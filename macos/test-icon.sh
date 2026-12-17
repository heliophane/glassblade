#!/bin/bash
# Exercise native packaging without opening a Matrix profile or rebuilding Rust.
set -euo pipefail
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp Glassblade-Info.plist "$tmp/Info.plist"
bash package-icon.sh "$tmp"
icon=$(plutil -extract CFBundleIconFile raw "$tmp/Info.plist")
iconutil -c iconset "$tmp/Resources/${icon%.icns}.icns" -o "$tmp/check.iconset"
test -s "$tmp/check.iconset/icon_512x512@2x.png"
if xcrun --find actool >/dev/null 2>&1; then
    test "$(plutil -extract CFBundleIconName raw "$tmp/Info.plist")" = Glassblade
fi
