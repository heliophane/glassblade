# Glassblade on macOS

Glassblade is the native macOS experiment in this fork of
[zerw0/twayblade](https://github.com/zerw0/twayblade). This document describes
the **proposed** SwiftUI/AppKit client on Apple silicon. The inherited
[GPUI app](GPUI.md) is the only executable in the Rust workspace today.

## Dependency direction

```text
Glassblade (planned)                      Twayblade (existing)
SwiftUI + AppKit                          crates/app (GPUI + GPUI Kit)
       │                                            │
Swift bindings → Rust FFI adapter                   │
                       └──────────┬─────────────────┘
                              crates/core
                          Matrix SDK and SDK UI
                            /              \
                  crates/platform       crates/media
                  Keychain, OS I/O      LiveKit, libwebrtc
```

Keep the adapter outside [core](../../crates/core/src/lib.rs). Decide between
UniFFI and a small C ABI when implementing the first Swift caller. The adapter
should depend on the Rust libraries directly. Linking the GPUI executable or
exporting its whole [backend snapshot](../../crates/app/src/backend.rs) would
couple the Mac client to the other frontend’s rendering and preferences.

| Owner | Responsibilities |
| --- | --- |
| Rust core | Matrix networking, discovery, authentication, sync, room state, membership, timelines, send queue, encrypted stores, verification, recovery and MatrixRTC signalling |
| Rust platform and media | Keychain access, notification delivery, media permissions, capture, encrypted LiveKit media and bounded frame handles |
| FFI adapter | Own Rust tasks and opaque handles, translate typed commands and results, bound delivery, cancel subscriptions and release resources |
| SwiftUI and AppKit | Window lifecycle, selection, drafts, menus, user-facing errors, focus, accessibility and rendering on the main actor |

## First end-to-end path

1. Give Swift an opaque account handle backed by [Rust authentication](../../crates/core/src/auth.rs).
   Keep the client, session and store passphrase in Rust. Use an isolated
   account and storage location for development. Never open an installed
   Twayblade session as an implicit migration.
2. Subscribe to [`Account::room_updates`](../../crates/core/src/rooms.rs).
   Project the account instance, sync status and just the room fields needed
   for the sidebar. Keep stable room IDs even when display names collide.
3. On selection, cancel the previous observation and advance a generation.
   Use [`select_room` and `conversation_updates`](../../crates/core/src/conversation.rs)
   to observe the selected timeline. Discard results for any earlier account
   or generation before updating the view.
4. Keep SDK work on Rust workers. Coalesce replaceable snapshots and preserve
   ordered results for commands. Do not drop individual timeline changes
   unless a complete replacement supersedes them. Associate errors with the
   request that produced them. Swift chooses how to explain them.
5. On sign-out, cancel subscriptions and release their handles. Test rapid
   room switches, late callbacks, cancellation during startup and repeated
   teardown across the actual Swift boundary.

No Matrix SDK objects or secrets belong in presentation records. Keep OAuth
and SSO in the system browser with callback validation and PKCE for OAuth.
Use Keychain for secrets and the SDK’s encrypted stores. Keep message bodies,
tokens, recovery material and callback URLs out of diagnostics.

For [calls](CALLS.md), transfer participant state separately from media.
Read video through a bounded latest-frame handle and retire it with the
track. The final Mac executable must retain libwebrtc’s Objective-C categories
with `-ObjC`. Verify message E2EE and media frame E2EE independently.

## Native window and materials

Use a SwiftUI `NavigationSplitView` for room navigation and conversation
detail. Prefer native toolbars, menus, sheets and `.searchable`. Use AppKit
when the window, responder chain or text input needs it. Keep long timelines
virtualized and preserve the visible message when older history loads.

| Surface | Treatment |
| --- | --- |
| Standard navigation and toolbar controls | Rely on the system appearance. Do not add another glass background. |
| Custom floating navigation or call controls | Apply Apple’s `glassEffect` once. Group related controls in a `GlassEffectContainer` without adding another glass layer. |
| Scrollable room lists, message history, bubbles, attachments and call video | Use ordinary content surfaces. Never apply glass to the list, its rows or its background. |

Use the real Liquid Glass APIs in the macOS 26 or newer SDK. Avoid simulated
blur and glass-on-glass compositions. Exercise resizing, keyboard traversal,
VoiceOver, light and dark appearances, increased contrast, Reduce Motion and
Reduce Transparency on physical hardware.

## Upstream review

Keep shared service changes independently testable. When a capability lives
in the GPUI backend, first identify the smallest UI-independent piece needed
by both clients. Extract only that piece, preserve existing GPUI behavior,
then add bindings and the Swift caller separately. Leave upstream product
identifiers, updater, packaging and third-party patches alone.
