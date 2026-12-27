import Foundation

struct Rules {
  var repeats = false
  var mouse = true
  var shortcuts: Set<Int> = []
  var idle = 15
}

/// A generator or an OS adapter passes only transient numeric fields. No adapter queues inputs.
enum Signal {
  case press(Int, repeatKey: Bool = false, flags: Int? = nil)
  case release(Int)
  case pulse(Int)
  case button(Int, clicks: Int)
  case lift(Int)
  case motion(Double, dragging: Int?)
  case scroll(Double, Double)
  var isMouse: Bool {
    switch self {
    case .press, .release, .pulse: return false
    default: return true
    }
  }
}

private struct Rate {
  var bins = Array(repeating: 0, count: 60)
  var second = -1
  var sum = 0
  mutating func read(_ now: Int, increment: Bool = false) -> Int {
    if now - second >= 60 || now < second {
      bins = Array(repeating: 0, count: 60)
      sum = 0
    } else if now > second {
      for t in (second + 1)...now {
        sum -= bins[t % 60]
        bins[t % 60] = 0
      }
    }
    second = now
    if increment {
      bins[now % 60] += 1
      sum += 1
    }
    return sum
  }
}

private struct Activity {
  var latest = -1, keyboard = -1, pointer = -1
  var run = 0
  var rate = Rate()
  var slot: Hour?

  mutating func note(
    second: Int, slot newSlot: Hour, mouse: Bool, idle: Int, in value: inout Metrics
  ) {
    let last = mouse ? pointer : keyboard
    if second == last && newSlot == slot { return }
    func span(_ before: Int) -> Int {
      guard before >= 0, second >= before, second - before <= idle else { return 1 }
      return second - before
    }
    let duration = span(last)
    value.active += span(latest)
    latest = second
    if mouse {
      pointer = second
      value.mouse += duration
    } else {
      run =
        keyboard >= 0 && second - keyboard <= idle && slot?.day == newSlot.day ? run + duration : 1
      value.longest = max(value.longest, run)
      keyboard = second
      value.typing += duration
    }
    slot = newSlot
  }
}

private struct Contact: Hashable {
  let device: String
  let code: Int
}

/// All state mutations, including pause and wake, are serialized. Disk operations occur outside the lock.
final class Counter: @unchecked Sendable {
  private let lock = NSLock()
  private var accepting = false
  private var rules = Rules()
  private var pending: [Hour: Metrics] = [:]
  private var streams: [String: Activity] = [:]
  // Only elapsed durations of currently depressed keys. Never store individual press dates.
  private var held: [Contact: Double] = [:]
  private var dragging: Set<Contact> = []
  private var clock: Double?
  private var cachedSecond = Int.min
  private var cachedHour = Hour(day: 0, hour: 0)

  func configure(_ rules: Rules) {
    lock.withLock { self.rules = rules }
  }
  func gate(consent: Bool, authorized: Bool, awake: Bool = true, secure: Bool = false) {
    lock.withLock {
      accepting = consent && authorized && awake && !secure
      resetTransient()
    }
  }
  func interrupt() {
    lock.withLock { resetTransient() }
  }
  private func resetTransient() {
    held.removeAll()
    dragging.removeAll()
    streams.removeAll()
    cachedSecond = Int.min
    clock = nil
  }
  func rate(_ device: String = "all", now: Double = ProcessInfo.processInfo.systemUptime) -> Int {
    lock.withLock {
      guard streams[device] != nil else { return 0 }
      return streams[device]!.rate.read(Int(now))
    }
  }
  func drain() -> [Hour: Metrics] {
    lock.withLock {
      let delta = pending
      pending = [:]
      return delta
    }
  }
  func ingest(
    _ event: Signal, device: String = "merged",
    time: Double = ProcessInfo.processInfo.systemUptime, date: Date = Date()
  ) {
    lock.lock()
    defer { lock.unlock() }
    guard accepting, rules.mouse || !event.isMouse else { return }
    let wall = Int(date.timeIntervalSinceReferenceDate)
    if wall != cachedSecond {
      cachedHour = Hour(date)
      cachedSecond = wall
    }
    let second = Int(time)
    let contact = { Contact(device: device, code: $0) }
    var hold: Int?
    var shortcut: Int?
    var firstDrag = false
    var countPress = false
    switch event {
    case .press(let code, let repeating, let flags):
      if repeating {
        guard rules.repeats else { return }
      } else {
        guard held[contact(code)] == nil else { return }
        updateHolds(time)
        held[contact(code)] = 0
        countPress = true
        if !rules.shortcuts.isEmpty && Chord.modifiers[code] == nil {
          let mods = flags ?? held.keys.reduce(0) { $0 | (Chord.modifiers[$1.code] ?? 0) }
          let id = Chord.id(code, mods)
          if rules.shortcuts.contains(id), Chord.allowed(id) { shortcut = id }
        }
      }
    case .release(let code):
      updateHolds(time)
      guard let ms = held.removeValue(forKey: contact(code)) else { return }
      hold = Int(ms)
    case .pulse: countPress = true
    case .button(let code, _): dragging.remove(contact(code))
    case .lift(let code):
      dragging.remove(contact(code))
      return
    case .motion(let distance, let btn):
      guard distance.isFinite, distance > 0 else { return }
      if let btn { firstDrag = dragging.insert(contact(btn)).inserted }
    case .scroll(let v, let h):
      guard v.isFinite, h.isFinite, v != 0 || h != 0 else { return }
    }
    func tally(_ key: Hour, _ activity: inout Activity, _ m: inout Metrics) {
      if hold == nil {
        activity.note(second: second, slot: key, mouse: event.isMouse, idle: rules.idle, in: &m)
      }
      if countPress {
        m.peak = max(m.peak, activity.rate.read(second, increment: true))
      }
      switch event {
      case .press(let code, let repeating, _):
        if repeating {
          m.keys[code, default: Stroke()].repeats += 1
        } else {
          m.keys[code, default: Stroke()].count += 1
        }
        if let shortcut { m.shortcuts[shortcut, default: 0] += 1 }
      case .release(let code):
        m.keys[code, default: Stroke()].heldMS += hold ?? 0
        m.keys[code, default: Stroke()].releases += 1
      case .pulse(let code): m.keys[code, default: Stroke()].count += 1
      case .button(let code, let clicks):
        m.buttons[code, default: 0] += 1
        if clicks == 2 { m.doubles += 1 }
      case .lift: break
      case .motion(let d, _):
        m.distance += d
        if firstDrag { m.drags += 1 }
      case .scroll(let v, let h):
        m.up += max(v, 0)
        m.down += max(-v, 0)
        m.horizontal += abs(h)
      }
    }
    var slot = cachedHour
    tally(slot, &streams["all", default: Activity()], &pending[slot, default: Metrics()])
    if device != "merged" && device != "all" {
      slot.device = device
      tally(slot, &streams[device, default: Activity()], &pending[slot, default: Metrics()])
    }
  }

  private func updateHolds(_ time: Double) {
    defer { clock = time }
    guard let clock, !held.isEmpty else { return }
    let elapsed = min(86400, max(0, time - clock)) * 1000
    for key in held.keys { held[key] = min(86_400_000, (held[key] ?? 0) + elapsed) }
  }
}
