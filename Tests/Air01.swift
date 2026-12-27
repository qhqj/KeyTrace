import AppKit
import Carbon
import CoreGraphics
import Foundation
import IOKit

// Independent matrix of USB usage IDs by physical position in Mac mode.
// Neither a firmware light key nor a firmware Fn layer has a standard keyboard-page usage.
private let rows = [
  [41, 58, 59, 60, 61, 62, 63, 64, 65, 66, 67, 68, 69, 70, 73, 0],
  [53, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 45, 46, 42, 74],
  [43, 20, 26, 8, 21, 23, 28, 24, 12, 18, 19, 47, 48, 49, 77],
  [57, 4, 22, 7, 9, 10, 11, 13, 14, 15, 51, 52, 40, 75],
  [225, 29, 27, 6, 25, 5, 17, 16, 54, 55, 56, 229, 82, 78],
  [0, 224, 226, 227, 44, 231, 230, 80, 81, 79],
]

func testAir01(_ board: Board) {
  let caps = board.keys.sorted { ($0.y, $0.x) < ($1.y, $1.x) }
  let usages = rows.flatMap { $0 }
  for cap in caps {
    if let icon = cap.alternate {
      precondition(NSImage(systemSymbolName: icon, accessibilityDescription: nil) != nil)
    }
  }
  precondition(caps.count == 84 && usages.count == 84)
  for (index, row) in rows.enumerated() {
    let line = caps.filter { $0.y == Double(index) }
    precondition(line.count == row.count && line.first?.x == 0 && line.last!.x + line.last!.w == 16)
  }
  for (cap, usage) in zip(caps, usages) where usage != 0 {
    precondition(DeviceState.usage[usage] == cap.code)
  }
  precondition(caps[15].isFirmware && caps[74].code == kVK_Function)
  precondition(caps[14].code == kVK_Help && caps[13].code == kVK_F13)
  precondition(caps[16].legend(false, extended: true).last == "~")
  precondition(caps[17].legend(false, extended: true) == "1 !")
  precondition(caps[17].legend(false, extended: false) == "1")
  var invalid = board
  invalid.keys[0].aliases = [kVK_F3]
  precondition(!invalid.valid())
  var raw = Metrics()
  for code in [259, 258, 274, 276, 272, 273, 275, 263, 74, 257, 73, 256, 72, kVK_F12] {
    raw.keys[code] = Stroke(count: 2, repeats: 3, heldMS: 4, releases: 2)
  }
  let mapped = board.projected(raw)
  precondition(mapped.keys[kVK_F12] == Stroke(count: 6, repeats: 9, heldMS: 12, releases: 6))
  precondition(mapped.presses == raw.presses && mapped.repeats == raw.repeats)
  precondition(board.projected(mapped) == mapped && raw.keys[256]?.count == 2)
  print(
    "PASS Air 01 84 positions, Mac USB map, media aliases, shift legends and archive invariance")
  if ProcessInfo.processInfo.environment["KEYTRACE_RECEIVER"] == "1" {
    checkReceiver(Set(usages).subtracting([0]))
  }
  guard !IsSecureEventInputEnabled() else {
    print("SKIP Air 01 Quartz test during Secure Input")
    return
  }
  let counter = Counter()
  let monitor = InputMonitor(counter)
  counter.gate(consent: true, authorized: true)
  counter.configure(Rules(repeats: true))
  let sides = [
    kVK_Shift: 2, kVK_RightShift: 4, kVK_Command: 8, kVK_RightCommand: 16, kVK_Control: 1,
    kVK_Option: 32, kVK_RightOption: 64,
  ]
  func send(_ code: Int, _ type: CGEventType, _ flags: Int = 0, _ repeated: Bool = false) {
    let event = CGEvent(
      keyboardEventSource: nil, virtualKey: CGKeyCode(code), keyDown: type != .keyUp)!
    event.flags = CGEventFlags(rawValue: UInt64(flags))
    event.setIntegerValueField(.keyboardEventAutorepeat, value: repeated ? 1 : 0)
    precondition(monitor.synthetic(type, event))
  }
  let codes = zip(caps, usages).compactMap { $1 == 0 ? nil : $0.code }
  for code in codes {
    if let bit = sides[code] {
      send(code, .flagsChanged, bit)
      send(code, .flagsChanged)
    } else if code == kVK_CapsLock {
      send(code, .flagsChanged, 1 << 16)
    } else {
      send(code, .keyDown)
      send(code, .keyDown)
      send(code, .keyDown, 0, true)
      send(code, .keyUp)
    }
  }
  var result = Metrics()
  for m in counter.drain().values { result.add(m) }
  precondition(result.presses == 82 && result.repeats == 74)
  for code in codes {
    precondition(result.keys[code]?.count == 1)
    precondition(result.keys[code]?.releases == (code == kVK_CapsLock ? 0 : 1))
  }
  for media in [0, 1, 2, 3, 7, 16, 17, 18, 19, 20] {
    for state in [0x0a00, 0x0a00, 0x0a01, 0x0b00] {
      let event = NSEvent.otherEvent(
        with: .systemDefined, location: .zero, modifierFlags: [],
        timestamp: 0, windowNumber: 0, context: nil, subtype: 8, data1: media << 16 | state,
        data2: -1)!
      precondition(monitor.synthetic(CGEventType(rawValue: 14)!, event.cgEvent!))
    }
  }
  var media = Metrics()
  for m in counter.drain().values { media.add(m) }
  let projected = board.projected(media)
  precondition(projected.presses == 10 && projected.repeats == 10)
  precondition(projected.keys[kVK_F7]?.count == 2 && projected.keys[kVK_F9]?.count == 2)
  precondition(projected.keys[kVK_F12]?.count == 1 && projected.keys[kVK_F10]?.releases == 1)
  print("PASS unposted media events including duplicate down, separate repeat and release")
  monitor.stop()
  print("PASS 82 unposted Air 01 Quartz keys, duplicate downs, 74 repeats, 81 releases")
}

