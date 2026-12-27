import AppKit
import PDFKit
import SwiftUI

/// Only linked into the separate QA bundle. No input permission requests, no copied databases.
@MainActor func runQA(_ m: Model, open: @escaping (Page) -> NSWindow) {
  let dir = m.directory
  precondition(dir.lastPathComponent.hasPrefix("qa."))
  let today = Civil.day(Date())
  let start = Civil.move(today, -365)
  var rows: [Hour: Metrics] = [:]
  let board = m.board
  var seed: UInt64 = 297
  func random(_ n: Int) -> Int {
    seed = 6_364_136_223_846_793_005 &* seed &+ 1
    return Int((seed >> 32) % UInt64(n))
  }
  for offset in 0...365 {
    let day = Civil.move(start, offset)
    if offset != 365 && random(9) == 0 { continue }
    for hour in 7...22 {
      if random(7) < 2 { continue }
      var v = Metrics()
      let strength = 2 + random(hour < 9 || hour > 19 ? 3 : 13)
      for k in board.keys where !k.isFirmware && k.code != 63 {
        let frequent = [
          49: 42, 8: 17, 36: 13, 14: 31, 0: 27, 1: 19, 31: 25, 55: 22, 51: 23, 17: 19, 45: 16,
          2: 18,
        ]
        let cap = frequent[k.code] ?? (k.y == 0 ? 1 : k.x > 13 || k.y == 1 ? 2 : random(8) + 1)
        let count = random(strength * cap + 1) / 6
        if count > 0 {
          v.keys[k.code] = Stroke(
            count: count, repeats: count / 8, heldMS: count * 102, releases: count)
        }
      }
      v.buttons = [0: strength * 9, 1: strength * 2, 2: random(4), 3: random(7)]
      v.drags = random(15)
      v.doubles = random(20)
      v.distance = Double(strength * 3050)
      v.up = Double(random(1300))
      v.down = Double(random(1900))
      v.horizontal = Double(random(180))
      v.active = strength * 102
      v.typing = strength * 73
      v.mouse = strength * 41
      v.peak = 65 + random(231)
      v.longest = 36 + random(90)
      for id in Chord.defaults { v.shortcuts[id] = random(8) }
      rows[Hour(day: day, hour: hour)] = v
    }
  }
  try! m.store.save(rows)
  m.welcome = false
  m.running = true
  m.prefs.shortcuts = true
  m.period = .today
  m.reload()
  let window = open(.overview)
  window.setContentSize(NSSize(width: 1150, height: 835))
  func save(_ view: NSView, _ name: String) {
    view.layoutSubtreeIfNeeded()
    view.displayIfNeeded()
    let rect = view.bounds
    guard let bitmap = view.bitmapImageRepForCachingDisplay(in: rect) else { fatalError("bitmap") }
    view.cacheDisplay(in: rect, to: bitmap)
    try! bitmap.representation(using: .png, properties: [:])!.write(
      to: dir.appendingPathComponent(name + ".png"))
    print("captured", name, bitmap.pixelsWide, bitmap.pixelsHigh)
  }
  func step(_ i: Int) {
    let pages: [Page] = [
      .overview, .keyboard, .mouse, .shortcuts, .history, .devices, .year, .settings, .overview,
      .overview,
    ]
    if i == pages.count {
      try! m.heatImage().write(to: dir.appendingPathComponent("heatmap.png"))
      m.prefs.en = false
      m.selectBoard("air01")
      m.prefs.legend = 1
      m.page = .year
      try! m.reportData(pdf: false).write(to: dir.appendingPathComponent("annual.png"))
      let pdf = try! m.reportData(pdf: true)
      precondition(PDFDocument(data: pdf)?.pageCount == 1)
      try! pdf.write(to: dir.appendingPathComponent("annual.pdf"))
      let panel = NSHostingView(
        rootView: StatusPanel(m: m).background(Color(nsColor: .windowBackgroundColor)))
      panel.frame.size = panel.fittingSize
      save(panel, "menu")
      m.running = false
      NSApp.terminate(nil)
      return
    }
    if i == 4 { m.period = .month30 }
    if i == 8 {
      m.period = .today
      m.prefs.en = true
      m.prefs.appearance = 2
    }
    if i == 9 {
      window.setContentSize(NSSize(width: 960, height: 680))
      m.selectBoard("full")
      m.prefs.legend = 2
    }
    m.page = pages[i]
    if i == 0 || i == 8 {
      m.prefs.legends = i == 0 ? 2 : 1
      window.contentView!.layoutSubtreeIfNeeded()
      save(window.contentView!, i == 0 ? "dense-zh" : "dense-en")
      var sample = Summary()
      var item = Metrics()
      item.keys = [
        0: Stroke(count: 32), 51: Stroke(count: 4), 49: Stroke(count: 7), 56: Stroke(count: 2),
      ]
      sample.include(Hour(day: today, hour: 3), item)
      m.view = sample
      m.today = sample
      m.prefs.legends = i == 0 ? 2 : 0
    } else {
      m.prefs.legends = 1
    }
    m.kpm = 126
    m.globalRate = 126
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.48) {
      m.kpm = 126
      window.contentView!.layoutSubtreeIfNeeded()
      save(window.contentView!, "page-\(i)")
      step(i + 1)
    }
  }
  DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { step(0) }
}
