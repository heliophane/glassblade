# Glassblade Mac development scope

Glassblade is the working name for the Apple silicon fork of
[zerw0/twayblade](https://github.com/zerw0/twayblade). The [roadmap](../../PLAN.md)
and [architecture](../architecture/MACOS.md) describe the proposed SwiftUI
and AppKit client, Liquid Glass placement and the boundary to Rust. The
binding technology is still open.

Updated contributor guidance and Mac setup, identified inherited packages,
screenshots and test results, and marked historical Twayblade records.
Source edits are comments only. The Cargo workspace, lockfiles, GPUI views,
release configuration and third-party implementations are unchanged.

## Checks on an Apple silicon Mac

Nix was absent. The user approved local Rust and Cargo 1.99.1 for verification.

- `cargo check --locked --workspace` passed.
- `cargo fmt --all -- --check` and strict locked workspace Clippy with all
  targets passed with both default features and all features.
- `bash -n macos/build.sh` passed. All 16 release-script tests passed under
  Python 3.15.2. The system Python 3.9 could not import two test modules.
- `cargo doc --locked --workspace --no-deps` completed with one existing
  bare-URL warning in `crates/app/src/ui/message_scroller.rs` at line 4.
- Local Markdown links and anchors resolved. Removing the archive labels from
  the 106 dated upstream notes reproduced their original bytes. The Rust and
  shell changes contained only comments. `git diff --check` passed.

## Remaining verification

No Swift target or bridge exists yet. No native app build, offline GPUI test
suite, live Matrix session, Element call, accessibility session or physical
media check was performed. No Linux or Windows builds were attempted.
