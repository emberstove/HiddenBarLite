<div align="center">
  <img src="docs/icon.svg" width="128" height="128" alt="HiddenBarLite 图标 / icon">
  <h1>HiddenBarLite</h1>
  <p>极简、低内存的 macOS 菜单栏图标隐藏工具 · A minimal, low-memory macOS menu bar icon hider</p>
  <p>纯 Objective-C + AppKit · 单文件源码 · 常驻约 13 MB · 无第三方依赖<br>Pure Objective-C + AppKit · Single-file source · ~13 MB resident · Zero dependencies</p>
  <p><a href="#中文文档">中文</a> · <a href="#english-documentation">English</a></p>
</div>

---

<a id="中文文档"></a>

# 中文文档

## 功能

- **一键收起 / 展开**：左键点击菜单栏上的箭头 `‹` / `›`，把箭头左侧的所有图标顶出屏幕即收起，点一下恢复展开。
- **⌘-拖拽收纳**：图标隐藏区就是箭头左侧。任何图标按住 `⌘` 拖到箭头左侧即进入隐藏区，拖到右侧即回到可见区。
- **收起态直接拖拽**：收起状态下也可直接 ⌘-拖动右侧图标，程序会自动展开让位，松手后图标留在隐藏区。
- **指针离开自动收起**：默认开启。展开后指针离开菜单栏 5 秒自动收起（无需任何设置）。
- **原生拖拽动画**：重排时箭头跟随系统状态项的原生 ease-out 动画滑动，只做极轻的指数平滑，无过冲、无回弹。
- **极小占用**：干净启动 `phys_footprint` 约 **13 MB**；空闲时收起态 1 Hz 兜底同步、展开态 4 Hz 计时，拖动时的高频跟踪只在按住鼠标期间运行。
- **登录自启 + 崩溃自动重启**：由用户级 LaunchAgent 托管，登录后自动启动，异常退出会被自动拉起。
- **失联图标巡检（v1.16，可选）**：获得「辅助功能」权限后，约每 20 秒在后台只读检查各 App 的状态栏图标；若有图标被系统“停放”到屏幕外（重启应用也拉不回来），箭头会变成**橙色**告警，悬停可看到是哪几个 App。未授权则自动跳过巡检，其余功能不受影响。
- **极简界面**：没有右键菜单、没有退出菜单项；排列顺序由系统自动记住（`autosaveName` + 应用偏好）。
- **单实例保护**：重复打开不会出现第二个箭头。

## 使用方式

1. 启动后菜单栏出现一个箭头：`‹` 表示当前收起，`›` 表示当前展开。
2. **左键单击箭头**：展开 / 收起隐藏区。
3. **按住 `⌘` 拖动菜单栏图标**：
   - 拖到箭头**左侧** → 进入隐藏区，收起后不可见；
   - 拖到箭头**右侧** → 保持可见。
4. 展开后不做操作：指针离开菜单栏 **5 秒**后自动收起。
5. 若箭头变成**橙色**：说明检测到有 App 的图标被系统停放到屏幕外。鼠标悬停在箭头上可看到具体 App 名称；这类图标通常需要修复该 App 的启动方式或更换 Bundle ID 才能恢复。不想让程序读取其他 App 的状态项，可在「系统设置 → 隐私与安全性 → 辅助功能」里关闭 HiddenBarLite 的授权（或 `defaults write com.jing.hbl.lite patrolWarn -bool NO`），箭头即恢复原色。

> 箭头本身不提供右键菜单；程序也不提供“退出”项，这是有意设计——它会一直常驻。
> 需要彻底停止时请使用下方的卸载脚本。

## 安装

### 方式 A：使用已构建的应用（推荐）

```bash
# 解压后把 HiddenBarLite.app 放到 ~/Applications
mkdir -p ~/Applications
cp -R HiddenBarLite.app ~/Applications/

# 注册登录自启并在当前会话启动
./install_autostart.sh
```

`install_autostart.sh` 会：

1. 把 `HiddenBarLite.app` 复制到 `~/Applications/HiddenBarLite.app`；
2. 写入 `~/Library/LaunchAgents/com.jing.hbl.lite.plist`（`RunAtLoad` + `KeepAlive`）；
3. 通过 `launchctl bootstrap` 立即启动。

