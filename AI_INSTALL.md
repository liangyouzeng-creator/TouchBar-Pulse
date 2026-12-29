# 请 AI 安装 Touch Bar pulse

复制下面这句话，发给能操作这台 Mac 终端的豆包或其他 AI 助手。

> 豆包，请在这台 Mac 上按 https://github.com/liangyouzeng-creator/TouchBar-Pulse/blob/main/AI_INSTALL.md 安装并打开 Touch Bar pulse 和 MTMR，保留现有布局，装好后检查运行状态，系统授权由我确认。

适用于带 Touch Bar 的 MacBook Pro，系统需为 macOS 13 或更新版本。仅能聊天的助手可以解释步骤，实际安装需要在目标 Mac 上运行命令。

## 给执行安装的助手

1. 在目标 Mac 上检查 `sw_vers -productVersion`、`xcode-select -p` 和 `xcrun --find swiftc`。缺少 Apple 命令行工具时，运行 `xcode-select --install`，提示机主在 Apple 窗口完成安装后继续。无需完整 Xcode。使用当前用户账号，不使用 sudo。
2. 在终端下载本仓库的 main 分支，检查根目录的 [install.sh](install.sh) 和 [构建脚本](Pulse/build.sh)。若已在该版本的源码目录，直接从检查命令开始。命令须在同一个终端中依次执行，任一步失败先处理错误。

```bash
work="$(mktemp -d)" &&
git clone --depth 1 --branch main https://github.com/liangyouzeng-creator/TouchBar-Pulse.git "$work/Pulse" &&
cd "$work/Pulse" &&
bash install.sh --check &&
bash install.sh --install &&
bash install.sh --verify
```

3. 安装器会把 Pulse 放到 `~/Applications/Touch Bar pulse最终版.app`。优先复用 `~/Applications` 或 `/Applications` 下的 MTMR，缺少时下载 [MTMR 0.29.1 官方安装包](https://github.com/Toxblh/MTMR/releases/tag/v0.29.1)，检查 SHA-256、签名和系统评估。兼容的已安装副本会复用，遇到不兼容副本请报告具体路径。只安装不打开时可用 `--no-launch` 替代 `--install`。
4. `--verify` 检查文件及签名。启动后另在「使用引导」点「重新检测」，确认 MTMR 正在运行、监控组件已就绪。若看不到界面，运行以下命令确认进程并说明尚未检查实体栏。

```bash
pgrep -x MTMR && pgrep -x Pulse
```

5. 报告应用位置、验证结果以及需要机主确认的权限。保留已有 MTMR 配置，不自动点「应用更改」、切换实时预览、开启联网歌词或修改隐私设置。如有安全警告，请保留系统保护并说明失败环节。无需提供密码、令牌或上传本机配置。

## 机主需要确认什么

- **普通布局** 打开 Pulse 查看「使用引导」。首次自定义时先试「实体实时预览」，满意后再点「应用更改」。应用布局会替换整份 MTMR 配置。
- **模拟按键** 使用 Esc、截图等功能时，按系统提示允许 MTMR 使用辅助功能、控制「系统事件」。
- **触觉反馈** 仅启用此扩展时，按需给 Pulse 辅助功能权限。
- **网易云歌词** 使用 media-control 获取精确进度，基础安装不会安装 Homebrew 或这个可选工具。歌词无需屏幕录制或系统音频权限。在线匹配默认关闭，详见[播放与权限](docs/PLAYBACK.md)。