// Optional hardware smoke test. Read only static IORegistry descriptors, never HID input reports.
private func checkReceiver(_ expected: Set<Int>) {
  var iterator: io_iterator_t = 0
  precondition(
    IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOHIDDevice"), &iterator)
      == KERN_SUCCESS)
  defer { IOObjectRelease(iterator) }
  var ranges = Set<Int>()
  var consumer = false
  var nkro = false
  var array = false
  while true {
    let entry = IOIteratorNext(iterator)
    guard entry != 0 else { break }
    defer { IOObjectRelease(entry) }
    func property(_ key: String) -> Any? {
      IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?
        .takeRetainedValue()
    }
    guard property("VendorID") as? Int == 0x38ee, property("ProductID") as? Int == 4,
      let descriptor = property("ReportDescriptor") as? Data
    else { continue }
    let bytes = [UInt8](descriptor)
    var page = 0
    var lower: Int?
    var upper: Int?
    var bits = 0
    var count = 0
    var i = 0
    while i < bytes.count {
      let prefix = Int(bytes[i])
      i += 1
      guard prefix != 254 else { break }
      let n = [0, 1, 2, 4][prefix & 3]
      guard i + n <= bytes.count else { break }
      var value = 0
      for j in 0..<n { value |= Int(bytes[i + j]) << (8 * j) }
      i += n
      switch prefix & 0xfc {
      case 0x04: page = value
      case 0x74: bits = value
      case 0x94: count = value
      case 0x18: lower = value
      case 0x28: upper = value
      case 0x80:
        if value & 1 == 0, let low = lower, let high = upper, low <= high, high < 1024 {
          if page == 7 {
            ranges.formUnion(low...high)
            nkro = nkro || bits == 1 && count >= 100
            array = array || bits == 8 && count == 6
          }
          if page == 12 { consumer = true }
        }
        lower = nil
        upper = nil
      default:
        if prefix & 12 == 0 {
          lower = nil
          upper = nil
        }
      }
    }
  }
  guard !ranges.isEmpty else {
    print("SKIP receiver 38ee:0004 not present")
    return
  }
  precondition(expected.isSubset(of: ranges))
  print(
    "PASS Akko 38ee:0004 static HID ranges cover \(expected.count) usages. 6KRO=\(array) NKRO=\(nkro) consumer=\(consumer). No actuation tested."
  )
}
