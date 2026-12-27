import Charts
import SwiftUI

extension Color {
  static var panel: Color { Color(nsColor: .controlBackgroundColor) }
  static var hairline: Color { Color.primary.opacity(0.085) }
  static var inkBlue: Color { Color(red: 0.24, green: 0.48, blue: 0.79) }
}
extension Preferences {
  var rgb: (Double, Double, Double) {
    switch palette {
    case 1: return (0.10, 0.52, 0.47)
    case 2: return (0.48, 0.38, 0.73)
    case 3: return (0.77, 0.36, 0.21)
    case 4: return (red, green, blue)
    default: return (0.235, 0.441, 0.715)
    }
  }
  var tint: Color { Color(red: rgb.0, green: rgb.1, blue: rgb.2) }
  func heat(_ level: Double, dark: Bool) -> Color {
    if level == 0 {
      return dark ? Color(white: 0.226) : Color(red: 0.944, green: 0.953, blue: 0.966)
    }
    let k = 0.09 + 0.91 * level
    let base = dark ? 0.215 : 1.0
    func blend(_ end: Double) -> Double { base * (1 - k) + min(1, end + (dark ? 0.085 : 0)) * k }
    return Color(red: blend(rgb.0), green: blend(rgb.1), blue: blend(rgb.2))
  }
}

struct Panel<Content: View>: View {
  let title: String
  var note: String?
  let content: Content
  init(_ title: String = "", note: String? = nil, @ViewBuilder content: () -> Content) {
    self.title = title
    self.note = note
    self.content = content()
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 15) {
      if !title.isEmpty {
        HStack {
          Text(title).font(.headline)
          Spacer()
          if let note { Text(note).font(.caption).foregroundStyle(.secondary) }
        }
      }
      content
    }.frame(maxWidth: .infinity, alignment: .leading).padding(18)
      .background(Color.panel, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(Color.hairline))
  }
}

struct Stat: View {
  let name: String, value: String, icon: String
  var tint: Color = .inkBlue
  var compact = false
  var body: some View {
    VStack(alignment: .leading, spacing: 7) {
      HStack(spacing: 6) {
        Image(systemName: icon).foregroundStyle(tint)
        Text(name).foregroundStyle(.secondary).font(
          .system(size: compact ? 11 : 12, weight: .medium))
      }
      Text(value).font(.system(size: compact ? 19 : 26, weight: .semibold, design: .rounded))
        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
}

struct Fact: View {
  var name: String, value: String
  init(_ n: String, _ v: String) {
    name = n
    value = v
  }
  var body: some View {
    HStack {
      Text(name).foregroundStyle(.secondary)
      Spacer()
      Text(value).fontWeight(.medium).monospacedDigit().textSelection(.enabled)
    }.lineLimit(1)
  }
}

struct HourChart: View {
  let values: [Int]
  var tint: Color = .inkBlue
  var mini = false
  @ViewState private var hover: Int?
  private var maximum: Int { max(1, values.max() ?? 0) }
  private var single: Bool { !mini && values.filter({ $0 > 0 }).count == 1 }

  var body: some View {
    GeometryReader { bounds in
      timeline(compact: mini || bounds.size.width < 420)
    }.frame(height: mini ? 62 : 142)
  }

  private func timeline(compact: Bool) -> some View {
    let ticks = compact ? [0, 6, 12, 18, 24] : [0, 4, 8, 12, 16, 20, 24]
    return Chart {
      ForEach(0..<24, id: \.self) { i in
        if i < values.count && values[i] > 0 {
          RectangleMark(
            xStart: .value("Start", Double(i) + 0.16), xEnd: .value("End", Double(i) + 0.84),
            yStart: .value("Baseline", 0), yEnd: .value("Count", values[i])
          )
          .foregroundStyle(tint.opacity(hover == i || values[i] == maximum ? 1 : 0.68))
          .cornerRadius(mini ? 1.5 : 3)
          .annotation(
            position: .top, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)
          ) {
            if single && hover == nil {
              Text(String(format: "%02d:00", i) + " · " + number(values[i]))
                .font(.caption.weight(.medium).monospacedDigit()).foregroundStyle(tint)
            }
          }
          .accessibilityLabel(String(format: "%02d:00 – %02d:00", i, i + 1))
        }
      }
      if let hover, values.indices.contains(hover) {
        RuleMark(x: .value("Hour", Double(hover) + 0.5))
          .foregroundStyle(tint.opacity(0.65))
          .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 2]))
          .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .disabled))
        {
          Text(String(format: "%02d:00", hover) + " · " + number(values[hover]))
            .font(.caption.monospacedDigit()).padding(.vertical, 3).padding(.horizontal, 6)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 5))
        }
      }
    }
    .chartXScale(domain: 0.0...24.0, range: .plotDimension(padding: 0))
    .chartYScale(domain: 0...max(4, Int(ceil(Double(maximum) * (single ? 1.36 : 1.12)))))
    .chartXAxis {
      AxisMarks(values: Array(0...24)) { value in
        if let hour = value.as(Int.self) {
          if ticks.contains(hour) {
            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.6, dash: [2, 3])).foregroundStyle(
              Color.primary.opacity(0.14))
            AxisTick(length: 5).foregroundStyle(Color.secondary.opacity(0.68))
            AxisValueLabel(
              anchor: hour == 0 ? .topLeading : hour == 24 ? .topTrailing : .top,
              collisionResolution: .disabled
            ) {
              Text(String(format: "%02d:00", hour)).font(.system(size: mini ? 9 : 10))
                .monospacedDigit()
            }
          } else {
            AxisTick(length: 2.5).foregroundStyle(Color.secondary.opacity(0.44))
          }
        }
      }
    }
    .chartYAxis {
      if !mini {
        AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
          AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
          AxisValueLabel()
        }
      }
    }
    .chartPlotStyle { plot in
      plot.overlay(alignment: .bottom) {
        Rectangle().fill(.secondary.opacity(0.32)).frame(height: 1)
      }
    }
    .chartOverlay { proxy in
      GeometryReader { geo in
        Color.clear.contentShape(Rectangle()).onContinuousHover { phase in
          guard case .active(let point) = phase, let anchor = proxy.plotFrame,
            geo[anchor].contains(point)
          else {
            hover = nil
            return
          }
          hover = min(23, Int(24 * (point.x - geo[anchor].minX) / max(geo[anchor].width, 1)))
        }
      }
    }
  }
}

