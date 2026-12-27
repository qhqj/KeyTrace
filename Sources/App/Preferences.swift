import Foundation

enum Page: Int, CaseIterable, Identifiable {
  case overview, keyboard, mouse, shortcuts, history, devices, year, settings
  var id: Int { rawValue }
  var icon: String {
    [
      "square.grid.2x2", "keyboard", "computermouse", "command", "chart.xyaxis.line",
      "desktopcomputer", "calendar", "gearshape",
    ][rawValue]
  }
  func name(_ p: Preferences) -> String {
    p.en
      ? [
        "Overview", "Keyboard", "Mouse", "Shortcuts", "Trends", "Devices", "Year in review",
        "Settings",
      ][rawValue] : ["概览", "键盘", "鼠标", "快捷键", "历史趋势", "设备管理", "年度报告", "设置"][rawValue]
  }
}

struct Preferences: Codable, Equatable {
  var en = false, dock = false, accepted = false, enabled = false
  var mouse = true, repeats = false, shortcuts = false, physical = false
  var windows = false, logarithmic = true
  // Optional for decoding preferences from 1.0.0.
  var capStyle: Int?
  var legends: Int {
    get { capStyle ?? 1 }
    set { capStyle = newValue }
  }
  var palette = 0, legend = 1, appearance = 0, menu = 0
  var red = 0.23, green = 0.45, blue = 0.74
  var showPresses = true, showClicks = true, showKPM = false
  var interval = 60, retention = 0, idle = 15
  var board = "air01"
  var bindings: [String: String] = [:]
  var allowed = Chord.defaults
  var calibrated = false, pointsPerCM = 120.0
  var rules: Rules {
    Rules(
      repeats: repeats, mouse: mouse,
      shortcuts: shortcuts ? Set(allowed.filter(Chord.allowed)) : [], idle: idle)
  }
  func t(_ zh: String, _ english: String) -> String { en ? english : zh }
  func period(_ period: Period) -> String {
    en
      ? [
        "Live session", "Today", "Yesterday", "Last 7 days", "Last 30 days", "This week",
        "This month", "This year", "All time", "Custom",
      ][period.rawValue]
      : ["实时会话", "今日", "昨日", "最近 7 天", "最近 30 天", "本周", "本月", "本年", "全部时间", "自定义"][period.rawValue]
  }
}

func number(_ v: Int) -> String { v.formatted(.number.grouping(.automatic)) }
func percent(_ n: Int, _ total: Int) -> String {
  total == 0 ? "0%" : String(format: "%.1f%%", Double(n) * 100 / Double(total))
}
func duration(_ sec: Int) -> String {
  if sec < 60 { return "\(sec) s" }
  if sec < 3600 { return "\(sec/60) m \(sec%60) s" }
  return "\(sec/3600) h \(sec/60%60) m"
}
func dayString(_ day: Int) -> String {
  String(format: "%04d-%02d-%02d", day / 10000, day / 100 % 100, day % 100)
}
extension Metrics {
  var ranking: [Int] {
    keys.keys.filter { keys[$0]!.count > 0 }.sorted {
      keys[$0]!.count == keys[$1]!.count ? $0 < $1 : keys[$0]!.count > keys[$1]!.count
    }
  }
  func count(_ code: Int) -> Int { keys[code]?.count ?? 0 }
}
