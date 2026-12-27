import AppKit
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

@MainActor final class Model: ObservableObject {
  let directory: URL
  private let preferencesURL: URL
  let store: Store
  let link: InterfaceLink?
  private var refreshing = false
  private var timer: Timer?
  private var started = false
  var quit: () -> Void = {}
  private var dirty: [Hour: Metrics] = [:]
  private var session = LiveSession()
  private var lastDay = Civil.day(Date())
  private var wasWindow = false, wasPanel = false
  var visible: Bool { wasWindow || wasPanel }
  var localizeMenu: () -> Void = {}
  var openWindow: (Page) -> Void = { _ in }
  @Published var prefs: Preferences {
    didSet { if started && !refreshing && oldValue != prefs { apply(oldValue) } }
  }
  @Published var boards: [Board]
  @Published var page: Page = .overview { didSet { reload() } }
  @Published var period: Period = .today { didSet { reload() } }
  @Published var from = Date() { didSet { reload() } }
  @Published var to = Date() { didSet { reload() } }
  @Published var year = Civil.day(Date()) / 10000 { didSet { reload() } }
  @Published var device = "all" { didSet { reload() } }
  @Published var devices = [String]()
  @Published var today = Summary()
  @Published var view = Summary()
  @Published var previous = Metrics()
  @Published var lifetime = Metrics()
  @Published var annual = Summary()
  @Published var kpm = 0
  @Published var globalRate = 0
  @Published var secure = false
  @Published var running = false
  @Published var authorized = false
  @Published var message: String?
  @Published var welcome = false
  @Published var login = SMAppService.mainApp.status == .enabled
  var board: Board {
    let choice = prefs.bindings[device] ?? prefs.board
    return boards.first { $0.id == choice } ?? boards[0]
  }
  var range: ClosedRange<Int> { period.range(from: from, to: to) }
  var status: String {
    if secure { return t("安全输入中", "Secure Input") }
    if running { return t("统计中", "Recording") }
    return authorized ? t("已暂停", "Paused") : t("未授权", "Permission needed")
  }
  func t(_ zh: String, _ en: String) -> String { prefs.t(zh, en) }

