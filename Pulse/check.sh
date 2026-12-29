#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
cp -R "${PULSE_OUT:-Touch Bar pulse最终版.app}/Contents/Resources/." "$dir/"
# Frequent polling must not start a screen capture when player metadata is missing.
if otool -L "$dir/lyrics" | grep -q 'ScreenCaptureKit'; then
  echo "Unexpected screen capture dependency in lyrics" >&2
  exit 1
fi
"$dir/lyrics" test
swiftc -D CHECKS Pulse/Widgets.swift Pulse/Ring.swift Pulse/Config.swift Pulse/Options.swift Pulse/Checks.swift -o "$dir/check"
"$dir/check"