首次从网络下载的压缩包可能带隔离属性，若系统提示无法验证开发者：在 Finder 中右键应用 →「打开」，或执行：

```bash
xattr -dr com.apple.quarantine ~/Applications/HiddenBarLite.app
```

### 方式 B：从源码构建

需要 macOS 11 或更新版本，以及 Xcode Command Line Tools（提供 `clang` 与系统框架）。

```bash
./build.sh
./install_autostart.sh
```

## 卸载

```bash
# 移除登录自启并退出进程（保留 ~/Applications 下的应用）
./uninstall_autostart.sh

# 同时删除已安装的应用副本
./uninstall_autostart.sh --remove-app
```

手动卸载等价于：

```bash
launchctl bootout gui/$(id -u)/com.jing.hbl.lite 2>/dev/null
rm -f ~/Library/LaunchAgents/com.jing.hbl.lite.plist
pkill -x HiddenBarLite
rm -rf ~/Applications/HiddenBarLite.app
```

## 实现说明

### 单一状态项 + 自绘浮层

- 只创建一个真正的状态项（`autosaveName = HBL.Lite.Toggle`），自身不绘制内容，只作为“分界线 + 箭头占位”。
- 槽位宽 **32 pt** = 16 pt 系统最小图标位（内容长 0）+ 16 pt 额外宽度（左右各 8 pt，与系统默认边距一致），因此箭头两侧留白与其他系统图标一致。
- 展开态：状态项长度 `16`，窗口 32 pt；收起态：长度设为 `10000`（系统截到约 5016 pt），右端原地不动，左侧全部图标被顶出屏幕。
- 箭头由无边框、非激活、层级为 `NSStatusWindowLevel + 1` 的 `HBLOverlayPanel` 浮层绘制，并接收鼠标事件；颜色随菜单栏明暗自动取白 / 黑。
- 之所以不用“分界项 + 箭头项”两个状态项：两个状态项相邻时，系统允许把图标 ⌘-拖到它们之间的缝隙，视觉上紧挨箭头却仍属可见区，收起时不会被隐藏。现在边界就是箭头本身，箭头左侧一定被隐藏。

### 收起态拖拽自动展开

收起态状态项窗口被拉到约 5000 pt，系统按位置排序时会把它拖在鼠标后面导致箭头跟着跑。检测到“左键按住 + 指针在菜单栏内 + 状态项窗口被动位移”时自动展开隐藏区，让状态项回到 32 pt 槽位参与正常排序，再放置图标即落在隐藏区。

### 滑动跟随

系统重排状态项时本身会给宿主窗口做原生动画（ease-out，约 0.45–0.5 s）。拖拽期间程序以 1/120 s 直接读取状态项宿主窗口的实时位置（`CGWindowListCopyWindowInfo`，只读几何信息，无需屏幕录制权限），再用时间常数 22 ms 的一阶低通把 60 Hz 的整数点台阶抹成连续滑动；不移动时没有任何跟踪定时器。

### 失联图标巡检（v1.16）

- 被系统「停放」的状态项会落到屏幕底部角落（如 `(7, 955)`、`(-1, 955)`）或完全出屏，且**不会出现在 `CGWindowList` 里**，只能通过辅助功能接口（`AXExtrasMenuBar`）读到。
- 巡检在后台串行队列执行，约每 **20 秒**一次（启动后 1.2 秒先查一次），只读取其他 App 状态项的 `AXPosition` / `AXSize`（单进程通信超时 0.4 s，不阻塞主线程）；竖直中心落在任一屏幕顶部 48 pt 菜单栏条带内即视为正常。
- 仅当有图标越界时才把箭头改为系统橙色（`systemOrangeColor`）并在悬停提示里列出 App 名称；本应用自己的 anchor 始终贴着菜单栏，不会误报。
- 需要「辅助功能」权限（只读、不注入任何事件）；首次启动且未授权时会弹一次系统授权引导。未授权时跳过巡检。
- 偏好 `patrolWarn` 默认 `YES`，设为 `NO` 可完全关闭巡检与橙色告警。

