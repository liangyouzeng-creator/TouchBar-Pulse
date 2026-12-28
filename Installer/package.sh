#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p dist
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
app="$tmp/image/安装 TouchBar Pulse.app"
r="$app/Contents/Resources"
mkdir -p "$r" "$app/Contents/MacOS"
if [[ -n "${VERIFIED_APP:-}" ]]; then
  codesign --verify --deep --strict "$VERIFIED_APP"
  ditto "$VERIFIED_APP" "$r/Pulse.app"
else
  PULSE_ARCHS="arm64 x86_64" PULSE_OUT="$r/Pulse.app" bash Pulse/build.sh
fi
for binary in MacOS/Pulse Resources/monitor Resources/lyrics; do
  archs=" $(lipo -archs "$r/Pulse.app/Contents/$binary") "
  [[ "$archs" == *" arm64 "* && "$archs" == *" x86_64 "* ]] || exit 1
done
cp "$r/Pulse.app/Contents/Resources/Pulse.icns" "$r/"
cp Installer/install.sh "$r/"
cp "$r/Pulse.app/Contents/Info.plist" "$app/Contents/"
plutil -replace CFBundleIdentifier -string local.touchbar.pulse.setup "$app/Contents/Info.plist"
plutil -replace CFBundleName -string "安装 TouchBar Pulse" "$app/Contents/Info.plist"
plutil -replace CFBundleExecutable -string Setup "$app/Contents/Info.plist"
for cpu in arm64 x86_64; do
  swiftc -parse-as-library -target "$cpu-apple-macos13.0" Installer/Setup.swift -o "$tmp/Setup.$cpu"
done
lipo -create "$tmp"/Setup.* -output "$app/Contents/MacOS/Setup"
codesign -fs - "$app"
codesign --verify --deep --strict "$app"
hdiutil create -quiet -ov -volname "TouchBar Pulse" -srcfolder "$tmp/image" -format UDZO "dist/TouchBar-Pulse-0.9.0-universal.dmg"
(cd dist && shasum -a 256 TouchBar-Pulse-0.9.0-universal.dmg > SHA256SUMS)
