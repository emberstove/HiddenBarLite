<div align="center">
  <img src="docs/icon.svg" width="128" height="128" alt="HiddenBarLite 图标">
  <h1>HiddenBarLite</h1>
  <p>极简、低内存的 macOS 菜单栏图标隐藏工具（Hidden Bar 核心功能复刻）</p>
  <p>纯 Objective-C + AppKit · 单文件源码 · 常驻约 13 MB · 无第三方依赖</p>
</div>

---

## 功能

- **一键收起 / 展开**：左键点击菜单栏上的箭头 `‹` / `›`，把箭头左侧的所有图标顶出屏幕即收起，点一下恢复展开。
- **⌘-拖拽收纳**：图标隐藏区就是箭头左侧。任何图标按住 `⌘` 拖到箭头左侧即进入隐藏区，拖到右侧即回到可见区。
- **收起态直接拖拽**：收起状态下也可直接 ⌘-拖动右侧图标，程序会自动展开让位，松手后图标留在隐藏区。
- **指针离开自动收起**：默认开启。展开后指针离开菜单栏 5 秒自动收起（无需任何设置）。
- **原生拖拽动画**：重排时箭头跟随系统状态项的原生 ease-out 动画滑动，只做极轻的指数平滑，无过冲、无回弹。
- **极小占用**：干净启动 `phys_footprint` 约 **13 MB**；空闲时收起态 1 Hz 兜底同步、展开态 4 Hz 计时，拖动时的高频跟踪只在按住鼠标期间运行。
- **登录自启 + 崩溃自动重启**：由用户级 LaunchAgent 托管，登录后自动启动，异常退出会被自动拉起。
- **极简界面**：没有右键菜单、没有退出菜单项；排列顺序由系统自动记住（`autosaveName` + 应用偏好）。
- **单实例保护**：重复打开不会出现第二个箭头。

## 使用方式

1. 启动后菜单栏出现一个箭头：`‹` 表示当前收起，`›` 表示当前展开。
2. **左键单击箭头**：展开 / 收起隐藏区。
3. **按住 `⌘` 拖动菜单栏图标**：
   - 拖到箭头**左侧** → 进入隐藏区，收起后不可见；
   - 拖到箭头**右侧** → 保持可见。
4. 展开后不做操作：指针离开菜单栏 **5 秒**后自动收起。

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

### 常驻与自启

- 登录任务：`~/Library/LaunchAgents/com.jing.hbl.lite.plist`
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
| 休眠 / 唤醒 | 监听系统唤醒通知，自动重新同步浮层并做一次布局自检 |
| 权限 | 不申请辅助功能 / 屏幕录制 / 网络等权限 |

## 偏好设置（可选）

偏好保存在 `~/Library/Preferences/com.jing.hbl.lite.plist`，正常使用无需手动修改：

| 键 | 默认值 | 说明 |
| --- | --- | --- |
| `NSStatusItem Preferred Position HBL.Lite.Toggle` | 系统记录 | 箭头在菜单栏中的位置（由系统拖拽排序自动维护） |
| `expanded` | `false` | 上次展开 / 收起状态（自动持久化） |
| `arrowStyle` | `0` | 箭头样式：`0` 原始粗箭头（默认）、`1` 发丝细箭头、`2` 双细角 `«`、`3` 尖角 |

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