### 常驻与自启

- 登录任务：`~/Library/LaunchAgents/com.jing.hbl.lite.plist`
  - 以 `/bin/sh -c '/usr/bin/open -g -W -a <app>; exit 1'` 拉起：若直接执行包内二进制，macOS 会把该 Bundle ID 的状态栏图标登记为“停放”到屏幕外（之后连 `open` 也拉不回来）；经 `open -g -W` 启动可避免。`open -W` 等应用退出后外层 shell 以 `exit 1` 结束，于是 `KeepAlive` 立即接管重启，行为与直接执行一致；
  - `RunAtLoad = true`：登录后自动启动；
  - `KeepAlive { SuccessfulExit = false }`：崩溃或被强杀后自动拉起；
  - `ThrottleInterval = 5`：避免频繁重启循环。
- 未使用 `SMAppService`：其后台任务要求正式签名，本项目为 ad-hoc 签名，实测会被 launchd 以代码签名原因拒绝。
- 单实例：`main()` 最前对临时目录下的锁文件执行 `flock(LOCK_EX | LOCK_NB)`，配合 `LSMultipleInstancesProhibited`。

### 资源占用

| 项目 | 数值 / 策略 |
| --- | --- |
| 干净启动 `phys_footprint` | 约 13 MB（峰值 13 MB） |
| 内存主要构成 | AppKit 框架基线约 8 MB，应用自身仅 1 个状态项 + 1 个浮层窗口 + 1 个绘制视图 |
| 空闲定时器 | 收起态 1 Hz（仅兜底几何同步），展开态 4 Hz（5 秒自动收起计时），均带 `tolerance` 允许系统合并唤醒 |
| 拖拽跟踪 | 120 Hz，仅在按住鼠标期间运行，停稳 0.35 s 自动销毁 |
| 失联图标巡检 | 约每 20 秒一次后台只读扫描（辅助功能接口，单进程超时 0.4 s），仅在布局稳定后 / 定时器兜底时触发 |
| 休眠 / 唤醒 | 监听系统唤醒通知，自动重新同步浮层并做一次布局自检 |
| 权限 | 可选「辅助功能」（仅用于只读巡检他人状态项；未授权则跳过巡检，其余功能不含任何权限需求）；不需要屏幕录制 / 网络 |

## 偏好设置（可选）

偏好保存在 `~/Library/Preferences/com.jing.hbl.lite.plist`，正常使用无需手动修改：

| 键 | 默认值 | 说明 |
| --- | --- | --- |
| `NSStatusItem Preferred Position HBL.Lite.Toggle` | 系统记录 | 箭头在菜单栏中的位置（由系统拖拽排序自动维护） |
| `expanded` | `false` | 上次展开 / 收起状态（自动持久化） |
| `arrowStyle` | `0` | 箭头样式：`0` 原始粗箭头（默认）、`1` 发丝细箭头、`2` 双细角 `«`、`3` 尖角 |
| `patrolWarn` | `true` | 失联图标巡检（需辅助功能权限）：检测到被系统停放的图标时箭头变橙色告警；`false` 完全关闭 |

修改箭头样式示例：

```bash
defaults write com.jing.hbl.lite arrowStyle -int 1
kill -9 $(pgrep -x HiddenBarLite)   # 登录任务会自动拉起，新样式随即生效
```

## 目录结构

```
HiddenBarLite/
├── main.m                    # 全部应用源码（纯 Objective-C + AppKit，单文件）
├── make_icon.m               # 应用图标矢量绘制源码（build.sh 首次构建时自动生成 AppIcon.icns）
├── Info.plist                # 应用信息（LSUIElement、单实例、版本等）
├── build.sh                  # 编译（-Os -flto -dead_strip）+ 生成图标 + 打包 .app + ad-hoc 签名
├── install_autostart.sh      # 安装到 ~/Applications 并注册登录自启
├── uninstall_autostart.sh    # 移除登录自启 / 卸载应用
├── docs/icon.svg             # README 用矢量图标
├── README.md
├── LICENSE                   # MIT
└── .gitignore                # 忽略构建产物（*.app、*.zip、生成的 AppIcon.icns 等）
```

