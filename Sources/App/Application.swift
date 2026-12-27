import AppKit
import SwiftUI

private final class StatusWindow: NSPanel {
  override var canBecomeKey: Bool { true }
  override func cancelOperation(_ sender: Any?) { close() }
}

@main @MainActor
final class Application: NSObject, NSApplicationDelegate, NSWindowDelegate {
  private var item: NSStatusItem!
  private var lastSymbol = ""
  private var window: NSWindow?
  private var panel: StatusWindow?
  private var model: Model!
  private var resident: Resident!
  private var interface: InterfaceProcess?
  private var closeTimer: Timer?
  private var tokens: [(NotificationCenter, NSObjectProtocol)] = []

  static func main() {
    signal(SIGPIPE, SIG_IGN)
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

      let client = CommandLine.arguments.contains("--interface")
      #if QA
        precondition(root.lastPathComponent.hasPrefix("qa."))
        if !client && ProcessInfo.processInfo.environment["KEYTRACE_LIFECYCLE"] == nil
          && ProcessInfo.processInfo.environment["KEYTRACE_BENCH"] != "1"
        {
          try startInterface(root, link: nil)
          runQA(model) { page in
            self.open(page)
            return self.window!
          }
          return
        }
      #endif
      if client {
        // A manual launch may not supply an interface protocol or request data.
        guard let parent = NSRunningApplication(processIdentifier: getppid()),
          let executable = Bundle.main.executableURL,
          parent.executableURL?.resolvingSymlinksInPath() == executable.resolvingSymlinksInPath(),
          [STDIN_FILENO, STDOUT_FILENO].allSatisfy({ fd in
            var info = stat()
            return fstat(fd, &info) == 0 && info.st_mode & S_IFMT == S_IFIFO
          })
        else {
          NSApp.terminate(nil)
          return
        }
        try startInterface(root, link: InterfaceLink())
        return
      }
      resident = try Resident(directory: root)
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

    resident.localizeMenu = { [weak self] in self?.buildMenu() }
    resident.updateStatus = { [weak self] in self?.updateStatus() }
    resident.start()
    if resident.prefs.dock { buildMenu() }
    updateStatus()
    observe()
    #if QA
      if ProcessInfo.processInfo.environment["KEYTRACE_BENCH"] == "1" {
        Bench(resident).run()
      } else {
        lifecycle()
      }
    #else
      if !resident.prefs.accepted || resident.prefs.dock { present(.overview) }
    #endif
  }

  private func startInterface(_ root: URL, link: InterfaceLink?) throws {
    NSApp.setActivationPolicy(.accessory)
    model = try Model(directory: root, resources: Bundle.main.resourceURL!, link: link)
    model.localizeMenu = { [weak self] in self?.buildMenu() }
    model.openWindow = { [weak self] page in self?.open(page) }
    model.quit = { [weak self] in self?.quit() }
    link?.onShow = { [weak self] surface in
      guard let self else { return }
      switch surface {
      case .overview: self.open(.overview)
      case .settings: self.open(.settings)
      case .panel(let rect): self.toggleStatus(rect)
      #if QA
        case .close:
          self.panel?.close()
          self.window?.close()
      #endif
      }
    }
    buildMenu()
    link?.start()
    model.start()
  }

  private func present(_ surface: Surface) {
    do {
      if interface?.running != true {
        let client = try InterfaceProcess { [weak self] in self?.resident.answer($0) }
        client.onExit = { [weak self, weak client] in
          guard let self, self.interface === client else { return }
          self.resident.attached = false
          self.interface = nil
        }
        interface = client
        resident.attached = true
      }
      interface?.show(surface)
    } catch { NSSound.beep() }
  }

