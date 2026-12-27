import SwiftUI

struct MainView: View {
  @ObservedObject var m: Model
  var body: some View {
    NavigationSplitView {
      VStack(alignment: .leading, spacing: 0) {
        HStack(spacing: 10) {
          Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 40, height: 40)
          VStack(alignment: .leading, spacing: 2) {
            Text("KeyTrace").font(.system(size: 17, weight: .semibold, design: .rounded))
            Text(m.t("键迹", "Input statistics")).font(.callout).foregroundStyle(.secondary)
          }
        }.padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 22)
        ScrollView {
          VStack(spacing: 4) {
            ForEach(Page.allCases) { page in
              let selected = m.page == page
              Button {
                m.page = page
              } label: {
                HStack(spacing: 10) {
                  Image(systemName: page.icon).frame(width: 19).foregroundStyle(Color.accentColor)
                  Text(page.name(m.prefs)).fontWeight(selected ? .semibold : .regular)
                  Spacer()
                }.padding(.horizontal, 11).frame(height: 36)
                  .background(
                    Color.accentColor.opacity(selected ? 0.135 : 0),
                    in: RoundedRectangle(cornerRadius: 9)
                  )
                  .contentShape(Rectangle())
              }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
            }
          }.padding(.horizontal, 12)
        }
        Divider().padding(.horizontal, 13)
        HStack {
          Circle().fill(m.running && !m.secure ? .green : .secondary).frame(width: 7, height: 7)
          Text(m.status).font(.callout).foregroundStyle(.secondary)
          Spacer()
          Button {
            if m.running { m.pause() } else { m.resume() }
          } label: {
            Image(systemName: m.running ? "pause.circle" : "play.circle").font(.title3)
          }.buttonStyle(.borderless).help(m.running ? m.t("暂停", "Pause") : m.t("恢复", "Resume"))
        }.padding(18)
      }.navigationSplitViewColumnWidth(min: 174, ideal: 194, max: 235)
    } detail: {
      VStack(alignment: .leading, spacing: 0) {
        HStack(spacing: 10) {
          Text(m.page.name(m.prefs)).font(.system(size: 25, weight: .bold))
          Spacer()
          if m.page != .settings && m.page != .devices && !m.devices.isEmpty {
            Picker("", selection: $m.device) {
              ForEach(["all"] + m.devices, id: \.self) { id in Text(sourceName(id, m.prefs)).tag(id)
              }
            }.labelsHidden().fixedSize()
          }
          if m.page == .year {
            YearPicker(m: m)
            Menu(m.t("导出", "Export")) {
              Button("PNG") { m.exportYear(pdf: false) }
              Button("PDF") { m.exportYear(pdf: true) }
            }.fixedSize()
          } else if m.page != .devices && m.page != .settings {
            Picker("", selection: $m.period) {
              ForEach(Period.allCases, id: \.self) { period in
                Text(m.prefs.period(period)).tag(period)
              }
            }.labelsHidden().frame(width: 136)
          }
        }.padding(.horizontal, 26).padding(.top, 19).padding(.bottom, 16)
        if m.period == .custom && ![Page.year, .settings, .devices].contains(m.page) {
          HStack {
            Spacer()
            DatePicker(m.t("从", "From"), selection: $m.from, displayedComponents: .date)
            DatePicker(m.t("到", "To"), selection: $m.to, displayedComponents: .date)
          }.padding(.horizontal, 26).padding(.bottom, 14)
        }
        ScrollView {
          VStack(alignment: .leading, spacing: 18) {
            if !m.running && !m.welcome && m.page == .overview {
              HStack(spacing: 10) {
                Image(systemName: "hand.raised").foregroundStyle(Color.accentColor)
                Text(m.t("统计已停止，当前没有采集输入。", "Monitoring is off. No input is being collected."))
                Spacer()
                Button(m.t("开始统计", "Start monitoring")) { m.resume() }.buttonStyle(
                  .borderedProminent)
              }.padding(13).background(
                Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
            }
            switch m.page {
            case .overview: Overview(m: m)
            case .keyboard: KeyboardPage(m: m)
            case .mouse: MousePage(m: m)
            case .shortcuts: ShortcutsPage(m: m)
            case .history: HistoryPage(m: m)
            case .devices: DevicePage(m: m)
            case .year: m.report
            case .settings: SettingsPage(m: m)
            }
          }.padding(.horizontal, 25).padding(.top, 5).padding(.bottom, 26)
        }.id(m.page)
      }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
    }
    .frame(minWidth: 960, minHeight: 680)
    .environment(\.locale, Locale(identifier: m.prefs.en ? "en_US" : "zh_CN"))
    .sheet(isPresented: $m.welcome) { Welcome(m: m) }
    .alert(
      m.t("键迹", "KeyTrace"),
      isPresented: Binding(get: { m.message != nil }, set: { if !$0 { m.message = nil } })
    ) {
      Button(m.t("好", "OK")) { m.message = nil }
    } message: {
      Text(m.message ?? "")
    }
  }
}
struct Welcome: View {
  @ObservedObject var m: Model
  var body: some View {
    VStack(alignment: .leading, spacing: 19) {
      HStack {
        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 64, height: 64)
        Text(m.t("欢迎使用键迹", "Welcome to KeyTrace")).font(.title.bold())
        Spacer()
        Button(m.prefs.en ? "中文" : "English") { m.prefs.en.toggle() }.buttonStyle(.link)
      }
      Label(m.t("由你决定何时开始", "You choose when to start"), systemImage: "hand.raised").font(.headline)
      Text(
        m.t(
          "启用后，键迹将请求 macOS「输入监控」权限，在后台统计各键次数、按住总时长、点击、滚动和指针距离。可以随时从菜单栏暂停。",
          "Enabling asks for macOS Input Monitoring to count key presses, total hold durations, clicks, scrolling and pointer distance in the background. Pause from the menu bar at any time."
        ))
      Label(m.t("数据只保存在这台 Mac", "Only on this Mac"), systemImage: "lock.shield").font(.headline)
      Text(
        m.t(
          "仅在应用支持目录的 SQLite 中保存小时汇总，不保存文本、输入顺序、逐次时间、坐标或轨迹。快捷键和设备识别默认关闭。安全输入期间暂停。",
          "Only hourly totals are saved in Application Support using SQLite. No text, order, per-event timestamps, coordinates or paths are saved. Shortcuts and device attribution are off by default. Secure Input suspends collection."
        ))
      Text(
        m.t(
          "未启用系统安全输入的密码框可能计入按键频次。共享屏幕、输入敏感信息或分享统计前，请留意这一点。",
          "Fields without Secure Input can contribute key counts. Pause for sensitive work and review aggregates before sharing."
        )
      )
      .foregroundStyle(.secondary).font(.callout)
      HStack {
        Button(m.t("暂不启用", "Not now")) { m.welcome = false }
        Spacer()
        Button(m.t("同意并启用输入监控", "Allow and enable monitoring")) { m.consent() }
          .buttonStyle(.borderedProminent)
      }
    }.fixedSize(horizontal: false, vertical: true).padding(28).frame(width: 485)
  }
}