struct Ranking: View {
  let m: Metrics, board: Board, p: Preferences
  var least = false
  var limit = 5
  var body: some View {
    let list = Array((least ? Array(m.ranking.reversed()) : m.ranking).prefix(limit))
    let maxCount = m.count(least ? list.last ?? -1 : list.first ?? -1)
    VStack(spacing: 9) {
      if list.isEmpty { EmptyNote(p: p).frame(height: 142) }
      ForEach(list, id: \.self) { code in
        HStack(spacing: 10) {
          Text(board.label(code, windows: p.windows)).font(.system(size: 11, weight: .medium))
            .lineLimit(1).frame(width: 49, height: 21)
            .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 5))
          GeometryReader { geo in
            Capsule().foregroundStyle(Color.hairline).overlay(alignment: .leading) {
              Capsule().fill(p.tint.opacity(0.8))
                .frame(width: geo.size.width * Double(m.count(code)) / Double(max(1, maxCount)))
            }
          }.frame(height: 6)
          Text(number(m.count(code))).monospacedDigit().font(.system(size: 12)).frame(
            minWidth: 47, alignment: .trailing)
        }
      }
    }
  }
}
struct EmptyNote: View {
  let p: Preferences
  var body: some View {
    Text(p.t("此时间段暂无统计", "No activity in this range")).foregroundStyle(.secondary)
      .frame(maxWidth: .infinity).font(.callout)
  }
}

struct Trend: View {
  let summary: Summary
  let p: Preferences
  var code: Int?
  var range: ClosedRange<Int>
  var body: some View {
    let points = data
    Chart {
      ForEach(points, id: \.day) { pt in
        LineMark(
          x: .value("Day", pt.date, unit: .day), y: .value("Keys", pt.keys),
          series: .value("Series", "keys")
        )
        .foregroundStyle(p.tint).lineStyle(StrokeStyle(lineWidth: 2))
        .symbol(Circle()).symbolSize(points.count > 50 ? 0 : 15)
        if code == nil {
          LineMark(
            x: .value("Day", pt.date, unit: .day), y: .value("Clicks", pt.clicks),
            series: .value("Series", "clicks")
          )
          .foregroundStyle(Color.teal).lineStyle(StrokeStyle(lineWidth: 1.8))
          .symbol(Circle()).symbolSize(points.count > 50 ? 0 : 12)
        }
      }
    }.chartXAxis {
      AxisMarks(values: .automatic(desiredCount: 6)) { _ in
        AxisValueLabel(format: .dateTime.month(.defaultDigits).day())
      }
    }.frame(height: 170)
  }
  struct Point { var day: Int, date: Date, keys: Int, clicks: Int }
  private var data: [Point] {
    var days = summary.daily.keys.sorted()
    if Civil.days(range) < 401 {
      days = (0..<Civil.days(range)).map { Civil.move(range.lowerBound, $0) }
    }
    return days.compactMap { day -> Point? in
      guard let date = Civil.date(day) else { return nil }
      let m = summary.daily[day] ?? Metrics()
      return Point(day: day, date: date, keys: code.map(m.count) ?? m.presses, clicks: m.clicks)
    }
  }
}
