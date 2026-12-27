import SwiftUI
import UniformTypeIdentifiers

struct YearReport: View {
  let year: Int
  let data: Summary
  let board: Board
  let p: Preferences
  var body: some View {
    let v = board.projected(data.total)
    let usage = board.fingers(v)
    let best = data.daily.keys.sorted().max {
      (data.daily[$0]?.presses ?? 0) < (data.daily[$1]?.presses ?? 0)
    }
    let hour = data.hourlyActive.indices.max { data.hourlyActive[$0] < data.hourlyActive[$1] } ?? 0
    let shortcut = v.shortcuts.max { $0.value < $1.value }
    VStack(alignment: .leading, spacing: 20) {
      HStack(alignment: .firstTextBaseline) {
        Text(String(year)).font(.system(size: 49, weight: .bold, design: .rounded)).foregroundStyle(
          p.tint)
        Text(p.t("年度输入报告", "Your year in keys")).font(.title.bold())
        Spacer()
        Label("KeyTrace", systemImage: "keyboard").font(.headline).foregroundStyle(.secondary)
      }
      HStack(spacing: 22) {
        Stat(
          name: p.t("累计按键", "Keystrokes"), value: number(v.presses), icon: "keyboard", tint: p.tint)
        Stat(
          name: p.t("累计点击", "Clicks"), value: number(v.clicks), icon: "computermouse", tint: .teal)
        Stat(
          name: p.t("指针移动", "Pointer travel"), value: number(Int(v.distance)) + " pt",
          icon: "cursorarrow.motionlines", tint: .indigo)
      }
      Divider()
      Text(p.t("年度热力图", "Annual heatmap") + "   ·   " + board.name).font(.headline)
      KeyMap(board: board, data: v, p: p)
      CalendarGrid(annual: data, year: year, p: p)
      Divider()
      HStack(alignment: .top, spacing: 38) {
        VStack(alignment: .leading, spacing: 15) {
          Text(p.t("最常用按键", "Top keys") + "  ·  10").font(.headline)
          Ranking(m: v, board: board, p: p, limit: 10)
        }.frame(maxWidth: .infinity)
        VStack(alignment: .leading, spacing: 16) {
          Text(p.t("这一年的习惯", "Your patterns")).font(.headline)
          Fact(
            p.t("常用快捷键", "Top shortcut"),
            shortcut.map { board.chord($0.key) + "  × " + number($0.value) } ?? "—")
          Fact(
            p.t("按键最多的一天", "Busiest typing day"), v.presses == 0 ? "—" : best.map(dayString) ?? "—")
          Fact(
            p.t("最活跃时段", "Peak active hour"),
            v.active == 0 ? "—" : String(format: "%02d:00 – %02d:00", hour, hour + 1))
          Fact(p.t("连续活跃天数", "Longest streak"), String(data.longestStreak))
          Fact(
            p.t("左手 / 右手估算", "Left / right estimate"),
            percent(usage.prefix(5).reduce(0, +), usage.reduce(0, +)) + " / "
              + percent(usage.suffix(5).reduce(0, +), usage.reduce(0, +)))
          Fact(p.t("活跃时间", "Active time"), duration(v.active))
          Divider()
          Text(
            v.presses > 0
              ? p.t(
                "这一年，空格键为你留出了 \(number(v.count(49))) 次呼吸。",
                "Your space bar made room for \(number(v.count(49))) little pauses.")
              : p.t("第一笔统计会出现在这里。", "Your first keystrokes will appear here.")
          )
          .foregroundStyle(p.tint).fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity)
      }
    }.padding(26).background(Color.panel, in: RoundedRectangle(cornerRadius: 18))
  }
}

struct HeatPoster: View {
  let board: Board, metrics: Metrics, p: Preferences, caption: String
  var body: some View {
    VStack(alignment: .leading, spacing: 22) {
      HStack {
        Text(board.name).font(.title.bold())
        Spacer()
        Text("KeyTrace").font(.title2.weight(.medium)).foregroundStyle(p.tint)
      }
      KeyMap(board: board, data: metrics, p: p)
      HStack {
        Text(caption + "   ·   " + number(metrics.presses) + " " + p.t("次按键", "keystrokes"))
          .foregroundStyle(.secondary)
        Spacer()
        ScaleStrip(p: p)
      }
    }.padding(35).background(Color.white)
  }
}

@MainActor enum Renderer {
  static func render<V: View>(_ content: V, width: Double, pdf: Bool) throws -> Data {
    let view = content.frame(width: width).fixedSize(horizontal: false, vertical: true)
      .background(Color.white).environment(\.colorScheme, .light)
    let renderer = ImageRenderer(content: view)
    renderer.proposedSize = ProposedViewSize(width: width, height: nil)
    renderer.scale = 3
    if !pdf, let cg = renderer.cgImage,
      let image = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])
    {
      return image
    }
    if pdf {
      let data = NSMutableData()
      renderer.render(rasterizationScale: 2) { size, draw in
        var mediaBox = CGRect(origin: .zero, size: size)
        guard let consumer = CGDataConsumer(data: data),
          let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil)
        else { return }
        context.beginPDFPage(nil)
        draw(context)
        context.endPDFPage()
        context.closePDF()
      }
      if data.length > 0 { return data as Data }
    }
    throw StoreError.invalidArchive
  }
}
extension Model {
  func heatImage() throws -> Data {
    let caption =
      period == .custom
      ? dayString(range.lowerBound) + " – " + dayString(range.upperBound) : prefs.period(period)
    return try Renderer.render(
      HeatPoster(board: board, metrics: view.total, p: prefs, caption: caption), width: 1250,
      pdf: false)
  }
  func exportKeyboard() {
    do { saveFile(try heatImage(), "KeyTrace-Heatmap.png", .png) } catch {
      message = t("热力图生成失败", "Heatmap failed")
    }
  }
  var report: YearReport { YearReport(year: year, data: annual, board: board, p: prefs) }
  func reportData(pdf: Bool) throws -> Data {
    try Renderer.render(report.padding(24), width: 980, pdf: pdf)
  }
  func exportYear(pdf: Bool) {
    do {
      saveFile(
        try reportData(pdf: pdf), "KeyTrace-\(year)." + (pdf ? "pdf" : "png"), pdf ? .pdf : .png)
    } catch { message = t("年度报告生成失败", "Report failed") }
  }
}
