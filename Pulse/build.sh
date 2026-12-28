#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out="${PULSE_OUT:-Touch Bar pulse最终版.app}"
mkdir -p "$out/Contents/"{MacOS,Resources}
cat > "$out/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.touchbar.pulse.v081</string>
<key>CFBundleIconFile</key><string>Pulse.icns</string>
<key>CFBundleName</key><string>Touch Bar pulse最终版</string>
<key>CFBundleDisplayName</key><string>Touch Bar pulse最终版</string>
<key>CFBundleExecutable</key><string>Pulse</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.8.1</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
export MACOSX_DEPLOYMENT_TARGET=13.0
swiftc -O Pulse/Lyrics.swift -o "$out/Contents/Resources/lyrics"
clang -O2 monitor.c -framework IOKit -framework CoreFoundation -o "$out/Contents/Resources/monitor"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/Pulse.iconset"
swift Pulse/Icon.swift "$tmp/Pulse.iconset"
iconutil -c icns "$tmp/Pulse.iconset" -o "$out/Contents/Resources/Pulse.icns"
cp mem_touchbar.sh ssd_touchbar.sh "$out/Contents/Resources/"
rm -rf "$out/Contents/Resources/Arcade" "$out/Contents/Resources/Licenses"
if [[ -d Vendor/Arcade ]]; then cp -R Vendor/Arcade "$out/Contents/Resources/Arcade"; fi
cp -R Vendor/Licenses "$out/Contents/Resources/Licenses"
for src in Vendor/HapticKey/*.m; do
  clang -c -O2 -fmodules -fobjc-arc -IVendor/HapticKey "$src" -o "$tmp/$(basename "$src" .m).o"
done
swiftc -import-objc-header Vendor/HapticKey/PulseHapticBridge.h \
  Pulse/Widgets.swift Pulse/Ring.swift Pulse/Config.swift Pulse/Options.swift Pulse/Services.swift Pulse/Preview.swift Pulse/Editor.swift Pulse/Arcade.swift Pulse/Views.swift \
  "$tmp"/*.o \
  -F/System/Library/PrivateFrameworks -framework DFRFoundation -framework MultitouchSupport -framework IOKit -framework AudioToolbox -framework SpriteKit -framework AVFoundation \
  -o "$out/Contents/MacOS/Pulse"
cp THIRD_PARTY_NOTICES.md "$out/Contents/Resources/"
codesign -fs - "$out"
