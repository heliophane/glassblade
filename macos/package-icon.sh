#!/bin/bash
# Run after copying Info.plist and before signing the native bundle.
set -euo pipefail
contents="${1:?Expected path to app Contents directory}"
resources="$contents/Resources"
mkdir -p "$resources"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

if xcrun --find actool >/dev/null 2>&1; then
    xcrun actool ../Glassblade.icon --compile "$resources" --platform macosx \
        --minimum-deployment-target 26.0 --target-device mac --app-icon Glassblade \
        --output-partial-info-plist "$tmp/icon.plist"
    /usr/libexec/PlistBuddy -c "Merge '$tmp/icon.plist'" "$contents/Info.plist"
    test -s "$resources/Assets.car"
else
    # Standalone Command Line Tools lack actool. Use the Icon Composer export.
    rm -f "$resources/Assets.car"
    setdir="$tmp/Glassblade.iconset"
    mkdir "$setdir"
    for size in 16 32 128 256 512; do
        sips -Z "$size" Glassblade.png --out "$setdir/icon_${size}x${size}.png" >/dev/null
        sips -Z "$((size * 2))" Glassblade.png --out "$setdir/icon_${size}x${size}@2x.png" >/dev/null
    done
    iconutil -c icns "$setdir" -o "$resources/Glassblade.icns"
fi
test -s "$resources/Glassblade.icns"
