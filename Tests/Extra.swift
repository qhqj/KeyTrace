import Foundation

func extraTests() throws {
  testQuartzFields()
  try testMigration()
  try testLiveSession()
  testCalendar()
  let boards = try Board.load(URL(fileURLWithPath: "Resources/Layouts"))
  testAir01(boards[0])
  precondition(boards.map { $0.keys.count } == [84, 78, 78, 61, 68, 84, 87, 100, 104, 108, 79, 82])
  precondition(
    boards[0].id == "air01" && boards[0].keys.contains(where: { $0.code == 49 && $0.w == 6.25 }))
  precondition(HeatScale([1, 2, 3, 5, 10000], log: false).level(3) > 0.5)
  print("PASS 12 JSON layouts, unique keys, geometry, heat clipping")
  var state = DeviceState()
  let one = DeviceState.group(vendor: 1, product: 123, transport: "USB", keyboard: true)!
  let two = DeviceState.group(vendor: 1, product: 123, transport: "Bluetooth", keyboard: true)!
  precondition(
    one != two
      && DeviceState.group(vendor: 1, product: 2, transport: "Virtual", keyboard: true) == nil)
  state.devices = [1: one, 2: two]
  state.set(1, physical: 1, down: true)
  precondition(state.press(1) == one)
  state.set(1, physical: 1, down: false)
  precondition(state.release(1) == one)
  state.set(55, physical: 1, down: true)
  state.set(55, physical: 2, down: true)
  precondition(state.press(55) == "merged")
  state.devices[2] = one
  precondition(state.press(55) == one)
  state.set(55, physical: 3, down: true)
  precondition(state.press(55) == "merged")
  state.clear()
  precondition(
    state.press(0) == "merged" && DeviceState.usage[225] == 56 && DeviceState.usage[229] == 60)
  print("PASS HID ambiguity, virtual exclusion and disconnect")
}

private func testLiveSession() throws {
  let db = try Store(path: ":memory:")
  var session = LiveSession()
  let earlier = Hour(day: 20_261_231, hour: 23)
  var metrics = Metrics()
  metrics.keys[8] = Stroke(count: 17, repeats: 1, heldMS: 700, releases: 17)
  metrics.peak = 81
  try db.save([earlier: metrics])
  metrics.peak = 14
  let additional = Hour(day: 20_270_101, hour: 0)
  let group = Hour(day: 20_270_101, hour: 0, device: "d-0000000000000001")
  let delta = [earlier: metrics, additional: metrics, group: metrics]
  for _ in 0..<3 {
    session.committed(delta, inserted: try db.save(delta))
  }
  precondition(session.created == [additional, group] && session.overlapping.count == 1)
  let all = try session.read(db, device: "all")
  let individual = try session.read(db, device: group.device)
  precondition(all.total.presses == 102 && all.total.peak == 14 && all.total.repeats == 6)
  precondition(all.hours[23] == 51 && all.hours[0] == 51 && individual.total.presses == 51)
  let erasure = earlier.day...earlier.day
  session.erase(erasure)
  try db.erase(erasure)
  let remaining = try session.read(db, device: "all")
  precondition(remaining.total.presses == 51 && session.overlapping.isEmpty)
  session.erase(Civil.all)
  let empty = try session.read(db, device: "all")
  precondition(empty.total.presses == 0)
  print(
    "PASS live session includes new hours once, isolates prior counts, clock overlap, groups and erase"
  )
}
