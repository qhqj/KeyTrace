import Charts
import SwiftUI

struct Overview: View {
  @ObservedObject var m: Model
  var body: some View {
    let v = m.board.projected(m.view.total)
    let p = m.prefs
    HStack(spacing: 22) {
      Stat(
        name: m.t("按键次数", "Keystrokes"), value: number(v.presses), icon: "keyboard", tint: p.tint)
      Divider().frame(height: 37)
      Stat(name: m.t("鼠标点击", "Clicks"), value: number(v.clicks), icon: "computermouse", tint: .teal)
      Divider().frame(height: 37)
      Stat(
        name: m.t("实时 KPM", "Live KPM"), value: number(m.kpm), icon: "waveform.path.ecg",
        tint: .indigo)
      Divider().frame(height: 37)
      Stat(
        name: m.t("活跃时间", "Active time"), value: duration(v.active), icon: "clock", tint: .orange)
    }.padding(.horizontal, 12).padding(.vertical, 4)
    KeyboardPanel(m: m)
    HStack(alignment: .top, spacing: 16) {
      Panel(m.t("每小时按键", "Keystrokes by hour"), note: "24 h") {
        HourChart(values: m.view.hours, tint: p.tint)
      }
      Panel(m.t("常用按键", "Top keys"), note: "TOP 5") {
        Ranking(m: v, board: m.board, p: p)
      }.frame(maxWidth: 355)
    }
  }
}

struct KeyboardPage: View {
  @ObservedObject var m: Model
  var body: some View {
    let p = m.prefs
    let v = m.board.projected(m.view.total)
    let usage = m.board.fingers(v)
    let sum = usage.reduce(0, +)
    let never = m.board.keys.filter { !$0.isFirmware && v.count($0.code) == 0 }.map {
      $0.text(p.windows)
    }
    HStack(spacing: 20) {
      Stat(name: m.t("累计按键", "All-time keys"), value: number(m.lifetime.presses), icon: "sum")
      Stat(name: m.t("峰值 KPM", "Peak KPM"), value: number(v.peak), icon: "bolt")
      Stat(
        name: m.t("平均活跃 KPM", "Active KPM"), value: String(format: "%.1f", v.average),
        icon: "metronome")
      Stat(name: m.t("最长连续输入", "Longest run"), value: duration(v.longest), icon: "timer")
    }.padding(.horizontal, 10)
    KeyboardPanel(m: m)
    Panel(
      m.t("指法估算", "Estimated finger use"),
      note: m.t("点按键帽可调整映射", "Select a key to edit its assignment")
    ) {
      HStack(spacing: 36) {
        ForEach(0..<2, id: \.self) { hand in
          VStack(spacing: 9) {
            Fact(
              hand == 0 ? m.t("左手", "Left hand") : m.t("右手", "Right hand"),
              percent(usage[(hand * 5)..<(hand * 5 + 5)].reduce(0, +), sum)
            ).font(.headline)
            ForEach(0..<5, id: \.self) { i in
              let index = hand == 0 ? i : 9 - i
              HStack {
                Text(finger(index, p)).frame(width: 74, alignment: .leading)
                ProgressView(value: Double(usage[index]), total: Double(max(1, sum))).tint(p.tint)
                Text(percent(usage[index], sum)).monospacedDigit().frame(
                  width: 52, alignment: .trailing)
              }
            }
          }
        }
      }
      Divider()
      HStack(spacing: 25) {
        Fact(m.t("退格", "Backspace"), percent(v.count(51), v.presses))
        Fact(m.t("空格", "Space"), percent(v.count(49), v.presses))
        Fact(m.t("重复次数", "Repeats"), number(v.repeats))
        Fact(m.t("输入时间", "Typing"), duration(v.typing))
      }
    }
    HStack(alignment: .top, spacing: 16) {
      Panel(m.t("常用按键", "Most used")) { Ranking(m: v, board: m.board, p: p, limit: 10) }
      Panel(m.t("低频按键", "Least used")) {
        Ranking(m: v, board: m.board, p: p, least: true, limit: 10)
      }
    }
    Panel(m.t("未使用", "Unused"), note: number(never.count)) {
      Text(never.isEmpty ? "—" : never.joined(separator: "   ")).foregroundStyle(.secondary)
        .lineSpacing(7).textSelection(.enabled)
    }
    let extra = v.ranking.filter { code in !m.board.keys.contains { $0.code == code } }
    if !extra.isEmpty {
      Panel(m.t("布局外按键", "Other key codes")) {
        ForEach(extra, id: \.self) { code in Fact(m.board.label(code), number(v.count(code))) }
      }
    }
  }
}

