# First native conversation window

The [Swift package](../../macos/Package.swift) now builds an arm64 macOS 26+
offline preview. It has no third-party dependencies. The separate
[build helper](../../macos/build-glassblade.sh) creates a local ad hoc signed
Glassblade bundle. The GPUI client, Twayblade packaging and Rust workspace
are unchanged.

The SwiftUI split view has a searchable sidebar, conversation info popover,
lazy message history with stable IDs, jump to latest and in-memory drafts.
The system supplies the navigation materials. The floating draft bar and
jump button share a glass container. Messages and room rows have no glass
effects. Samples are labeled Offline Preview. No accounts, secrets or
network connections are used. Copy Draft is an explicit pasteboard action.

## Compilation and offline checks

Apple M5, macOS 27.2.1, Apple Command Line Tools, SDK 27.2 and Swift 6.4.2.
Full Xcode was unavailable. The toolchain lacks the SwiftUI macro plugin,
so the views use the SwiftUI State property wrapper through a type alias.

- `bash -n macos/build-glassblade.sh`, plist validation and
  `bash macos/build-glassblade.sh` passed. The executable is arm64.
  `codesign --verify --strict` passed. The release bundle occupied 560 KiB
  on disk. The linker warned about two absent Command Line Tools search
  paths for libraries and frameworks.
- `xcrun swift test --package-path macos --arch arm64 --disable-xctest --enable-swift-testing`
  passed five Swift Testing cases. Coverage includes empty state, name and
  topic filtering, no match, draft isolation across duplicate names and
  stable sample identities. Swift format lint passed with four-space
  indentation and 110-column lines.
- A temporary local AppKit harness exercised the sample views at 1000 × 680
  and 680 × 492 points. A three-column version clipped at minimum width,
  so conversation info now uses a popover. Synthetic ⌘K moved focus to a
  field editor and ⌘I presented a popover. A filtered-list reset triggered
  an AppKit table delegate warning. Separating flat search results from the
  grouped sidebar removed the warning on rerun. View-cache captures omit
  composited materials and cannot validate the final glass appearance.

## Launch baseline

Five runs of `xcrun swift macos/measure-launch.swift` measured 271, 273, 276,
263 and 268 ms from spawning the release executable to detection of an
on-screen window (median 271 ms). These are fresh processes on the same
logged-in Mac with caches available. See the [measurement method](../../DEVELOPMENT.md#launch-timing).
The goal of a responsive cold launch under two seconds remains unverified.

## Remaining work

- Rust compilation and workspace checks were not run. Nix is absent and
  no Rust sources changed. The first native milestone still needs the FFI
  adapter, isolated account, bounded room and timeline subscriptions,
  cancellation and stale-update checks across the boundary.
- No live Matrix, interoperability, sending, encryption, pagination or call
  tests ran. Sample drafts disappear on quit.
- Verify cold launch after reboot, input readiness, scrolling, keyboard
  navigation, VoiceOver, contrast, both appearances, Reduce Transparency
  and Reduce Motion on hardware. Repeat performance checks with Rust linked.
