# Glassblade on macOS

Glassblade is the native macOS experiment in this fork of
[zerw0/twayblade](https://github.com/zerw0/twayblade). The [Swift package](../../macos/Package.swift)
links the Rust adapter on Apple silicon. The default window opens a
Glassblade profile. An explicit `--preview` launch uses in-memory sample
conversations without opening the profile. The upstream [GPUI app](GPUI.md)
remains a separate executable.

## Dependency direction

```text
Glassblade (SwiftUI + AppKit)           Twayblade (GPUI)
           │                                    │
       CGlassblade                              │
           │                                    │
   crates/glassblade-ffi                        │
           └────────────────┬───────────────────┘
                       crates/core
                  Matrix SDK and SDK UI
                    /             \
          crates/platform       crates/media (calls feature)
          Keychain, OS I/O      LiveKit, libwebrtc
```

The [C header](../../macos/Sources/CGlassblade/Glassblade.h) is the public
interface to the [adapter](../../crates/glassblade-ffi). The app bundles a
signed dynamic library. Neither the GPUI executable nor its backend snapshot
is part of the Swift target.

| Owner | Responsibilities |
| --- | --- |
| Rust core | Matrix networking, discovery, authentication, sync, room state, membership, timelines, send queue, encrypted stores, verification, recovery and MatrixRTC signalling |
| Rust platform and media | Keychain access, notification delivery, media permissions, capture, encrypted LiveKit media and bounded frame handles |
| FFI adapter | Own Rust tasks and opaque handles, translate typed commands and results, bound delivery, cancel subscriptions and release resources |
| SwiftUI and AppKit | Window lifecycle, selection, drafts, menus, user-facing errors, focus, accessibility and rendering on the main actor |

## Account and subscription lifetime

1. A [MatrixSession](../../macos/Sources/Glassblade/MatrixSession.swift) starts
   one opaque client off the main actor. Rust locks a dedicated Glassblade
   data directory and uses `dev.glassblade.matrix` in Keychain. No Twayblade
   store or credentials are migrated. [Core](../../crates/core/src/auth/profile.rs)
   restores the session or waits for login. Rust discovers an HTTPS homeserver
   and its available login methods. Swift presents the destination and
   offers only supported methods. Rust checks the selected method again.
2. Commands copy bounded UTF-8 arguments before returning. Two queues of
   16 entries preserve commands and ordered replies. A full command queue
   rejects new work. The latest room selection supersedes pending selections.
   The [engine](../../crates/glassblade-ffi/src/engine.rs) uses two Tokio
   workers and subscribes to core’s room and conversation streams.
3. Separate latest-value channels carry complete room and selected timeline
   snapshots. The adapter projects up to 2,048 text conversations, looks up
   previews for the leading 32 with a 250 ms budget, and includes up to 300
   recent timeline items and 256 members. Older history paging is pending.
4. One background [reader](../../macos/Sources/Glassblade/MatrixBridge.swift)
   blocks in `gb_next`, decodes each owned JSON event and releases it once
   with `gb_string_free`. Swift applies presentation state on the main actor.
   Changing rooms drops the previous Rust observer. Account and selection
   generations guard against late updates. A send acknowledgement clears
   only the matching unchanged draft. Delivery comes from the SDK timeline.
5. Logout goes through core and releases the account, subscriptions and
   Swift workspace. Stop cancels the engine and wakes the reader without
   signing out. Each outstanding read retains the handle. After the final
   call, Swift schedules exactly one `gb_free` off the main actor.

Snapshots never contain credentials, SDK clients or keys. Keep message bodies,
tokens, recovery material and callback URLs out of diagnostics.

## Browser sign-in

One browser attempt can run per profile. Core generates an HTTPS authorization
URL using the SDK and requires S256 PKCE for OAuth. The adapter delivers this
URL once as an ordered event. Swift passes it to NSWorkspace and keeps only
the current phase for the view. The system browser handles provider selection.
Neither the return URL nor the exchanged tokens pass through Swift.

Rust accepts a state-bound callback on a temporary IPv4 loopback listener.
The [receiver](../../crates/core/src/auth/loopback.rs) validates the host,
path, method, state and expected parameters before the SDK exchanges
the authorization code or SSO login token. A failed browser launch and
Cancel both signal the same receiver. The UI waits for cleanup before
allowing a retry. The callback wait expires after five minutes.

[Calls](CALLS.md) remain deferred for Glassblade. Core enables its `calls`
feature by default for the GPUI client. The standalone Mac adapter disables
that feature so its release build excludes LiveKit and libwebrtc while
retaining Matrix SDK message encryption.

## Image messages

The timeline carries the SDK item ID, image or sticker kind, optional
filename and caption. Swift requests pixels for visible rows separately.
A cancellable `GBPreview` owns one PNG until Swift copies it on a background
worker. The Swift operation retains the client and handle through the read.
Swift frees the handle once the read and cancellation callbacks finish.
At most three requests run concurrently. Room changes drop pending reads.
Both sides check the account and room selection before applying results.
The SDK handles authenticated media retrieval and decryption. Core limits
inline previews to 512 pixels on the long edge. Clicking a photo requests
the viewer’s larger still image, capped at 4,096 pixels.

The live composer uses NSTextView for standard text editing and image paste.
Return sends from this editor and Shift-Return inserts a newline. The system
file picker supplies a security-scoped URL. A worker checks the opened file,
copies at most 24 MiB of selected data and releases access. Each room draft
can hold one selected file or converted clipboard PNG, plus an optional
thumbnail. Reading, conversion and transfer run off the main actor.

An explicit send passes the basename, bytes and optional caption to the
adapter, which admits one upload at a time for the selected SDK conversation.
Core sanitizes the filename, checks the homeserver limit and prepares media.
A successful queue acknowledgement clears the submitted attachment and
unchanged text. Later edits survive. The SDK owns delivery and encryption.

## Native window and materials

Use a SwiftUI `NavigationSplitView` for room navigation and conversation
detail. Prefer native toolbars, menus, sheets and `.searchable`. Use AppKit
when the window, responder chain or text input needs it. Keep long timelines
virtualized and preserve the visible message when older history loads.

| Surface | Treatment |
| --- | --- |
| Standard navigation and toolbar controls | Rely on the system appearance. Do not add another glass background. |
| Custom floating navigation or draft controls | Apply Apple’s `glassEffect` once. Group related controls in a `GlassEffectContainer` without adding another glass layer. |
| Scrollable room lists, message history, bubbles and attachments | Use ordinary content surfaces. Never apply glass to the list, its rows or its background. |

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
