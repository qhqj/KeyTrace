import AppKit
import Carbon

// Optional foreground exercise. No global monitor, device opening, event
// posting, typing field, backing store or per-key console output.
@MainActor final class CheckWindow: NSWindow, NSWindowDelegate {
  private let tests: [(Int, String)] = [
    (kVK_Home, "Home"), (kVK_End, "End"), (kVK_PageUp, "PgUp"), (kVK_PageDown, "PgDn"),
    (kVK_LeftArrow, "←"), (kVK_DownArrow, "↓"), (kVK_UpArrow, "↑"), (kVK_RightArrow, "→"),
    (kVK_Shift, "左 ⇧"), (kVK_RightShift, "右 ⇧"), (kVK_Command, "左 ⌘"), (kVK_RightCommand, "右 ⌘"),
    (kVK_Option, "左 ⌥"), (kVK_RightOption, "右 ⌥"), (kVK_Control, "左 ⌃"), (kVK_Delete, "⌫"),
    (kVK_Return, "Return"), (kVK_Space, "空格"), (kVK_Tab, "Tab"), (kVK_Escape, "Esc"),
  ]
  private var labels = [Int: NSTextField]()
  private var counter = Counter()
  private var adapter: InputMonitor?
  private var totals = Metrics()
  private let status = NSTextField(labelWithString: "尚未开始 · 仅在本窗口内生效")
  private let start = NSButton(title: "开始核对", target: nil, action: nil)
  private var active = false
  private var finished = false
  private var target: Int { tests.firstIndex { totals.keys[$0.0]?.releases != 1 } ?? tests.count }
  func setup() {
    delegate = self
    isReleasedWhenClosed = false
    title = "KeyTrace   ·   AKKO Air 01 实体键核对"
    let root = contentView!
    func label(_ text: String, _ x: Int, _ y: Int, _ w: Int, _ h: Int) -> NSTextField {
      let view = NSTextField(wrappingLabelWithString: text)
      view.frame = NSRect(x: x, y: y, width: w, height: h)
      root.addSubview(view)
      return view
    }
    let heading = label("AKKO Air 01   ·   Mac 模式", 24, 360, 530, 28)
    heading.font = .boldSystemFont(ofSize: 20)
    let description = label(
      "点「开始核对」后，按蓝色提示逐个按下并松开，每键一次。仅核对此窗口的指定键，切换窗口即暂停。无全局监听，不保存输入。", 24, 296, 530, 56)
    description.textColor = .secondaryLabelColor
    for (index, pair) in tests.enumerated() {
      let cap = label(pair.1, 24 + 135 * (index % 4), 250 - 44 * (index / 4), 124, 34)
      cap.alignment = .center
      cap.font = .monospacedSystemFont(ofSize: 14, weight: .medium)
      cap.wantsLayer = true
      cap.layer?.cornerRadius = 7
      cap.layer?.backgroundColor = NSColor.quaternaryLabelColor.cgColor
      labels[pair.0] = cap
    }
    status.frame = NSRect(x: 24, y: 23, width: 385, height: 23)
    root.addSubview(status)
    start.frame = NSRect(x: 427, y: 17, width: 130, height: 34)
    start.bezelStyle = .rounded
    start.action = #selector(beginCheck)
    start.target = self
    root.addSubview(start)
  }
  @objc private func beginCheck() {
    if IsSecureEventInputEnabled() {
      status.stringValue = "安全输入已启用，核对暂停。"
      return
    }
    if finished || active {
      totals = Metrics()
      counter = Counter()
      finished = false
    }
    if target < tests.count { totals.keys.removeValue(forKey: tests[target].0) }
    adapter?.stop()
    adapter = InputMonitor(counter)
    counter.gate(consent: true, authorized: true)
    active = true
    makeFirstResponder(nil)
    start.title = "重测"
    refresh()
  }
  private func refresh() {
    var passed = 0
    for (code, title) in tests {
      let n = totals.keys[code]?.count ?? 0
      let good = n == 1 && totals.keys[code]?.releases == 1
      if good { passed += 1 }
      labels[code]?.stringValue = title + (n > 0 ? "  ×\(n)" : "")
      labels[code]?.layer?.backgroundColor =
        (good
        ? NSColor.systemGreen.withAlphaComponent(0.32)
        : n > 1 ? NSColor.systemOrange.withAlphaComponent(0.5) : NSColor.quaternaryLabelColor)
        .cgColor
    }
    status.stringValue = "匹配 \(passed) / \(tests.count)    ·    按下 \(totals.presses) 次"
    if passed == tests.count {
      stop()
      finished = true
      status.stringValue += "    ·    全部通过"
      print("PASS foreground check 20/20")
      fflush(stdout)
    } else if target < tests.count && totals.presses < tests.count + 1 {
      let expected = tests[target]
      labels[expected.0]?.layer?.backgroundColor =
        NSColor.systemBlue.withAlphaComponent(0.36).cgColor
      status.stringValue += "   ·   请按下并松开 " + expected.1
    } else if totals.presses >= tests.count
      && totals.keys.values.allSatisfy({ $0.releases == $0.count })
    {
      finished = true
      stop()
      status.stringValue += "   ·   请重测"
    }
  }
  private func stop() {
    active = false
    adapter?.stop()
    adapter = nil
  }
  func windowDidResignKey(_ notification: Notification) {
    guard active else { return }
    stop()
    start.title = "继续核对"
    status.stringValue = "已暂停，点击继续核对"
  }
  override func sendEvent(_ event: NSEvent) {
    guard active, isKeyWindow, NSApp.isActive,
      [.keyDown, .keyUp, .flagsChanged].contains(event.type),
      labels[Int(event.keyCode)] != nil, let cg = event.cgEvent
    else {
      super.sendEvent(event)
      return
    }
    evaluate(cg, code: Int(event.keyCode), type: cg.type)
  }
  private func evaluate(_ cg: CGEvent, code: Int, type: CGEventType) {
    guard active && target < tests.count else { return }
    guard !IsSecureEventInputEnabled() else {
      stop()
      status.stringValue = "安全输入中，已暂停。"
      return
    }
    guard code == tests[target].0 else {
      if type != .keyUp {
        status.stringValue = "与高亮位置不符，请检查 Mac 模式或重映射。"
      }
      return
    }
    guard adapter?.synthetic(type, cg) == true else {
      stop()
      status.stringValue = "安全输入中，已暂停。"
      return
    }
    for m in counter.drain().values { totals.add(m) }
    refresh()
  }
  func smoke() {
    guard !IsSecureEventInputEnabled() else { return }
    beginCheck()
    let sides = [56: 2, 60: 4, 55: 8, 54: 16, 58: 32, 61: 64, 59: 1]
    func simulate(_ code: Int) {
      for down in [true, false] {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(code), keyDown: down)!
        let flags = sides[code]
        event.flags = CGEventFlags(rawValue: UInt64(down ? flags ?? 0 : 0))
        evaluate(event, code: code, type: flags == nil ? (down ? .keyDown : .keyUp) : .flagsChanged)
      }
    }
    simulate(kVK_End)
    precondition(totals.presses == 0)
    for test in tests { simulate(test.0) }
    precondition(finished && totals.presses == 20 && target == 20)
  }
  func windowWillClose(_ notification: Notification) {
    delegate = nil
    stop()
    print(
      "Foreground check ended. Distinct test keys \(totals.keys.count)/20. Total \(totals.presses)."
    )
    DispatchQueue.main.async { NSApp.terminate(nil) }
  }
}

@main @MainActor enum AirCheck {
  static func main() {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let window = CheckWindow(
      contentRect: NSRect(x: 0, y: 0, width: 580, height: 410), styleMask: [.closable, .titled],
      backing: .buffered, defer: false)
    window.setup()
    window.center()
    if CommandLine.arguments.contains("--smoke") {
      print("Synthetic, unposted fixture check")
      window.orderBack(nil)
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
        window.smoke()
        let view = window.contentView!
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        view.displayIfNeeded()
        view.layoutSubtreeIfNeeded()
        let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let path = URL(fileURLWithPath: CommandLine.arguments.last!)
        try! bitmap.representation(using: .png, properties: [:])!.write(to: path)
        window.close()
      }
    } else {
      window.orderFrontRegardless()
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 300) { window.close() }
    withExtendedLifetime(window) { app.run() }
  }
}
