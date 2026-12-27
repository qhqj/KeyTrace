import SwiftUI

// Refer to the property wrapper explicitly on SDKs that also ship a State macro.
typealias ViewState<Value> = SwiftUI.State<Value>

struct KeyMap: View {
  let board: Board
  let data: Metrics
  let p: Preferences
  var miniature = false
  var pick: ((Cap) -> Void)?
  @Environment(\.colorScheme) private var scheme
  @ViewState private var hovered: Int?
  var body: some View {
    let mapped = board.projected(data)
    let scale = HeatScale(board.keys.map { mapped.count($0.code) }, log: p.logarithmic)
    let total = mapped.presses
    GeometryReader { geo in
      let unit = geo.size.width / board.width
      let gap = miniature ? 1.5 : max(3.5, unit * 0.092)
      ZStack(alignment: .topLeading) {
        ForEach(board.keys) { key in
          let hits = mapped.count(key.code)
          let level = scale.level(hits)
          let color = p.heat(level, dark: scheme == .dark)
          let name = key.legend(p.windows, extended: !miniature && p.legends == 2)
          let size = min(14, unit * 0.29)
          let info = mapped.keys[key.code] ?? Stroke()
          let detail =
            key.isFirmware
            ? p.t("灯光键由键盘固件处理，系统可能收不到事件", "Backlight is handled in firmware and may send no event")
            : name + "  ·  " + number(hits) + "  ·  " + percent(hits, total) + "  ·  "
              + String(format: "%.2f s", Double(info.heldMS) / 1000)
          VStack(spacing: max(0, unit * 0.045)) {
            if p.legends != 0 && (!miniature || unit >= 12) {
              if !miniature, !p.windows, p.legends == 2, let icon = key.alternate {
                HStack(spacing: 2) {
                  Text(name).font(.system(size: size * 0.83, weight: .medium)).lineLimit(1)
                    .minimumScaleFactor(0.55)
                  Image(systemName: icon).font(.system(size: size * 0.72, weight: .medium))
                }
              } else {
                Text(name).font(
                  .system(
                    size: miniature ? min(8, unit * 0.42) : (name.count > 2 ? size * 0.87 : size),
                    weight: .medium)
                )
                .lineLimit(1).minimumScaleFactor(0.5)
              }
            }
            if !miniature && p.legend != 0 && (key.h >= 0.7 || p.legends == 0) {
              let countText = p.legend == 1 ? number(hits) : percent(hits, total)
              Text(key.isFirmware ? "–" : countText)
                .font(
                  .system(
                    size: p.legends == 0 ? size : min(10.5, unit * 0.198), weight: .medium,
                    design: .rounded)
                )
                .lineLimit(1).minimumScaleFactor(0.55).opacity(p.legends == 0 ? 1 : 0.84)
            }
          }
          .foregroundStyle(keyInk(level))
          .padding(.horizontal, miniature ? 0 : 2)
          .frame(width: max(1, key.w * unit - gap), height: max(1, key.h * unit - gap))
          .background(
            color, in: RoundedRectangle(cornerRadius: miniature ? 2 : min(8, unit * 0.15))
          )
          .overlay(
            RoundedRectangle(cornerRadius: miniature ? 2 : min(8, unit * 0.15))
              .strokeBorder(
                hovered == key.code
                  ? Color.accentColor
                  : Color.primary.opacity(hits == 0 ? (scheme == .dark ? 0.24 : 0.21) : 0.075),
                lineWidth: hovered == key.code ? 2 : (hits == 0 ? 1 : 0.6))
          )
          .contentShape(Rectangle()).help(detail)
          .accessibilityLabel(detail)
          .onHover { inside in
            guard pick != nil else { return }
            if inside { hovered = key.code } else if hovered == key.code { hovered = nil }
          }
          .onTapGesture { pick?(key) }
          .position(x: (key.x + key.w / 2) * unit, y: (key.y + key.h / 2) * unit)
        }
      }
    }.aspectRatio(board.width / board.height, contentMode: .fit)
  }
  private func keyInk(_ level: Double) -> Color {
    let (r, g, b) = p.rgb
    let k = level == 0 ? 0 : 0.09 + 0.91 * level
    let luma =
      (r * 0.299 + g * 0.587 + b * 0.114 + (scheme == .dark ? 0.085 : 0)) * k
      + (scheme == .dark ? 0.215 : 1) * (1 - k)
    return luma < 0.57 ? .white : Color(white: 0.11)
  }
}