构建产物 `HiddenBarLite.app`、`HiddenBarLite-*.zip` 以及生成的 `AppIcon.icns` 不纳入版本库；`./build.sh` 会在需要时自动从 `make_icon.m` 生成图标并完成构建。

## 兼容性

- macOS 11 Big Sur 及以上（Apple Silicon 与 Intel，按当前机器架构构建）。
- 菜单栏图标排列由系统（Control Center / WindowServer）管理；若第三方状态项在重排后暂时消失或位置被系统改变，重启该应用或重启对应状态项宿主通常会恢复。
- 本项目与 Hidden Bar 原项目无隶属关系，仅复刻其核心交互。

## 许可证

[MIT](LICENSE) © 2026 emberstove

---

<a id="english-documentation"></a>

# English Documentation

## Features

- **One-click collapse / expand**: Left-click the arrow `‹` / `›` in the menu bar to push every icon to the left of the arrow off-screen; click again to restore them.
- **⌘-Drag to organize**: The hidden area is everything to the left of the arrow. Hold `⌘` and drag any icon to the left of the arrow to hide it, or to the right to keep it visible.
- **Drag while collapsed**: Even when collapsed, you can ⌘-drag icons on the right — the app automatically expands to make room and the icon stays in the hidden area.
- **Auto-collapse on pointer leave**: Enabled by default. After expanding, icons hide automatically 5 seconds after the pointer leaves the menu bar (no settings needed).
- **Native drag animation**: During reordering, the arrow follows the system status item's native ease-out animation with only very light exponential smoothing — no overshoot, no bounce.
- **Tiny footprint**: Clean launch `phys_footprint` ≈ **13 MB**; 1 Hz fallback sync while collapsed, 4 Hz timing while expanded; high-frequency tracking only runs while the mouse button is held.
- **Launch at login + crash auto-restart**: Managed by a user-level LaunchAgent; starts at login and is automatically relaunched after an abnormal exit.
- **Parked-icon patrol (v1.16, optional)**: With Accessibility permission granted, a background read-only check inspects other apps' status items about every 20 seconds; if any icon has been "parked" off-screen by the system (restarting the app does not bring it back), the arrow turns **orange** and hovering lists the affected apps. Without permission the patrol is skipped and everything else works as usual.
- **Minimal UI**: No context menu, no quit item; icon order is remembered by the system (`autosaveName` + app preferences).
- **Single instance**: Repeated launches never create a second arrow.

## Usage

1. After launch, an arrow appears in the menu bar: `‹` means currently collapsed, `›` means currently expanded.
2. **Left-click the arrow**: expand / collapse the hidden area.
3. **Hold `⌘` and drag menu bar icons**:
   - Drop to the **left** of the arrow → enters the hidden area, invisible when collapsed;
   - Drop to the **right** of the arrow → stays visible.
4. Leave it alone after expanding: it auto-collapses **5 seconds** after the pointer leaves the menu bar.
5. If the arrow turns **orange**: an app's status item has been parked off-screen by the system. Hover over the arrow to see which app; such icons usually require fixing that app's launch method or changing its Bundle ID to recover. To stop the app from reading other apps' status items, revoke HiddenBarLite's permission in System Settings → Privacy & Security → Accessibility (or run `defaults write com.jing.hbl.lite patrolWarn -bool NO`) and the arrow returns to its normal color.

> The arrow has no context menu and the app provides no "Quit" item — this is intentional: it stays resident.
> To stop it completely, use the uninstall script below.

## Installation

### Option A: Use the prebuilt app (recommended)

```bash
# After extracting, place HiddenBarLite.app in ~/Applications
mkdir -p ~/Applications
cp -R HiddenBarLite.app ~/Applications/

# Register launch-at-login and start it in the current session
./install_autostart.sh
```

`install_autostart.sh` will:

1. Copy `HiddenBarLite.app` to `~/Applications/HiddenBarLite.app`;
2. Write `~/Library/LaunchAgents/com.jing.hbl.lite.plist` (`RunAtLoad` + `KeepAlive`);
3. Start it immediately via `launchctl bootstrap`.

