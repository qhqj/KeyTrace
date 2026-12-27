import Foundation
import SQLite3

enum StoreError: Error {
  case database(Int32)
  case newerVersion, invalidArchive, tooLarge
}

struct Archive: Codable {
  let version: Int
  let records: [Record]

  static func validate(_ row: Record) throws {
    let m = row.totals
    let h = row.slot
    let device = h.device
    let validID =
      device == "all"
      || (device.count == 18 && device.hasPrefix("d-")
        && device.dropFirst(2).allSatisfy { $0.isHexDigit && $0.isASCII })
    let ints = [m.doubles, m.drags, m.active, m.typing, m.mouse, m.peak, m.longest]
    let doubles = [m.distance, m.up, m.down, m.horizontal]
    guard validID, Civil.all.contains(h.day), let date = Civil.date(h.day),
      Civil.day(date) == h.day,
      (0..<24).contains(h.hour), ints.allSatisfy({ (0...100_000_000).contains($0) }),
      doubles.allSatisfy({ $0.isFinite && (0...1e13).contains($0) }),
      m.keys.allSatisfy({
        (0..<512).contains($0.key)
          && [$0.value.count, $0.value.repeats, $0.value.releases].allSatisfy({
            (0...100_000_000).contains($0)
          }) && (0...100_000_000_000).contains($0.value.heldMS)
      }),
      m.buttons.allSatisfy({ (0...63).contains($0.key) && (0...100_000_000).contains($0.value) }),
      m.shortcuts.allSatisfy({ Chord.allowed($0.key) && (0...100_000_000).contains($0.value) })
    else { throw StoreError.invalidArchive }
  }

  static func decode(_ data: Data) throws -> [Record] {
    guard data.count <= 128 * 1024 * 1024 else { throw StoreError.tooLarge }
    let archive = try JSONDecoder().decode(Self.self, from: data)
    guard archive.version == 1, archive.records.count <= 400_000 else {
      throw StoreError.invalidArchive
    }
    var seen = Set<Hour>()
    for row in archive.records {
      try validate(row)
      guard seen.insert(row.slot).inserted else { throw StoreError.invalidArchive }
    }
    return archive.records
  }

  static func json(_ rows: [Record]) throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    return try encoder.encode(Archive(version: 1, records: rows))
  }

  /// One row per metric. All text fields are constant tokens or validated device aliases.
  static func csv(_ rows: [Record]) -> Data {
    var result = "day,hour,device,metric,code,value\n"
    for row in rows {
      let m = row.totals
      let prefix = "\(row.slot.day),\(row.slot.hour),\(row.slot.device),"
      for (k, v) in m.keys.sorted(by: { $0.key < $1.key }) {
        result += prefix + "key,\(k),\(v.count)\n" + prefix + "repeat,\(k),\(v.repeats)\n"
        result += prefix + "held_ms,\(k),\(v.heldMS)\n" + prefix + "releases,\(k),\(v.releases)\n"
      }
      for (k, v) in m.buttons.sorted(by: { $0.key < $1.key }) {
        result += prefix + "button,\(k),\(v)\n"
      }
      for (k, v) in m.shortcuts.sorted(by: { $0.key < $1.key }) {
        result += prefix + "shortcut,\(k),\(v)\n"
      }
      for (label, value) in [
        ("double", m.doubles), ("drag", m.drags), ("active_s", m.active),
        ("typing_s", m.typing), ("mouse_s", m.mouse), ("peak_kpm", m.peak),
        ("longest_s", m.longest),
      ] {
        result += prefix + "\(label),,\(value)\n"
      }
      for (label, value) in [
        ("distance_pt", m.distance), ("up", m.up), ("down", m.down), ("horizontal", m.horizontal),
      ] {
        result += prefix + "\(label),,\(value)\n"
      }
    }
    return Data(result.utf8)
  }
}

