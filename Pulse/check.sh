#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
cp -R "${PULSE_OUT:-TouchBar Pulse 0.9.0.app}/Contents/Resources/." "$dir/"
"$dir/lyrics" test
swiftc -D CHECKS Pulse/Widgets.swift Pulse/Ring.swift Pulse/Config.swift Pulse/Options.swift Pulse/Checks.swift -o "$dir/check"
"$dir/check"
