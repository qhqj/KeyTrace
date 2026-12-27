import Foundation

/// Only a currently held switch can help label a Quartz event. HID never increments totals.
struct DeviceState {
  private var switches: [Int: Set<UInt64>] = [:]
  private var bindings: [Int: String] = [:]
  var devices: [UInt64: String] = [:]

  static func group(vendor: Int, product: Int, transport: String, keyboard: Bool) -> String? {
    let buses = ["USB", "Bluetooth", "BluetoothLowEnergy", "SPI", "I2C", "AID", "SPU", "BT-AACP"]
    guard let bus = buses.firstIndex(of: transport), vendor > 0, product > 0 else { return nil }
    // No serial number, location ID, Bluetooth address or registry ID in persistent data.
    return String(
      format: "d-%04x%04x%04x%04x", vendor & 65535, product & 65535, bus + 1, keyboard ? 1 : 2)
  }
  mutating func set(_ code: Int, physical: UInt64, down: Bool) {
    if down {
      switches[code, default: []].insert(physical)
    } else {
      switches[code]?.remove(physical)
    }
  }
  mutating func press(_ code: Int) -> String {
    let held = switches[code] ?? []
    // The 6KRO and NKRO collections of one receiver can both report a switch.
    // Agree only on a known model group. HID is never another count source.
    let source: String
    if let first = held.first, let group = devices[first], held.allSatisfy({ devices[$0] == group })
    {
      source = group
    } else {
      source = "merged"
    }
    bindings[code] = source
    return source
  }
  mutating func release(_ code: Int) -> String { bindings.removeValue(forKey: code) ?? "merged" }
  func current(_ code: Int) -> String { bindings[code] ?? "merged" }
  mutating func remove(_ id: UInt64) {
    devices.removeValue(forKey: id)
    for key in switches.keys { switches[key]?.remove(id) }
    bindings.removeAll()
  }
  mutating func clear() {
    switches.removeAll()
    bindings.removeAll()
  }

  // USB HID keyboard page → macOS hardware key code. Never interpret a character.
  static let usage: [Int: Int] = {
    var keys = [Int: Int]()
    let letters = [
      0, 11, 8, 2, 14, 3, 5, 4, 34, 38, 40, 37, 46, 45, 31, 35, 12, 15, 1, 17, 32, 9, 13, 7, 16, 6,
    ]
    for (offset, code) in letters.enumerated() { keys[4 + offset] = code }
    let row = [
      18, 19, 20, 21, 23, 22, 26, 28, 25, 29, 36, 53, 51, 48, 49, 27, 24, 33, 30, 42, 42, 41, 39,
      50, 43, 47, 44, 57,
    ]
    for (offset, code) in row.enumerated() { keys[30 + offset] = code }
    let functions = [
      122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113, 114, 115, 116, 117,
      119, 121, 124, 123, 125, 126, 71, 75, 67, 78, 69, 76, 83, 84, 85, 86, 87, 88, 89, 91, 92, 82,
      65, 10, 110,
    ]
    for (offset, code) in functions.enumerated() { keys[58 + offset] = code }
    for (offset, code) in [59, 56, 58, 55, 62, 60, 61, 54].enumerated() {
      keys[224 + offset] = code
    }
    for (offset, code) in [105, 107, 113, 106, 64, 79, 80, 90].enumerated() {
      keys[104 + offset] = code
    }
    keys[103] = 81
    keys[135] = 94
    keys[137] = 93
    keys[138] = 104
    keys[139] = 102
    return keys
  }()
}