struct MousePage: View {
  @ObservedObject var m: Model
  var body: some View {
    let v = m.view.total
    let side = v.buttons.filter { $0.key > 2 }.values.reduce(0, +)
    Panel {
      HStack(spacing: 30) {
        ZStack {
          RoundedRectangle(cornerRadius: 61).fill(m.prefs.tint.opacity(0.075))
          RoundedRectangle(cornerRadius: 61).stroke(m.prefs.tint.opacity(0.45), lineWidth: 1.5)
          HStack {
            Text(percent(v.buttons[0] ?? 0, v.clicks))
            Spacer()
            Text(percent(v.buttons[1] ?? 0, v.clicks))
          }.font(.caption.bold()).padding(.horizontal, 12).offset(y: -48)
          Capsule().fill(m.prefs.tint).frame(width: 8, height: 32).offset(y: -42)
          Image(systemName: "cursorarrow").font(.title2).foregroundStyle(.secondary).offset(y: 34)
        }.frame(width: 136, height: 190).padding(12)
        VStack(alignment: .leading, spacing: 19) {
          Stat(name: m.t("点击总数", "Total clicks"), value: number(v.clicks), icon: "computermouse")
          Divider()
          HStack {
            Stat(
              name: m.t("左键", "Left"), value: number(v.buttons[0] ?? 0), icon: "l.square",
              compact: true)
            Stat(
              name: m.t("右键", "Right"), value: number(v.buttons[1] ?? 0), icon: "r.square",
              compact: true)
            Stat(
              name: m.t("中键", "Middle"), value: number(v.buttons[2] ?? 0), icon: "m.square",
              compact: true)
            Stat(name: m.t("侧键", "Side"), value: number(side), icon: "s.square", compact: true)
          }
          HStack {
            Stat(
              name: m.t("双击", "Double click"), value: number(v.doubles), icon: "hand.tap",
              compact: true)
            Stat(name: m.t("拖拽", "Drags"), value: number(v.drags), icon: "move.3d", compact: true)
            Stat(
              name: m.t("活跃时间", "Active"), value: duration(v.mouse), icon: "clock", compact: true)
          }
        }
      }
    }
    HStack(alignment: .top, spacing: 16) {
      Panel(m.t("滚动量", "Scroll amount"), note: "pt") {
        Fact(m.t("向上", "Up"), number(Int(v.up)))
        Fact(m.t("向下", "Down"), number(Int(v.down)))
        Fact(m.t("水平", "Horizontal"), number(Int(v.horizontal)))
      }
      Panel(m.t("指针距离", "Pointer distance")) {
        Fact(m.t("屏幕增量估算", "Estimated screen movement"), number(Int(v.distance)) + " pt")
        Toggle(m.t("估算桌面移动距离", "Estimate physical travel"), isOn: $m.prefs.calibrated)
        if m.prefs.calibrated {
          TextField(m.t("每厘米点数", "Points per cm"), value: $m.prefs.pointsPerCM, format: .number)
          Text(String(format: "≈ %.2f m", v.distance / max(1, m.prefs.pointsPerCM) / 100))
        }
        Text(
          m.t(
            "用直尺移动鼠标 10 cm，将点数增量除以 10 填入。加速和速度会影响估算，指针距离不等于实际移动距离。",
            "Move the mouse 10 cm and divide the added points by ten. Acceleration affects calibration. Screen deltas only approximate physical travel."
          )
        )
        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      }
    }
    Panel(m.t("每小时点击", "Clicks by hour")) { HourChart(values: m.view.hourlyClicks, tint: .teal) }
  }
}