An archive downloaded from the web may carry a quarantine attribute. If macOS refuses to verify the developer, right-click the app in Finder → "Open", or run:

```bash
xattr -dr com.apple.quarantine ~/Applications/HiddenBarLite.app
```

### Option B: Build from source

Requires macOS 11 or newer and Xcode Command Line Tools (providing `clang` and the system frameworks).

```bash
./build.sh
./install_autostart.sh
```

## Uninstall

```bash
# Remove launch-at-login and quit the process (keep the app under ~/Applications)
./uninstall_autostart.sh

# Also delete the installed app copy
./uninstall_autostart.sh --remove-app
```

The manual equivalent is:

```bash
launchctl bootout gui/$(id -u)/com.jing.hbl.lite 2>/dev/null
rm -f ~/Library/LaunchAgents/com.jing.hbl.lite.plist
pkill -x HiddenBarLite
rm -rf ~/Applications/HiddenBarLite.app
```

## Implementation

### Single status item + custom-drawn overlay

- Only one real status item is created (`autosaveName = HBL.Lite.Toggle`); it draws nothing itself and serves purely as the "divider + arrow slot".
- Slot width **32 pt** = 16 pt system minimum icon slot (zero content length) + 16 pt extra width (8 pt on each side, matching the system default margin), so the padding around the arrow matches other system icons.
- Expanded: status item length `16`, window 32 pt. Collapsed: length set to `10000` (the system clamps it to roughly 5016 pt), with its right edge fixed in place while every icon on the left is pushed off-screen.
- The arrow is drawn by a borderless, non-activating `HBLOverlayPanel` at `NSStatusWindowLevel + 1`, which also receives mouse events; its color automatically follows the menu bar's light / dark appearance (white / black).
- Why not use two status items ("divider" + "arrow"): when two status items sit adjacent, the system allows ⌘-dragging an icon into the gap between them — visually right next to the arrow yet still in the visible zone, so it would not be hidden. Now the boundary *is* the arrow: anything to its left is always hidden.

### Auto-expand when dragging in the collapsed state

In the collapsed state the status item window is stretched to ~5000 pt, and the system's position-based ordering drags it along with the mouse, making the arrow follow. When it detects "left button held + pointer inside the menu bar + passive displacement of the status item window", it automatically expands the hidden area, returning the item to its 32 pt slot for normal ordering; dropping the icon to the left of the arrow then places it in the hidden area.

### Slide-follow

The system already applies a native animation to the host window when reordering status items (ease-out, ~0.45–0.5 s). During a drag the app reads the status item host window's live position at 1/120 s (`CGWindowListCopyWindowInfo`, geometry only — no screen-recording permission required), then uses a 22 ms first-order low-pass filter to smooth the 60 Hz integer-point steps into continuous motion; no tracking timer runs while idle.

### Parked-icon patrol (v1.16)

- A status item "parked" by the system lands in a bottom corner of a display (e.g. `(7, 955)`, `(-1, 955)`) or fully off-screen, and **does not appear in `CGWindowList`** — it can only be read through the Accessibility API (`AXExtrasMenuBar`).
- The patrol runs on a background serial queue about every **20 seconds** (first run 1.2 s after launch) and only reads the `AXPosition` / `AXSize` of other apps' status item windows (0.4 s per-process messaging timeout, never blocking the main thread); a vertical center inside the top 48 pt menu bar band of any display counts as normal.
- Only when an icon is out of bounds does the arrow switch to system orange (`systemOrangeColor`) and the tooltip list the affected app names; this app's own anchor always hugs the menu bar, so it is never reported.
- Requires the Accessibility permission (read-only, injects no events); on first launch without it the system prompt appears once. Without permission the patrol is skipped.
- Preference `patrolWarn` defaults to `YES`; set it to `NO` to disable both the patrol and the orange warning.

### Residency and launch-at-login

