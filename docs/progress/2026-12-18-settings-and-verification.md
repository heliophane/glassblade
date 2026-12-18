# 2026-12-18 · Settings window, bubble colors, and session verification

Frontend: native SwiftUI client ([macos/](../../macos)) and Rust FFI adapter ([crates/glassblade-ffi](../../crates/glassblade-ffi)). Shared core (`crates/core`) and Twayblade (`crates/app`) were left unchanged.

## Changes

- **C ABI and Rust FFI adapter** ([Glassblade.h](../../macos/Sources/CGlassblade/Glassblade.h), [events.rs](../../crates/glassblade-ffi/src/events.rs), [engine.rs](../../crates/glassblade-ffi/src/engine.rs), [lib.rs](../../crates/glassblade-ffi/src/lib.rs)):
  - Added eight `gb_security_*` commands (`refresh`, `verify_self`, `verify_device`, `accept`, `confirm`, `cancel`, `recover`, `setup_backup`) backed by `twayblade_core::security::Security`.
  - Exposed a `security` latest-value snapshot channel (`Event::Security`, bounded to 128 devices and 16 verification emojis) and one-shot ordered `Event::RecoveryKey` replies (never placed in snapshots or logs).
  - Mapped `SecurityError` variants to typed `Failure` values and guarded commands by session `epoch` and active state.
- **Native Settings window and bubble colors** ([Preferences.swift](../../macos/Sources/Glassblade/Preferences.swift), [SettingsView.swift](../../macos/Sources/Glassblade/SettingsView.swift), [Conversation.swift](../../macos/Sources/Glassblade/Conversation.swift)):
  - Added a `Settings` scene (`⌘,`) with **Appearance** and **Encryption** tabs, plus entry points in the sidebar rail (gear button), account menu, and a non-glass verification notice banner in [GlassbladeApp.swift](../../macos/Sources/Glassblade/GlassbladeApp.swift), [Sidebar.swift](../../macos/Sources/Glassblade/Sidebar.swift), and [AccountView.swift](../../macos/Sources/Glassblade/AccountView.swift).
  - Added nine outgoing bubble colors (`Green` default `#249E5C`, `Blue`, `System Accent`, `Indigo`, `Purple`, `Pink`, `Orange`, `Teal`, and `Graphite`) with increased-contrast variants, a live bubble preview, Reset to Default, and `UserDefaults` persistence.
- **Session verification and key recovery** ([MatrixBridge.swift](../../macos/Sources/Glassblade/MatrixBridge.swift), [MatrixSession.swift](../../macos/Sources/Glassblade/MatrixSession.swift), [Workspace.swift](../../macos/Sources/Glassblade/Workspace.swift), [SettingsAndSecurityTests.swift](../../macos/Tests/GlassbladeTests/SettingsAndSecurityTests.swift)):
  - Wired SAS emoji self-verification, per-device verification, incoming request review/accept/decline, recovery key entry/history restoration, and one-time recovery key display with matching-clipboard cleanup on acknowledgement, logout, stop, and sign-out.
  - Updated [MACOS.md](../architecture/MACOS.md) to document the new Settings files, C ABI commands, and security snapshot stream.

## Verification

Apple silicon (`arm64`), macOS SDK `27.3`, Swift `6.4.4`, and local Rust `1.99.1` (`nix` is not installed on this machine):

- `cargo fmt --all -- --check`: passed.
- `cargo check --locked --workspace`: passed.
- `cargo clippy --locked -p glassblade-ffi --all-targets -- -D warnings`: passed with zero warnings.
- `cargo clippy --locked --workspace --all-targets --all-features -- -D warnings`: passed with zero warnings.
- `RUST_MIN_STACK=8388608 cargo test --locked --workspace --all-features`: 439 passed (`glassblade-ffi`: 8; `twayblade`: 285; `twayblade-core`: 91; `twayblade-media`: 22; `twayblade-platform`: 33), 0 failed, 41 opt-in integration/audio tests ignored.
- `xcrun swift format lint -s --configuration '{"version": 1, "indentation": {"spaces": 4}, "lineLength": 110}' -r macos/Sources macos/Tests`: passed.
- `bash macos/test-glassblade.sh`: 28 offline Swift tests in 5 suites passed (including 5 tests in `SettingsAndSecurityTests`); 2 opt-in integration tests (`isolatedBrowserLogin`, `isolatedMatrixRoundTrip`) skipped.
- `bash macos/build-glassblade.sh`: built ad hoc signed `arm64` [Glassblade.app](../../macos/build/Glassblade.app) and passed `codesign --verify --strict --deep` (the Command Line Tools test/build linker printed its usual warnings for two absent developer search paths).
- `xcrun swift macos/measure-launch.swift`: passed in `0.826774042 seconds` on `--preview`.

## Remaining gaps

- Isolated Synapse integration tests (`bash macos/test-integration.sh` and `tests/integration/run.sh`) were not run because the local Docker daemon was not running.
- Live cross-client SAS emoji verification, incoming verification prompts, recovery key restoration, and one-time backup setup against a homeserver and Element remain unverified.
- Physical Mac visual checks (Light/Dark appearance, Increase Contrast, Reduce Transparency, VoiceOver traversal, and keyboard focus across the Settings tabs and verification banner) remain unverified.
