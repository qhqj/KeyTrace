# KeyTrace · 键迹

[简体中文](README.zh-CN.md) · [**Windows version**](https://github.com/qhqj/KeyTraceWin) · [Download v1.0.1](https://github.com/qhqj/KeyTrace/releases/tag/v1.0.1) · [Privacy](PRIVACY.md) · [Tests and measurements](docs/TESTING.md)

KeyTrace is an offline macOS menu-bar app for exploring how you use your keyboard and mouse. Pick a date, inspect an individual key, compare weeks, or export a year in review. All computation runs on your Mac. No accounts, telemetry or runtime downloads.

![English overview, dark appearance, AKKO Air 01](docs/images/overview-en.png)

The screenshots are native application views with generated statistics. The release starts empty. Simplified Chinese is the default. To change it, open **设置 → 通用 → 语言 → English**.

Choose **Keys** in Overview to hide legends, show standard labels or include shifted symbols and Mac function icons. Counts and percentages have separate controls. Hourly charts keep the full day visible and annotate a [single active hour](docs/images/sparse.png).

Closing the last window or status panel releases the interface process. A small resident process manages authorization, counting and commits. See the [memory and CPU measurements](docs/TESTING.md).

## Install

1. On macOS 14 or later, download the universal disk image and SHA256SUMS from [Releases](https://github.com/qhqj/KeyTrace/releases). In the download directory, run `shasum -a 256 -c SHA256SUMS` if you want to verify the bytes.
2. Mount the image and copy KeyTrace.app into Applications or your user Applications folder. Eject the image before opening the app.
3. This build has a local ad hoc signature. It has no Developer ID signature or Apple notarization. Gatekeeper may refuse a downloaded copy. Building from the reviewed source is supported. Keep system security protections enabled.
4. Read the first-run explanation. To start, choose the enable button and grant **System Settings → Privacy & Security → Input Monitoring**. Reopen the app if macOS asks, then select Enable or Resume. No Accessibility or administrator access is requested. Rebuilt applications may need a fresh grant.

The status item remains available after the main window closes. Use its panel to pause, resume, show the window, open settings or quit. While paused, KeyTrace closes both input sources. The Dock icon and login launch are optional.

## Explore

| Area | What to try |
| --- | --- |
| Overview | Switch from Today to a custom day. Hover a key for totals and hold time, then click it for history. Export a 3× PNG. |
| Keyboard | Compare frequent, infrequent and unused keys, backspace and space ratios, active typing speed, longest runs and estimated fingers. Edit a key and save a new layout. |
| Mouse | Compare left, right, middle and side buttons, double clicks, drags, directional scroll amounts, active time and pointer deltas. Calibrate points per centimetre for an approximate conversion. |
| Shortcuts | Opt in to exact predefined or explicitly selected combinations. Auto-repeats have a separate optional counter. |
| Trends | Review daily key and click series, a previous equal-length interval, 24 hours, weekdays and a selectable calendar. |
| Devices | Use the combined view by default. Enable optional HID grouping for identifiable held keys and buttons. Assign a different layout per group. |
| Year in review | See annual totals, top ten keys, top shortcut, busiest typing day, peak hour, longest streak, hand estimates and the heatmap. Export a long PNG or single-page PDF. |
| Settings | Choose theme, language, menu text, startup, appearance, heat scale, palette, idle threshold, saving and retention. Back up before restoring or deleting records. |

![Activity and comparisons](docs/images/trends.png)

<details>
<summary>Menu and report</summary>

<img src="docs/images/menu.png" alt="Native status panel" width="336">

![Annual report with synthetic values](docs/images/year.png)
</details>

The twelve [JSON layouts](docs/LAYOUTS.md) cover AKKO Air 01, Magic Keyboard, MacBook, 60%, 65%, compact 75%, TKL, 96%, ANSI 104 and 108, Apple ISO and JIS. Windows legends, fingering, positions, sizes and codes can be customized. The cool blue scale clips unusually frequent keys at the 95th percentile. Both linear and logarithmic scales preserve the actual counts.

## Data and privacy

The [passive Quartz tap](https://developer.apple.com/documentation/coregraphics/cgeventtapoptions/listenonly) is the sole count source. Optional HID state can annotate an event with a device group. This avoids adding a second stream of keystrokes. Secure Input suspends processing when detected. Fields without system protection can still contribute frequencies. Pause before sensitive work.

The app never reads typed text, clipboard data, titles or pointer coordinates. It retains no ordered input, individual event timestamps or raw events. A 60-second rolling counter stays in memory. Local SQLite data under `~/Library/Application Support/KeyTrace/` consists of hourly aggregates. Sparse counts can reveal habits. The database and exports are unencrypted. See [PRIVACY.md](PRIVACY.md) for boundaries and deletion.

Export JSON or create a statistics backup to restore all device groups. Restore validates first, pauses capture and replaces the statistics transactionally. CSV uses one metric per row. Export layouts separately. Deletion applies across devices. The all-device rows already include attributed events. Never sum them with device groups.

## Build

Use a recent macOS Swift toolchain and SDK. SwiftUI, AppKit, Swift Charts, CoreGraphics, IOKit, Carbon, ServiceManagement and SQLite are system frameworks. No package manager, third-party runtime or network connection is required.

```sh
Scripts/test.sh
Scripts/privacy-check.sh
Scripts/build.sh        # Universal app in dist/
Scripts/package.sh      # Rebuild, create and verify DMG and SHA256SUMS
```

The packaging script uses Python 3 for the system mount result. The native-only fast build is `Scripts/build.sh native`. For Xcode, open KeyTrace.xcodeproj or run the following from the root with full Xcode selected for that shell.

```sh
xcodebuild -project KeyTrace.xcodeproj -scheme KeyTrace -configuration Release \
  -derivedDataPath "$PWD/.local/DerivedData" CODE_SIGNING_ALLOWED=NO build
```

The CLI and Xcode share application sources. The standalone synthetic suite runs separately through Scripts/test.sh. See [CONTRIBUTING.md](CONTRIBUTING.md).

## Check the Air 01

Run `Scripts/check-air01.sh` from the source tree. It builds and opens a separate local diagnostic. Select Mac mode, click 开始核对 and press and release each highlighted key once. The foreground exercise checks 20 navigation, modifier and editing keys. Pause the main app first to exclude them from personal totals. See the [layout notes](docs/LAYOUTS.md).

## Limitations

- Counts follow the key codes delivered by macOS. Hardware-only Fn layers, Touch ID, power, some media controls and firmware shortcuts may never arrive. Caps Lock uses state changes. Remappers can change codes or create synthetic events. The default combined mode is recommended with Karabiner-Elements.
- Device labels depend on the observed HID switch being held at event delivery. A missing or ambiguous match goes to the combined view. Identical model/transport groups are pooled. Simultaneous identical keys can collapse. Trackpads and ordinary motion/scroll are generally combined. Physical devices and an Intel runtime require additional hardware verification.
- Pointer length uses the norm of [Quartz motion deltas](https://developer.apple.com/documentation/coregraphics/cgeventfield/mouseeventdeltax), expressed as approximate logical points. Acceleration, coalescing and display boundaries affect the estimate. Physical distance is a user calibration only. Hand and finger estimates depend on the selected layout.
- Today uses local civil time. The live session starts with this process. Per-hour data keeps the original date during travel and combines repeated daylight-saving hours. Active time and run lengths are estimates. An interrupted hold may lack a release duration. A crash can lose the unsaved interval.
- No Developer ID or notarization. The [test record](docs/TESTING.md) distinguishes synthetic coverage, measured performance and outstanding checks.

## License

[MIT](LICENSE). The app icon is original, generated by Scripts/Icon.swift. Product names identify compatible layouts. No vendor images or fonts are redistributed.
