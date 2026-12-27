import AppKit
import Carbon
import SQLite3

func testQuartzFields() {
  if IsSecureEventInputEnabled() {
    print("SKIP Quartz field test during system Secure Input")
    return
  }
  let counter = Counter()
  let monitor = InputMonitor(counter)
  precondition(!monitor.start(mouse: true, perDevice: true, consent: false))
  counter.configure(Rules(repeats: true, shortcuts: Set(Chord.defaults)))
  counter.gate(consent: true, authorized: true)
  func key(_ code: Int, _ type: CGEventType, _ flags: UInt64 = 0, repeated: Bool = false) {
    let event = CGEvent(
      keyboardEventSource: nil, virtualKey: CGKeyCode(code), keyDown: type != .keyUp)!
    event.flags = CGEventFlags(rawValue: flags)
    event.setIntegerValueField(.keyboardEventAutorepeat, value: repeated ? 1 : 0)
    monitor.synthetic(type, event)
  }
  key(56, .flagsChanged, 2)
  key(60, .flagsChanged, 6)
  key(56, .flagsChanged, 4)
  key(60, .flagsChanged, 0)
  key(8, .keyDown, CGEventFlags.maskCommand.rawValue)
  key(8, .keyDown, CGEventFlags.maskCommand.rawValue, repeated: true)
  key(8, .keyUp)
  let move = CGEvent(
    mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: .zero, mouseButton: .left)!
  move.setIntegerValueField(.mouseEventDeltaX, value: -3)
  move.setIntegerValueField(.mouseEventDeltaY, value: 4)
  monitor.synthetic(.mouseMoved, move)
  let click = CGEvent(
    mouseEventSource: nil, mouseType: .otherMouseDown, mouseCursorPosition: .zero,
    mouseButton: .center)!
  click.setIntegerValueField(.mouseEventClickState, value: 2)
  monitor.synthetic(.otherMouseDown, click)
  monitor.stop()
  key(12, .keyDown)
  var result = Metrics()
  for m in counter.drain().values { result.add(m) }
  precondition(result.presses == 3 && result.keys[56]?.count == 1 && result.keys[60]?.count == 1)
  precondition(result.shortcuts == [Chord.id(8, 1): 1] && result.repeats == 1)
  precondition(result.buttons[2] == 1 && result.doubles == 1 && result.distance == 5)
  print("PASS unposted Quartz event fields and stop gate")
}

func testMigration() throws {
  let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: file) }
  var db: OpaquePointer?
  precondition(sqlite3_open(file.path, &db) == SQLITE_OK)
  precondition(
    sqlite3_exec(
      db,
      "CREATE TABLE cells(day INTEGER, hour INTEGER, device TEXT, metrics BLOB, PRIMARY KEY(day,hour,device)); PRAGMA user_version=1",
      nil, nil, nil) == SQLITE_OK)
  sqlite3_close(db)
  let slot = Hour(day: 20_240_101, hour: 1)
  var value = Metrics()
  value.buttons[0] = 8
  try Store(path: file.path).save([slot: value])
  let records = try Store(path: file.path).rows()
  precondition(records == [Record(slot: slot, totals: value)])
  precondition(sqlite3_open(file.path, &db) == SQLITE_OK)
  precondition(sqlite3_exec(db, "PRAGMA user_version=30", nil, nil, nil) == SQLITE_OK)
  sqlite3_close(db)
  do {
    _ = try Store(path: file.path)
    fatalError("Accepted newer schema")
  } catch StoreError.newerVersion {}
  print("PASS v1 migration and future-version refusal")
}

func testCalendar() {
  let end = Civil.date(20_260_101)!
  let start = Civil.date(20_251_227)!
  func range(_ option: Period) -> ClosedRange<Int> { option.range(now: end, from: end, to: start) }
  precondition(range(.custom) == 20_251_227...20_260_101)
  precondition(range(.week) == 20_251_229...20_260_101)
  precondition(range(.month) == 20_260_101...20_260_101)
  precondition(range(.week7) == 20_251_226...20_260_101)
  precondition(Civil.preceding(range(.week7)) == 20_251_219...20_251_225)
  var s = Summary()
  var value = Metrics()
  value.keys[0] = Stroke(count: 43)
  value.active = 10
  for day in [20_251_228, 20_251_230, 20_251_231, 20_260_101] {
    s.include(Hour(day: day, hour: 10), value)
  }
  s.finish()
  precondition(s.longestStreak == 3 && s.hours[10] == 172 && s.weekdays.reduce(0, +) == 172)
  print("PASS calendar ranges, previous period, streak, weekday and hourly totals")
}