  init(directory: URL, resources: URL, link: InterfaceLink? = nil) throws {
    self.link = link
    self.directory = directory
    try FileManager.default.createDirectory(
      at: directory, withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])
    let file = directory.appendingPathComponent("Preferences.json")
    preferencesURL = file
    let p =
      (try? JSONDecoder().decode(Preferences.self, from: Data(contentsOf: file))) ?? Preferences()
    prefs = p
    let presets = try Board.load(resources.appendingPathComponent("Layouts"))
    guard !presets.isEmpty else { throw StoreError.invalidArchive }
    let custom = (try? Board.load(directory.appendingPathComponent("Layouts"))) ?? []
    boards = presets + custom
    store = try Store(path: directory.appendingPathComponent("Statistics.sqlite").path)
    welcome = !p.accepted
  }

  func start() {
    started = true
    applyAppearance()
    reload()
  }
  @discardableResult private func sync(_ action: Action) -> Update? {
    guard let update = link?.request(action, device: device) else { return nil }
    if running != update.running { running = update.running }
    if secure != update.secure { secure = update.secure }
    if authorized != update.authorized { authorized = update.authorized }
    if kpm != update.rate { kpm = update.rate }
    if globalRate != update.globalRate { globalRate = update.globalRate }
    if prefs.accepted != update.accepted || prefs.enabled != update.enabled {
      refreshing = true
      prefs.accepted = update.accepted
      prefs.enabled = update.enabled
      refreshing = false
    }
    if let failure = update.failure { message = failure }
    if let pending = update.pending {
      dirty = pending
      session = update.live ?? LiveSession()
    } else {
      collect(update.delta)
    }
    return update
  }
  func checkPermission() { sync(.check) }
  func consent() {
    sync(.consent)
    welcome = false
    if !authorized {
      page = .settings
      permissionSettings()
    }
  }
  func permissionSettings() {
    if let url = URL(
      string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")
    {
      NSWorkspace.shared.open(url)
    }
  }

  func pause() { sync(.pause) }
  func resume() {
    sync(.resume)
    if !prefs.accepted || !authorized { welcome = true }
  }
  private func apply(_ old: Preferences) {
    sync(.configure(prefs))
    if old.appearance != prefs.appearance { applyAppearance() }
    if old.en != prefs.en { localizeMenu() }
    if old.retention != prefs.retention { reload() }
  }
  func applyAppearance() {
    NSApp.appearance =
      prefs.appearance == 0 ? nil : NSAppearance(named: prefs.appearance == 1 ? .aqua : .darkAqua)
  }
  func setLogin(_ value: Bool) {
    do {
      if value {
        try SMAppService.mainApp.register()
      } else {
        try SMAppService.mainApp.unregister()
      }
      if SMAppService.mainApp.status == .requiresApproval {
        SMAppService.openSystemSettingsLoginItems()
      }
    } catch { message = t("请先安装至应用程序目录，再检查登录项。", "Install in Applications and check Login Items.") }
    login = SMAppService.mainApp.status == .enabled
  }

  func visibility(window: Bool? = nil, panel: Bool? = nil) {
    if let window { wasWindow = window }
    if let panel { wasPanel = panel }
    if window == false {
      annual = Summary()
      view = Summary()
    }

    timer?.invalidate()
    guard visible else { return }
    if window == true || panel == true { reload() }
    checkPermission()
    timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
      MainActor.assumeIsolated { self?.pulse() }
    }
    timer?.tolerance = 0.14
  }
  private func collect(_ changes: [Hour: Metrics]) {
    guard !changes.isEmpty else { return }
    var now = today
    var current = view
    var yearly = annual
    var life = lifetime
    var prev = previous
    let selected = range
    let prior = Civil.preceding(selected)
    for (slot, m) in changes {
      if slot.device == "all", slot.day == lastDay { now.include(slot, m) }
      if slot.device != "all" && !devices.contains(slot.device) { devices.append(slot.device) }
      guard slot.device == device && wasWindow else { continue }
      life.add(m)
      if period == .live || selected.contains(slot.day) { current.include(slot, m) }
      if prior?.contains(slot.day) == true { prev.add(m) }
      if (page == .year || page == .history) && Civil.year(year).contains(slot.day) {
        yearly.include(slot, m)
      }
    }
    if page == .history && wasWindow { current.finish() }
    today = now
    view = current
    annual = yearly
    lifetime = life
    previous = prev
  }

  func pulse() {
    if Civil.day(Date()) != lastDay { reload() }
    sync(.tick)
  }
  private func persist() throws {
    guard let reply = sync(.flush), reply.failure == nil else { throw StoreError.invalidArchive }
  }
  private func invalidate(_ range: ClosedRange<Int>, reset: Bool) throws {
    guard let reply = sync(.invalidated(range, reset: reset)), reply.failure == nil else {
      throw StoreError.invalidArchive
    }
  }
  private func summary(_ range: ClosedRange<Int>, for id: String, live: Bool = false) throws
    -> Summary
  {
    var result = try live ? session.read(store, device: id) : Summary()
    if !live { try store.scan(range, device: id) { result.include($0, $1) } }
    for (slot, value) in dirty
    where slot.device == id && (live || range.contains(slot.day)) {
      result.include(slot, value)
    }
    result.finish()
    return result
  }
  private func metrics(_ range: ClosedRange<Int>) throws -> Metrics {
    var m = Metrics()
    try store.scan(range, device: device) { _, v in m.add(v) }
    for (key, v) in dirty where key.device == device && range.contains(key.day) { m.add(v) }
    return m
  }
  func reload() {
    do {

      lastDay = Civil.day(Date())
      // A periodic commit may overlap this read. Read the snapshot again if
      // the committed generation changed, so no pending hour is added twice.
      for _ in 0..<3 {
        let stamp = sync(.snapshot(live: period == .live))?.version
        today = try summary(lastDay...lastDay, for: "all")
        view = try summary(range, for: device, live: period == .live)
        if page == .year || page == .history {
          annual = try summary(Civil.year(year), for: device)
        } else if !annual.daily.isEmpty {
          annual = Summary()
        }
        if page == .keyboard { lifetime = try metrics(Civil.all) }
        if page == .history, let prior = Civil.preceding(range), period != .live {
          previous = try metrics(prior)
        } else {
          previous = Metrics()
        }
        devices = Array(Set(try store.devices() + dirty.keys.map(\.device)).subtracting(["all"]))
          .sorted()

        if sync(.tick)?.version == stamp { return }
      }
      throw StoreError.invalidArchive
    } catch { message = t("本地数据库读取失败", "Cannot read the local database") }
  }
  func show(day: Int) {
    guard let date = Civil.date(day) else { return }
    from = date
    to = date
    period = .custom
    page = .overview
  }
  func selectBoard(_ id: String) {
    if device == "all" { prefs.board = id } else { prefs.bindings[device] = id }
  }
  func addBoard(_ new: Board) throws {
    var layout = new
    layout.id = UUID().uuidString
    guard layout.valid() else { throw StoreError.invalidArchive }
    let folder = directory.appendingPathComponent("Layouts")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    try encoder.encode(layout).write(
      to: folder.appendingPathComponent(layout.id + ".json"), options: .atomic)
    boards.append(layout)
    selectBoard(layout.id)
  }
  func exportData(csv: Bool, backup: Bool = false) {
    do {
      try persist()
      let rows = try store.rows()
      let data = try csv ? Archive.csv(rows) : Archive.json(rows)
      saveFile(
        data, backup ? "KeyTrace-Backup.json" : "KeyTrace." + (csv ? "csv" : "json"),
        csv ? .commaSeparatedText : .json)
    } catch { message = t("无法导出统计", "Export failed") }
  }
  func saveFile(_ data: Data, _ name: String, _ type: UTType) {
    let panel = NSSavePanel()
    panel.allowedContentTypes = [type]
    panel.nameFieldStringValue = name
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do { try data.write(to: url, options: .atomic) } catch {
      message = t("无法写入所选文件", "Could not write file")
    }
  }
  func chooseJSON(layout: Bool) {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.json]
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
      if layout {
        try addBoard(Board.read(url))
      } else if confirm(t("用所选备份替换全部统计？", "Replace all statistics with this backup?")) {
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        _ = try Archive.decode(data)
        pause()
        try persist()
        try store.restore(data)

        try invalidate(Civil.all, reset: false)
        device = "all"
        reload()
      }
    } catch { message = t("文件无效，或无法完成导入。", "Invalid file or import failure.") }
  }
  func confirm(_ title: String) -> Bool {
    let alert = NSAlert()
    alert.messageText = title
    alert.informativeText = t(
      "操作无法撤销。建议先备份。", "This cannot be undone. Consider exporting a backup first.")
    alert.addButton(withTitle: t("取消", "Cancel"))
    alert.addButton(withTitle: t("确认", "Confirm"))
    return alert.runModal() == .alertSecondButtonReturn
  }
  func erase(_ range: ClosedRange<Int>) {
    let all = range == Civil.all
    guard
      confirm(
        all
          ? t("删除全部统计、布局和偏好设置？", "Erase all statistics, layouts and preferences?")
          : t("删除此日期范围内所有设备的统计？", "Erase this range across all devices?")
            + " \(dayString(range.lowerBound)) – \(dayString(range.upperBound))")
    else { return }
    pause()
    do {
      try persist()
      try store.erase(range)

      try invalidate(range, reset: all)
      if all {
        if login { setLogin(false) }

        refreshing = true
        prefs = Preferences()
        refreshing = false
        applyAppearance()
        localizeMenu()
        boards.removeAll { UUID(uuidString: $0.id) != nil }
        let folder = directory.appendingPathComponent("Layouts")
        if FileManager.default.fileExists(atPath: folder.path) {
          try FileManager.default.removeItem(at: folder)
        }
        if FileManager.default.fileExists(atPath: preferencesURL.path) {
          try FileManager.default.removeItem(at: preferencesURL)
        }
        welcome = true
      }
      device = "all"
      reload()
    } catch { message = t("删除失败，请检查磁盘。", "Could not complete deletion. Check the disk.") }
  }
}
