# TouchBar Pulse 0.9.0 · AI 辅助安装

## 发给能操作 Mac 的 AI

> 请在我的 Mac 上安装这个源码包里的 TouchBar Pulse 0.9.0。按照 AI_INSTALL.md 先检查环境，复用已有 MTMR，缺少时安装官方 MTMR。保留已有配置，不自动应用布局。安装后打开权限引导，告诉我需要亲自确认哪些项目。不要替我更改系统安全设置。

仅上传这份文字无法操作电脑。AI 需要能访问你的 Mac、本地终端和这个版本的源码目录。请提供源码 ZIP 或解压目录，勿提供凭据或个人配置。

## 执行流程

1. 在包含本文件和 `Installer/install.sh` 的目录操作。核对版本、脚本来源和安装位置，确认是目标 Mac。需要 macOS 13+，实体显示需要带 Touch Bar 的 MacBook Pro。脚本无须管理员权限。
2. 运行 `bash Installer/install.sh --check`。检查结果仅用于判断已有应用与配置。若需要本地编译而缺少 Apple 命令行工具，运行 `xcode-select --install` 后让机主完成 Apple 安装界面，然后继续。无需安装完整 Xcode 或 Homebrew。
3. 运行 `bash Installer/install.sh --install`。无人值守或希望稍后再打开时用 `--no-launch` 替代。安装到 `~/Applications`。已有同版本会复用。不会替换其他版本或已有 MTMR。未发现依赖时从 [MTMR 官方发布页](https://github.com/Toxblh/MTMR/releases/tag/v0.29.1) 下载固定版本，核对 SHA-256、签名、系统评估及应用标识，失败即停止。
4. 再次运行 `bash Installer/install.sh --check`，并运行 `codesign --verify --deep --strict "$HOME/Applications/TouchBar Pulse 0.9.0.app"`。若已启动，检查引导页的 MTMR 状态。不要为了测试而自动应用布局或修改用户的 items.json。
5. 向机主说明[各项权限](docs/INSTALL.md)。若 macOS 阻止启动，不要关闭 Gatekeeper、SIP 或移除隔离属性。请报告具体错误。

需要手动完成的步骤包括系统权限、Apple 安装器确认以及按需授权自动化。请勿声称已验证实体栏，除非确实完成实机检查。