  @objc private func quit() {
    if let link = model?.link {
      _ = link.request(.quit, device: "all")
    } else {
      NSApp.terminate(nil)
    }
  }
  private func buildMenu() {
    let p = model?.prefs ?? resident.prefs
    let menu = NSMenu()
    let app = NSMenuItem()
    let base = NSMenu()
    base.addItem(
      withTitle: p.t("打开键迹", "Open KeyTrace"), action: #selector(showMain), keyEquivalent: "0")
    base.addItem(
      withTitle: p.t("设置…", "Settings…"), action: #selector(showSettings), keyEquivalent: ",")
    base.addItem(.separator())
    base.addItem(
      withTitle: p.t("关闭窗口", "Close"), action: #selector(NSWindow.performClose(_:)),
      keyEquivalent: "w")
    base.addItem(
      withTitle: p.t("退出键迹", "Quit KeyTrace"), action: #selector(quit),
      keyEquivalent: "q")
    app.submenu = base
    menu.addItem(app)
    let edit = NSMenuItem(title: p.t("编辑", "Edit"), action: nil, keyEquivalent: "")
    let sub = NSMenu(title: edit.title)
    sub.addItem(
      withTitle: p.t("剪切", "Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
    sub.addItem(
      withTitle: p.t("复制", "Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
    sub.addItem(
      withTitle: p.t("粘贴", "Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
    sub.addItem(
      withTitle: p.t("全选", "Select All"), action: #selector(NSText.selectAll(_:)),
      keyEquivalent: "a")
    edit.submenu = sub
    menu.addItem(edit)
    NSApp.mainMenu = menu
  }
  private func updateStatus() {
    guard let button = item.button else { return }
    let p = resident.prefs
    let symbol = resident.secure ? "lock" : resident.running ? "keyboard" : "pause.circle"
    if lastSymbol != symbol {
      button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "KeyTrace")
      lastSymbol = symbol
    }
    var parts: [String] = []
    if p.menu == 1 || p.menu == 4 && p.showPresses {
      parts.append(number(resident.presses))
    }
    if p.menu == 2 || p.menu == 4 && p.showKPM { parts.append("\(resident.globalRate) KPM") }
    if p.menu == 3 || p.menu == 4 && p.showClicks {
      parts.append("◉ " + number(resident.clicks))
    }
    let title = parts.isEmpty ? "" : " " + parts.joined(separator: "  ")
    if button.title != title { button.title = title }
    let tip = "KeyTrace · " + resident.status
    if button.toolTip != tip { button.toolTip = tip }
  }
  private func observe() {
    let workspace = NSWorkspace.shared.notificationCenter
    let center = NotificationCenter.default
    func watch(
      _ center: NotificationCenter, _ name: Notification.Name,
      _ action: @escaping @MainActor (Resident) -> Void
    ) {
      let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
        MainActor.assumeIsolated { if let model = self?.resident { action(model) } }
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
    guard let button = item.button, let window = button.window else { return }
    present(.panel(window.convertToScreen(button.convert(button.bounds, to: nil))))
  }

  private func toggleStatus(_ rect: CGRect) {
    if let panel {
      panel.close()
      return
    }
    closeTimer?.invalidate()
    model.visibility(panel: true)
    let view = NSHostingView(
      rootView: StatusPanel(m: model)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16)))
    let size = view.fittingSize
    let screen = NSScreen.screens.first(where: { $0.frame.intersects(rect) }) ?? NSScreen.main
    let bounds = screen?.visibleFrame ?? .infinite
    let x = max(bounds.minX + 5, min(rect.midX - size.width / 2, bounds.maxX - size.width - 5))
    let y = min(rect.minY, bounds.maxY) - size.height - 5
    let popup = StatusWindow(
      contentRect: NSRect(origin: NSPoint(x: x, y: y), size: size),
      styleMask: [.borderless], backing: .buffered, defer: false)
    popup.isOpaque = false
    popup.backgroundColor = .clear
    popup.hasShadow = true
    popup.level = .popUpMenu
    popup.hidesOnDeactivate = false
    popup.collectionBehavior = [.transient, .moveToActiveSpace, .fullScreenAuxiliary]
    popup.isReleasedWhenClosed = false
    popup.delegate = self
    popup.contentView = view
    panel = popup
    NSApp.activate(ignoringOtherApps: true)
    popup.makeKeyAndOrderFront(nil)
    #if QA
      checkSurface(model, view, "panel")
    #endif
  }
  func windowDidResignKey(_ notification: Notification) {
    if let panel, notification.object as? NSWindow === panel { panel.close() }
  }
  @objc private func showMain() {
    if resident != nil { present(.overview) } else { open(.overview) }
  }
  @objc private func showSettings() {
    if resident != nil { present(.settings) } else { open(.settings) }
  }
  private func open(_ page: Page) {
    panel?.close()
    closeTimer?.invalidate()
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
    #if QA
      if model.link == nil {
        window?.orderBack(nil)
        return
      }
    #endif
    window?.makeKeyAndOrderFront(nil)
    #if QA
      checkSurface(model, window!.contentView!, page == .overview ? "overview" : "settings")
    #endif
    NSApp.activate(ignoringOtherApps: true)
  }

  func windowWillClose(_ notification: Notification) {
    if let panel, notification.object as? NSWindow === panel {
      self.panel = nil
      model.visibility(panel: false)
    } else if let window, notification.object as? NSWindow === window {
      self.window = nil
      model.visibility(window: false)
    }
    if window == nil && panel == nil && model.link != nil {
      closeTimer?.invalidate()
      closeTimer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: false) { _ in
        MainActor.assumeIsolated { NSApp.terminate(nil) }
      }
    }
  }
  func windowDidMiniaturize(_ notification: Notification) { model.visibility(window: false) }
  func windowDidDeminiaturize(_ notification: Notification) { model.visibility(window: true) }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {

    if resident != nil { present(.overview) } else if model != nil { open(.overview) }
    return true
  }
  func applicationDidBecomeActive(_ notification: Notification) { model?.checkPermission() }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
  func applicationWillTerminate(_ notification: Notification) {
    resident?.shutdown()
    interface?.close()
    for (center, token) in tokens { center.removeObserver(token) }
  }
  #if QA
    private func lifecycle() {
      runLifecycle(
        resident, show: present, attached: { [weak self] in self?.interface?.running == true })
    }
  #endif
}
