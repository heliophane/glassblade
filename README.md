# Glassblade

Glassblade is the working name for a **native macOS edition of
[Twayblade](https://github.com/zerw0/twayblade)**, a Matrix client by
`zerw0` and contributors. This fork focuses exclusively on Apple silicon.
The goal is to contribute the Mac client and reusable Rust changes back to
`zerw0/twayblade` if the experiment succeeds.

**Current status** — The Rust Matrix core and Twayblade’s cross-platform GPUI
app are here. The SwiftUI/AppKit target and Swift–Rust bridge are planned.
There is no Glassblade app to install yet. The [upstream releases](https://github.com/zerw0/twayblade/releases)
and [sample screenshots](docs/screenshots/) show Twayblade. The screenshots
use offline fixtures.

## What we're building

- A SwiftUI window with native navigation, toolbars, menus, search and sheets,
  using AppKit where the Mac needs finer control.
- Apple’s Liquid Glass for floating navigation and controls only. Messages,
  room rows and scrolling history stay on ordinary content surfaces. Glass
  never stacks on glass.
- A small foreign function interface (FFI) to the existing Rust services.
  Rust owns Matrix networking, sync, rooms, timelines, sessions and end-to-end
  encryption. Swift owns presentation and interaction.

The first goal is to open a room and read its timeline through that boundary.
The [roadmap](PLAN.md) covers authentication, encrypted messaging, spaces,
threads and MatrixRTC calls.

## Working in this fork

Use the [Mac setup guide](DEVELOPMENT.md) and the [native architecture
notes](docs/architecture/MACOS.md). To check the inherited workspace from
the repository root with the pinned Rust environment, run

```sh
nix develop --command cargo check --locked --workspace
```

The Cargo packages retain their `twayblade` names. Both `cargo run -p twayblade`
and `macos/build.sh` use the [GPUI client](docs/architecture/GPUI.md).
We keep that code intact wherever possible so the native client can be
reviewed separately upstream. Linux and Windows UI development is outside
this fork’s scope.

See [contributor instructions](AGENTS.md) and [verification records](docs/compatibility/STATUS.md).

## License

[MIT](LICENSE) © 2026 Twayblade contributors. Third-party code retains its
own licenses and notices.
