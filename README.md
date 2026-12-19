https://github.com/user-attachments/assets/16329504-f135-458d-9e89-9239e5622bb9

<p align="center">20 秒动画演示 · <a href="https://github.com/Cartzeng/jarvis-skydive/releases/latest">下载 Mac 版</a></p>

<details>
<summary>Watch in English · 20-second animated demo</summary>

https://github.com/user-attachments/assets/1df9341d-4a11-4531-ac79-7166a47c8da2

</details>

<p align="center">
  <img src="Resources/Jarvis.svg" width="120" height="120" alt="Jarvis 光球图标">
</p>

<h1 align="center">Jarvis for Skydive</h1>

<p align="center">全屏光球开场，随后跟随 Skydive 悬浮图标。<br>
A native macOS launcher with a skippable intro and a floating orb that follows Skydive.</p>

<p align="center"><strong>Swift 6</strong> · Apple Silicon · macOS 14+ · <a href="LICENSE">MIT</a></p>

**双击 `Jarvis.app` 进入，再次打开同一个图标退出。** 运行时，单击 Dock 中的 Jarvis 图标或在访达中再次双击 `Jarvis.app`，即可请求退出 Skydive 和 Jarvis。即使悬浮窗收起也可以用。退出前请先处理尚未发送的文字。

打开时，粒子在鼠标所在的屏幕上汇聚成光球。开场覆盖悬浮窗，Jarvis 在下方打开或激活 Skydive，定位原图标并预先绘制光球。约 2.2 秒后画面淡出。**点光球中心即可打字。** 输入框展开时，蓝色光线沿边缘绕行，光球缩小到输入栏下方。等小光球停稳后，点击它中央的 **×** 也能退出两个应用。

**这是独立的社区项目。** 你需要在本机已有可用的 Skydive。仓库不包含 Skydive、ChatGPT 或它们的资源，也不修改这些应用。全屏效果只覆盖开场，之后的窗口、语音与会话由 Skydive 管理。

## 从源码构建

需要 Apple 芯片 Mac、支持 Swift 6 的 Apple Command Line Tools，以及满足本机 Skydive 版本要求的 macOS。Jarvis 的最低部署目标为 macOS 14，Skydive 可能要求更高版本。构建脚本使用 `/Library/Developer/CommandLineTools`，无需第三方依赖。

克隆仓库或解压源码后，在包含 `build.sh` 的目录打开终端，执行以下命令。

```bash
/bin/bash build.sh app
```

脚本会检查源码、生成应用图标、编译 arm64 可执行文件，并对应用进行本机临时签名和验证。构建成功后，在访达中双击仓库根目录下的 **Jarvis.app**。构建脚本不会启动或安装应用。日后直接双击即可。

如果只想检查 Swift 源码和应用清单，可以运行 `/bin/bash build.sh check`。

## 使用

| 场景 | 行为 |
| --- | --- |
| 想跳过动画 | 用鼠标左键点一下画面，打开请求会继续 |
| 使用多台显示器 | 开场出现在指针所在的屏幕，找不到时使用主屏幕 |
| 系统已开启“减弱动态效果” | 静态光球短暂停留，约半秒后淡出 |
| Skydive 冷启动较慢 | 开场照常结束。若 12 秒内系统仍未确认打开请求，Jarvis 会提示超时 |
| 移动悬浮图标 | 拖动大光球中间，Skydive 处理原生拖动，光球跟随移动。左上角原关闭区域由 Jarvis 遮挡 |
| 展开输入框 | 输入和发送仍由 Skydive 处理，Jarvis 只绘制外框和独立的退出键。动画不指示录音状态 |
| 退出两个应用 | 点 Dock 中的 Jarvis、在访达中再次打开 Jarvis，或点输入栏下方的 ×。也可右键点击 Jarvis 的 Dock 图标，选择「退出 Skydive 和 Jarvis」 |
| 仅退出 Jarvis | 按住 Option 在访达中再次打开 Jarvis，或在 Jarvis 位于前台时选择菜单中的「仅退出 Jarvis」。Skydive 会继续运行 |
| 跳过动画后连续点击 | 开场期间及跳过后的系统双击间隔内，忽略重复打开。仅切换到 Jarvis 不会触发退出 |

