import AppKit

/// The long-lived process owns the event source and the commit clock. It has
/// no SwiftUI view graph, layout catalog, historical dashboard or rendered chart.
@MainActor final class Resident {
  let directory: URL
  private let preferencesURL: URL
  let store: Store
  let counter = Counter()
  private var capture: InputMonitor?
  private var dirty: [Hour: Metrics] = [:]
  private var session = LiveSession()
  private var delta: [Hour: Metrics] = [:]
  private var version = 0
  private var lastDay = Civil.day(Date())
  private var timers: [Timer] = []
  private var sleeping = false, suspended = false
  private var message: String?
  var updateStatus: () -> Void = {}
  var localizeMenu: () -> Void = {}
  var attached = false { didSet { delta.removeAll() } }
  var prefs: Preferences {
    didSet { if oldValue != prefs { apply(oldValue) } }
  }
  private(set) var running = false
  #if QA
    func synthetic(_ enabled: Bool) {
      running = enabled
      counter.gate(consent: enabled, authorized: enabled)
      schedule()
      updateStatus()
    }
  #endif
  private(set) var secure = false, authorized = false
  private(set) var presses = 0, clicks = 0, globalRate = 0
  var status: String {
    if secure { return t("安全输入中", "Secure Input") }
    if running { return t("统计中", "Recording") }
    return authorized ? t("已暂停", "Paused") : t("未授权", "Permission needed")
  }
  func t(_ zh: String, _ en: String) -> String { prefs.t(zh, en) }