struct ScaleStrip: View {
  let p: Preferences
  @Environment(\.colorScheme) private var scheme
  var body: some View {
    HStack(spacing: 4) {
      Text(p.t("少", "Low")).padding(.trailing, 2)
      ForEach(0..<6, id: \.self) { i in
        RoundedRectangle(cornerRadius: 3).fill(p.heat(Double(i) / 5, dark: scheme == .dark)).frame(
          width: 14, height: 11)
      }
      Text(p.t("多", "High")).padding(.leading, 2)
    }.font(.caption).foregroundStyle(.secondary)
  }
}

struct LayoutMenu: View {
  @ObservedObject var m: Model
  var body: some View {
    Picker(m.t("布局", "Layout"), selection: Binding(get: { m.board.id }, set: m.selectBoard)) {
      ForEach(m.boards) { board in Text(board.name).tag(board.id) }
    }.labelsHidden().fixedSize()
  }
}

struct KeyboardPanel: View {
  @ObservedObject var m: Model
  @ViewState private var selected: Cap?
  var body: some View {
    Panel {
      HStack(spacing: 12) {
        Text(m.t("按键热力图", "Key heatmap")).font(.headline)
        LayoutMenu(m: m).controlSize(.small)
        Spacer()
        Menu {
          Picker(m.t("键帽字符", "Key legends"), selection: $m.prefs.legends) {
            Text(m.t("隐藏字符", "Hide legends")).tag(0)
            Text(m.t("标准字符", "Standard")).tag(1)
            Text(m.t("双字符与功能符号", "Shift and function symbols")).tag(2)
          }
        } label: {
          Label(
            m.t("键帽", "Keys"), systemImage: m.prefs.legends == 0 ? "rectangle.dashed" : "character")
        }.fixedSize().help(m.t("选择键帽字符", "Choose key legends"))
        Picker("", selection: $m.prefs.legend) {
          Text(m.t("无数值", "None")).tag(0)
          Text(m.t("次数", "Counts")).tag(1)
          Text("%").tag(2)
        }.labelsHidden().pickerStyle(.segmented).frame(width: 150)
        Button {
          m.exportKeyboard()
        } label: {
          Image(systemName: "square.and.arrow.up")
        }
        .help(m.t("导出高清 PNG", "Export high-resolution PNG"))
      }
      KeyMap(board: m.board, data: m.view.total, p: m.prefs, pick: { selected = $0 })
      HStack(spacing: 9) {
        ScaleStrip(p: m.prefs)
        Divider().frame(height: 12)
        Text(m.prefs.logarithmic ? m.t("对数", "Log") : m.t("线性", "Linear")).font(.caption)
          .foregroundStyle(.secondary)
        Spacer()
        Text(m.t("点按键帽查看历史", "Select a key for its history")).font(.caption).foregroundStyle(
          .secondary)
      }
    }.sheet(item: $selected) { key in KeyDetail(m: m, key: key) }
  }
}