Jarvis 根据 macOS 的“再次打开”事件判断退出意图。其他启动器或自动化工具重复打开 `Jarvis.app` 也可能触发退出。只想切换前台应用时，可用 Command + Tab。

## 跟随方式与隐私

开场后 Jarvis 在后台跟随本次打开的 Skydive 进程。悬浮窗隐藏时光球隐藏，目标进程退出时 Jarvis 一起退出。联合退出只向这个进程发送正常退出请求，确认它结束后 Jarvis 才退出。若 Skydive 取消或拒绝退出，Jarvis 会继续运行。请求发出后 4 秒内会忽略重复请求，之后可重试。

Jarvis 通过 Core Graphics 枚举屏幕上的窗口信息，按进程标识和窗口尺寸定位悬浮窗。锁定后按窗口编号更新坐标。绘图层不接收鼠标事件，只有遮挡原关闭键和显示 × 的小区域有独立的鼠标处理。程序不读取窗口标题、屏幕像素、键盘输入或会话内容，不保存位置记录，不申请麦克风、语音识别、录屏或辅助功能权限。没有登录启动项。打开应用不保证唤醒语音会话。

当前适配的悬浮窗尺寸为 509 × 157 点、509 × 150 点和 509 × 116 点。快速拖动时可能略有延迟。窗口移动、输入框变高或布局切换时，× 会暂时隐藏，回到已知输入布局并停稳后再显示。原关闭键的位置按当前布局估算，若 Skydive 改变外观或悬停位置，可能需要重新校准。

## 找不到 Skydive 时

先确认 Skydive 自身可以打开。Jarvis 优先复用以下位置中正在运行的副本，否则依次检查两个位置。

1. `~/.codex/skydive/Skydive.app`
2. `/Applications/ChatGPT.app/Contents/Resources/Skydive.app`

启动前，Jarvis 会检查应用路径、包标识 `com.openai.sky.dive` 和签名团队，再调用 `NSWorkspace.openApplication`。如果应用位置或签名发生变化，现有检查可能无法匹配。报告问题时，请提供 macOS 版本、Skydive 版本和报错文字，并去掉个人路径与会话内容。

## 开发

| 文件 | 功能 |
| --- | --- |
| [JarvisApp.swift](Sources/JarvisApp.swift) | 创建全屏窗口、发起启动请求、处理跳过、超时、图标再次打开与 Dock 菜单 |
| [SignalDial.swift](Sources/SignalDial.swift) | 用 SwiftUI Canvas 绘制粒子球、轨道和光波 |
| [AppTarget.swift](Sources/AppTarget.swift) | 查找并核对 Skydive，打开或激活已有实例 |
| [LauncherFollower.swift](Sources/LauncherFollower.swift) | 定位悬浮窗，转换多屏坐标并跟随位置变化 |
| [OrbArt.swift](Sources/OrbArt.swift) | 绘制光球、轨道和呼吸动画 |
| [OrbControlPanel.swift](Sources/OrbControlPanel.swift) | 处理小光球的退出键，过滤拖动、连击和布局变化导致的误触 |
| [build.sh](build.sh) | 检查、编译、制作图标并验证签名 |

提交改动前，请运行类型检查。涉及窗口行为的改动，建议验证冷启动、已有实例、跳过动画、减弱动态效果、拖动、展开输入框，以及从访达、Dock 和小光球发起退出。

## 许可

本仓库的代码和原创图标按 [MIT 许可证](LICENSE) 发布。该许可证不涵盖 Skydive、ChatGPT 或第三方商标。
