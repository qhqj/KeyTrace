import Foundation

/// Keys and shortcuts have numeric identifiers. No string from a live event enters this model.
struct Stroke: Codable, Equatable {
  var count = 0
  var repeats = 0
  var heldMS = 0
  var releases = 0

  mutating func add(_ s: Self) {
    count += s.count
    repeats += s.repeats
    heldMS += s.heldMS
    releases += s.releases
  }
}

struct Metrics: Codable, Equatable {
  var keys: [Int: Stroke] = [:]
  var shortcuts: [Int: Int] = [:]
  var buttons: [Int: Int] = [:]
  var doubles = 0
  var drags = 0
  var distance = 0.0
  var up = 0.0, down = 0.0, horizontal = 0.0
  var active = 0, typing = 0, mouse = 0
  var peak = 0, longest = 0

  var presses: Int { keys.values.reduce(0) { $0 + $1.count } }
  var repeats: Int { keys.values.reduce(0) { $0 + $1.repeats } }
  var clicks: Int { buttons.values.reduce(0, +) }
  var average: Double { typing > 0 ? 60 * Double(presses) / Double(typing) : 0 }

  mutating func add(_ m: Self) {
    for (key, value) in m.keys { keys[key, default: Stroke()].add(value) }
    shortcuts.merge(m.shortcuts, uniquingKeysWith: +)
    buttons.merge(m.buttons, uniquingKeysWith: +)
    drags += m.drags
    doubles += m.doubles
    distance += m.distance
    up += m.up
    down += m.down
    horizontal += m.horizontal
    active += m.active
    typing += m.typing
    mouse += m.mouse
    peak = max(peak, m.peak)
    longest = max(longest, m.longest)
  }
}

/// Civil time is frozen on arrival. Both occurrences of a repeated DST hour share one cell.
struct Hour: Hashable, Codable {
  var day: Int
  var hour: Int
  var device = "all"

  init(day: Int, hour: Int, device: String = "all") {
    self.day = day
    self.hour = hour
    self.device = device
  }
  init(_ date: Date, calendar: Calendar = Civil.calendar) {
    let parts = calendar.dateComponents([.year, .month, .day, .hour], from: date)
    self.init(
      day: (parts.year ?? 0) * 10000 + (parts.month ?? 0) * 100 + (parts.day ?? 0),
      hour: parts.hour ?? 0)
  }
}

enum Civil {
  static var calendar: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = .current
    c.firstWeekday = 2
    c.minimumDaysInFirstWeek = 4
    return c
  }
  static func day(_ date: Date) -> Int { Hour(date).day }
  static func date(_ day: Int) -> Date? {
    calendar.date(
      from: DateComponents(year: day / 10000, month: day / 100 % 100, day: day % 100, hour: 12))
  }
  static func move(_ day: Int, _ n: Int) -> Int {
    guard let date = date(day), let shifted = calendar.date(byAdding: .day, value: n, to: date)
    else { return day }
    return self.day(shifted)
  }
  static func year(_ n: Int) -> ClosedRange<Int> { (n * 10000 + 101)...(n * 10000 + 1231) }
  static let all = 19_000_101...99_991_231
  static func days(_ range: ClosedRange<Int>) -> Int {
    guard let a = date(range.lowerBound), let b = date(range.upperBound) else { return 0 }
    return (calendar.dateComponents([.day], from: a, to: b).day ?? 0) + 1
  }
  static func preceding(_ range: ClosedRange<Int>) -> ClosedRange<Int>? {
    guard range != all else { return nil }
    let end = move(range.lowerBound, -1)
    return move(end, 1 - days(range))...end
  }
}

enum Period: Int, CaseIterable {
  case live, today, yesterday, week7, month30, week, month, year, all, custom
  func range(now: Date = Date(), from: Date, to: Date) -> ClosedRange<Int> {
    let today = Civil.day(now)
    switch self {
    case .live, .today: return today...today
    case .yesterday:
      let d = Civil.move(today, -1)
      return d...d
    case .week7: return Civil.move(today, -6)...today
    case .month30: return Civil.move(today, -29)...today
    case .week:
      return Civil.move(today, -((Civil.calendar.component(.weekday, from: now) + 5) % 7))...today
    case .month: return (today / 100 * 100 + 1)...today
    case .year: return (today / 10000 * 10000 + 101)...today
    case .all: return Civil.all
    case .custom:
      let a = Civil.day(from)
      let b = Civil.day(to)
      return min(a, b)...max(a, b)
    }
  }
}

struct Record: Codable, Equatable {
  var slot: Hour
  var totals: Metrics
}

struct Summary {
  var total = Metrics()
  var hours = Array(repeating: 0, count: 24)
  var hourlyClicks = Array(repeating: 0, count: 24)
  var hourlyActive = Array(repeating: 0, count: 24)
  var daily: [Int: Metrics] = [:]
  var weekdays = Array(repeating: 0, count: 7)
  mutating func include(_ slot: Hour, _ value: Metrics) {
    total.add(value)
    let hits = value.presses
    hours[slot.hour] += hits
    hourlyClicks[slot.hour] += value.clicks
    hourlyActive[slot.hour] += value.active
    daily[slot.day, default: Metrics()].add(value)
  }
  mutating func finish() {
    weekdays = Array(repeating: 0, count: 7)
    for (day, m) in daily {
      if let date = Civil.date(day) {
        let index = (Civil.calendar.component(.weekday, from: date) + 5) % 7
        weekdays[index] += m.presses
      }
    }
  }
  var longestStreak: Int {
    var best = 0
    var length = 0
    var last = 0
    for d in daily.keys.sorted() where (daily[d]?.active ?? 0) > 0 {
      length = last != 0 && Civil.move(last, 1) == d ? length + 1 : 1
      best = max(best, length)
      last = d
    }
    return best
  }
}

enum Chord {
  static let command = 1, control = 2, option = 4, shift = 8
  static let defaults = [8, 9, 7, 6, 1, 0, 48].map { id($0, command) }
  static func id(_ code: Int, _ modifiers: Int) -> Int { modifiers * 512 + code }
  static func allowed(_ id: Int) -> Bool {
    (1...15).contains(id / 512) && id / 512 & 7 != 0 && id % 512 < 256
      && !modifiers.keys.contains(id % 512)
  }
  static let modifiers = [
    55: command, 54: command, 56: shift, 60: shift, 58: option, 61: option, 59: control,
    62: control,
  ]
}