struct ShortcutsPage: View {
  @ObservedObject var m: Model
  @ViewState private var key = 8
  @ViewState private var mods = 1
  var body: some View {
    let list = Set(m.prefs.allowed).union(m.view.total.shortcuts.keys).sorted {
      let a = m.view.total.shortcuts[$0] ?? 0
      let b = m.view.total.shortcuts[$1] ?? 0
      return a == b ? $0 < $1 : a > b
    }
    Panel {
      Toggle(m.t("统计指定快捷键", "Count selected shortcuts"), isOn: $m.prefs.shortcuts).toggleStyle(
        .switch)
      Text(
        m.t(
          "仅统计下方启用的组合。必须包含 ⌘、⌃ 或 ⌥，不保存普通组合和按键顺序。",
          "Only enabled combinations count. Require ⌘, ⌃ or ⌥. No plain sequences are stored.")
      )
      .foregroundStyle(.secondary)
      HStack {
        ForEach([1, 2, 4, 8], id: \.self) { bit in
          Toggle(
            [1: "⌘", 2: "⌃", 4: "⌥", 8: "⇧"][bit]!,
            isOn: Binding(
              get: { mods & bit != 0 },
              set: { on in
                if on { mods |= bit } else { mods &= ~bit }
              })
          ).toggleStyle(.button)
        }
        Picker("", selection: $key) {
          ForEach(m.board.keys.filter { Chord.allowed(Chord.id($0.code, 1)) }) { cap in
            Text(cap.label).tag(cap.code)
          }
        }.labelsHidden().frame(width: 110)
        let id = Chord.id(key, mods)
        Button(m.t("添加", "Add"), systemImage: "plus") { m.prefs.allowed.append(id) }
          .disabled(!Chord.allowed(id) || m.prefs.allowed.contains(id))
      }
    }
    Panel(m.t("快捷键排行", "Shortcut usage")) {
      ForEach(list, id: \.self) { id in
        HStack {
          Text(m.board.chord(id)).font(.system(size: 15, weight: .medium)).frame(
            width: 108, alignment: .leading)
          ProgressView(
            value: Double(m.view.total.shortcuts[id] ?? 0),
            total: Double(max(1, m.view.total.shortcuts.values.max() ?? 0))
          )
          .tint(m.prefs.tint)
          Text(number(m.view.total.shortcuts[id] ?? 0)).monospacedDigit().frame(
            width: 85, alignment: .trailing)
          Toggle(
            "",
            isOn: Binding(
              get: { m.prefs.allowed.contains(id) },
              set: { on in
                if on { m.prefs.allowed.append(id) } else { m.prefs.allowed.removeAll { $0 == id } }
              })
          ).labelsHidden().toggleStyle(.switch).controlSize(.small)
        }
      }
    }
  }
}

