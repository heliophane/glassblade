#!/bin/bash
# Build the native SwiftUI client. macos/build.sh belongs to Twayblade.
set -euo pipefail
cd "$(dirname "$0")"

if [[ $# -gt 1 || ( $# -eq 1 && $1 != --run ) ]]; then
    echo "Usage: $0 [--run]" >&2
    exit 2
fi

version="${GLASSBLADE_VERSION:-}"
if [[ -n "$version" && ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$ ]]; then
    echo "GLASSBLADE_VERSION is not a valid release version: $version" >&2
    exit 2
fi

build_number="${GLASSBLADE_BUILD_NUMBER:-}"
if [[ -n "$build_number" && ! "$build_number" =~ ^[0-9]+(\.[0-9]+)*$ ]]; then
    echo "GLASSBLADE_BUILD_NUMBER must be numeric: $build_number" >&2
    exit 2
fi

identity="${GLASSBLADE_SIGN_IDENTITY:--}"

(cd .. && cargo build --locked -p glassblade-ffi --release)
xcrun swift build -c release --arch arm64
bin=$(xcrun swift build -c release --arch arm64 --show-bin-path)
app="$PWD/build/Glassblade.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Frameworks"

lib="$app/Contents/Frameworks/libglassblade_ffi.dylib"
install -m 755 ../target/release/libglassblade_ffi.dylib "$lib"
xcrun strip -x "$lib"
codesign --force --sign "$identity" "$lib"

cp Glassblade-Info.plist "$app/Contents/Info.plist"
if [[ -n "$version" ]]; then
    # CFBundleShortVersionString takes only the numeric prefix ("0.1.0-alpha.1" -> "0.1.0").
    /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${version%%[-+]*}" "$app/Contents/Info.plist"
fi
if [[ -n "$build_number" ]]; then
    /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $build_number" "$app/Contents/Info.plist"
fi

bash package-icon.sh "$app/Contents"

exe="$app/Contents/MacOS/Glassblade"
install -m 755 "$bin/Glassblade" "$exe"
xcrun strip -x "$exe"

codesign --force --sign "$identity" "$app"
codesign --verify --strict --deep "$app"
echo "$app"

if [[ ${1:-} == --run ]]; then
    open "$app"
fi
