import AppKit
import Carbon
import CoreGraphics

/// The OS delivers events only to this private run loop. The menu and database never block it.
final class InputMonitor: @unchecked Sendable {
  private let counter: Counter
  private let devices = DeviceMonitor()
  private var port: CFMachPort?
  private var loop: CFRunLoop?
  private var source: CFRunLoopSource?
  private var watch: Timer?
  private var secure = false
  private var pressed: Set<Int> = []
  private let ready = DispatchSemaphore(value: 0)
  private let stopped = DispatchSemaphore(value: 0)
  private var mouse = false
  private var perDevice = false
  private var initialized = false
  var onRevoked: () -> Void = {}
  var onSecure: (Bool) -> Void = { _ in }

  init(_ counter: Counter) { self.counter = counter }

  func start(mouse: Bool, perDevice: Bool, consent: Bool) -> Bool {
    guard consent, CGPreflightListenEventAccess() else { return false }
    self.mouse = mouse
    self.perDevice = perDevice
    Thread.detachNewThread { [self] in
      Thread.current.name = "KeyTrace capture"
      loop = CFRunLoopGetCurrent()
      initialized = install()
      ready.signal()
      if initialized { CFRunLoopRun() }
      watch?.invalidate()
      devices.stop()
      if let port { CFMachPortInvalidate(port) }
      stopped.signal()
    }
    ready.wait()
    return initialized
  }
  func stop() {
    counter.gate(consent: false, authorized: false)
    if initialized, let loop {
      // A stop queued just before the worker enters CFRunLoopRun must still take effect.
      CFRunLoopPerformBlock(loop, CFRunLoopMode.commonModes.rawValue) {
        CFRunLoopStop(CFRunLoopGetCurrent())
      }
      CFRunLoopWakeUp(loop)
      stopped.wait()
      initialized = false
    }
  }
  private func install() -> Bool {
    var types: [CGEventType] = [.keyDown, .keyUp, .flagsChanged, CGEventType(rawValue: 14)!]
    if mouse {
      types += [
        .leftMouseDown, .rightMouseDown, .otherMouseDown, .leftMouseUp, .rightMouseUp,
        .otherMouseUp,
        .leftMouseDragged, .rightMouseDragged, .otherMouseDragged, .mouseMoved, .scrollWheel,
      ]
    }
    let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
    guard
      let port = CGEvent.tapCreate(
        tap: .cgSessionEventTap, place: .tailAppendEventTap,
        options: .listenOnly, eventsOfInterest: mask,
        callback: { _, type, event, context in
          if let context {
            Unmanaged<InputMonitor>.fromOpaque(context).takeUnretainedValue().receive(type, event)
          }
          return Unmanaged.passUnretained(event)
        }, userInfo: Unmanaged.passUnretained(self).toOpaque())
    else { return false }
    self.port = port
    source = CFMachPortCreateRunLoopSource(nil, port, 0)
    CFRunLoopAddSource(loop, source, .commonModes)
    counter.gate(consent: true, authorized: true)
    _ = permitted()
    if perDevice {
      devices.allowed = { [weak self] in self?.permitted() == true }
      devices.disconnected = { [weak self] in self?.reset() }
      devices.start()
    }
    let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
      guard let self else { return }
      if !CGPreflightListenEventAccess() || !CFMachPortIsValid(port) {
        self.revoke()
      } else {
        _ = self.permitted()
      }
    }
    timer.tolerance = 0.3
    watch = timer
    CFRunLoopAddTimer(loop, timer, .commonModes)
    CGEvent.tapEnable(tap: port, enable: true)
    return true
  }

  private func revoke() {
    counter.gate(consent: false, authorized: false)
    onRevoked()
    CFRunLoopStop(CFRunLoopGetCurrent())
  }
  private func reset() {
    counter.interrupt()
    devices.state.clear()
    pressed.removeAll()
  }
  private func permitted() -> Bool {
    let flag = IsSecureEventInputEnabled()
    if flag != secure {
      secure = flag
      reset()
      onSecure(flag)
    }
    return !flag
  }
  #if QA
    @discardableResult func synthetic(_ type: CGEventType, _ event: CGEvent) -> Bool {
      precondition(port == nil)
      receive(type, event)
      return !secure
    }
  #endif
  private func receive(_ type: CGEventType, _ event: CGEvent) {
    if type == .tapDisabledByUserInput {
      revoke()
      return
    }
    if type == .tapDisabledByTimeout {
      reset()
      guard CGPreflightListenEventAccess(), let port else {
        revoke()
        return
      }
      CGEvent.tapEnable(tap: port, enable: true)
      return
    }
    guard permitted() else { return }
    func field(_ key: CGEventField) -> Int { Int(event.getIntegerValueField(key)) }
    func button() -> Int { min(63, max(0, field(.mouseEventButtonNumber))) }
    switch type {
    case .keyDown, .keyUp, .flagsChanged:
      let code = field(.keyboardEventKeycode)
      guard (0...255).contains(code) else { return }
      let flags = event.flags
      if type == .flagsChanged {
        if code == 57 {
          counter.ingest(.pulse(code))
          return
        }
        guard let mask = Self.sides[code] else { return }
        let down = flags.rawValue & mask != 0
        key(code, down: down, repeating: false, flags: nil)
      } else {
        let modifiers =
          (flags.contains(.maskCommand) ? 1 : 0) | (flags.contains(.maskControl) ? 2 : 0)
          | (flags.contains(.maskAlternate) ? 4 : 0) | (flags.contains(.maskShift) ? 8 : 0)
        key(
          code, down: type == .keyDown, repeating: field(.keyboardEventAutorepeat) != 0,
          flags: modifiers)
      }
    case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
      let length = hypot(Double(field(.mouseEventDeltaX)), Double(field(.mouseEventDeltaY)))
      let btn = type == .mouseMoved ? nil : button()
      let device = btn.map { devices.state.current($0 + 512) } ?? "merged"
      counter.ingest(.motion(length, dragging: btn), device: device)
    case .scrollWheel:
      counter.ingest(
        .scroll(
          Double(field(.scrollWheelEventPointDeltaAxis1)),
          Double(field(.scrollWheelEventPointDeltaAxis2))))
    case .leftMouseDown, .rightMouseDown, .otherMouseDown:
      let b = button()
      counter.ingest(
        .button(b, clicks: field(.mouseEventClickState)), device: devices.state.press(512 + b))
    case .leftMouseUp, .rightMouseUp, .otherMouseUp:
      let b = button()
      counter.ingest(.lift(b), device: devices.state.release(512 + b))
    default:
      if type.rawValue == 14 {
        autoreleasepool {
          guard let special = NSEvent(cgEvent: event), special.subtype.rawValue == 8 else { return }
          let code = (special.data1 >> 16) & 0xffff
          guard [0, 1, 2, 3, 7, 14, 16, 17, 18, 19, 20, 21, 22].contains(code) else { return }
          key(
            256 + code, down: ((special.data1 >> 8) & 0xff) == 10,
            repeating: special.data1 & 1 != 0, flags: nil)
        }
      }
    }
  }
  private func key(_ code: Int, down: Bool, repeating: Bool, flags: Int?) {
    if down {
      if !repeating && !pressed.insert(code).inserted { return }
      let device = repeating ? devices.state.current(code) : devices.state.press(code)
      counter.ingest(.press(code, repeatKey: repeating, flags: flags), device: device)
    } else {
      pressed.remove(code)
      counter.ingest(.release(code), device: devices.state.release(code))
    }
  }
  // Device-specific modifier masks from the public IOLLEvent.h header.
  private static let sides: [Int: UInt64] = [
    59: 1, 56: 2, 60: 4, 55: 8, 54: 16, 58: 32, 61: 64, 62: 8192, 63: 0x800000,
  ]
}
