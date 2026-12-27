import Foundation
import SQLite3

private func check(_ ok: Bool, _ label: String, line: Int = #line) {
  if !ok { fatalError("FAILED \(label) at line \(line)") }
  print("PASS \(label)")
}

@main enum Tests {
  static func main() throws {
    let args = CommandLine.arguments
    if args.contains("--crash") {
      let store = try Store(path: args.last!)
      var v = Metrics()
      v.buttons[0] = 27
      try store.save([Hour(day: 20_260_831, hour: 23): v])
      var db: OpaquePointer?
      sqlite3_open(args.last!, &db)
      guard sqlite3_exec(db, "BEGIN IMMEDIATE; DELETE FROM cells;", nil, nil, nil) == SQLITE_OK
      else { exit(2) }
      _exit(91)
    }
    if args.contains("--soak") {
      try soak(seconds: Int(args.last!) ?? 600)
      return
    }
    if args.contains("--ordinary") {
      try ordinary(seconds: Int(args.last!) ?? 60)
      return
    }
    let counter = Counter()
    let day = Date(timeIntervalSince1970: 1_788_111_234)
    func send(_ event: Signal, _ t: Double, _ device: String = "merged") {
      counter.ingest(event, device: device, time: t, date: day)
    }
    func total() -> Metrics { counter.drain()[Hour(day)] ?? Metrics() }
    send(.press(0), 0)
    check(total().presses == 0, "opt-in")
    counter.gate(consent: true, authorized: true)
    send(.press(0), 0)
    send(.press(0), 0.1)
    send(.press(1), 0.2)
    send(.press(0, repeatKey: true), 0.3)
    send(.release(0), 0.5)
    send(.release(1), 0.6)
    let result = total()
    check(
      result.presses == 2 && result.keys[0]?.heldMS == 500 && result.repeats == 0,
      "simultaneous, hold, duplicate, repeat default")
    counter.configure(Rules(repeats: true, shortcuts: Set(Chord.defaults)))
    send(.press(55), 1)
    send(.press(54), 1)
    send(.press(8), 1)
    send(.press(8, repeatKey: true), 1)
    send(.release(8), 2)
    send(.press(4), 2)
    let m = total()
    check(
      m.keys[55]?.count == 1 && m.keys[54]?.count == 1 && m.repeats == 1
        && m.shortcuts == [Chord.id(8, 1): 1] && !Chord.allowed(8),
      "sided modifiers and exact shortcut allowlist")
    check(counter.rate(now: 2) == 6 && counter.rate(now: 62) == 0, "rolling rate and expiry")
    counter.gate(consent: false, authorized: true)
    send(.press(56), 65)
    counter.gate(consent: true, authorized: false)
    send(.press(60), 66)
    counter.gate(consent: true, authorized: true, awake: false)
    send(.press(56), 67)
    counter.gate(consent: true, authorized: true, secure: true)
    send(.press(1), 68)
    check(total().presses == 0, "pause, permission loss, sleep, Secure Input gates")
    counter.gate(consent: true, authorized: true)
    for code in [56, 60, 59, 62, 58, 61, 55, 54, 18, 83, 123, 122, 256] { send(.press(code), 70) }
    check(total().keys.count == 13, "resume, wake, left/right, keypad, arrows, function, media")
    for i in 0...4 { send(.button(i, clicks: i == 0 ? 2 : 1), 71) }
    send(.motion(7, dragging: 0), 71)
    send(.motion(6, dragging: 0), 72)
    send(.lift(0), 72)
    send(.scroll(-3, 2), 73)
    send(.scroll(1, -4), 73)
    let mouse = total()
    check(
      mouse.clicks == 5 && mouse.drags == 1 && mouse.doubles == 1 && mouse.distance == 13
        && mouse.down == 3 && mouse.up == 1 && mouse.horizontal == 6 && mouse.mouse == 3,
      "mouse totals, activity and drag edge")
    counter.configure(Rules(mouse: false))
    send(.button(0, clicks: 1), 74)
    check(total().clicks == 0, "mouse disabled")
    counter.interrupt()
    let ids = ["d-0000000000000001", "d-0000000000000002"]
    for id in ids {
      send(.press(0), 100, id)
      send(.press(0), 100, id)
      send(.release(0), 100.1, id)
    }
    let delta = counter.drain()
    check(
      delta[Hour(day)]?.presses == 2 && delta.count == 3 && delta[Hour(day)]?.active == 1,
      "two devices, duplicate down suppression and union active second")
    let start = Civil.calendar.date(
      from: DateComponents(year: 2025, month: 12, day: 31, hour: 23, minute: 59, second: 59))!
    counter.ingest(.press(4), time: 200, date: start)
    counter.ingest(.press(5), time: 201, date: start.addingTimeInterval(1))
    let split = counter.drain()
    check(
      split[Hour(day: 20_251_231, hour: 23)]?.presses == 1
        && split[Hour(day: 20_260_101, hour: 0)]?.presses == 1
        && Civil.move(20_240_228, 1) == 20_240_229 && Civil.days(Civil.year(2024)) == 366,
      "year boundary and leap year")
    var utc = Civil.calendar
    utc.timeZone = TimeZone(secondsFromGMT: 0)!
    var pacific = utc
    pacific.timeZone = TimeZone(identifier: "America/Los_Angeles")!
    let repeated = Date(timeIntervalSince1970: 1_730_622_600)
    check(
      Hour(repeated, calendar: pacific)
        == Hour(repeated.addingTimeInterval(3600), calendar: pacific)
        && Hour(repeated, calendar: utc) != Hour(repeated, calendar: pacific),
      "DST fold and time zones")
    let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).path
    defer { try? FileManager.default.removeItem(atPath: path) }
    let process = Process()
    process.executableURL = URL(fileURLWithPath: args[0])
    process.arguments = ["--crash", path]
    try process.run()
    process.waitUntilExit()
    let store = try Store(path: path)
    check(
      try store.rows().first?.totals.clicks == 27 && process.terminationStatus == 91,
      "abrupt exit and rollback")
    try store.erase(Civil.all)
    try store.save(delta)
    try store.save(delta)
    try store.save(split)
    let rows = try Store(path: path).rows()
    check(
      rows.count == 5 && rows.first(where: { $0.slot == Hour(day) })?.totals.presses == 4,
      "SQLite incremental commit, reopen")
    let json = try Archive.json(rows)
    let csv = Archive.csv(rows)
    check(
      try Archive.decode(json) == rows && String(decoding: csv, as: UTF8.self).contains(",key,0,2"),
      "JSON and CSV")
    let fields = try JSONSerialization.jsonObject(with: json) as! [String: Any]
    let first = (fields["records"] as! [[String: Any]])[0]
    let allowed: Set<String> = [
      "keys", "shortcuts", "buttons", "doubles", "drags", "distance", "up", "down", "horizontal",
      "active", "typing", "mouse", "peak", "longest",
    ]
    check(
      Set((first["slot"] as! [String: Any]).keys) == ["day", "hour", "device"]
        && Set((first["totals"] as! [String: Any]).keys) == allowed,
      "aggregate-only serialized schema")
    do {
      try store.restore(Archive.json(rows + rows))
      fatalError("duplicate accepted")
    } catch StoreError.invalidArchive {}
    check(try store.rows() == rows, "failed import leaves data intact")
    try store.erase(20_251_231...20_260_101)
    check(try store.rows().count == 3, "range delete")
    try store.restore(json)
    check(try store.rows() == rows, "restore replaces, no double counting")
    try store.erase(Civil.all)
    check(try store.rows().isEmpty, "erase all")
    try extraTests()
    let now = ProcessInfo.processInfo.systemUptime
    DispatchQueue.concurrentPerform(iterations: 8) { i in
      for _ in 0..<50000 { counter.ingest(.pulse(i), time: 300, date: day) }
    }
    let seconds = ProcessInfo.processInfo.systemUptime - now
    check(total().presses == 400000, "concurrent 8 producers, 400000 pulses")
    print(String(format: "%.0f pulses/s (%.3fs)", 400000 / seconds, seconds))
  }

  static func ordinary(seconds: Int) throws {
    let c = Counter()
    c.gate(consent: true, authorized: true)
    let db = try Store(path: ":memory:")
    for i in 0..<(seconds * 125) {
      if i % 25 == 0 {
        c.ingest(.press(2))
        c.ingest(.release(2))
      }
      c.ingest(.motion(1.2, dragging: nil))
      if i % 3750 == 0 { try db.save(c.drain()) }
      usleep(8000)
    }
    try db.save(c.drain())
    print("ordinary presses", try db.rows().reduce(0) { $0 + $1.totals.presses })
  }
  static func soak(seconds: Int) throws {
    let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).path
    defer { try? FileManager.default.removeItem(atPath: path) }
    let store = try Store(path: path)
    let c = Counter()
    c.gate(consent: true, authorized: true)
    let start = ProcessInfo.processInfo.systemUptime
    var count = 0
    while ProcessInfo.processInfo.systemUptime - start < Double(seconds) {
      for i in 0..<1000 {
        c.ingest(.motion(1, dragging: nil))
        c.ingest(.press(i % 80))
        c.ingest(.release(i % 80))
      }
      count += 1000
      if count % 100000 == 0 { try store.save(c.drain()) }
      usleep(20000)
    }
    try store.save(c.drain())
    let result = try store.rows().map(\.totals)
    check(
      result.reduce(0) { $0 + $1.presses } == count
        && result.reduce(0) { $0 + $1.distance } == Double(count), "soak integrity")
    print("seconds \(seconds), \(count*3) signals, \(count) presses")
  }
}
