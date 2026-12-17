#!/usr/bin/env bash
# Packs a built Glassblade.app into a compressed disk image with an
# Applications shortcut, for direct downloads and the Homebrew cask.
#
#     GLASSBLADE_VERSION=0.1.0-alpha.1 bash macos/build-glassblade.sh
#     GLASSBLADE_VERSION=0.1.0-alpha.1 bash macos/make-glassblade-dmg.sh \
#         [path/to/Glassblade.app] [output.dmg]
#
# The image is ad hoc signed unless GLASSBLADE_SIGN_IDENTITY was provided
# when building Glassblade.app. Uses only hdiutil and ditto, which ship with
# macOS. macos/make-dmg.sh belongs to Twayblade.
set -euo pipefail
cd "$(dirname "$0")/.."

app="${1:-macos/build/Glassblade.app}"
exe="$app/Contents/MacOS/Glassblade"
dylib="$app/Contents/Frameworks/libglassblade_ffi.dylib"

if [[ ! -x "$exe" || ! -f "$dylib" ]]; then
    echo "make-glassblade-dmg: incomplete app bundle at $app; run macos/build-glassblade.sh first" >&2
    exit 1
fi

version="${GLASSBLADE_VERSION:-$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")}"
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$ ]]; then
    echo "make-glassblade-dmg: invalid version '$version'" >&2
    exit 2
fi

arch="$(/usr/bin/lipo -archs "$exe" | tr ' ' '-')"
if [[ "$arch" != "arm64" ]]; then
    echo "make-glassblade-dmg: expected arm64 executable, found '$arch'" >&2
    exit 1
fi

out="${2:-dist/Glassblade-$version-$arch.dmg}"

stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
# ditto keeps the bundle's symlinks, extended attributes and signature.
/usr/bin/ditto "$app" "$stage/Glassblade.app"
ln -s /Applications "$stage/Applications"

mkdir -p "$(dirname "$out")"
rm -f "$out"
/usr/bin/hdiutil create -quiet -volname "Glassblade $version" -srcfolder "$stage" \
    -fs HFS+ -format UDZO -imagekey zlib-level=9 "$out"
/usr/bin/hdiutil verify -quiet "$out"
echo "$out"
