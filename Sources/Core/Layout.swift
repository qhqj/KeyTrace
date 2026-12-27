import Foundation

struct Cap: Codable, Hashable, Identifiable {
  var code: Int
  var label: String
  var win: String?
  var x: Double, y: Double, w: Double, h: Double
  var finger: Int
  var id: Int { code }
  func text(_ windows: Bool) -> String { windows ? win ?? label : label }
}

struct Board: Codable, Identifiable, Hashable {
  var id: String
  var name: String
  var keys: [Cap]
  var width: Double { keys.map { $0.x + $0.w }.max() ?? 1 }
  var height: Double { keys.map { $0.y + $0.h }.max() ?? 1 }
  func valid() -> Bool {
    guard (1...180).contains(keys.count), !name.isEmpty, name.count <= 64,
      !id.isEmpty, id.count < 80, Set(keys.map(\.code)).count == keys.count
    else { return false }
    for (i, k) in keys.enumerated() {
      guard (0...40).contains(k.x), (0...14).contains(k.y), (0.4...12).contains(k.w),
        (0.4...6).contains(k.h), (0..<512).contains(k.code), !k.label.isEmpty,
        k.label.count <= 18, (k.win?.count ?? 0) <= 18, (0...9).contains(k.finger)
      else { return false }
      for other in keys.prefix(i) {
        if min(k.x + k.w, other.x + other.w) - max(k.x, other.x) > 0.001
          && min(k.y + k.h, other.y + other.h) - max(k.y, other.y) > 0.001
        {
          return false
        }
      }
    }
    return true
  }
  static func read(_ url: URL) throws -> Board {
    let data = try Data(contentsOf: url, options: .mappedIfSafe)
    guard data.count < 256 * 1024 else { throw StoreError.tooLarge }
    let board = try JSONDecoder().decode(Self.self, from: data)
    guard board.valid() else { throw StoreError.invalidArchive }
    return board
  }
  static func load(_ folder: URL) throws -> [Self] {
    let files = try FileManager.default.contentsOfDirectory(
      at: folder, includingPropertiesForKeys: nil)
    return try files.filter { $0.pathExtension == "json" }.sorted { $0.path < $1.path }.map(read)
  }
  func fingers(_ metrics: Metrics) -> [Int] {
    var result = Array(repeating: 0, count: 10)
    for key in keys { result[key.finger] += metrics.keys[key.code]?.count ?? 0 }
    return result
  }
  func label(_ code: Int, windows: Bool = false) -> String {
    if let key = keys.first(where: { $0.code == code }) { return key.text(windows) }
    return Self.other[code] ?? "#\(code)"
  }
  static let other = [
    256: "Vol +", 257: "Vol −", 258: "☀ +", 259: "☀ −", 263: "Mute", 270: "⏏", 272: "Play",
    273: "Next", 274: "Prev", 275: "⏩", 276: "⏪", 277: "⌨ +", 278: "⌨ −", 76: "Num ↵", 65: "Num .",
    67: "Num ×", 69: "Num +", 71: "Clear", 75: "Num /", 78: "Num −", 81: "Num =", 82: "Num 0",
    83: "Num 1", 84: "Num 2", 85: "Num 3", 86: "Num 4", 87: "Num 5", 88: "Num 6", 89: "Num 7",
    91: "Num 8", 92: "Num 9", 63: "fn", 115: "Home", 119: "End", 116: "PgUp", 121: "PgDn",
    117: "Del", 114: "Ins",
  ]
  func chord(_ id: Int) -> String {
    let m = id / 512
    return
      ((m & 2 > 0 ? "⌃" : "") + (m & 4 > 0 ? "⌥" : "") + (m & 8 > 0 ? "⇧" : "")
      + (m & 1 > 0 ? "⌘" : "") + " " + label(id % 512))
  }
}

struct HeatScale {
  let cap: Double
  let logarithmic: Bool
  init(_ values: [Int], log: Bool) {
    let sorted = values.filter { $0 > 0 }.sorted()
    cap = sorted.isEmpty ? 1 : Double(sorted[Int(Double(sorted.count - 1) * 0.95)])
    logarithmic = log
  }
  func level(_ value: Int) -> Double {
    guard value > 0 else { return 0 }
    return min(1, logarithmic ? log1p(Double(value)) / log1p(cap) : Double(value) / cap)
  }
}
