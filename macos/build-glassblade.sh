#!/bin/bash
# Build the native SwiftUI client. macos/build.sh belongs to Twayblade.
set -euo pipefail
cd "$(dirname "$0")"

if [[ $# -gt 1 || ( $# -eq 1 && $1 != --run ) ]]; then
    echo "Usage: $0 [--run]" >&2
    exit 2
fi

(cd .. && cargo build --locked -p glassblade-ffi --release)
xcrun swift build -c release --arch arm64
bin=$(xcrun swift build -c release --arch arm64 --show-bin-path)
app="$PWD/build/Glassblade.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Frameworks"
lib="$app/Contents/Frameworks/libglassblade_ffi.dylib"
install -m 755 ../target/release/libglassblade_ffi.dylib "$lib"
xcrun strip -x "$lib"
codesign --force --sign - "$lib"
cp Glassblade-Info.plist "$app/Contents/Info.plist"
bash package-icon.sh "$app/Contents"
install -m 755 "$bin/Glassblade" "$app/Contents/MacOS/Glassblade"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "$app"

if [[ ${1:-} == --run ]]; then
    open "$app"
fi
