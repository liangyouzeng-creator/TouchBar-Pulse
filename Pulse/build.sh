#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out="${PULSE_OUT:-TouchBar Pulse 0.9.0.app}"
mkdir -p "$out/Contents/"{MacOS,Resources}
cat > "$out/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.touchbar.pulse.v090</string>
<key>CFBundleIconFile</key><string>Pulse.icns</string>
<key>CFBundleName</key><string>TouchBar Pulse</string>
<key>CFBundleExecutable</key><string>Pulse</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.9.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
export MACOSX_DEPLOYMENT_TARGET=13.0
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/Pulse.iconset"
swift Pulse/Icon.swift "$tmp/Pulse.iconset"
iconutil -c icns "$tmp/Pulse.iconset" -o "$out/Contents/Resources/Pulse.icns"
cp mem_touchbar.sh ssd_touchbar.sh "$out/Contents/Resources/"
cp -R Vendor/Licenses "$out/Contents/Resources/"
for cpu in ${PULSE_ARCHS:-$(uname -m)}; do
  case "$cpu" in arm64|x86_64) ;; *) exit 2;; esac
  target="$cpu-apple-macos13.0"
  swiftc -target "$target" -O Pulse/Lyrics.swift -o "$tmp/lyrics.$cpu"
  clang -target "$target" -O2 monitor.c -framework IOKit -framework CoreFoundation -o "$tmp/monitor.$cpu"
  mkdir "$tmp/$cpu"
  for src in Vendor/HapticKey/*.m; do
    clang -target "$target" -c -O2 -fmodules -fobjc-arc -IVendor/HapticKey "$src" -o "$tmp/$cpu/$(basename "$src" .m).o"
  done
  swiftc -target "$target" -import-objc-header Vendor/HapticKey/PulseHapticBridge.h Pulse/Arcade.swift "$tmp/$cpu"/*.o -F/System/Library/PrivateFrameworks -framework DFRFoundation -framework MultitouchSupport -framework IOKit -framework AudioToolbox -framework SpriteKit -framework AVFoundation Pulse/Widgets.swift Pulse/Ring.swift Pulse/Config.swift Pulse/Options.swift Pulse/Services.swift Pulse/Preview.swift Pulse/Editor.swift Pulse/Views.swift -o "$tmp/Pulse.$cpu"
done
lipo -create "$tmp"/Pulse.*64 -output "$out/Contents/MacOS/Pulse"
for name in lyrics monitor; do
  lipo -create "$tmp"/"$name".*64 -output "$out/Contents/Resources/$name"
  codesign -fs - "$out/Contents/Resources/$name"
done
cp THIRD_PARTY_NOTICES.md "$out/Contents/Resources/"
codesign -fs - "$out"
