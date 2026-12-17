<p align="center">
  <img src="macos/Glassblade.png" width="128" height="128" alt="">
</p>

<h1 align="center">Glassblade</h1>

Glassblade is a native Matrix client for Apple silicon Macs running macOS 26 or later. It pairs a SwiftUI and AppKit interface with a Rust Matrix core.

![Glassblade in light mode with the conversation sidebar, General room timeline and message composer](docs/glassblade/conversation.png)

<details>
<summary>View Conversation Info in dark mode</summary>

![Glassblade in dark mode with the General room topic and member list open beside the timeline](docs/glassblade/inspector.png)

</details>

Both screenshots show the native Mac app running with `--preview` and sample conversations.

> [!NOTE]
> Glassblade is an active development build, not a finished 1.0 release. Use isolated test accounts while trying it out. Device verification and encrypted history recovery are not implemented yet.

## What this is (and how it relates to Twayblade)

Glassblade is a macOS-only fork of [**zerw0/twayblade**](https://github.com/zerw0/twayblade), branched from Twayblade `0.1.1-rc.15` in December 2026:

- **Twayblade** is a cross-platform desktop Matrix client written in Rust and GPUI for macOS, Linux, and Windows (after upstream replaced earlier Iced and SwiftUI/UniFFI prototypes in November 2026). Its Rust workspace provides Matrix discovery, authentication, sliding sync, encrypted SQLite stores, timelines, E2EE, and native MatrixRTC calling.
- **Glassblade** keeps Twayblade’s Rust Matrix services (`crates/core`, `crates/platform`) and builds a dedicated **native Apple silicon SwiftUI/AppKit frontend** (`macos/`) connected through a narrow C FFI adapter (`crates/glassblade-ffi`).
- **Upstream goal:** Keep the inherited GPUI client (`crates/app`), Linux/Windows packaging, and Cargo package names intact so reusable Rust improvements and the native Mac client can be reviewed and contributed back to `zerw0/twayblade` if the experiment succeeds.

The [upstream releases](https://github.com/zerw0/twayblade/releases) and [`docs/screenshots/`](docs/screenshots/) show **Twayblade (GPUI)**, not Glassblade.

## Architecture at a glance

```text
Glassblade (SwiftUI + AppKit)           Twayblade (GPUI, preserved)
           │                                       │
       CGlassblade (Glassblade.h)                  │
           │                                       │
   crates/glassblade-ffi                           │
           └───────────────────┬───────────────────┘
                          crates/core
                   matrix-sdk & matrix-sdk-ui
                      /                 \
            crates/platform         crates/media (calls feature)
            Keychain, OS I/O        LiveKit, libwebrtc (excluded from Glassblade)
```

- **Rust owns protocol and state** (`crates/core`, `crates/platform`, `crates/glassblade-ffi`): HTTPS `.well-known` server discovery, native simplified sliding sync, password / legacy SSO / OAuth (S256 PKCE) authentication, encrypted SQLite stores, macOS Keychain persistence, room and timeline state, E2EE, authenticated media fetch/decryption, and file uploads. Credentials, keys, and SDK clients never cross into UI snapshots.
- **Swift owns presentation and Mac interaction** (`macos/Sources/Glassblade`): `NavigationSplitView` window chrome, filter rail, grouped conversation list, room header and `.inspector` details, AppKit `NSTextView` live composer, inline image previews and still-image viewer, per-room in-memory drafts, focus, and accessibility on the main actor.
- **Liquid Glass discipline**: Real macOS 26+ `glassEffect` and `GlassEffectContainer` APIs are restricted to floating navigation and control chrome (the floating composer and jump-to-latest button). Standard controls supply their own material; scrolling room lists, message history, bubbles, and attachments stay on ordinary content surfaces, with no glass-on-glass layering or simulated blur.
- **Profile isolation**: Glassblade uses its own bundle identifier (`dev.glassblade.mac`), data directory (`~/Library/Application Support/Glassblade.Glassblade`), and macOS Keychain service (`dev.glassblade.matrix`). It never reads or migrates Twayblade accounts or stores.

## Project status

Glassblade connects SwiftUI to real Matrix homeservers today, with automated offline Swift tests and isolated local Synapse / Matrix Authentication Service integration tests. See [docs/compatibility/STATUS.md](docs/compatibility/STATUS.md) and [docs/progress/README.md](docs/progress/README.md) for detailed evidence.

### What works today

- **Homeserver discovery & sign-in:** HTTPS `.well-known` discovery; password login, Matrix legacy SSO, and OAuth/OIDC with S256 PKCE in the system browser (loopback callback validation, 5-minute timeout, cancel and retry); macOS Keychain session restoration across launches; sign-out with local store cleanup.
- **Navigation & conversations:** Live room sync (up to 2,048 joined conversations), left filter rail (**Home**, **Favorites**, **Rooms**, **Direct Messages**), Home grouping without duplicating favorites, live Matrix favorites toggle, toolbar search (`⌘K`), conversation switcher (`⌘N`), and a **Conversation Info** inspector (`⌘I`) showing topic, encryption status, and up to 256 members.
- **Messaging & composer:** Grouped message timelines (up to 300 recent items), text messaging with `NSTextView` (`Return` sends, `Shift-Return` adds a newline, `⌘Return` sends), automatic composer focus when opening a live room, per-room in-memory drafts, queued/failed delivery indicators, membership notices, and redacted/undecryptable message placeholders.
- **Images & file attachments:** Inline decrypted image previews (up to 512 px), sticker rendering, click-to-enlarge still image viewer (up to 4,096 px with Fit / Actual Size toggle), clipboard image/screenshot paste (`⌘V` or **+ → Paste Image**), and general file attachments via paperclip or **+ → Attach File…** (up to 24 MiB, subject to homeserver limits) with optional captions.
- **Offline preview mode:** Launch with `--preview` to explore the SwiftUI interface with in-memory sample conversations without starting Rust or opening a profile.

### Pending

- Device verification (cross-signing / SAS) and encrypted history backup/recovery.
- Older history back-pagination, replies, edits, reactions, threads, spaces hierarchy, creating new rooms/DMs, and downloading non-image files.
- Multiple saved accounts, Settings window, native OS notifications, and hardware acceptance for VoiceOver, keyboard navigation, appearance modes, Reduce Transparency, Reduce Motion, and cold-start timing.
- Developer ID signing/notarization and an in-app update channel.

### Deferred / out of scope

- **Voice and video calls (MatrixRTC):** Deferred for Glassblade. `crates/glassblade-ffi` disables `core`’s `calls` feature so native Mac builds exclude LiveKit and `libwebrtc` while keeping Matrix message E2EE. Upstream call support remains intact in `crates/core` and `crates/media` for Twayblade.
- **Linux and Windows UI:** Outside this fork’s scope; inherited GPUI views and platform packaging are preserved intact.

## Quick start

### Install with Homebrew (pre-release)

Requires an Apple silicon Mac running **macOS 26 or newer**:

```sh
brew tap heliophane/glassblade
brew trust heliophane/glassblade   # required on newer Homebrew for third-party taps
brew install --cask heliophane/glassblade/glassblade
```

Or download the `.dmg` directly from [GitHub Releases](https://github.com/heliophane/glassblade/releases).

> [!NOTE]
> Glassblade is ad hoc signed (not notarized with Apple). On first launch macOS refuses to open it: choose **Done**, then open **System Settings › Privacy & Security** and click **Open Anyway** next to Glassblade.

### Build from source

#### Requirements

- **Mac:** Apple silicon (`arm64`) running **macOS 26 or newer** (Liquid Glass SDK)
- **Swift:** **Swift 6.2 or newer** (Xcode or Apple Command Line Tools)
- **Rust:** **Rust 1.99 or newer** with `rustfmt`, Clippy, CMake, `pkg-config`, and Python 3 (available via `nix develop` or an approved local toolchain; see [DEVELOPMENT.md](DEVELOPMENT.md#rust-checks))
- **Matrix homeserver:** HTTPS homeserver supporting **native simplified sliding sync** (required by `matrix-sdk` 0.19.1)

#### Build and run

From the repository root:

```sh
bash macos/build-glassblade.sh --run
```

This builds `crates/glassblade-ffi` in release mode, compiles the Swift package for `arm64`, bundles `libglassblade_ffi.dylib` inside `macos/build/Glassblade.app`, ad hoc signs it, and launches the app. Omit `--run` to build without launching.

To package a distributable disk image (`dist/Glassblade-<version>-arm64.dmg`):

```sh
GLASSBLADE_VERSION=0.1.0-alpha.1 bash macos/build-glassblade.sh
GLASSBLADE_VERSION=0.1.0-alpha.1 bash macos/make-glassblade-dmg.sh
```

### Signing in

On launch, Glassblade restores its saved session or prompts for your homeserver:

- Enter a server name (for example `mozilla.org`) or HTTPS URL and click **Continue**.
- Glassblade discovers the server over HTTPS and shows only the login methods it advertises (SSO, OAuth, and/or password).
- For [Mozilla Matrix](https://wiki.mozilla.org/Matrix%3AJoin), enter `mozilla.org`, choose **Continue**, then **Sign In with SSO**, finish in your default browser, and return to Glassblade.
- Pass `-Homeserver mozilla.org` to prefill the server field on a signed-out launch:
  ```sh
  open -n macos/build/Glassblade.app --args -Homeserver mozilla.org
  ```

### Offline preview (no account required)

To inspect the native SwiftUI window with sample data and no Rust session:

```sh
open -n macos/build/Glassblade.app --args --preview
```

### Keyboard shortcuts

| Shortcut | Action |
| --- | --- |
| `⌘K` | Focus toolbar conversation search (`Return` opens the first match) |
| `⌘N` | Open conversation switcher (choose an existing joined room or DM) |
| `⌘I` | Toggle the Conversation Info inspector |
| `Return` / `⌘Return` | Send message (or attachment with caption) in a live conversation |
| `Shift-Return` | Insert a newline in the message composer |
| `⌘V` | Paste text or an image/screenshot into the draft |
| `Esc` | Close the image viewer or cancel an active browser sign-in |

## Testing and verification

| Check | Command | What it verifies |
| --- | --- | --- |
| Native Swift unit & UI tests | `bash macos/test-glassblade.sh` | Offline Swift Testing suite against the real C ABI (room sections, drafts, hit targets, composer focus, image handling) |
| Offline launch timing | `xcrun swift macos/measure-launch.swift` | Process launch to first on-screen `--preview` window (goal: responsive window under 2 s) |
| Native Matrix integration | `bash macos/test-integration.sh` | Local Docker Synapse + test Keychain: discovery, password login, favorites, encrypted text/image/file sends, restore, logout |
| Native SSO & OAuth integration | `bash tests/integration/run.sh glassblade-browser` | Local Docker Synapse + MAS: SSO & OAuth (S256 PKCE), cancel/retry, Keychain restore, logout |
| Rust workspace check | `nix develop --command cargo check --locked --workspace` | Full Rust workspace including shared core and retained GPUI client |

For full formatting, Clippy, workspace test, and Twayblade GPUI reference commands, see [DEVELOPMENT.md](DEVELOPMENT.md).

> [!TIP]
> To run the inherited **Twayblade (GPUI)** client for visual reference without touching a saved account, use `cargo run --locked -p twayblade -- --preview` or `bash macos/build.sh --run --preview`.

## Repository layout

```text
macos/                  Native SwiftUI/AppKit package, C header, build/test scripts
  Sources/CGlassblade/  Public C ABI header (Glassblade.h) and module map
  Sources/Glassblade/   SwiftUI views, AppKit editor, bridge, session & workspace state
  Tests/                Offline and opt-in integration Swift Testing suites
crates/
  glassblade-ffi/       Narrow Rust C-ABI adapter (disables core's calls feature)
  core/                 Shared Matrix SDK services: auth, sync, rooms, timelines, E2EE
  platform/             OS services: Keychain/credentials, notifications, appearance, updates
  app/                  Inherited Twayblade GPUI client (preserved intact)
  media/                Inherited LiveKit/libwebrtc media crate (used by Twayblade calls)
tests/integration/      Local Docker Synapse, MAS, and Element Call test fixtures
docs/                   Architecture, verification status, progress notes, Glassblade and Twayblade screenshots
packaging/              Inherited Twayblade Linux, Windows, macOS, and Nix packaging inputs
vendor/                 Inherited Cargo dependency patches (LiveKit gain, GPUI fixes)
```

## Documentation

- [**PLAN.md**](PLAN.md) — Glassblade decisions, native macOS milestones, and archived Twayblade roadmap
- [**DEVELOPMENT.md**](DEVELOPMENT.md) — Toolchain setup, Xcode workflow, Rust/Swift checks, integration tests, and diagnostics
- [**AGENTS.md**](AGENTS.md) — Contributor and coding-agent rules, privacy requirements, and upstream branch workflow
- [**docs/architecture/MACOS.md**](docs/architecture/MACOS.md) — Native SwiftUI/AppKit architecture, C ABI contract, lifecycle, and Liquid Glass rules
- [**docs/architecture/GPUI.md**](docs/architecture/GPUI.md) — Preserved Twayblade GPUI architecture and shared core contracts
- [**docs/architecture/CALLS.md**](docs/architecture/CALLS.md) — Inherited MatrixRTC/LiveKit design (currently deferred for Glassblade)
- [**docs/architecture/UPDATES.md**](docs/architecture/UPDATES.md) — Inherited Twayblade update service (not connected to Glassblade)
- [**docs/compatibility/STATUS.md**](docs/compatibility/STATUS.md) — Separate verification matrices for Glassblade and historical Twayblade
- [**docs/progress/README.md**](docs/progress/README.md) — Dated Glassblade change logs and archived upstream notes
- [**tests/integration/README.md**](tests/integration/README.md) — Isolated Synapse, MAS, and call integration harnesses
- [**packaging/README.md**](packaging/README.md) — Inherited Twayblade packaging reference
- [**vendor/README.md**](vendor/README.md) — Inventory of retained Cargo dependency patches

## License

[MIT](LICENSE) © 2026 Twayblade contributors. Glassblade is a fork of [zerw0/twayblade](https://github.com/zerw0/twayblade). Third-party dependencies and vendored patches retain their respective licenses and notices.
