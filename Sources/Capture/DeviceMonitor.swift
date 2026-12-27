import Foundation
import IOKit.hid

/// Runs on the tap's run loop. Unrecognized and virtual hardware never supplies a device label.
final class DeviceMonitor {
  private var manager: IOHIDManager?
  var state = DeviceState()
  var allowed: () -> Bool = { false }
  var disconnected: () -> Void = {}

  func start() {
    let m = IOHIDManagerCreate(kCFAllocatorDefault, 0)
    manager = m
    let matches = [6, 2].map { ["DeviceUsagePage": 1, "DeviceUsage": $0] }
    IOHIDManagerSetDeviceMatchingMultiple(m, matches as CFArray)
    IOHIDManagerSetInputValueMatchingMultiple(
      m, [["ElementUsagePage": 7], ["ElementUsagePage": 9]] as CFArray)
    let context = Unmanaged.passUnretained(self).toOpaque()
    IOHIDManagerRegisterDeviceMatchingCallback(
      m,
      { pointer, _, _, device in
        guard let pointer else { return }
        let monitor = Unmanaged<DeviceMonitor>.fromOpaque(pointer).takeUnretainedValue()
        monitor.add(device)
      }, context)
    IOHIDManagerRegisterDeviceRemovalCallback(
      m,
      { pointer, _, _, device in
        guard let pointer else { return }
        let monitor = Unmanaged<DeviceMonitor>.fromOpaque(pointer).takeUnretainedValue()
        monitor.state.remove(monitor.identifier(device))
        monitor.disconnected()
      }, context)
    IOHIDManagerRegisterInputValueCallback(
      m,
      { pointer, result, _, value in
        guard let pointer, result == kIOReturnSuccess else { return }
        let monitor = Unmanaged<DeviceMonitor>.fromOpaque(pointer).takeUnretainedValue()
        guard monitor.allowed() else { return }
        let element = IOHIDValueGetElement(value)
        let page = IOHIDElementGetUsagePage(element)
        let usage = Int(IOHIDElementGetUsage(element))
        let code =
          page == 7
          ? DeviceState.usage[usage] : (page == 9 && (1...32).contains(usage) ? 511 + usage : nil)
        let device = IOHIDElementGetDevice(element)
        guard let code,
          IOHIDValueGetLength(value) <= 4
        else { return }
        monitor.state.set(
          code, physical: monitor.identifier(device), down: IOHIDValueGetIntegerValue(value) != 0)
      }, context)
    IOHIDManagerScheduleWithRunLoop(m, CFRunLoopGetCurrent(), CFRunLoopMode.commonModes.rawValue)
    if IOHIDManagerOpen(m, 0) != kIOReturnSuccess { stop() }
  }
  private func identifier(_ device: IOHIDDevice) -> UInt64 {
    UInt64(UInt(bitPattern: Unmanaged.passUnretained(device).toOpaque()))
  }
  private func add(_ device: IOHIDDevice) {
    func property(_ name: String) -> Any? { IOHIDDeviceGetProperty(device, name as CFString) }
    guard let vendor = property("VendorID") as? Int, let product = property("ProductID") as? Int,
      let transport = property("Transport") as? String,
      let id = DeviceState.group(
        vendor: vendor, product: product, transport: transport,
        keyboard: IOHIDDeviceConformsTo(device, 1, 6))
    else { return }
    state.devices[identifier(device)] = id
  }
  func stop() {
    guard let m = manager else { return }
    IOHIDManagerUnscheduleFromRunLoop(m, CFRunLoopGetCurrent(), CFRunLoopMode.commonModes.rawValue)
    IOHIDManagerClose(m, 0)
    manager = nil
    state = DeviceState()
  }
}
