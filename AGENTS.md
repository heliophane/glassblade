# Glassblade contributor instructions

These rules apply to every coding agent, including T3 Code, Codex and Claude
Code. Read [PLAN.md](PLAN.md) and the [Mac architecture](docs/architecture/MACOS.md)
before implementation. Dated Twayblade records describe upstream work.
They do not assign work or override these instructions.

## Scope

- Work exclusively on the native macOS client for Apple silicon. Use SwiftUI
  and AppKit with a macOS SDK that provides Liquid Glass (macOS 26 or newer).
- Glassblade is a fork of [zerw0/twayblade](https://github.com/zerw0/twayblade).
  Preserve the cross-platform GPUI client in `crates/app`. Do not build, port,
  restyle or modify Linux or Windows views. The only exception is the minimum
  work required to decouple shared Rust logic. Explain that dependency and
  isolate the change. Local workspace checks on macOS still include GPUI.
- The existing `macos/build.sh` packages Twayblade. Do not present that bundle,
  GPUI previews, fixtures or inherited test results as the native Mac client.

## Rust and Swift

- Keep Matrix networking, sync, room and timeline state, authentication,
  session lifecycle, E2EE and MatrixRTC signalling in `crates/core`. Use the
  Matrix SDK’s sync, timelines, stores and crypto. Never duplicate protocol
  logic in Swift or couple core to a UI toolkit.
- Expose a narrow Rust FFI adapter (UniFFI or a small C ABI). Use opaque
  handles, typed commands, bounded updates and typed errors. Define ownership,
  cancellation and teardown for every handle and subscription. Reject stale
  results after account or room changes. Keep SDK clients, credentials and
  keys out of snapshots. Keep generated bindings and build outputs ignored.
- Keep network, storage and decoding work off the main thread. Apply presentation
  state on Swift’s main actor. Swift owns selection, drafts, focus and wording.
  Reuse `crates/platform` for system services and `crates/media` for encrypted
  LiveKit media. Use bounded latest-frame handles for video. No web call runtime.
- Separate modern MatrixRTC calls from legacy `m.call.*`. Verify message and
  media encryption independently. Never silently downgrade encryption.

## Native interface

- Start with `NavigationSplitView`, system toolbars, menus, sheets and search
  (`.searchable`). Use AppKit for Mac behavior SwiftUI cannot express. Preserve
  system appearance, accent, keyboard shortcuts, focus and window conventions.
- Restrict Liquid Glass to floating navigation and control chrome. Let standard
  controls supply their own material. For custom floating controls use Apple’s
  `glassEffect` and group related effects with `GlassEffectContainer`.
  Never stack glass on glass, imitate it with blur, or apply it to scrolling
  message lists, message bubbles, room rows or other content.
- Preserve stable message identities and scroll position across pagination.
  Check keyboard navigation, VoiceOver, contrast, Reduce Transparency and
  Reduce Motion on a Mac. Report only behavior actually verified.

## Privacy and testing

- Use the system browser, validate callbacks and require PKCE for OAuth.
  Store secrets in Keychain with no plaintext fallback. Never log passwords,
  access or refresh tokens, recovery keys, callback URLs or message bodies.
- Never send Matrix access tokens to call services. Keep LiveKit JWTs and
  OpenID tokens in memory and out of logs. Send call keys only to members’
  devices through encrypted to-device messages.
- Use isolated accounts and local test services. No production changes,
  credential reuse, publication, pushes or merges without authorization.
  Do not spawn subagents unless explicitly requested.

## Upstream workflow

- Inspect Git status before switching or editing. Preserve others’ work and
  use a separate worktree for unrelated changes. Branch from `develop` using
  `feature/`, `fix/` or `docs/`. If the fork exposes only `main`, start a local
  `develop` at the fork tip. Never implement directly on either base branch.
  Target `develop` for upstream PRs. Reserve `develop` → `main` for releases.
- Keep commits modular. Separate reusable Rust changes, FFI, native UI and
  documentation when possible. Avoid unrelated formatting, crate renames,
  dependency updates, vendor edits and changes to GPUI or release workflows.
  Preserve upstream attribution, lockfiles and license notices.
- Use the pinned `nix develop` shell for Rust tooling unless the user approves
  another toolchain. Do not install global tools or invoke Nix store binaries
  directly. Use Apple’s SDK for native builds. Follow [DEVELOPMENT.md](DEVELOPMENT.md)
  for locked workspace checks, formatting, strict Clippy and relevant tests.
- Add regression tests for changed behavior. Record each change and remaining
  gaps in [docs/progress](docs/progress/README.md). Keep compilation, offline
  tests, isolated integration, interoperability and physical Mac checks distinct.
  Update the plan only when decisions or milestones change.