/// Single owner. Each transaction replaces complete hour cells. SQLite's rollback journal
/// is sufficient for a single process and does not retain a WAL full of intermediate versions.
final class Store {
  private var db: OpaquePointer?
  private let encoder = JSONEncoder()
  private let decoder = JSONDecoder()

  init(path: String) throws {
    let status = sqlite3_open_v2(
      path, &db, SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX, nil)
    guard status == SQLITE_OK else {
      sqlite3_close(db)
      db = nil
      throw StoreError.database(status)
    }
    encoder.outputFormatting = [.sortedKeys]
    sqlite3_busy_timeout(db, 2000)
    try exec(
      "PRAGMA journal_mode=DELETE; PRAGMA synchronous=FULL; PRAGMA secure_delete=ON; PRAGMA temp_store=MEMORY; PRAGMA cache_size=-1024"
    )
    let version = try statement("PRAGMA user_version") { s -> Int32 in
      guard sqlite3_step(s) == SQLITE_ROW else { throw failure }
      return sqlite3_column_int(s, 0)
    }
    guard version <= 2 else { throw StoreError.newerVersion }
    if version < 2 {
      try transaction {
        if version < 1 {
          try exec(
            """
            CREATE TABLE cells(day INTEGER NOT NULL, hour INTEGER NOT NULL CHECK(hour BETWEEN 0 AND 23),
            device TEXT NOT NULL, metrics BLOB NOT NULL, PRIMARY KEY(day,hour,device)) WITHOUT ROWID;
            PRAGMA user_version=1;
            """)
        }
        try exec(
          "CREATE INDEX IF NOT EXISTS by_device ON cells(device,day,hour); PRAGMA user_version=2")
      }
    }
  }
  deinit { sqlite3_close(db) }
  private var failure: StoreError { .database(sqlite3_errcode(db)) }
  private func exec(_ sql: String) throws {
    guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw failure }
  }
  private func statement<T>(_ sql: String, _ body: (OpaquePointer) throws -> T) throws -> T {
    var handle: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &handle, nil) == SQLITE_OK, let handle else {
      throw failure
    }
    defer { sqlite3_finalize(handle) }
    return try body(handle)
  }
  private func transaction(_ block: () throws -> Void) throws {
    try exec("BEGIN IMMEDIATE")
    do {
      try block()
      try exec("COMMIT")
    } catch {
      try? exec("ROLLBACK")
      throw error
    }
  }
  private func bind(_ s: OpaquePointer, _ h: Hour) throws {
    guard sqlite3_bind_int64(s, 1, Int64(h.day)) == SQLITE_OK,
      sqlite3_bind_int64(s, 2, Int64(h.hour)) == SQLITE_OK,
      sqlite3_bind_text(s, 3, h.device, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
        == SQLITE_OK
    else { throw failure }
  }
  private func metrics(_ s: OpaquePointer, _ index: Int32) throws -> Metrics {
    guard let ptr = sqlite3_column_blob(s, index) else { throw StoreError.invalidArchive }
    return try decoder.decode(
      Metrics.self, from: Data(bytes: ptr, count: Int(sqlite3_column_bytes(s, index))))
  }
  private func put(_ slot: Hour, _ value: Metrics) throws {
    let data = try encoder.encode(value)
    try statement("INSERT OR REPLACE INTO cells VALUES(?,?,?,?)") { s in
      try bind(s, slot)
      try data.withUnsafeBytes { ptr in
        guard sqlite3_bind_blob(s, 4, ptr.baseAddress, Int32(ptr.count), nil) == SQLITE_OK,
          sqlite3_step(s) == SQLITE_DONE
        else { throw failure }
      }
    }
  }
  @discardableResult
  func save(_ delta: [Hour: Metrics]) throws -> Set<Hour> {
    guard !delta.isEmpty else { return [] }
    var inserted = Set<Hour>()
    try transaction {
      for (slot, addition) in delta {
        var metric = try statement("SELECT metrics FROM cells WHERE day=? AND hour=? AND device=?")
        { s -> Metrics in
          try bind(s, slot)
          switch sqlite3_step(s) {
          case SQLITE_DONE:
            inserted.insert(slot)
            return Metrics()
          case SQLITE_ROW: return try metrics(s, 0)
          default: throw failure
          }
        }
        metric.add(addition)
        try put(slot, metric)
      }
    }
    return inserted
  }
  func scan(
    _ range: ClosedRange<Int> = Civil.all, device: String? = nil,
    _ block: (Hour, Metrics) -> Void
  ) throws {
    let sql =
      "SELECT day,hour,device,metrics FROM cells WHERE day BETWEEN ? AND ?"
      + (device == nil ? "" : " AND device=?") + " ORDER BY day,hour,device"
    try statement(sql) { s in
      sqlite3_bind_int64(s, 1, Int64(range.lowerBound))
      sqlite3_bind_int64(s, 2, Int64(range.upperBound))
      if let device {
        sqlite3_bind_text(s, 3, device, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
      }
      while true {
        switch sqlite3_step(s) {
        case SQLITE_DONE: return
        case SQLITE_ROW:
          guard let id = sqlite3_column_text(s, 2) else { throw StoreError.invalidArchive }
          let slot = Hour(
            day: Int(sqlite3_column_int(s, 0)), hour: Int(sqlite3_column_int(s, 1)),
            device: String(cString: id))
          block(slot, try metrics(s, 3))
        default: throw failure
        }
      }
    }
  }
  func devices() throws -> [String] {
    try statement("SELECT DISTINCT device FROM cells WHERE device != 'all' ORDER BY device") { s in
      var result: [String] = []
      while sqlite3_step(s) == SQLITE_ROW {
        if let str = sqlite3_column_text(s, 0) { result.append(String(cString: str)) }
      }
      return result
    }
  }
  func rows() throws -> [Record] {
    var records: [Record] = []
    try scan { records.append(Record(slot: $0, totals: $1)) }
    return records
  }
  func restore(_ data: Data) throws {
    let records = try Archive.decode(data)
    try transaction {
      try exec("DELETE FROM cells")
      for row in records { try put(row.slot, row.totals) }
    }
  }
  func erase(_ range: ClosedRange<Int>) throws {
    try statement("DELETE FROM cells WHERE day BETWEEN ? AND ?") { s in
      sqlite3_bind_int64(s, 1, Int64(range.lowerBound))
      sqlite3_bind_int64(s, 2, Int64(range.upperBound))
      guard sqlite3_step(s) == SQLITE_DONE else { throw failure }
    }
    if range == Civil.all { try exec("VACUUM") }
  }
}

/// Keep only identifiers of hours created by this run. The original counts of a
/// partially used hour (e.g. after relaunch or a clock change) must not enter the
/// live totals, so those few overlapping cells retain their session-only metrics.
struct LiveSession: Codable {
  private(set) var created: Set<Hour> = []
  private(set) var overlapping: [Hour: Metrics] = [:]

  mutating func committed(_ data: [Hour: Metrics], inserted: Set<Hour>) {
    created.formUnion(inserted)
    for (slot, m) in data where !created.contains(slot) {
      overlapping[slot, default: Metrics()].add(m)
    }
  }
  mutating func erase(_ range: ClosedRange<Int>) {
    created = created.filter { !range.contains($0.day) }
    overlapping = overlapping.filter { !range.contains($0.key.day) }
  }
  func read(_ store: Store, device: String) throws -> Summary {
    var result = Summary()
    if let first = created.map(\.day).min(), let last = created.map(\.day).max() {
      try store.scan(first...last, device: device) { slot, m in
        if created.contains(slot) { result.include(slot, m) }
      }
    }
    for (slot, m) in overlapping where slot.device == device { result.include(slot, m) }
    return result
  }
}