struct CalendarGrid: View {
  let annual: Summary
  let year: Int
  let p: Preferences
  var choose: ((Int) -> Void)?
  @Environment(\.colorScheme) private var scheme
  @ViewState private var selected: Int?
  var body: some View {
    let span = Civil.year(year)
    let data = annual.daily
    let start = Civil.date(span.lowerBound)!
    let calendar = Civil.calendar
    let offset = (calendar.component(.weekday, from: start) + 5) % 7
    let count = Civil.days(span)
    let columns = (offset + count + 6) / 7
    let scale = HeatScale(data.values.map(\.presses), log: false)
    VStack(alignment: .leading, spacing: 9) {
      HStack(spacing: 0) {
        ForEach(1...12, id: \.self) { mon in
          Text(
            p.en
              ? [
                "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
              ][mon - 1] : "\(mon) 月"
          )
          .font(.caption).foregroundStyle(.secondary).frame(
            maxWidth: .infinity, alignment: .leading)
        }
      }
      Canvas { ctx, size in
        let w = size.width / Double(columns)
        let h = size.height / 7
        for index in 0..<count {
          let n = index + offset
          let date = calendar.date(byAdding: .day, value: index, to: start)!
          let value = data[Civil.day(date)]?.presses ?? 0
          let rect = CGRect(
            x: Double(n / 7) * w, y: Double(n % 7) * h, width: w - 2.5, height: h - 2.5)
          ctx.fill(
            Path(roundedRect: rect, cornerRadius: 2.5),
            with: .color(p.heat(scale.level(value), dark: scheme == .dark)))
        }
      }.aspectRatio(Double(columns) / 7, contentMode: .fit)
        .overlay {
          GeometryReader { geo in
            Color.clear.contentShape(Rectangle())
              .onContinuousHover { phase in
                if case .active(let pt) = phase, geo.size.width > 0, geo.size.height > 0 {
                  let i =
                    Int(pt.x * Double(columns) / geo.size.width) * 7
                    + Int(pt.y * 7 / geo.size.height) - offset
                  selected = (0..<count).contains(i) ? Civil.move(span.lowerBound, i) : nil
                } else {
                  selected = nil
                }
              }
              .onTapGesture { if let selected { choose?(selected) } }
          }
        }
      HStack {
        if let selected {
          Text(dayString(selected) + "  ·  " + number(data[selected]?.presses ?? 0))
        } else {
          Text(p.t("按键次数", "Keystrokes") + "  ·  \(year)")
        }
        Spacer()
        ScaleStrip(p: p)
      }.font(.caption).foregroundStyle(.secondary)
    }
  }
}

struct HistoryPage: View {
  @ObservedObject var m: Model
  var body: some View {
    Panel(m.t("每日趋势", "Daily trends")) {
      HStack(spacing: 16) {
        Label(m.t("按键", "Keys"), systemImage: "circle.fill").foregroundStyle(m.prefs.tint)
        Label(m.t("点击", "Clicks"), systemImage: "circle.fill").foregroundStyle(.teal)
        Spacer()
        if m.period != .all && m.period != .live {
          let keys = m.view.total.presses - m.previous.presses
          let clicks = m.view.total.clicks - m.previous.clicks
          Text(
            m.t("较上一等长时段", "vs. preceding period") + "  "
              + String(format: "%+ld  /  %+ld", keys, clicks)
          )
          .monospacedDigit().foregroundStyle(.secondary)
        }
      }.font(.callout)
      Trend(summary: m.view, p: m.prefs, range: m.range)
    }
    HStack(alignment: .top, spacing: 16) {
      Panel(m.t("每小时活跃秒数", "Active seconds by hour")) {
        HourChart(values: m.view.hourlyActive, tint: m.prefs.tint)
      }
      Panel(m.t("星期分布", "Keys by weekday")) {
        let labels =
          m.prefs.en
          ? ["M", "Tu", "W", "Th", "F", "Sa", "Su"] : ["一", "二", "三", "四", "五", "六", "日"]
        Chart(0..<7, id: \.self) { i in
          BarMark(x: .value("Day", labels[i]), y: .value("Keys", m.view.weekdays[i]))
            .foregroundStyle(m.prefs.tint.opacity(0.78)).cornerRadius(4)
        }.frame(height: 142)
      }
    }
    Panel {
      HStack {
        Text(m.t("年度活跃日历", "Year calendar")).font(.headline)
        Spacer()
        YearPicker(m: m)
      }
      CalendarGrid(annual: m.annual, year: m.year, p: m.prefs, choose: m.show)
    }
  }
}
struct YearPicker: View {
  @ObservedObject var m: Model
  var body: some View {
    Picker("", selection: $m.year) {
      ForEach((min(2000, m.year)...max(m.year, Civil.day(Date()) / 10000)).reversed(), id: \.self) {
        y in
        Text(String(y)).tag(y)
      }
    }.labelsHidden().frame(width: 94)
  }
}
