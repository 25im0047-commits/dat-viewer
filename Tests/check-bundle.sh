#!/bin/bash
set -euo pipefail
app="$1"
bin="$app/Contents/MacOS/DATViewer"
min=$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$app/Contents/Info.plist")
[[ "$min" == 12.0 ]] || { echo "Minimum OS in Info.plist is $min" >&2; exit 1; }
xcrun lipo "$bin" -verify_arch arm64 x86_64
for arch in arm64 x86_64; do
    target=$(xcrun vtool -arch "$arch" -show-build "$bin" | awk '$1=="minos"{print $2}')
    [[ "$target" == "$min" ]] || { echo "Unexpected $arch minimum OS: $target" >&2; exit 1; }
    echo "PASS $arch minimum macOS $target"
done
