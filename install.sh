#!/bin/bash
# Run from a checked-out source tree with macOS Bash 3.2.
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
cd "$(dirname "$0")"
fail() { printf '%s\n' "$*" >&2; exit 1; }
info() { /usr/libexec/PlistBuddy -c "Print :$2" "$1/Contents/Info.plist" 2>/dev/null; }
verify_mtmr() {
  [[ ! -L "$1" && -x "$1/Contents/MacOS/MTMR" && "$(info "$1" CFBundleIdentifier)" == Toxblh.MTMR ]] || fail "无法识别 MTMR，未覆盖 $1"
  codesign --verify --deep --strict "$1" || fail "MTMR 签名校验失败，请检查 $1"
}
verify_pulse() {
  [[ ! -L "$1" && "$(info "$1" CFBundleIdentifier)" == local.touchbar.pulse.v081 && "$(info "$1" CFBundleShortVersionString)" == 0.8.1 ]] || fail "目标位置已有其他版本，未覆盖 $1"
  for exe in MacOS/Pulse Resources/lyrics Resources/monitor; do
    [[ -x "$1/Contents/$exe" ]] || fail "应用缺少 $exe，未覆盖 $1"
  done
  codesign --verify --deep --strict "$1" || fail "Pulse 签名校验失败，未覆盖 $1"
  # Earlier local builds with the same version used a capture-based fallback.
  if LC_ALL=C grep -aF '/ScreenCaptureKit.framework/' "$1/Contents/Resources/lyrics" >/dev/null; then
    fail "此副本是旧的录屏识别版。请退出并移走 $1 后再安装，保留原来的配置目录。"
  fi
}
mode="${1:---check}"
case "$mode" in
  --check|--install|--no-launch|--verify) ;;
  *) fail '用法：bash install.sh --check | --install | --no-launch | --verify' ;;
esac
[[ "$(uname -s)" == Darwin && "$(sw_vers -productVersion | cut -d. -f1)" -ge 13 ]] || fail '需要 macOS 13 或更新版本。'
[[ $EUID -ne 0 && "$HOME" == /* && "$HOME" != / ]] || fail '请使用普通 Mac 用户运行，无需 sudo。'
root="$HOME/Applications"
dest="$root/Touch Bar pulse最终版.app"
mtmr=""
for candidate in "$root/MTMR.app" "/Applications/MTMR.app"; do
  if [[ -e "$candidate" || -L "$candidate" ]]; then
    verify_mtmr "$candidate"
    mtmr="$candidate"
    break
  fi
done
if [[ -n "$mtmr" ]]; then echo "复用 $mtmr"; else echo '缺少 MTMR，安装时将下载官方 0.29.1 版。'; fi
if [[ -e "$dest" || -L "$dest" ]]; then
  verify_pulse "$dest"
  echo "复用 $dest"
else
  echo "待安装 $dest"
fi
if [[ -f "$HOME/Library/Application Support/MTMR/items.json" ]]; then
  echo '检测到现有 MTMR 配置，安装脚本不会改写它。'
fi
if [[ "$mode" == --verify ]]; then
  [[ -d "$dest" && -n "$mtmr" ]] || fail '安装尚未完成。'
  echo 'Pulse 和 MTMR 均已安装并通过校验。'
  exit 0
fi
if [[ ! -d "$dest" ]]; then
  [[ -f Pulse/build.sh && -f Pulse/Lyrics.swift ]] || fail '请下载完整项目，在项目根目录运行脚本。'
  xcode-select -p >/dev/null 2>&1 && xcrun --find swiftc >/dev/null 2>&1 || fail '请运行 xcode-select --install，完成 Apple 命令行工具安装后再试。'
fi
if [[ ! -x /opt/homebrew/bin/media-control && ! -x /usr/local/bin/media-control ]]; then
  echo '可选功能：网易云精确进度需要 media-control。基础布局可直接使用。'
fi
if [[ "$mode" == --check ]]; then exit 0; fi
mkdir -p "$root"
tmp=$(mktemp -d "$root/.pulse-install.XXXXXXXX")
volume="$tmp/volume"
mounted=0
cleanup() {
  if [[ $mounted == 1 ]]; then
    hdiutil detach "$volume" >/dev/null 2>&1 || { echo "请在访达中推出 $volume" >&2; return; }
  fi
  if ! mount | grep -F " on $volume (" >/dev/null; then
    rm -rf "$tmp"
  fi
}
trap cleanup EXIT
if [[ -z "$mtmr" ]]; then
  echo '正在下载 MTMR 并核对 SHA-256…'
  curl -fsSL --proto '=https' --proto-redir '=https' --retry 2 --max-time 120 'https://github.com/Toxblh/MTMR/releases/download/v0.29.1/MTMR.0.29.1.dmg' -o "$tmp/mtmr.dmg" || fail '无法下载 MTMR，请检查网络。'
  [[ "$(shasum -a 256 "$tmp/mtmr.dmg" | cut -d' ' -f1)" == 99186cef98284fbb01ce44fa4ee34db83b9acca83d6318a3056e5a278512ab46 ]] || fail 'MTMR 下载文件校验失败。'
  mkdir "$volume"
  hdiutil attach -readonly -nobrowse -mountpoint "$volume" "$tmp/mtmr.dmg" >/dev/null
  mounted=1
  ditto "$volume/MTMR.app" "$tmp/MTMR.app"
  verify_mtmr "$tmp/MTMR.app"
  spctl --assess --type execute "$tmp/MTMR.app" || fail 'macOS 未通过 MTMR 安全检查，已停止。'
  hdiutil detach "$volume" >/dev/null
  mounted=0
  mtmr="$root/MTMR.app"
fi
if [[ ! -d "$dest" ]]; then
  echo '正在本机编译 Touch Bar pulse最终版…'
  PULSE_OUT="$tmp/Pulse.app" bash Pulse/build.sh
  verify_pulse "$tmp/Pulse.app"
fi
place_app() {
  [[ ! -e "$2" && ! -L "$2" ]] || fail "目标已存在，未覆盖 $2"
  mv -n "$1" "$2"
  [[ ! -e "$1" ]] || fail "安装位置发生变化，未覆盖 $2"
}
if [[ -d "$tmp/MTMR.app" ]]; then place_app "$tmp/MTMR.app" "$mtmr"; fi
if [[ -d "$tmp/Pulse.app" ]]; then place_app "$tmp/Pulse.app" "$dest"; fi
verify_pulse "$dest"
verify_mtmr "$mtmr"
echo "已安装并校验 $dest"
if [[ "$mode" == --install ]]; then
  [[ ! -e "$HOME/Library/Application Support/TouchBar Pulse/LivePreview/original.json" ]] || fail '检测到未结束的实体预览。已安装，暂不启动。请先在原版 Pulse 结束预览。'
  open "$mtmr"
  for i in {1..20}; do
    [[ -f "$HOME/Library/Application Support/MTMR/items.json" ]] && break
    sleep 0.25
  done
  open "$dest"
  echo '请在「使用引导」查看 MTMR 状态。按键需要时由你确认辅助功能与自动化权限。歌词无需录屏。'
fi
