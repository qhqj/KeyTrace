import Foundation

struct Cap: Codable, Hashable, Identifiable {
  var code: Int
  var label: String
  var win: String?
  var aliases: [Int]?
  var alternate: String?
  var firmware: Bool?
  var isFirmware: Bool { firmware == true }
  func legend(_ windows: Bool, extended: Bool) -> String {
    let base = text(windows)
    guard extended else { return base }
    if let symbol = Self.shifted[code], base == symbol.first || base == symbol.second {
      return symbol.first + " " + symbol.second
    }
    if let alternate, !windows { return base + " " + alternate }
    return base
  }
  private static let shifted: [Int: (first: String, second: String)] = {
    let codes = [
      50, 18, 19, 20, 21, 23, 22, 26, 28, 25, 29, 27, 24, 33, 30, 42, 41, 39, 43, 47, 44,
    ]
    let base = Array("`1234567890-=[]\\;',./")
    let shift = Array("~!@#$%^&*()_+{}|:\"<>?")
    return Dictionary(
      uniqueKeysWithValues: codes.indices.map { (codes[$0], (String(base[$0]), String(shift[$0]))) }
    )
  }()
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
    var taken = Set(keys.map(\.code))
    for (i, k) in keys.enumerated() {
      guard (k.alternate?.count ?? 0) <= 12, (k.aliases?.count ?? 0) <= 12 else { return false }
      for alias in k.aliases ?? [] {
        guard (0..<512).contains(alias), taken.insert(alias).inserted else { return false }
      }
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
  // A presentation-only projection. The SQLite cells keep the original codes so
  // toggling layouts never mutates an archive or adds an extra press.
  func projected(_ raw: Metrics) -> Metrics {
    var output = raw
    for cap in keys {
      for alias in cap.aliases ?? [] {
        if let stroke = output.keys.removeValue(forKey: alias) {
          output.keys[cap.code, default: Stroke()].add(stroke)
        }
      }
    }
    return output
  }
  func projected(_ raw: Summary) -> Summary {
    var output = raw
    output.total = projected(raw.total)
    output.daily = raw.daily.mapValues { projected($0) }
    return output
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