struct KeyDetail: View {
  @ObservedObject var m: Model
  let key: Cap
  @Environment(\.dismiss) private var dismiss
  @ViewState private var editing = false
  @ViewState private var draft: Cap
  @ViewState private var invalid = false
  init(m: Model, key: Cap) {
    self.m = m
    self.key = key
    _draft = State(initialValue: key)
  }
  var body: some View {
    let value = m.board.projected(m.view.total).keys[key.code] ?? Stroke()
    VStack(alignment: .leading, spacing: 18) {
      HStack {
        Text(key.text(m.prefs.windows)).font(.largeTitle.bold())
        Text("#\(key.code)   ·   " + m.prefs.period(m.period)).foregroundStyle(.secondary)
        Spacer()
        Button(m.t("完成", "Done")) { dismiss() }.keyboardShortcut(.defaultAction)
      }
      if key.isFirmware || (m.board.id == "air01" && key.code == 63) {
        Label(
          m.t(
            "此键由键盘固件处理。只有系统收到对应键码时才能统计。",
            "Firmware may handle this key without sending an event to macOS."),
          systemImage: "info.circle"
        ).foregroundStyle(.secondary)
      } else if let aliases = key.aliases, !aliases.isEmpty {
        Text(
          m.t(
            "含媒体功能估算，合并设备时也包含其他键盘。",
            "Includes media functions. Merged totals can include other keyboards.")
        ).foregroundStyle(.secondary)
      }
      HStack {
        Stat(
          name: m.t("次数", "Presses"), value: number(value.count), icon: "keyboard", compact: true)
        Stat(
          name: m.t("重复", "Repeats"), value: number(value.repeats), icon: "repeat", compact: true)
        Stat(
          name: m.t("累计按住", "Total hold"),
          value: String(format: "%.2f s", Double(value.heldMS) / 1000), icon: "clock", compact: true
        )
        Stat(
          name: m.t("平均按住", "Mean hold"), value: "\(value.heldMS/max(1,value.releases)) ms",
          icon: "timer", compact: true)
      }
      Text(m.t("每日次数", "Daily presses")).font(.headline)
      Trend(summary: m.board.projected(m.view), p: m.prefs, code: key.code, range: m.range)
      DisclosureGroup(m.t("自定义此键", "Customize this key"), isExpanded: $editing) {
        VStack(alignment: .leading, spacing: 10) {
          HStack {
            TextField(m.t("键帽", "Label"), text: $draft.label)
            TextField(
              "Windows",
              text: Binding(get: { draft.win ?? "" }, set: { draft.win = $0.isEmpty ? nil : $0 }))
            TextField(m.t("键码", "Code"), value: $draft.code, format: .number)
          }
          HStack {
            TextField("X", value: $draft.x, format: .number)
            TextField("Y", value: $draft.y, format: .number)
            TextField("W", value: $draft.w, format: .number)
            TextField("H", value: $draft.h, format: .number)
          }
          HStack {
            Picker(m.t("指法", "Finger"), selection: $draft.finger) {
              ForEach(0..<10, id: \.self) { i in Text(finger(i, m.prefs)).tag(i) }
            }
            Button(m.t("另存为新布局", "Save as a new layout")) {
              var b = m.board
              if let index = b.keys.firstIndex(where: { $0.code == key.code }) {
                if draft.code != key.code {
                  draft.aliases = nil
                  draft.firmware = nil
                  draft.alternate = nil
                }
                b.keys[index] = draft
                b.name = String(b.name.prefix(42)) + " · " + String(m.boards.count + 1)
                do {
                  try m.addBoard(b)
                  dismiss()
                } catch { invalid = true }
              }
            }
          }
          if invalid {
            Text(m.t("请检查键码冲突、标签、尺寸和重叠。", "Check for duplicate codes, invalid labels or overlaps."))
              .foregroundStyle(.red)
          }
        }.padding(.top, 10)
      }
    }.padding(26).frame(width: 580)
  }
}
func finger(_ i: Int, _ p: Preferences) -> String {
  p.en
    ? [
      "L pinky", "L ring", "L middle", "L index", "L thumb", "R thumb", "R index", "R middle",
      "R ring", "R pinky",
    ][i] : ["左小指", "左无名指", "左中指", "左食指", "左拇指", "右拇指", "右食指", "右中指", "右无名指", "右小指"][i]
}
