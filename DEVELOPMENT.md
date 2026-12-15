# Developing Glassblade on macOS

This fork of [zerw0/twayblade](https://github.com/zerw0/twayblade) targets
Apple silicon exclusively. Read the [roadmap](PLAN.md), [agent instructions](AGENTS.md)
and [Mac architecture](docs/architecture/MACOS.md) before making changes.

**What you can build today** — The workspace contains four Rust packages.
The only application target is Twayblade’s GPUI client. There is no Glassblade
Xcode project, Swift package, FFI crate or binding generation command yet.
Use the Rust checks below to establish a baseline before adding the bridge.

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
For native app work, select Xcode with that SDK. Check the active tools from
a regular terminal so the Rust shell’s SDK settings do not mask them.

```sh
uname -m
xcode-select -p
xcrun --sdk macosx --show-sdk-version
xcrun swift --version
```

Expect `arm64`. The inherited Rust workspace can use Apple Command Line Tools.
A successful Rust check does not compile SwiftUI or exercise Liquid Glass.
When the Swift target lands, document its scheme, bindings and native tests
here. The final executable will need `-ObjC` for libwebrtc, as described in
[the call architecture](docs/architecture/CALLS.md).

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

Run [isolated Matrix checks](tests/integration/README.md) with local Docker
and Compose. Start with `bash tests/integration/run.sh` for SDK messaging and
store reopening. The Keychain and call profiles are separate opt-in checks.
Use generated test accounts only. Native sliding sync and HTTPS are required.

Once the Swift client exists, exercise account restoration, room switching,
pagination, encrypted send and receive, and teardown across the real FFI.
Check keyboard focus, VoiceOver, appearance and accessibility settings on
hardware. Keep floating controls legible without applying glass to scrolling
content. Test real call devices, permissions and media encryption separately.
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
