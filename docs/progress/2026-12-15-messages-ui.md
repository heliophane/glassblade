# Messages-style navigation and drafts

The native preview now uses one searchable conversation list with round
avatars, timestamps, two-line previews and filters for rooms, direct
messages and local favorites. The sample Design Team space follows
[Twayblade’s conversation example](../screenshots/chat.png). Group
messages show author names and avatars. Consecutive messages from the same
author within five minutes share a visual group until the day changes.
The draft field, actions and emoji picker use separate floating controls.
Message content stays on ordinary surfaces.

⌘N opens a recipient field. Choose an existing sample by typing its name
and pressing Return or by using the plus menu. The selected conversation
keeps its own draft. Cancel returns to the previous selection. The new
message view keeps the recipient field below the toolbar because the native
toolbar overflow menu hid it at narrow sizes.

Calls are deferred in the [native plan](../../PLAN.md). The Swift package
has no call controls, permissions or media dependency. Rust core still
depends on media. The shared Rust crates and GPUI client are unchanged.

## Checks

Apple M5, macOS 27.2.1, Swift 6.4.2, SDK 27.2, Apple Command Line Tools.

- `bash macos/build-glassblade.sh` built the arm64 release bundle.
  Strict ad hoc signature verification passed. The bundle used 876 KiB
  on disk. The same two unused linker search path warnings remain.
- Nine Swift Testing tests passed, including the new filters, recipient
  cancellation, draft isolation, preview wording and message grouping
  cases. SwiftPM failed to discover TestingMacros automatically. The
  [explicit plugin command](../../DEVELOPMENT.md#native-offline-preview)
  passed using the installed Apple plugin. Swift format lint passed with
  four spaces and 110 columns.
- A temporary AppKit harness checked the sample UI at 1000 × 680 and
  680 × 492 points. Synthetic ⌘N focused the recipient field, typing a
  sample name narrowed the list to one row and Return selected it. ⌘K
  focused search after switching rooms and ⌘I presented conversation info.
  The timeline is clipped to keep messages clear of the title.
- Five runs of `xcrun swift macos/measure-launch.swift` recorded 369, 296,
  298, 336 and 298 ms to an on-screen window. These are fresh processes
  with system caches available. Cold boot and input readiness remain
  unmeasured.

## Remaining checks

No Rust checks or Matrix integration ran. No account, sending, sync or
interoperability is implemented in the preview. Favorites and drafts are
local until quit. Verify the composited glass appearance, contrast, light
and dark modes, reduced effects, VoiceOver, physical keyboard navigation
and emoji insertion on hardware. AppKit view-cache captures omit system
materials and cannot establish final visual acceptance.
