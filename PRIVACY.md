# KeyTrace privacy

KeyTrace runs on your Mac. It needs no account, server, network access or administrator privileges. There are no analytics, ads, update requests or third-party runtime dependencies. Releases and CI live on GitHub. The application never contacts GitHub.

## Consent and controls

On first launch, read the explanation and choose whether to enable monitoring. The default is off. KeyTrace checks macOS Input Monitoring permission before starting. It opens the system permission page only on request. A grant in System Settings alone does not enable collection on first use. Return to KeyTrace and press Enable if needed. Consent and the last running state are local preferences. A previously enabled installation can resume at launch or wake if the system still authorizes it.

Pause in the menu bar closes the input sources and discards temporary held-key, drag and speed state. Committed totals remain. Sleep and inactive login sessions stop monitoring. A disabled tap or detected revocation stops collection. An OS timeout can restart the same passive tap after another permission check. The system controls delivery. A watchdog also rechecks permission about every two seconds while running.

## What crosses the boundary

* A [passive Quartz event tap](https://developer.apple.com/documentation/coregraphics/cgeventtapoptions/listenonly) receives system events. The adapter reads numeric key codes, modifier and repeat flags, a small allowlist of media codes, button numbers, click count, motion deltas and scroll quantities. It never modifies, synthesizes or forwards input to another process.
* Optional device grouping uses [IOHIDManager input callbacks](https://developer.apple.com/documentation/iokit/1438367-iohidmanagerregisterinputvalueca) for switch state. This is off by default. HID cannot increment any statistic by itself. The group code encodes vendor, product, transport and device class. It can identify a model. No serial numbers, Bluetooth addresses, location identifiers or product strings are retained.
* The adapter checks macOS Secure Input before handling input. While the flag is observed, the app discards events and clears held state. It cannot identify every password field. A program that omits Secure Input may contribute counts even when its field is sensitive. Pause before entering sensitive information. System toggles and delivery are beyond the app's control.
* The adapter neither obtains text nor accesses clipboard contents, application names, window titles or pointer positions. No typed strings, passwords, paths of movement, click locations, event streams, order or per-keypress timestamps are logged or written. OS events remain in their callback only.
* A lock protects in-memory aggregates. Transient state holds codes of depressed switches with elapsed durations, active drag flags, monotonic timing for activity, a shared clock for duration increments, and 60 one-second count buckets per stream. Debug fixtures use generated numbers and unposted events in a separate build.
* Shortcuts are off by default. An exact configured combination with Command, Control or Option increments a numeric identifier. Ordinary sequences are never matched. Switching a category off prevents new counts and leaves historical totals available.

## Local window process

The menu-bar process owns the only capture source. Opening a window or the menu panel launches a temporary instance of the same signed executable. It reads local summaries, shows charts and handles user-requested imports, deletions and exports. Its connection consists of anonymous pipes inherited from the parent. These carry window commands, settings, status, rates and numeric aggregate changes. No raw events or switch state travel between processes. The interface has no input tap. It exits after its final window closes. The status item continues using the same counter.

The optional source-tree Air 01 diagnostic runs separately from the shipped app. Only after Start, it handles 20 specified keys in its own focused window. It does not open HID devices or install a global monitor. It keeps test counts in memory and reports overall progress. It has no access path to the statistics database. An independently running KeyTrace can still count physical tests, so pause it first if desired.

## What remains on disk

The standard user Application Support directory contains a KeyTrace folder. Its SQLite database stores local calendar day, hour, group and numeric totals, including key counts, release counts, accumulated hold milliseconds, optional repeats and shortcuts, mouse activity and hourly peak metrics. Preferences and custom layouts are separate JSON files. The database is local and unencrypted. Anyone with file access can inspect it. Sparse hourly histograms can reveal activity times, keys used and habits, especially for rare combinations. Consider FileVault and a private user account. macOS and backup software may independently make copies.

SQLite uses a transient rollback journal, full synchronous commits and secure deletion. A crash can lose the uncommitted interval. An intentional JSON export or statistics backup includes every device group. A CSV export carries the same categories in long format. PNG and PDF contain visible statistics. Pick a local destination to avoid cloud sync. Review files before sharing.

Delete a date range across all groups in Settings. Erase all pauses, clears database rows, vacuums the store and removes app-managed custom layouts and preferences. An empty database can remain for reuse. macOS permissions, independent exports, external backups, filesystem snapshots and OS-managed metadata remain outside this operation. No application can promise physical erasure on an SSD. To remove the installation, erase in Settings, quit, revoke Input Monitoring and remove the app and its KeyTrace support directory.

## 中文摘要

默认不监听。用户同意且系统授权后才开始。点击菜单栏暂停会关闭采集源。程序只在内存中短暂维护按住状态、累计时长、活动间隔和秒级次数桶。磁盘只保存按小时聚合的统计、设置和可选布局。不会读取输入文本、剪贴板、窗口标题或鼠标坐标，不保存按键顺序、原始事件、逐次时间戳或轨迹。

常驻进程负责采集，按需启动的界面进程通过匿名管道接收汇总、状态和设置。最后一个窗口和菜单面板关闭后，界面进程退出。源码附带的 Air 01 前台核对工具仅在点击开始并获得焦点时处理指定测试键，单独运行，不读写统计库。

检测到安全输入会暂停统计。未启用安全输入的应用可能把敏感字段中的按键计入频次，建议主动暂停。稀疏的小时汇总及可选设备型号分组仍可能暴露使用习惯。数据库和导出文件没有额外加密。请妥善保管。清空全部会移除统计、布局和偏好设置，系统权限、已导出的文件和外部备份需另行管理。
