import AppKit
import SwiftUI

@main @MainActor
final class Application: NSObject, NSApplicationDelegate, NSWindowDelegate, NSPopoverDelegate {
  private var item: NSStatusItem!
  private var window: NSWindow?
  private var panel: NSPopover?
  private var model: Model!
  private var tokens: [(NotificationCenter, NSObjectProtocol)] = []

  static func main() {
    let app = NSApplication.shared
    let delegate = Application()
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    do {
      #if QA
        let root = URL(fileURLWithPath: ProcessInfo.processInfo.environment["KEYTRACE_QA"]!)
      #else
        let root = try FileManager.default.url(
          for: .applicationSupportDirectory, in: .userDomainMask,
          appropriateFor: nil, create: true
        ).appendingPathComponent("KeyTrace", isDirectory: true)
      #endif
      model = try Model(directory: root, resources: Bundle.main.resourceURL!)
    } catch {
      let alert = NSAlert()
      alert.messageText = "无法打开本地数据 · Cannot open local storage"
      alert.runModal()
      NSApp.terminate(nil)
      return
    }
    item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    item.button?.target = self
    item.button?.action = #selector(togglePanel)
    item.button?.imagePosition = .imageLeading
    model.localizeMenu = { [weak self] in self?.buildMenu() }
    model.updateStatus = { [weak self] in self?.updateStatus() }
    model.openWindow = { [weak self] page in self?.open(page) }
    model.start()
    buildMenu()
    updateStatus()
    observe()
    #if QA
      runQA(model) { page in
        self.open(page)
        return self.window!
      }
    #else
      if model.welcome || model.prefs.dock { open(.overview) }
    #endif
  }
  private func buildMenu() {
    let menu = NSMenu()
    let app = NSMenuItem()
    let base = NSMenu()
    base.addItem(
      withTitle: model.t("打开键迹", "Open KeyTrace"), action: #selector(showMain), keyEquivalent: "0")
    base.addItem(
      withTitle: model.t("设置…", "Settings…"), action: #selector(showSettings), keyEquivalent: ",")
    base.addItem(.separator())
    base.addItem(
      withTitle: model.t("关闭窗口", "Close"), action: #selector(NSWindow.performClose(_:)),
      keyEquivalent: "w")
    base.addItem(
      withTitle: model.t("退出键迹", "Quit KeyTrace"), action: #selector(NSApplication.terminate(_:)),
      keyEquivalent: "q")
    app.submenu = base
    menu.addItem(app)
    let edit = NSMenuItem(title: model.t("编辑", "Edit"), action: nil, keyEquivalent: "")
    let sub = NSMenu(title: edit.title)
    sub.addItem(
      withTitle: model.t("剪切", "Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
    sub.addItem(
      withTitle: model.t("复制", "Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
    sub.addItem(
      withTitle: model.t("粘贴", "Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
    sub.addItem(
      withTitle: model.t("全选", "Select All"), action: #selector(NSText.selectAll(_:)),
      keyEquivalent: "a")
    edit.submenu = sub
    menu.addItem(edit)
    NSApp.mainMenu = menu
  }
  private func updateStatus() {
    guard let button = item.button else { return }
    let p = model.prefs
    let symbol = model.secure ? "lock" : model.running ? "keyboard" : "pause.circle"
    button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "KeyTrace")
    var parts: [String] = []
    if p.menu == 1 || p.menu == 4 && p.showPresses {
      parts.append(number(model.today.total.presses))
    }
    if p.menu == 2 || p.menu == 4 && p.showKPM { parts.append("\(model.globalRate) KPM") }
    if p.menu == 3 || p.menu == 4 && p.showClicks {
      parts.append("◉ " + number(model.today.total.clicks))
    }
    let title = parts.isEmpty ? "" : " " + parts.joined(separator: "  ")
    if button.title != title { button.title = title }
    button.toolTip = "KeyTrace · " + model.status
  }
  private func observe() {
    let workspace = NSWorkspace.shared.notificationCenter
    let center = NotificationCenter.default
    func watch(
      _ center: NotificationCenter, _ name: Notification.Name,
      _ action: @escaping @MainActor (Model) -> Void
    ) {
      let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
        MainActor.assumeIsolated { if let model = self?.model { action(model) } }
      }
      tokens.append((center, token))
    }
    watch(workspace, NSWorkspace.willSleepNotification) { $0.sleep(true) }
    watch(workspace, NSWorkspace.didWakeNotification) { $0.sleep(false) }
    watch(workspace, NSWorkspace.sessionDidResignActiveNotification) {
      $0.sleep(true, sessionLock: true)
    }
    watch(workspace, NSWorkspace.sessionDidBecomeActiveNotification) {
      $0.sleep(false, sessionLock: true)
    }
    watch(center, .NSSystemTimeZoneDidChange) { $0.clockChanged() }
    watch(center, .NSCalendarDayChanged) { $0.clockChanged() }
    watch(center, .NSSystemClockDidChange) { $0.clockChanged() }
  }
  @objc private func togglePanel() {
    if panel?.isShown == true {
      panel?.performClose(nil)
      return
    }
    guard let button = item.button else { return }
    model.visibility(panel: true)
    let pop = NSPopover()
    pop.delegate = self
    pop.behavior = .transient
    pop.contentViewController = NSHostingController(rootView: StatusPanel(m: model))
    pop.contentSize = pop.contentViewController!.view.fittingSize
    panel = pop
    pop.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
  }
  func popoverDidClose(_ notification: Notification) {
    model.visibility(panel: false)
    panel = nil
  }
  @objc private func showMain() { open(.overview) }
  @objc private func showSettings() { open(.settings) }
  private func open(_ page: Page) {
    panel?.performClose(nil)
    model.page = page
    if window == nil {
      let view = NSHostingView(rootView: MainView(m: model))
      let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 1150, height: 835),
        styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered,
        defer: false)
      window.title = "KeyTrace"
      window.titleVisibility = .hidden
      window.titlebarAppearsTransparent = true
      window.isReleasedWhenClosed = false
      window.delegate = self
      window.contentView = view
      window.contentMinSize = NSSize(width: 960, height: 680)
      if let screen = NSScreen.main {
        let frame = screen.visibleFrame
        window.setContentSize(
          NSSize(width: min(1150, frame.width - 35), height: min(835, frame.height - 70)))
      }
      window.center()
      self.window = window
    }
    model.visibility(window: true)
    window?.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }
  func windowWillClose(_ notification: Notification) {
    model.visibility(window: false)
    window = nil
  }
  func windowDidMiniaturize(_ notification: Notification) { model.visibility(window: false) }
  func windowDidDeminiaturize(_ notification: Notification) { model.visibility(window: true) }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    open(.overview)
    return true
  }
  func applicationDidBecomeActive(_ notification: Notification) { model?.checkPermission() }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
  func applicationWillTerminate(_ notification: Notification) {
    model?.shutdown()
    for (center, token) in tokens { center.removeObserver(token) }
  }
}
