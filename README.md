<div align="center">

# Touch Bar pulse最终版

**拖动一个按钮，就能在 MacBook Pro 的 Touch Bar 上看到效果。**

A native SwiftUI editor for MTMR with live Touch Bar preview, app shortcuts and system monitors.

![macOS 13+](https://img.shields.io/badge/macOS-13%2B-222222?logo=apple&logoColor=white)
![SwiftUI](https://img.shields.io/badge/SwiftUI-native-087F78)
![Final](https://img.shields.io/badge/version-0.8.1%20Final-2271B3)

[快速开始](#快速开始) · [功能演示](#功能演示) · [备份与恢复](#备份与恢复) · [English](docs/README.en.md)

</div>

## 一句话安装

将下面这句话复制给能操作 Mac 终端的豆包或其他 AI 助手。

> 豆包，请在这台 Mac 上按 https://github.com/liangyouzeng-creator/TouchBar-Pulse/blob/main/AI_INSTALL.md 安装并打开 Touch Bar pulse 和 MTMR，保留现有布局，装好后检查运行状态，系统授权由我确认。

脚本会检查环境、复用或安装 MTMR，在本机编译并打开 Pulse。首次安装 Apple 命令行工具和授权时，需要你在系统窗口确认。安装不会自动应用布局。需要 macOS 13 或更新版本和带 Touch Bar 的 MacBook Pro。

[查看代装说明和权限清单](AI_INSTALL.md) · [检查安装脚本](install.sh)

![布局编辑器，可拖动 Esc、功能键、应用和监控，顶部显示整条 Touch Bar 的预览](docs/layout.png)

Touch Bar pulse最终版 为带 Touch Bar 的 MacBook Pro 提供中文图形编辑器。你可以把常用应用放在手指最容易够到的位置，给截图键换个动作，再用剩余空间显示系统状态。Pulse 生成配置，由 [MTMR](https://github.com/Toxblh/MTMR) 在实体触控栏上显示。

**空间不够时怎么办？** 自动适配会优先为前四个应用入口留位，先缩短监控读数，再把部分指标收进「状态」。其余应用可从「•••」打开。关闭监控后，空位会重新分给已启用的组件。

## 最终版功能

- **同步歌词** 支持调整歌词位置、宽度、高亮颜色、底色和逐字覆盖。前奏显示歌名与歌手，暂停保留当前歌词和高亮进度，继续播放时恢复同步。
- **网易云自动匹配** 在「组件库 → 同步歌词」中开启。缺少本地歌词时，仅将歌名和歌手发送给 [LRCLIB](https://lrclib.net/) 查询同步文字。可随时关闭。[播放与权限说明](docs/PLAYBACK.md)
- **开源扩展** 集成 HapticKey 触觉反馈和 TouchBarDino、Pac-Bar、TouchBarSpaceFight 三款小游戏。公开源码使用系统图标和几何图形，不附带原游戏图片、音乐或音效。[作者及许可](THIRD_PARTY_NOTICES.md)

## 快速开始

已安装 Apple 命令行工具时，也可以在终端复制整行运行。

```bash
(work="$(mktemp -d)" && git clone --depth 1 --branch main https://github.com/liangyouzeng-creator/TouchBar-Pulse.git "$work/Pulse" && cd "$work/Pulse" && bash install.sh --install && bash install.sh --verify)
```

### 手动构建

需要带 Touch Bar 的 MacBook Pro、macOS 13 或更高版本，以及 Apple 命令行开发工具。当前提供源码构建版，默认界面为中文。其他 Mac 无法使用实体预览。

> [!IMPORTANT]
> 「应用更改」会替换整份 MTMR 配置，无法合并已有的自定义脚本。首次使用前请先[备份原配置](#备份与恢复)。

1. 安装并运行一次 [MTMR](https://github.com/Toxblh/MTMR/releases)。如果没有开发工具，请运行 `xcode-select --install` 并等待安装完成。
2. 在 GitHub 选择 **Code → Download ZIP**，解压后在包含 `Pulse` 文件夹的目录打开终端。
3. 运行以下命令。本机构建会生成临时签名的应用，不需要打开 Xcode 工程。

```bash
bash Pulse/build.sh
open "Touch Bar pulse最终版.app"
```

4. 在「快捷应用」里从访达拖入一个应用，打开「实体实时预览」，试着将它移到最左边。关闭预览可恢复原布局，满意后点击「应用更改」。

首次启动没有识别到 Pulse 方案时，会显示 Finder、Safari、备忘录和终端。仓库没有附带开发者的个人布局。

## 功能演示

| 快捷应用 | 性能监控 |
| --- | --- |
| [![应用排序和分组](docs/apps.png)](docs/apps.png) | [![内存占用圆环和监控选项](docs/stats.png)](docs/stats.png) |
| 拖动排序，替换图标，或将多个应用放入同一组。 | 点按圆环切换 RAM、CPU 和 GPU。可选趋势图、中英文标签、电池和网速。 |

<details>
<summary><strong>查看组件库与可选功能</strong></summary>

![组件库与音量滑块预览](docs/widgets.png)

- **独立功能键**可以放到 Esc 或应用区的另一侧，用于截图、复制、搜索或自定义组合键。
- **工具组件**包括动态 Dock、番茄钟、时钟、正在播放、音量、亮度和 AirPods 电量。音量和亮度带独立标签，排不下的组件会进入「更多」。
- **配置方案**可以为工作和娱乐各存一套布局。分享时使用应用内导出，导入后需重新确认应用匹配和设备信息。
- **同步歌词**为实验功能，独立于「正在播放」。前奏和在线匹配期间先显示歌名与歌手，第一句开始后只显示歌词。详见[播放器和权限说明](docs/PLAYBACK.md)。

</details>

截图由 0.8.1 的编辑器视图使用示例布局渲染。顶部为窗口预览，实体显示会随设备、MTMR 版本和已启用的组件变化。

## 备份与恢复

MTMR 的配置位于 `~/Library/Application Support/MTMR/items.json`。已有布局可用以下命令另存到桌面。

```bash
cp -n "$HOME/Library/Application Support/MTMR/items.json" \
  "$HOME/Desktop/MTMR-items-$(date +%Y%m%d-%H%M%S).json"
```

- **试排期间**，Pulse 会临时写入 MTMR 配置。关闭预览或正常退出时还原。请勿同时运行多个 Pulse 版本或用其他工具改写同一份文件。
- **应用更改后**，可在「恢复与备份」选择历史版本。本机备份位于 `~/Library/Application Support/TouchBar Pulse/Backups/`。
- **快捷键无响应**时，检查 MTMR 的辅助功能和自动化权限。普通应用启动器不需要录屏权限。
- **反馈问题前**，请遮挡截图中的路径、设备地址和个人信息。不要上传原始配置、歌词文件或备份。

## 开发与验证

构建后运行 `bash Pulse/check.sh`。脚本在临时目录测试 384 种布局组合、配置读写、快捷键、监控图像、歌词和备份恢复。请在有图形会话的 Mac 上执行。实际触控、权限和不同机型的 GPU 数据仍需[实机测试](TESTING.md)。

| 模块 | 入口 |
| --- | --- |
| 编辑器与组件 | [Views](Pulse/Views.swift) · [Editor](Pulse/Editor.swift) · [Widgets](Pulse/Widgets.swift) |
| 宽度分配与 MTMR 配置 | [Options](Pulse/Options.swift) · [Config](Pulse/Config.swift) |
| 临时预览与恢复 | [Preview](Pulse/Preview.swift) · [Services](Pulse/Services.swift) |
| 系统采样与显示 | [monitor.c](monitor.c) · [Ring](Pulse/Ring.swift) · [Lyrics](Pulse/Lyrics.swift) |

[版本记录](CHANGELOG.md) · [反馈问题](.github/ISSUE_TEMPLATE/bug.md) · [第三方作者与许可](THIRD_PARTY_NOTICES.md)

## 致谢与许可

感谢 Anton Palgunov 和 MTMR 贡献者。项目也参考了 LyricsX 和 Lyrimuse 的相关设计，可选用 ungive 的 media-control。各上游项目保留自己的许可，详见第三方声明。Pulse 自有代码暂未指定开源许可证。
