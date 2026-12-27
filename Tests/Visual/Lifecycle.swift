import AppKit

/// The interface writes only assertions about generated fixture totals in a disposable QA directory.
@MainActor func checkSurface(_ model: Model, _ view: NSView, _ kind: String) {
  guard ProcessInfo.processInfo.environment["KEYTRACE_LIFECYCLE"] != nil else { return }
  DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
    view.layoutSubtreeIfNeeded()
    if let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
      view.cacheDisplay(in: view.bounds, to: rep)
      try! rep.representation(using: .png, properties: [:])?.write(
        to: model.directory.appendingPathComponent(kind + ".png"))
    }
    model.pulse()
    let count = model.today.total.presses
    if kind == "panel" && count == 396 {
      model.openWindow(.overview)
      return
    }
    if kind != "panel" {
      precondition(model.view.total.presses == count)
      model.period = .live
      precondition(model.view.total.presses == count)
      model.period = .today
      model.prefs.legends = 2
    }
    if kind == "settings" {
      model.prefs.menu = 4
      model.prefs.showKPM = true
    }
    if count == 396 {
      precondition(model.running && model.prefs.legends == 2)
      model.pause()
      precondition(!model.running && !model.prefs.enabled)
      model.resume()
      precondition(!model.running && model.welcome && !model.authorized)
    }
    let path = model.directory.appendingPathComponent("ack-\(count)")
    try! Data(kind.utf8).write(to: path)
  }
}

@MainActor func runLifecycle(
  _ r: Resident, show: @escaping (Surface) -> Void, attached: @escaping () -> Bool
) {
  precondition(!r.authorized && !r.running)
  r.prefs.accepted = true
  r.synthetic(true)
  func sample(_ label: String) {
    var usage = rusage()
    getrusage(RUSAGE_SELF, &usage)
    print(label, "peak RSS MiB", Double(usage.ru_maxrss) / 1_048_576, "attached", attached())
    fflush(stdout)
  }
  func step(_ i: Int) {
    precondition(!attached())
    sample("cycle \(i)")
    if i == 4 {
      precondition(!r.running && r.prefs.menu == 4 && r.prefs.showKPM)
      r.counter.ingest(.pulse(10))
      r.save()
      let rows = try! r.store.rows()
      precondition(rows.reduce(0) { $0 + $1.totals.presses } == 4 * 99)
      precondition(r.prefs.legends == 2)
      print(
        "PASS menu, overview, settings, relaunch, session snapshots, commits, preferences, pause and denied resume"
      )
      r.synthetic(false)
      NSApp.terminate(nil)
      return
    }
    for _ in 0..<98 { r.counter.ingest(.pulse(0)) }
    let rect = NSRect(
      x: NSScreen.main!.visibleFrame.midX, y: NSScreen.main!.visibleFrame.maxY, width: 24,
      height: 24)
    let kind = ["panel", "overview", "settings", "overview"][i]
    let destinations: [Surface] = [.panel(rect), .overview, .settings, .panel(rect)]
    show(destinations[i])
    r.counter.ingest(.pulse(49))
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { r.save() }
    let path = r.directory.appendingPathComponent("ack-\((i+1)*99)")
    func check(_ tick: Int) {
      if FileManager.default.fileExists(atPath: path.path) {
        precondition(tryRead(path) == kind)
        precondition(attached())
        show(.close)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { step(i + 1) }
      } else {
        precondition(tick < 60, "Window did not acknowledge generated totals")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { check(tick + 1) }
      }
    }
    check(0)
  }
  func tryRead(_ url: URL) -> String { try! String(contentsOf: url, encoding: .utf8) }
  DispatchQueue.main.asyncAfter(deadline: .now() + 3) { step(0) }
}
