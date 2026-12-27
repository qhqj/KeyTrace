import SwiftUI
import UniformTypeIdentifiers

struct DevicePage: View {
  @ObservedObject var m: Model
  var body: some View {
    Panel(m.t("设备来源", "Device identification")) {
      Toggle(m.t("辅助识别物理设备", "Identify physical devices when possible"), isOn: $m.prefs.physical)
        .toggleStyle(.switch)
      Text(
        m.t(
          "开启后，使用只读 HID 接口核对当前按住的键和鼠标按钮。系统事件只计一次。完全相同的型号和连接方式合并显示，不能确认的来源只进入合并统计。移动和滚动通常无法分设备。使用键位映射软件时建议关闭。",
          "Uses read-only HID state to identify held keys and buttons. Each system event counts once. Identical models on the same transport share a group. Unclear sources, pointer movement and scrolling usually appear only in All devices. Keep this off with remappers."
        )
      )
      .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
    Panel(m.t("统计来源与布局", "Sources and layouts")) {
      ForEach(["all"] + m.devices, id: \.self) { id in
        HStack {
          Image(
            systemName: id == "all"
              ? "square.stack" : id.hasSuffix("0001") ? "keyboard" : "computermouse"
          )
          .foregroundStyle(.secondary)
          Text(sourceName(id, m.prefs))
          Spacer()
          Picker(
            "",
            selection: Binding(
              get: { m.prefs.bindings[id] ?? m.prefs.board },
              set: { selected in
                if id == "all" { m.prefs.board = selected } else { m.prefs.bindings[id] = selected }
              })
          ) {
            ForEach(m.boards) { b in Text(b.name).tag(b.id) }
          }.labelsHidden().frame(width: 195)
          Button(m.device == id ? m.t("已选", "Selected") : m.t("查看", "Select")) { m.device = id }
            .disabled(m.device == id)
        }
      }
      if m.devices.isEmpty {
        Text(m.t("确认设备来源后会自动出现。", "Groups appear after an identifiable input.")).font(.caption)
          .foregroundStyle(.secondary)
      }
    }
    LayoutSettings(m: m)
  }
}
func sourceName(_ id: String, _ p: Preferences) -> String {
  guard id != "all", id.count == 18 else { return p.t("全部设备", "All devices") }
  let number = String(id.dropFirst(2).prefix(8))
  let bus = Int(id.dropFirst(10).prefix(4), radix: 16) ?? 0
  let name =
    [1: "USB", 2: "Bluetooth", 3: "BLE", 4: "SPI", 5: "I²C", 6: "AID", 7: "SPU", 8: "BT"][bus]
    ?? "HID"
  return name + " · " + number + (id.hasSuffix("0001") ? " ⌨" : " ◉")
}

struct LayoutSettings: View {
  @ObservedObject var m: Model
  var body: some View {
    Panel(m.t("键盘布局", "Keyboard layout")) {
      HStack {
        LayoutMenu(m: m)
        Spacer()
        Button(m.t("导入布局", "Import layout")) { m.chooseJSON(layout: true) }
        Button(m.t("导出布局", "Export layout")) {
          let encoder = JSONEncoder()
          encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
          if let data = try? encoder.encode(m.board) {
            m.saveFile(data, "KeyTrace-Layout.json", .json)
          }
        }
      }
      Picker(m.t("键帽字符", "Key legends"), selection: $m.prefs.legends) {
        Text(m.t("隐藏", "Hidden")).tag(0)
        Text(m.t("标准", "Standard")).tag(1)
        Text(m.t("双字符和功能符号", "Shift and function symbols")).tag(2)
      }.pickerStyle(.segmented)
      Toggle(m.t("显示 Windows 键帽", "Windows keycaps"), isOn: $m.prefs.windows)
      Text(
        m.t(
          "点击热力图上的键帽可编辑键码、指法、标签、尺寸和位置。",
          "Select a key in the heatmap to edit its code, finger, label, size and position.")
      )
      .font(.callout).foregroundStyle(.secondary)
    }
  }
}
struct SettingsPage: View {
  @ObservedObject var m: Model
  @ViewState private var lower = Date()
  @ViewState private var upper = Date()
  var body: some View {
    Panel(m.t("输入监控", "Input Monitoring"), note: m.status) {
      HStack {
        Button(m.running ? m.t("暂停统计", "Pause") : m.t("启用统计", "Enable monitoring")) {
          if m.running { m.pause() } else { m.resume() }
        }.buttonStyle(.borderedProminent)
        Button(m.t("检查权限", "Check permission")) { m.checkPermission() }
        Button(m.t("系统设置", "System Settings")) { m.permissionSettings() }
        Spacer()
        Button(m.t("隐私说明", "Privacy")) { m.welcome = true }
      }
      Toggle(m.t("统计鼠标和触控板", "Count mouse and trackpad input"), isOn: $m.prefs.mouse)
      Toggle(m.t("单独统计自动重复", "Count auto-repeat separately"), isOn: $m.prefs.repeats)
      Toggle(m.t("启用快捷键白名单", "Enable shortcut allowlist"), isOn: $m.prefs.shortcuts)
      Stepper(
        m.t("空闲判定", "Idle threshold") + "   \(m.prefs.idle) s", value: $m.prefs.idle, in: 3...120)
    }
    Panel(m.t("通用", "General")) {
      Toggle(m.t("登录时启动", "Launch at login"), isOn: Binding(get: { m.login }, set: m.setLogin))
      Toggle(m.t("在程序坞显示图标", "Show Dock icon"), isOn: $m.prefs.dock)
      HStack {
        Picker(m.t("语言", "Language"), selection: $m.prefs.en) {
          Text("简体中文").tag(false)
          Text("English").tag(true)
        }
        Picker(m.t("外观", "Appearance"), selection: $m.prefs.appearance) {
          Text(m.t("系统", "System")).tag(0)
          Text(m.t("浅色", "Light")).tag(1)
          Text(m.t("深色", "Dark")).tag(2)
        }
      }
      Picker(m.t("菜单栏", "Menu bar"), selection: $m.prefs.menu) {
        Text(m.t("仅图标", "Icon only")).tag(0)
        Text(m.t("今日按键", "Today's keys")).tag(1)
        Text(m.t("实时 KPM", "Live KPM")).tag(2)
        Text(m.t("今日点击", "Today's clicks")).tag(3)
        Text(m.t("自定义组合", "Custom")).tag(4)
      }
      if m.prefs.menu == 4 {
        HStack {
          Toggle(m.t("按键", "Keys"), isOn: $m.prefs.showPresses)
          Toggle("KPM", isOn: $m.prefs.showKPM)
          Toggle(m.t("点击", "Clicks"), isOn: $m.prefs.showClicks)
        }
      }
    }
    Panel(m.t("热力图", "Heatmap")) {
      HStack {
        Picker(m.t("配色", "Color"), selection: $m.prefs.palette) {
          Text(m.t("雾蓝", "Mist blue")).tag(0)
          Text(m.t("松绿", "Pine")).tag(1)
          Text(m.t("鸢尾", "Iris")).tag(2)
          Text(m.t("陶土", "Clay")).tag(3)
          Text(m.t("自定义", "Custom")).tag(4)
        }
        if m.prefs.palette == 4 {
          ColorPicker(
            "",
            selection: Binding(
              get: { m.prefs.tint },
              set: { color in
                if let rgb = NSColor(color).usingColorSpace(.sRGB) {
                  m.prefs.red = rgb.redComponent
                  m.prefs.green = rgb.greenComponent
                  m.prefs.blue = rgb.blueComponent
                }
              }), supportsOpacity: false
          ).labelsHidden()
        }
        ScaleStrip(p: m.prefs)
      }
      Picker(m.t("色阶映射", "Scale"), selection: $m.prefs.logarithmic) {
        Text(m.t("对数", "Logarithmic")).tag(true)
        Text(m.t("线性", "Linear")).tag(false)
      }.pickerStyle(.segmented)
    }
    LayoutSettings(m: m)
    Panel(m.t("本地统计数据", "Local statistics")) {
      HStack {
        Picker(m.t("自动保存", "Save every"), selection: $m.prefs.interval) {
          ForEach([15, 30, 60, 120, 300], id: \.self) { s in Text("\(s) s").tag(s) }
        }
        Picker(
          m.t("保留期限", "Retain"),
          selection: Binding(
            get: { m.prefs.retention },
            set: { n in
              if n == 0
                || m.confirm(m.t("立即删除期限外的统计？", "Immediately delete data older than this limit?"))
              {
                m.prefs.retention = n
              }
            })
        ) {
          Text(m.t("永久", "Forever")).tag(0)
          ForEach([7, 30, 90, 180, 365, 730], id: \.self) { n in
            Text("\(n) " + m.t("天", "days")).tag(n)
          }
        }
      }
      HStack {
        Button(m.t("导出 JSON", "Export JSON")) { m.exportData(csv: false) }
        Button(m.t("导出 CSV", "Export CSV")) { m.exportData(csv: true) }
        Button(m.t("备份统计", "Back up")) { m.exportData(csv: false, backup: true) }
        Button(m.t("导入 / 恢复", "Import / Restore")) { m.chooseJSON(layout: false) }
      }
      Text(
        m.t(
          "备份包含所有设备的小时汇总。恢复会替换现有统计并暂停监听。请单独导出自定义布局。",
          "Backups contain hourly totals for all devices. Restore replaces statistics and pauses monitoring. Export custom layouts separately."
        )
      )
      .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      Divider()
      HStack {
        DatePicker(m.t("从", "From"), selection: $lower, displayedComponents: .date).fixedSize()
        DatePicker(m.t("到", "To"), selection: $upper, displayedComponents: .date).fixedSize()
        Spacer()
        Button(m.t("删除区间", "Delete range"), role: .destructive) {
          m.erase(Period.custom.range(from: lower, to: upper))
        }
        Button(m.t("清空全部", "Erase all"), role: .destructive) { m.erase(Civil.all) }.foregroundStyle(
          .red)
      }
    }
    let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    Text("KeyTrace  \(version)   ·   MIT").font(.caption).foregroundStyle(.tertiary)
  }
}