- Login task: `~/Library/LaunchAgents/com.jing.hbl.lite.plist`
  - Launched via `/bin/sh -c '/usr/bin/open -g -W -a <app>; exit 1'`: executing the binary inside the bundle directly makes macOS register that Bundle ID's status item as "parked" off-screen (after which even `open` cannot bring it back); starting through `open -g -W` avoids this. With `open -W` the wrapper shell exits with `exit 1` once the app quits, so `KeepAlive` restarts it immediately — same behaviour as direct execution;
  - `RunAtLoad = true`: start automatically at login;
  - `KeepAlive { SuccessfulExit = false }`: relaunch after a crash or kill;
  - `ThrottleInterval = 5`: avoid rapid restart loops.
- `SMAppService` is not used: its background tasks require a proper signature, and this project is ad-hoc signed — in testing it was rejected by launchd for code-signing reasons.
- Single instance: `main()` first calls `flock(LOCK_EX | LOCK_NB)` on a lock file in the temp directory, combined with `LSMultipleInstancesProhibited`.

### Resource usage

| Item | Value / Strategy |
| --- | --- |
| Clean launch `phys_footprint` | ~13 MB (peak 13 MB) |
| Main memory breakdown | AppKit framework baseline ~8 MB; the app itself has just 1 status item + 1 overlay window + 1 drawing view |
| Idle timers | 1 Hz collapsed (fallback geometry sync only), 4 Hz expanded (5 s auto-collapse timing), both with `tolerance` so the system can coalesce wakeups |
| Drag tracking | 120 Hz, only while the mouse button is held, auto-destroyed 0.35 s after things settle |
| Parked-icon patrol | Background read-only scan about every 20 s (Accessibility API, 0.4 s per-process timeout), triggered only after layout settles / by the fallback timer |
| Sleep / wake | Listens for system wake notifications to re-sync the overlay and run a layout self-check |
| Permissions | Optional Accessibility (read-only, solely for the parked-icon patrol; skipped when not granted — all other features need no permission); no Screen Recording / Network |

## Preferences (optional)

Preferences are stored in `~/Library/Preferences/com.jing.hbl.lite.plist`; no manual editing is needed for normal use:

| Key | Default | Description |
| --- | --- | --- |
| `NSStatusItem Preferred Position HBL.Lite.Toggle` | System-managed | Arrow position in the menu bar (maintained automatically by system drag ordering) |
| `expanded` | `false` | Last expanded / collapsed state (auto-persisted) |
| `arrowStyle` | `0` | Arrow style: `0` original thick arrow (default), `1` hairline thin arrow, `2` double guillemet `«`, `3` pointed angle |
| `patrolWarn` | `true` | Parked-icon patrol (needs Accessibility permission): turns the arrow orange when a parked icon is detected; `false` disables it entirely |

Example of changing the arrow style:

```bash
defaults write com.jing.hbl.lite arrowStyle -int 1
kill -9 $(pgrep -x HiddenBarLite)   # the login task relaunches it automatically; new style takes effect immediately
```

## Directory structure

```
HiddenBarLite/
├── main.m                    # Full application source (pure Objective-C + AppKit, single file)
├── make_icon.m               # Vector icon drawing source (build.sh generates AppIcon.icns on first build)
├── Info.plist                # App metadata (LSUIElement, single instance, version, etc.)
├── build.sh                  # Compile (-Os -flto -dead_strip) + generate icon + package .app + ad-hoc sign
├── install_autostart.sh      # Install to ~/Applications and register launch-at-login
├── uninstall_autostart.sh    # Remove launch-at-login / uninstall the app
├── docs/icon.svg             # Vector icon used by the README
├── README.md
├── LICENSE                   # MIT
└── .gitignore                # Ignore build artifacts (*.app, *.zip, generated AppIcon.icns, etc.)
```

Build artifacts — `HiddenBarLite.app`, `HiddenBarLite-*.zip`, and the generated `AppIcon.icns` — are not tracked; `./build.sh` regenerates the icon from `make_icon.m` and builds the app when needed.

## Compatibility

- macOS 11 Big Sur or newer (Apple Silicon and Intel, built for the current machine's architecture).
- Menu bar icon ordering is managed by the system (Control Center / WindowServer); if a third-party status item temporarily disappears or changes position after reordering, restarting that app or its status item host usually restores it.
- This project is not affiliated with the original Hidden Bar project; it only replicates its core interactions.

## License

[MIT](LICENSE) © 2026 emberstove
