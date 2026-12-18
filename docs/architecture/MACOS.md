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

### Native target map

| Path | Role |
| --- | --- |
| [Glassblade.h](../../macos/Sources/CGlassblade/Glassblade.h) | Public C ABI (`gb_open`, discovery/auth, selection, text/attachment sends, `GBPreview`, security/verification commands, event polling, teardown) |
| [crates/glassblade-ffi](../../crates/glassblade-ffi) | Tokio engine, bounded command/event queues, room/timeline/security projections, image preview and upload tasks |
| [GlassbladeApp.swift](../../macos/Sources/Glassblade/GlassbladeApp.swift) | App entry point (`--preview`, `-Homeserver`), `NavigationSplitView`, toolbar search, `RoomHeader`, `.inspector`, `Settings` scene, verification notice |
| [MatrixSession.swift](../../macos/Sources/Glassblade/MatrixSession.swift), [MatrixBridge.swift](../../macos/Sources/Glassblade/MatrixBridge.swift) | Account/bridge lifecycle, background `gb_next` event loop, safe `gb_free` teardown |
| [Workspace.swift](../../macos/Sources/Glassblade/Workspace.swift), [Sidebar.swift](../../macos/Sources/Glassblade/Sidebar.swift), [NewMessage.swift](../../macos/Sources/Glassblade/NewMessage.swift) | Main-actor workspace state, filter rail, Home/Favorites/Rooms/DM sections, `ConversationInfo`, room switcher |
| [Conversation.swift](../../macos/Sources/Glassblade/Conversation.swift), [MessageEditor.swift](../../macos/Sources/Glassblade/MessageEditor.swift), [TimelinePicture.swift](../../macos/Sources/Glassblade/TimelinePicture.swift), [Images.swift](../../macos/Sources/Glassblade/Images.swift) | Grouped message timeline, AppKit `NSTextView` live composer, inline image previews, still-image viewer, file/clipboard attachment prep |
| [SettingsView.swift](../../macos/Sources/Glassblade/SettingsView.swift), [Preferences.swift](../../macos/Sources/Glassblade/Preferences.swift) | Native Settings window (`⌘,`), outgoing message bubble color preferences, SAS emoji and recovery-key session verification |
| [AccountView.swift](../../macos/Sources/Glassblade/AccountView.swift) | Homeserver discovery, SSO/OAuth/password sign-in flow, sidebar account menu, verification status and sign-out confirmation |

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
   workers and subscribes to core’s room, conversation and security streams.
3. Separate latest-value channels carry complete room, selected timeline and
   security snapshots. The adapter projects up to 2,048 text conversations, looks up
   previews for the leading 32 with a 250 ms budget, includes up to 300
   recent timeline items and 256 members, and projects up to 128 signed-in
   sessions plus the active SAS emoji verification flow. Older history paging is pending.
   One-time generated recovery keys travel only on the ordered reply channel
   and never enter snapshots.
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

## Composer, images, and attachments

The timeline carries the SDK item ID, image or sticker kind, optional
filename and caption. Swift requests pixels for visible rows separately.
A cancellable `GBPreview` owns one PNG until Swift copies it on a background
worker. The Swift operation retains the client and handle through the read.
Swift frees the handle once the read and cancellation callbacks finish.
At most three requests run concurrently. Room changes drop pending reads.
Both sides check the account and room selection before applying results.
The SDK handles authenticated media retrieval and decryption. Core limits
inline previews to 512 pixels on the long edge. Clicking a photo opens the
still-image viewer sheet, which requests a larger still capped at 4,096
pixels with Fit and Actual Size controls.

The live composer uses an AppKit `NSTextView`
([MessageEditor.swift](../../macos/Sources/Glassblade/MessageEditor.swift))
spanning the full 40-point input field with internal text insets; the
enclosing scroll view redirects background hits to the editor while leaving
scrollbar handling intact. Return or keypad Enter sends without repeating on
key hold, Shift-Return inserts a newline, and marked text remains with the
input method. Clicking a room, submitting toolbar search, or choosing a
recipient requests composer focus in live rooms while preserving explicit
keyboard navigation in the sidebar.

The composer supports both file attachments and pasted images:

- The paperclip button or **+ → Attach File…** opens the system file picker,
  supplying a security-scoped URL. A background worker validates the open
  file descriptor, copies at most 24 MiB of nonempty regular file bytes
  while preserving original bytes and metadata, and releases security-scoped
  access.
- ⌘V in the editor or **+ → Paste Image** converts PNG, TIFF or JPEG
  clipboard data to PNG off the main actor (bounded to 96 MiB clipboard
  input, 8,192 pixels per side, 16,777,216 total pixels and 24 MiB PNG
  output).
- Each room draft holds at most one pending file or pasted image with an
  optional thumbnail and remove control; draft text becomes the caption.

An explicit send passes the basename, bytes and optional caption through
`gb_send_attachment`, which admits one upload at a time pinned to the
selected SDK conversation. Core sanitizes the filename, checks the
homeserver upload limit, preserves explicit file/audio/video captions in
timeline snapshots and prepares media. A successful queue acknowledgement
clears the submitted attachment and unchanged text while preserving later
edits. The SDK owns delivery and encryption.

## Native window and materials

Use a SwiftUI `NavigationSplitView` for room navigation and conversation
detail, aligned with Twayblade’s conversation hierarchy:

- **Sidebar:** A left filter rail switches between **Home**, **Favorites**,
  **Rooms** and **Direct Messages** (until Matrix space hierarchy is exposed
  through the adapter). Home groups favorites, rooms and direct messages
  without repeating favorites. An account menu below the list shows the
  current user, sync state and sign-out confirmation.
- **Conversation detail:** A `RoomHeader` shows the room title, favorite
  toggle, member count (capped at 256), topic, confirmed encryption lock
  and an inspector toggle (`⌘I`). `ConversationInfo` uses SwiftUI’s
  `.inspector` column.
- **Timeline and composer:** Messages use a lazy vertical stack with stable
  identities, grouped rounded bubbles (within five minutes on the same day),
  top-aligned avatars, colored sender names and membership notices. The
  floating composer bar and jump-to-latest button share a
  `GlassEffectContainer`. Keep long timelines virtualized and preserve the
  visible message when older history loads.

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
