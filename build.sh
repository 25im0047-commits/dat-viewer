#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
dest="${1:-$PWD/build}"
mkdir -p "$dest"
dest="$(cd "$dest" && pwd -P)"
d="$(mktemp -d)"
trap 'rm -rf "$d"' EXIT
a="$d/DAT Viewer.app"
mkdir -p "$a/Contents/MacOS" "$a/Contents/Resources/ja.lproj" "$d/Viewer.iconset"
cp Resources/Info.plist "$a/Contents/"
for arch in arm64 x86_64; do
    DAT_ARCH="$arch" ./compiler.sh -O -whole-module-optimization -module-name DATViewer Core/*.swift App/*.swift -o "$d/DATViewer-$arch"
done
xcrun lipo -create "$d/DATViewer-arm64" "$d/DATViewer-x86_64" -output "$a/Contents/MacOS/DATViewer"
./compiler.sh Resources/Icon.swift -o "$d/make-icon"
"$d/make-icon" "$d/Viewer.iconset"
iconutil -c icns "$d/Viewer.iconset" -o "$a/Contents/Resources/Viewer.icns"
codesign --force --sign "${SIGN_IDENTITY:--}" --timestamp=none --options runtime --entitlements Resources/Sandbox.plist "$a"
codesign --verify --all-architectures --strict --deep "$a"
./Tests/check-bundle.sh "$a"
if [[ -e "$dest/DAT Viewer.app" ]]; then
    echo "Destination already contains DAT Viewer.app. Choose a fresh folder." >&2
    exit 1
fi
ditto "$a" "$dest/DAT Viewer.app"
if [[ "${2:-}" == "--dmg" ]]; then
    mkdir "$d/image"
    mv "$a" "$d/image/"
    ln -s /Applications "$d/image/Applications"
    hdiutil create -volname 'DAT Viewer' -fs HFS+ -format UDZO -srcfolder "$d/image" "$dest/DAT Viewer.dmg"
    hdiutil verify "$dest/DAT Viewer.dmg"
fi
