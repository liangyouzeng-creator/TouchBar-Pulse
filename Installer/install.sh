#!/bin/bash
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
cd "$(dirname "$0")"
root="$HOME/Applications"
dest="$root/TouchBar Pulse 0.9.0.app"
mtmr=""
fail() { printf '%s\n' "$*" >&2; exit 1; }
info() { /usr/libexec/PlistBuddy -c "Print :$2" "$1/Contents/Info.plist" 2>/dev/null; }
[[ "$(uname -s)" == Darwin && "$(sw_vers -productVersion | cut -d. -f1)" -ge 13 ]] || fail '需要 macOS 13 或更新版本。'
for app in "$root/MTMR.app" "/Applications/MTMR.app"; do
  if [[ -e "$app" || -L "$app" ]]; then
    [[ "$(info "$app" CFBundleIdentifier)" == Toxblh.MTMR && -x "$app/Contents/MacOS/MTMR" ]] || fail "已有同名应用，请先核对 $app"
    mtmr="$app"
    break
  fi
done
[[ -n "$mtmr" ]] && echo "复用 $mtmr" || echo '将下载 MTMR 0.29.1（约 3 MB）。'
if [[ -e "$dest" || -L "$dest" ]]; then
  [[ ! -L "$dest" && "$(info "$dest" CFBundleIdentifier)" == local.touchbar.pulse.v090 && "$(info "$dest" CFBundleShortVersionString)" == 0.9.0 ]] || fail "目标已占用，未覆盖 $dest"
  codesign --verify --deep --strict "$dest" || fail '已有应用校验失败，未覆盖。'
  echo "已安装 $dest"
else
  echo "目标 $dest"
fi
[[ ! -f "$HOME/Library/Application Support/MTMR/items.json" ]] || echo '检测到现有 MTMR 配置。安装器不会改写该文件。'
case "${1:---check}" in
  --check) exit 0;;
  --install|--no-launch) ;;
  *) fail '请使用 --check、--install 或 --no-launch';;
esac
[[ $EUID -ne 0 ]] || fail '请使用普通 Mac 用户运行，不要使用 sudo。'
mkdir -p "$root"
tmp=$(mktemp -d "$root/.pulse-install.XXXXXXXX")
mount="$tmp/volume"
mounted=0
cleanup() {
  if [[ $mounted == 1 ]]; then
    hdiutil detach "$mount" >/dev/null 2>&1 || return 0
  fi
  if ! mount | grep -Fq " on $mount ("; then rm -rf "$tmp"; fi
}
trap cleanup EXIT
if [[ ! -e "$dest" ]]; then
  if [[ -d Pulse.app ]]; then
    ditto Pulse.app "$tmp/Pulse.app"
  else
    [[ -f ../Pulse/build.sh ]] || fail '缺少安装文件，请重新下载安装包。'
    xcode-select -p >/dev/null 2>&1 && xcrun --find swiftc >/dev/null 2>&1 || fail '源码构建需要 Apple 命令行工具。运行 xcode-select --install，完成后重试。'
    echo '正在本机构建，请稍候…'
    PULSE_ARCHS="$(uname -m)" PULSE_OUT="$tmp/Pulse.app" bash ../Pulse/build.sh
  fi
  [[ "$(info "$tmp/Pulse.app" CFBundleIdentifier)" == local.touchbar.pulse.v090 ]] || fail 'Pulse 身份不匹配。'
  codesign --verify --deep --strict "$tmp/Pulse.app" || fail 'Pulse 文件不完整。'
fi
if [[ -z "$mtmr" ]]; then
  echo '正在获取并校验官方 MTMR…'
  curl -fsSL --proto '=https' --proto-redir '=https' --retry 2 --max-time 120 'https://github.com/Toxblh/MTMR/releases/download/v0.29.1/MTMR.0.29.1.dmg' -o "$tmp/mtmr.dmg" || fail '无法下载 MTMR。检查网络或先安装官方 MTMR 后重试。'
  [[ "$(shasum -a 256 "$tmp/mtmr.dmg" | cut -d' ' -f1)" == 99186cef98284fbb01ce44fa4ee34db83b9acca83d6318a3056e5a278512ab46 ]] || fail 'MTMR 下载文件校验失败。'
  mkdir -p "$mount"
  hdiutil attach -readonly -nobrowse -mountpoint "$mount" "$tmp/mtmr.dmg" >/dev/null
  mounted=1
  ditto "$mount/MTMR.app" "$tmp/MTMR.app"
  codesign --verify --deep --strict "$tmp/MTMR.app"
  spctl --assess --type execute "$tmp/MTMR.app" || fail 'macOS 未通过 MTMR 安全检查。'
  [[ "$(info "$tmp/MTMR.app" CFBundleIdentifier)" == Toxblh.MTMR ]] || fail 'MTMR 身份不匹配。'
  mtmr="$root/MTMR.app"
  [[ ! -e "$mtmr" && ! -L "$mtmr" ]] || fail '已存在 MTMR，请重试。'
  mv -n "$tmp/MTMR.app" "$mtmr"
fi
if [[ -d "$tmp/Pulse.app" ]]; then
  [[ ! -e "$dest" && ! -L "$dest" ]] || fail '安装位置发生变化，请重试。'
  mv -n "$tmp/Pulse.app" "$dest"
fi
echo '安装完成。打开「使用引导」查看权限清单。'
if [[ "$1" == --install ]]; then
  [[ ! -e "$HOME/Library/Application Support/TouchBar Pulse/LivePreview/original.json" ]] || fail '已安装，暂不打开。请先在旧版关闭实体预览，再打开新版。'
  open "$mtmr"
  for i in {1..20}; do
    [[ -f "$HOME/Library/Application Support/MTMR/items.json" ]] && break
    sleep 0.25
  done
  open "$dest"
fi
