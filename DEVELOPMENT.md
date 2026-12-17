# Developing Glassblade on macOS

This fork of [zerw0/twayblade](https://github.com/zerw0/twayblade) targets
Apple silicon exclusively. Read the [roadmap](PLAN.md), [agent instructions](AGENTS.md)
and [Mac architecture](docs/architecture/MACOS.md) before making changes.

The [Swift package](macos/Package.swift) links the [Rust adapter](crates/glassblade-ffi)
through a small C interface. The packaging script builds both.

## Get the source

```sh
git clone https://github.com/heliophane/glassblade.git
cd glassblade
git status --short --branch
git branch --all
```

Use a dedicated `feature/`, `fix/` or `docs/` branch based on `develop`.
If the fresh clone has only `origin/main`, create a local `develop` first.

```sh
git branch --no-track develop origin/main
git switch -c feature/my-change develop
```

If `origin/develop` already exists, use
`git switch -c feature/my-change origin/develop` instead.

Keep native changes separate from reusable Rust work for upstream review.
Leave the GPUI views, Linux and Windows packaging and CI matrix in place.
The [upstream setup guide](https://github.com/zerw0/twayblade/blob/main/DEVELOPMENT.md)
covers other platforms.

## Apple tools

Use an Apple silicon Mac and a macOS 26 or newer SDK for Liquid Glass.
Use Swift 6.2 or newer from Xcode or Apple Command Line Tools. Check the
active tools from a regular terminal so the Rust shell’s SDK settings do not mask them.

```sh
uname -m
xcode-select -p
xcrun --sdk macosx --show-sdk-version
xcrun swift --version
```

Expect `arm64`. The inherited Rust workspace can use Apple Command Line Tools.
A successful Rust check does not compile SwiftUI or exercise Liquid Glass.

<a id="native-offline-preview"></a>

## Native Mac client

With [Cargo and the Rust prerequisites](#rust-checks) available, run these
commands from the repository root. The first builds and opens the ad hoc
signed arm64 bundle in `macos/build/Glassblade.app`. Omit `--run` to build only.
The second runs Swift Testing offline and loads the Apple testing plugin
explicitly when required by standalone Command Line Tools.

```sh
bash macos/build-glassblade.sh --run
bash macos/test-glassblade.sh
```

For Xcode development, first run `cargo build --locked --release -p glassblade-ffi`.
Open `macos/Package.swift` and use the Glassblade debug scheme. Rebuild the
Rust library after Rust changes. SwiftPM looks for it under `target/release`.
The signed bundle includes its own copy in `Contents/Frameworks`.

Normal startup checks only Glassblade’s bundle (`dev.glassblade.mac`),
account store (`~/Library/Application Support/Glassblade.Glassblade`) and
Keychain service (`dev.glassblade.matrix`). Use an isolated test account.
Confirm the discovered HTTPS destination before entering a password. Servers
can offer Matrix SSO, OAuth with PKCE or password login. Browser sign-in opens
the system browser and waits for a local callback for up to five minutes. Use
Cancel in Glassblade if you close the browser tab. Sign out from the account
menu below the sidebar. Device verification and history recovery are pending.

To prefill the editable server field on a signed-out launch, pass
`-Homeserver mozilla.org` as a launch argument. This leaves discovery and
sign-in under user control.

For sample conversations without starting a Rust session, run

```sh
open -n macos/build/Glassblade.app --args --preview
```

The left rail filters conversations by Home, Favorites, Rooms or Direct
Messages. Home groups favorites, rooms and direct messages without repeating
favorites. ⌘K focuses toolbar search and Return opens the first visible match.
⌘N chooses an existing conversation and ⌘I toggles the Conversation Info
inspector. Clicking a room, submitting search or choosing a recipient focuses
the composer in live rooms while preserving explicit keyboard navigation in the
sidebar. The star changes Matrix favorites when signed in. Preview favorites
and all drafts stay in memory. In a live conversation, Return (or keypad Enter)
sends and Shift-Return inserts a newline. The send button and ⌘Return also send.

Use the paperclip or **+ → Attach File…** to open the system picker. The draft keeps
one nonempty regular file up to 24 MiB, subject to the homeserver’s
upload limit. Selected files retain their original bytes and metadata.
⌘V in the message field or **+ → Paste Image** converts PNG, TIFF or JPEG
clipboard data to PNG. Review or remove the attachment before sending.
Text in the same draft becomes the caption.

### Launch timing

With the release bundle built and Glassblade closed, run this in a logged-in
graphical session.

```sh
xcrun swift macos/measure-launch.swift
```

The helper uses `--preview` so the library loads without restoring an account.
It measures from process launch until WindowServer reports the first
on-screen, normal-level window of at least 680 × 440 points.
It samples at roughly 10 ms intervals and closes only the process it started.
Exit status 0 means under two seconds, 1 means at least two seconds, and 2
means no window appeared before exit or the ten-second timeout.

This is a quick regression check. It excludes compilation and Launch Services,
can benefit from cached libraries and does not establish first paint or
input readiness. For the cold-start goal, separately measure a first launch
after a restart through Finder to a responsive window. Record the machine,
OS and account state. Time session restoration and sync separately.

## Rust checks

The workspace requires Rust 1.99 or newer. Keep `Cargo.lock` and `flake.lock`
committed. The pinned Matrix SDK and SDK UI crates are 0.19.1. Native media
uses LiveKit 0.10.1 and a prebuilt libwebrtc archive. Allow time and network
access for the first dependency fetch. See the [patch inventory](vendor/README.md).

Use the pinned Nix shell for agent work unless the user approves a local
toolchain. With an existing local Rust setup, the prerequisites are Cargo,
rustfmt, Clippy, CMake, pkg-config, Python 3 and Apple developer tools.
The release-script tests require Python 3.11 or newer for `tomllib`.
Run these commands from the repository root in the selected environment.

```sh
cargo check --locked --workspace
cargo fmt --all -- --check
cargo clippy --locked --workspace --all-targets --all-features -- -D warnings
RUST_MIN_STACK=8388608 cargo test --locked --workspace --all-features
```

The workspace check includes the retained GPUI client on macOS. The offline
Kit interaction tests exercise only that client. No Linux or Windows UI build
is needed for Glassblade development. See [verification records](docs/compatibility/STATUS.md)
for the distinction between Rust, Swift, interoperability and hardware checks.

### Pinned Nix shell

The flake’s Apple silicon shell supplies the Rust tools, pkg-config, CMake,
Python, Node.js and OpenSSL. Apple’s developer tools still come from the host.

Enter the shell with `nix develop`. To run a single check from outside it,
use `nix develop --command cargo check --locked --workspace`.

The existing flake package, app and overlay produce Twayblade. The Nix package
uses the libwebrtc archive pinned in `nix/webrtc-sources.nix`. Keep those hashes
aligned with the Cargo dependencies.

## Integration and Mac acceptance

With a local Docker context, Compose and an unlocked test Keychain, run
`bash macos/test-integration.sh`. This opt-in test starts the [local Synapse
fixture](tests/integration/README.md), generates accounts, creates two encrypted
rooms and a separate room with an incoming unencrypted photo, and runs
Swift against the real adapter. The test uses a dedicated
store, Keychain service and loopback CA. It exercises password login,
switching rooms, favorites, sending text, a screenshot and a document,
reopening the session and logout. It checks event types and media uploads
in Synapse, then stops the fixture on exit. Run the native scripts
sequentially since they share the Rust release output directory.

Run `bash tests/integration/run.sh glassblade-browser` for the separate
native SSO and OAuth checks. It starts local Synapse and Matrix Authentication
Service containers, drives registration and consent for generated accounts,
and checks cancellation, retry, Keychain restoration and logout. A loopback
form driver replaces the default browser in this test.

Use `bash tests/integration/run.sh` for separate inherited Rust checks.
Repeat encrypted exchange with a second client and verify history pagination
once available. Use generated test accounts only.
Check keyboard focus, VoiceOver, appearance and accessibility settings on
hardware. Keep floating controls legible without applying glass to scrolling
content. Native calling is deferred.
Record results and gaps in [dated progress notes](docs/progress/README.md).

## Twayblade reference app

For comparison with the inherited client, run an offline preview from a
graphical session. Both commands display sample data in GPUI.

```sh
cargo run --locked -p twayblade -- --preview
bash macos/build.sh --run --preview
```

The helper creates `target/debug/bundle/Twayblade.app`. It uses
`scripts/cargo-pruned`, which removes superseded build artifacts after a
successful build. It signs with a configured local identity or falls back to
ad hoc signing. Its SDK metadata adjustment does not build a SwiftUI target.

**Account isolation matters.** Normal launches can restore saved sessions.
Debug builds use `Twayblade Development` and the `twayblade.development`
Keychain service. Release builds use `Twayblade` and `twayblade` and can share
state with an installed upstream app. Use offline previews for visual reference.
Never use an installed account to test Glassblade. Preserve credentials,
encrypted stores and recovery material when diagnosing failures.

### More GPUI previews

These modes skip the credential store, login and synchronization. Samples are
labeled offline; sending and account operations are disabled. You can type local
drafts, switch rooms and open sample profiles.

```sh
cargo run --locked -p twayblade -- --preview
cargo run --locked -p twayblade -- --preview-home
cargo run --locked -p twayblade -- --preview-profile
cargo run --locked -p twayblade -- --preview-details
cargo run --locked -p twayblade -- --preview-signin
cargo run --locked -p twayblade -- --preview-thread
cargo run --locked -p twayblade -- --preview-settings notifications
cargo run --locked -p twayblade -- --preview-notification
cargo run --locked -p twayblade -- --preview-directory
cargo run --locked -p twayblade -- --preview-invites
cargo run --locked -p twayblade -- --preview-viewer
cargo run --locked -p twayblade -- --preview-subspaces
cargo run --locked -p twayblade -- --preview-large
cargo run --locked -p twayblade -- --preview-verify-start
```

`--preview-notification --preview-no-message-preview` shows the private “New message”
sample. These modes send no native notification and request no permission.
They cannot establish macOS notification delivery.

`--preview-large` supplies 10,000 sample messages to Kit's virtual message
scroller. It is a smoke fixture, not a measured performance guarantee.

To capture only the app's rendered content and exit:

```sh
cargo run --locked -p twayblade --features capture -- \
  --preview --capture /tmp/matrix-gpui.png
```

The `capture` feature enables Kit's test/render support; it requires additional
build dependencies. Captures require an offline preview and are rejected for
normal sessions. Keep captures outside commits. On macOS, the build helper enables
capture support automatically when passed `--capture`:

```sh
bash macos/build.sh --run --preview --capture /tmp/matrix-gpui.png
```

## Diagnostics

Twayblade logging is **off by default**. Start the GPUI app from a terminal with an opt-in
tracing filter (quit an existing instance first):

```sh
TWAYBLADE_LOG=1 cargo run --locked -p twayblade
# With the project's pinned shell:
TWAYBLADE_LOG=1 nix develop --command cargo run --locked -p twayblade
# A narrower filter; SDK store-lock spans include acquisition and completion:
TWAYBLADE_LOG='off,twayblade_core=debug,matrix_sdk::event_cache=trace,matrix_sdk_common::cross_process_lock=debug,matrix_sdk_sqlite=info' cargo run --locked -p twayblade
```

`1` enables our crates at debug, `matrix_sdk`, `matrix_sdk_ui`,
`matrix_sdk_base`, `matrix_sdk_sqlite` and cross-process-lock spans at info.
The filter changes verbosity, never the privacy policy. Invalid filters or log
initialization failures leave logging disabled and print only a generic warning.
This does not enable reqwest/HTTP wire logs.

On macOS, logs live in `~/Library/Logs/Twayblade/`. `diagnostics.log` rotates through
`diagnostics.1.log`–`diagnostics.3.log`: four files, at most 2 MiB each (8 MiB
in total), plus an empty `.diagnostics.lock` file preventing concurrent writers
from racing rotation. A second writer leaves its logging disabled. On Unix the directory is private (0700) and files are 0600. Rotation
closes the file before renaming, including on Windows.

The formatter writes static span names/targets, start/end times, parent/span
IDs and allowlisted numeric/boolean counters. It deliberately omits **all**
free text, string/Debug/error fields, request/response payloads, URLs, room/user
IDs and unknown fields. This is stronger than just redacting `body`,
`formatted_body`, `token` and `password`: SDK warnings can embed content in
`message` or `error`. Even a trace filter cannot bypass this policy. No access
or refresh tokens, recovery keys, message bodies or authentication callback
URLs should appear. Raw SDK errors are not formatted. The log is intended to
answer *where and how long*, rather than preserve server error text.

For a stuck room, locate `room_open` by its selection `generation` and
`attempt`, then follow span/parent IDs through `event_cache_for_room`,
`encryption_state_fetch`, `timeline_build` and `timeline_subscribe`. Each stage
records `elapsed_ms` and `cancelled` when it completes or is dropped. An open
SDK `read`, `write` or `spin_lock` child span identifies an in-progress store
lock acquisition; a completed `spin_lock` distinguishes acquisition from later
storage work. `room_open_retry` records timeout versus returned error and the
retry delay; `first_snapshot` records readiness. Background SDK task spans may
have independent roots. There is no claim that a crypto-lease heartbeat alone
identifies the cause of a room-open wait.

The 15-second open budget and base 1–30-second backoff remain; parsed Matrix
rate-limit retry-after hints can extend that delay. SDK HTTP requests
that use the client default make one attempt (SDK default 30-second timeout),
so transient 5xx/rate-limit responses return control to the app rather than
sleeping invisibly in the SDK for up to 15 minutes. A stalled response is cut
off by the 15-second open budget.
SDK operations that explicitly supply a request configuration, such as sliding
sync (long polling) or member fetching, retain their own limits. Unknown room
encryption state is fetched through the SDK before timeline construction;
a fetch failure leaves the room retrying, without assuming it is unencrypted.

Sync lifecycle events (for a room list that stops updating after sleep, a
network change, a token refresh or a restart). The event name carries the
reason; only counts and flags are written (`rooms`, `failures`, `delay_ms`,
`active`, `empty`, `status`: 0 connecting, 1 syncing, 2 connected, 3 offline,
4 failed, 5 stopped):

- `sync_state_running` / `sync_state_offline`: the SDK sync service changed state.
- `sync_restart_scheduled_error|idle|terminated`, then `sync_restart`: the
  service stopped and a restart is waiting out its backoff.
- `session_state_active|soft_logged_out|hard_logged_out`: login state changes.
- `room_stream_end_*` (`room_updates_closed`, `session_inactive`,
  `selection_closed`, `subscriptions_closed`, `sync_state_closed`,
  `room_list_closed`): why the room list stream ended. `room_stream_task_end`
  and `room_stream_restart` show the backend noticing and starting it again.
- `rooms_snapshot`: room count and status when either changes.
- `ui_window_active`: the window gained or lost focus (a wake from sleep shows
  up here) with the room count the UI holds; `ui_room_state` adds `rooms` and
  `empty` (timeline has no items).

Remove `TWAYBLADE_LOG` from the environment to disable logging. Log files are not
automatically uploaded. Isolated reproduction commands and their limitations
are in [the integration guide](tests/integration/README.md).
