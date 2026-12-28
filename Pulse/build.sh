#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out="${PULSE_OUT:-TouchBar Pulse 0.8.1.app}"
mkdir -p "$out/Contents/"{MacOS,Resources}
cat > "$out/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.touchbar.pulse.v081</string>
<key>CFBundleIconFile</key><string>Pulse.icns</string>
<key>CFBundleName</key><string>TouchBar Pulse</string>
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
swiftc Pulse/Widgets.swift Pulse/Ring.swift Pulse/Config.swift Pulse/Options.swift Pulse/Services.swift Pulse/Preview.swift Pulse/Editor.swift Pulse/Views.swift -o "$out/Contents/MacOS/Pulse"
cp THIRD_PARTY_NOTICES.md "$out/Contents/Resources/"
codesign -fs - "$out"
