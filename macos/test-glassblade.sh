#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
args=(--locked --release -p glassblade-ffi)
if [[ ${GLASSBLADE_INTEGRATION:-} == 1 || ${GLASSBLADE_BROWSER_INTEGRATION:-} == 1 ]]; then
    args+=(--features local-fixture)
fi
cargo build "${args[@]}"
flags=(--arch arm64 --disable-xctest --enable-swift-testing)
plugin="$(xcode-select -p)/usr/lib/swift/host/plugins/testing/libTestingMacros.dylib"
if [[ -f "$plugin" ]]; then
    flags+=(-Xswiftc -load-plugin-library -Xswiftc "$plugin")
fi
xcrun swift test --package-path macos \
    "${flags[@]}" "$@"