  init(directory: URL) throws {
    self.directory = directory
    try FileManager.default.createDirectory(
      at: directory, withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])
    let file = directory.appendingPathComponent("Preferences.json")
    preferencesURL = file
    let p =
      (try? JSONDecoder().decode(Preferences.self, from: Data(contentsOf: file))) ?? Preferences()
    prefs = p
    store = try Store(path: directory.appendingPathComponent("Statistics.sqlite").path)
  }

  func start() {
    NSApp.setActivationPolicy(prefs.dock ? .regular : .accessory)
    checkPermission()
    counter.configure(prefs.rules)
    prune()
    if prefs.enabled && prefs.accepted && authorized { listen() }
    reload()
    schedule()
  }
  private func checkPermission() {
    #if QA
      authorized = false
    #else
      authorized = CGPreflightListenEventAccess()
      if !authorized && running { pause() }
    #endif
  }
  private func consent() {
    prefs.accepted = true
    #if !QA
      if !CGPreflightListenEventAccess() { _ = CGRequestListenEventAccess() }
    #endif
    resume()
  }
  func pause() {
    disconnect()
    prefs.enabled = false
    save()
    pulse()
  }
  func resume() {
    checkPermission()
    guard prefs.accepted && authorized else { return }
    prefs.enabled = true
    listen()
    schedule()
  }
  private func listen() {
    guard capture == nil, prefs.enabled, prefs.accepted, !sleeping, !suspended, authorized else {
      return
    }
    let tap = InputMonitor(counter)
    capture = tap
    tap.onSecure = { [weak self, weak tap] state in
      DispatchQueue.main.async {
        guard let self, self.capture === tap else { return }
        self.secure = state
        self.updateStatus()
      }
    }
    tap.onRevoked = { [weak self, weak tap] in
      DispatchQueue.main.async {
        guard let self, self.capture === tap else { return }
        self.pause()
        self.checkPermission()
        self.message = self.t(
          "监听已停止。请检查输入监控权限后手动恢复。", "Monitoring stopped. Check Input Monitoring and resume manually."
        )
      }
    }
    if tap.start(mouse: prefs.mouse, perDevice: prefs.physical, consent: prefs.accepted) {
      running = true
    } else {
      capture = nil
      prefs.enabled = false
      message = t("无法启动监听，请检查系统权限并重新打开应用。", "Unable to start. Check Input Monitoring and relaunch.")
    }
    updateStatus()
  }
  private func disconnect() {
    capture?.stop()
    counter.gate(consent: false, authorized: false)
    capture = nil
    running = false
    secure = false
    updateStatus()
  }
  func sleep(_ value: Bool, sessionLock: Bool = false) {
    if sessionLock { suspended = value } else { sleeping = value }
    if value {
      disconnect()
      save()
    } else {
      checkPermission()
      listen()
      reload()
    }
    schedule()
  }
  func clockChanged() {
    counter.interrupt()
    save()
    lastDay = Civil.day(Date())
    prune()
    reload()
  }
  func shutdown() {
    disconnect()
    timers.forEach { $0.invalidate() }
    save()
  }
  private func apply(_ old: Preferences) {
    do { try JSONEncoder().encode(prefs).write(to: preferencesURL, options: .atomic) } catch {
      message = t("偏好设置保存失败", "Could not save preferences")
    }
    counter.configure(prefs.rules)
    if old.dock != prefs.dock {
      NSApp.setActivationPolicy(prefs.dock ? .regular : .accessory)
    }
    if old.menu != prefs.menu { reload() }
    if old.en != prefs.en || old.dock != prefs.dock { localizeMenu() }
    if running && (old.mouse != prefs.mouse || old.physical != prefs.physical) {
      disconnect()
      listen()
    }
    if old.retention != prefs.retention {
      save()
      prune()
      reload()
    }
    schedule()
    updateStatus()
  }

  private func schedule() {
    timers.forEach { $0.invalidate() }
    timers.removeAll()
    guard !sleeping && !suspended else { return }
    func every(_ interval: Double, _ body: @escaping @MainActor (Resident) -> Void) {
      let timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
        MainActor.assumeIsolated { if let self { body(self) } }
      }
      timer.tolerance = interval * 0.15
      timers.append(timer)
    }
    if running || !dirty.isEmpty { every(Double(prefs.interval)) { $0.save() } }
    if running && prefs.menu != 0 {
      every(prefs.menu == 2 || prefs.showKPM ? 1 : 5) { $0.pulse() }
    }
  }

  private func reload() {
    presses = 0
    clicks = 0
    guard prefs.menu != 0 else { return }
    do {
      try store.scan(lastDay...lastDay, device: "all") { _, value in
        presses += value.presses
        clicks += value.clicks
      }
      for (slot, value) in dirty where slot.day == lastDay && slot.device == "all" {
        presses += value.presses
        clicks += value.clicks
      }
    } catch { message = t("本地数据库读取失败", "Cannot read the local database") }
  }

  private func collect() {
    for (slot, m) in counter.drain() {
      dirty[slot, default: Metrics()].add(m)
      if attached { delta[slot, default: Metrics()].add(m) }
      if prefs.menu != 0 && slot.day == lastDay && slot.device == "all" {
        presses += m.presses
        clicks += m.clicks
      }
    }
  }
  func pulse() {
    if Civil.day(Date()) != lastDay { clockChanged() }
    collect()
    globalRate = counter.rate()
    updateStatus()
  }
  func save() {
    collect()
    guard !dirty.isEmpty else { return }
    do {
      let inserted = try store.save(dirty)
      session.committed(dirty, inserted: inserted)
      version &+= 1
      dirty.removeAll()
    } catch {
      message = t("统计保存失败，正在保留内存数据等待重试。", "Write failed. Changes remain in memory for retry.")
    }
  }
  private func prune() {
    guard prefs.retention > 0 else { return }
    let limit = Civil.move(lastDay, -prefs.retention)
    do {
      try store.erase(Civil.all.lowerBound...limit)
      session.erase(Civil.all.lowerBound...limit)
      version &+= 1
      dirty = dirty.filter { $0.key.day > limit }
    } catch { message = t("清理失败", "Retention cleanup failed") }
  }

  func answer(_ request: Request) -> Update? {
    var pending: [Hour: Metrics]?
    var live: LiveSession?
    switch request.action {
    case .snapshot(let needsSession):
      collect()
      pending = dirty
      if needsSession { live = session }
    case .tick: collect()
    case .pause: pause()
    case .consent: consent()
    case .check: checkPermission()
    case .resume: resume()
    case .configure(var p):
      // Only the explicit consent/resume actions may start a listener.
      p.accepted = prefs.accepted
      p.enabled = prefs.enabled
      prefs = p
    case .flush: save()
    case .invalidated(let range, let reset):
      guard !running && dirty.isEmpty else {
        message = t("请先暂停统计并保存。", "Pause and save first.")
        break
      }
      session.erase(range)
      delta.removeAll()
      if reset {
        prefs = Preferences()
        try? FileManager.default.removeItem(at: preferencesURL)
      }
      prune()
      reload()
      version &+= 1
      updateStatus()
    case .quit:
      NSApp.terminate(nil)
      return nil
    }
    defer {
      delta.removeAll()
      message = nil
    }
    return Update(
      running: running, secure: secure, authorized: authorized, accepted: prefs.accepted,
      enabled: prefs.enabled, rate: counter.rate(request.device), globalRate: counter.rate(),
      version: version, failure: message, delta: delta, pending: pending, live: live)
  }
}
