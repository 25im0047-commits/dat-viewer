#!/bin/bash
set -eu
# Isolate stale duplicate CLT module maps without modifying the toolchain.
flags=(-target arm64-apple-macos14.0 -swift-version 5)
inc="$(xcode-select -p)/usr/include/swift"
if grep -qs 'module SwiftBridging ' "$inc/module.modulemap" && grep -qs 'module SwiftBridging ' "$inc/bridging.modulemap"; then
    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT
    touch "$tmp/empty"
    printf '{"version":0,"roots":[{"type":"file","name":"%s/module.modulemap","external-contents":"%s/empty"}]}' "$inc" "$tmp" > "$tmp/overlay.json"
    flags+=(-vfsoverlay "$tmp/overlay.json" -Xcc -ivfsoverlay -Xcc "$tmp/overlay.json")
fi
xcrun swiftc "${flags[@]}" "$@"
