# Glassblade

Glassblade is the working name for a **native macOS edition of
[Twayblade](https://github.com/zerw0/twayblade)**, a Matrix client by
`zerw0` and contributors. This fork focuses exclusively on Apple silicon.
The goal is to contribute the Mac client and reusable Rust changes back to
`zerw0/twayblade` if the experiment succeeds.

**Native Mac client** — On Apple silicon with macOS 26 or newer, Swift
6.2 or newer and the [Rust toolchain](DEVELOPMENT.md#rust-checks), run

```sh
bash macos/build-glassblade.sh --run
```

The SwiftUI window restores a Glassblade session or asks for your Matrix
homeserver. It offers the sign-in methods advertised by the server. For
[Mozilla Matrix](https://wiki.mozilla.org/Matrix%3AJoin), enter `mozilla.org`,
choose **Continue**, then **Sign In with SSO**. Finish in your default browser
and return to Glassblade. OAuth and password sign-in are available on servers
that support them. Use isolated accounts for testing.

This development build supports joined rooms, favorites, text messages
and inline photos. Click an image to enlarge it. Choose **+ → Attach File…**
or paste a screenshot with ⌘V. You can add a caption or remove the
attachment before sending. Return sends and Shift-Return adds a new line.
Device verification and encrypted history recovery are still pending.

Use ⌘K to search, ⌘N to choose a joined conversation and ⌘I for details.
Drafts stay in memory. See the [development guide](DEVELOPMENT.md#native-mac-client)
for offline previews, tests and launch timing.

The [upstream releases](https://github.com/zerw0/twayblade/releases)
and [sample screenshots](docs/screenshots/) show Twayblade.

## What we're building

- A SwiftUI window with native navigation, toolbars, menus, search and sheets,
  using AppKit where the Mac needs finer control.
- Apple’s Liquid Glass for floating navigation and controls only. Messages,
  room rows and scrolling history stay on ordinary content surfaces. Glass
  never stacks on glass.
- A small foreign function interface (FFI) to the existing Rust services.
  Rust owns Matrix networking, sync, rooms, timelines, sessions and end-to-end
  encryption. Swift owns presentation and interaction.

The [roadmap](PLAN.md) covers authentication, encrypted messaging, spaces
and threads. Calling is deferred for the native client.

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