struct StatusPanel: View {
  @ObservedObject var m: Model
  var body: some View {
    let v = m.today.total
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Text(m.t("键迹", "KeyTrace")).font(.title3.bold())
        Text(m.t("今日", "Today")).foregroundStyle(.secondary)
        Spacer()
        Circle().fill(m.running && !m.secure ? Color.green : .secondary).frame(width: 7, height: 7)
        Text(m.status).font(.callout).foregroundStyle(.secondary)
      }
      HStack {
        Stat(name: m.t("按键", "Keys"), value: number(v.presses), icon: "keyboard", compact: true)
        Stat(
          name: m.t("点击", "Clicks"), value: number(v.clicks), icon: "computermouse", tint: .teal,
          compact: true)
      }
      HStack {
        Stat(
          name: m.t("实时 KPM", "Live KPM"), value: number(m.globalRate), icon: "waveform.path.ecg",
          tint: .indigo, compact: true)
        Stat(
          name: m.t("活跃时间", "Active time"), value: duration(v.active), icon: "clock", tint: .orange,
          compact: true)
      }
      HourChart(values: m.today.hours, tint: m.prefs.tint, mini: true)
      KeyMap(
        board: m.boards.first { $0.id == m.prefs.board } ?? m.boards[0], data: v, p: m.prefs,
        miniature: true)
      Divider()
      HStack(spacing: 12) {
        Button(m.t("打开主窗口", "Open")) { m.openWindow(.overview) }
        Button(m.running ? m.t("暂停", "Pause") : m.t("恢复", "Resume")) {
          if m.running {
            m.pause()
          } else if !m.authorized || !m.prefs.accepted {
            m.openWindow(.settings)
            m.welcome = true
          } else {
            m.resume()
          }
        }
        Spacer()
        Button {
          m.openWindow(.settings)
        } label: {
          Image(systemName: "gearshape")
        }.help(m.t("设置", "Settings"))
        Button {
          NSApp.terminate(nil)
        } label: {
          Image(systemName: "power")
        }.help(m.t("退出", "Quit"))
      }.buttonStyle(.borderless)
    }.padding(19).frame(width: 336)
      .environment(\.locale, Locale(identifier: m.prefs.en ? "en_US" : "zh_CN"))
  }
}
