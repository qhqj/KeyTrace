# 键迹 · KeyTrace

[English](README.md) · [**Windows 版**](https://github.com/qhqj/KeyTraceWin/blob/main/README.zh-CN.md) · [下载 v1.0.1](https://github.com/qhqj/KeyTrace/releases/tag/v1.0.1) · [隐私边界](PRIVACY.md) · [测试记录](docs/TESTING.md)

键迹是常驻 macOS 菜单栏的离线键盘与鼠标统计工具。可以查看一天里常用的按键、对比两段时间的输入习惯，也可以把年度统计导出为长图或 PDF。无需账号、网络或后台服务。

![键迹原生窗口与 AKKO Air 01 热力图](docs/images/overview-zh.png)

截图来自实际运行的原生界面，所有数字均由测试程序生成。正式版首次打开时没有统计数据。默认使用简体中文，可在「设置 → 通用 → 语言」切换英文。

在概览的「键帽」中选隐藏、标准、双字符与功能符号，可独立切换次数、百分比或无数值。小时图保留 0 到 24 时的时间轴，只有一个活跃小时也会显示时间和数值。[查看单小时示例](docs/images/sparse.png)

关闭最后一个窗口或菜单面板后，负责显示界面的进程会退出。常驻进程继续管理授权、计数和写入。菜单栏暂停仍会关闭采集。详见[内存和 CPU 实测](docs/TESTING.md)。

## 安装和权限

1. 使用 macOS 14 或更高版本。从 [Releases](https://github.com/qhqj/KeyTrace/releases) 下载通用 DMG 和 SHA256SUMS。在下载目录执行 `shasum -a 256 -c SHA256SUMS` 可校验文件。
2. 打开磁盘镜像，把 KeyTrace.app 复制到「应用程序」或个人应用程序目录，推出镜像，再打开应用。
3. 此版本使用本地临时签名，未使用 Developer ID，未经过 Apple 公证。系统可能拦截下载的应用。也可以审阅源码后在本机编译，请保留系统安全保护。
4. 阅读首次启动说明，主动点击同意后，在「系统设置 → 隐私与安全性 → 输入监控」中允许键迹。按系统提示重新打开应用，再点击启用或恢复。无需辅助功能或管理员权限。替换临时签名构建后可能需要重新授权。

关闭主窗口后，点击菜单栏图标可查看今日按键、点击、实时 KPM、活跃时间、小时趋势和迷你热力图，也可暂停、恢复、打开设置或退出。暂停会关闭采集源。

## 使用

| 页面 | 功能 |
| --- | --- |
| 概览 | 切换实时会话、今日、昨日、近 7 天、近 30 天、本周、本月、本年、全部时间或自定义日期。悬停查看次数、占比和按住时长，点击键帽查看历史或另存布局。支持 3 倍 PNG。 |
| 键盘 | 累计次数、常用和低频排行、未使用键、空格及退格占比、估算指法、峰值和平均活跃 KPM、连续输入、单独重复计数。 |
| 鼠标 | 左右键、中键、侧键、双击、拖拽、双向及水平滚动量、活跃时间、指针距离和可选校准。 |
| 快捷键 | 默认关闭。只匹配指定组合，用户可添加包含 Command、Control 或 Option 的组合。 |
| 历史趋势 | 每日按键与点击、上一等长时段对比、小时活跃度、星期分布和年度日历。点击日历可回到当天热力图。 |
| 设备管理 | 默认合并。可开启只读 HID 辅助识别，给能识别的设备组绑定布局。 |
| 年度报告 | 全年按键、点击、十个常用键、最常用快捷键、最忙日期、活跃时段、连续天数、左右手、指针距离与年度热力图。支持长图与单页 PDF。 |
| 设置 | 登录启动、程序坞、菜单栏组合、深浅色、热力图、自动重复、鼠标、空闲判定、保存周期、保留期限、权限和数据管理。 |

![近一个月与年度日历](docs/images/trends.png)

<details>
<summary>菜单栏与年度长图</summary>

<img src="docs/images/menu.png" alt="菜单栏面板" width="336">

![合成数据年度报告](docs/images/year.png)
</details>

内置 12 份独立 [JSON 布局](docs/LAYOUTS.md)，覆盖 AKKO Air 01、Magic Keyboard、MacBook、60%、65%、75%、TKL、96%、ANSI 104 和 108、Apple ISO 与 JIS。可切换 Windows 键帽，调整指法、标签、键码、位置和尺寸。热力颜色以非零次数的第 95 百分位作为上限，支持线性、对数和自定义配色。真实次数与百分比保持原值。

## 数据与隐私

仅从[被动 Quartz 事件监听](https://developer.apple.com/documentation/coregraphics/cgeventtapoptions/listenonly)增加计数，可选 HID 接口仅辅助判断设备来源。检测到安全输入时暂停处理。部分密码框没有启用系统安全输入，其中的按键可能计入频次，敏感操作前建议暂停。

不会读取输入文本、剪贴板、窗口标题或指针坐标，不保存输入顺序、单次时间戳、事件或移动轨迹。60 秒速度桶只在内存中维护。SQLite 数据位于 `~/Library/Application Support/KeyTrace/`，按本地小时聚合。稀疏数据仍可能透露习惯，数据库与导出文件未额外加密。详见 [PRIVACY.md](PRIVACY.md)。

JSON 兼作统计备份。恢复前会校验文件、暂停采集，再以事务替换现有统计。CSV 每行一种指标。布局请单独备份。区间删除覆盖所有设备，清空全部还会删除偏好与自定义布局。合并行已包含独立设备的输入，分析导出数据时请勿重复相加。

## 构建

使用较新的 macOS Swift 工具链和 SDK。仅依赖系统框架，不需要下载第三方运行库。打包脚本使用 Python 3 解析挂载信息。

```sh
Scripts/test.sh
Scripts/privacy-check.sh
Scripts/build.sh
Scripts/package.sh
```

产物在 dist 目录。只构建本机架构可用 `Scripts/build.sh native`。也可打开 KeyTrace.xcodeproj，或在当前终端选择完整 Xcode 后执行以下命令。

```sh
xcodebuild -project KeyTrace.xcodeproj -scheme KeyTrace -configuration Release \
  -derivedDataPath "$PWD/.local/DerivedData" CODE_SIGNING_ALLOWED=NO build
```

## 核对 Air 01

在源码目录运行 `Scripts/check-air01.sh`，或双击它生成的 `dist/Air01 Check.app`。将键盘切至 Mac 模式，点击「开始核对」，按蓝色提示逐个按下并松开 20 个指定键。只处理核对窗口获得焦点期间的指定测试键，不申请全局权限。若不希望日常统计中出现这些测试按键，先从菜单栏暂停键迹。详见[布局说明](docs/LAYOUTS.md)。

## 已知限制

- 系统只提供部分实物键对应的键码。固件 Fn 层、Touch ID、电源键和部分媒体键可能不可见。大写锁定按状态变化计数。重映射软件可能改变键码或产生合成事件，建议默认使用合并模式。
- 设备独立统计依赖事件到达时唯一可识别的按住状态。相同型号和连接方式会合并，同一键码重叠按下可能合并。触控板、普通移动、滚动和无法确认的事件通常仅进入合并统计。尚需实物设备和 Intel 运行验证。
- 指针距离通过 [Quartz 移动增量](https://developer.apple.com/documentation/coregraphics/cgeventfield/mouseeventdeltax)估算为逻辑点，受加速度、事件合并与屏幕边界影响。实际桌面移动距离依赖校准，指法比例依赖所选布局。
- 实时会话从本进程启动开始。历史保留采集时的本地日期，夏令时重复小时合并。活跃时间和连续输入为估算。被暂停打断的按住动作可能没有释放时长。意外退出可能损失最后一个未保存周期。
- 实测结果及未覆盖范围见[测试记录](docs/TESTING.md)。

采用 [MIT 许可](LICENSE)。图标为本项目独立绘制，品牌名称仅用于说明布局。
