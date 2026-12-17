# Native Rust bridge and isolated encrypted send

The default SwiftUI window now opens a dedicated Glassblade account store.
Password sign-in, restoration, room and timeline sync, favorites, text
sending and logout use Twayblade’s Rust services and Matrix SDK. The
[adapter](../../crates/glassblade-ffi) exposes a small C ABI. Swift reads and
decodes events off the main actor. See the [Mac architecture](../architecture/MACOS.md)
for ownership, cancellation and snapshot bounds. The sample UI remains
available with `--preview`.

The bundle ID is `dev.glassblade.mac`. The profile uses
`~/Library/Application Support/Glassblade.Glassblade` and the
`dev.glassblade.matrix` Keychain service. The native adapter builds core
without the default calls feature. A shared event constant moved to the
channel module so messaging builds can still identify voice rooms. GPUI
and Twayblade’s default calling path are intact. Cargo.lock gained only the
local adapter package.

## Compilation and offline checks

Apple M5, macOS 27.2.1, Apple Command Line Tools, SDK 27.2, Swift 6.4.2.
Used the authorized local Rust 1.99.1 toolchain.

- Locked workspace check, Rust formatting and strict Clippy passed. Clippy
  covered all workspace targets and features and the isolated adapter with
  its normal features. The locked workspace test run with all features and
  `RUST_MIN_STACK=8388608` passed 432 tests and ignored 41. The Twayblade
  test linker warned about the compact unwind table size.
- `bash macos/test-glassblade.sh` passed 11 offline Swift tests and skipped
  the opt-in integration case. Tests include stale account, room and
  generation handling and cancellation during startup. Swift format lint,
  shell syntax and plist validation passed.
- `bash macos/build-glassblade.sh` built the arm64 release app and bundled
  Rust library. The linker warned about two missing Command Line Tools
  search paths. Deep strict ad hoc signature verification passed. The
  bundle occupied 63,520 KiB on disk. The adapter’s normal Cargo tree
  excluded GPUI, LiveKit and libwebrtc.

## Isolated Matrix integration

`bash macos/test-integration.sh` passed all 12 Swift tests using a local
Docker Synapse fixture. The opt-in build uses a fixed HTTPS loopback
endpoint, test CA, separate storage and `dev.glassblade.matrix.fixture`
Keychain service. The test bypasses normal homeserver discovery. It exercised
the Swift session model and actual C boundary with a newly generated account.

- Rejected the HTTP fixture URL, signed in with a password over HTTPS,
  synced two encrypted rooms, switched selections 24 times and set a favorite.
- Queued one text message, observed sent state and checked that the message
  did not appear in the other room. A read-only check of the server database
  counted one `m.room.encrypted` event and zero `m.room.message` events
  from the generated sender.
- Reopened the bridge in the same process and observed the favorite and
  message again. Logged out and opened a third bridge to confirm the
  session stayed signed out. The script stopped Synapse.

## Window launch and remaining checks

Five fresh `--preview` processes with the Rust library linked reached an
on-screen window in 659, 280, 295, 297 and 296 ms. A separate launch via
NSWorkspace with an empty Glassblade profile took 229 ms to an on-screen
window. The running process loaded the bundled library and held the
Glassblade profile lock. System caches were warm. Cold launch to usable
input and signed-in startup time remain unmeasured.

No production account was used. Public homeserver discovery, a second
client decrypting messages, live window interaction, process restart while
signed in, VoiceOver, appearance and reduced effects remain unverified.
Browser login, device verification, recovery, creating conversations,
attachment transfer and older history pagination remain pending.
