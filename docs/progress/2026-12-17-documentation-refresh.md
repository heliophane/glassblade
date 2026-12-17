# README and documentation refresh

Reviewed the repository git history (forked from `zerw0/twayblade` at
`0.1.1-rc.15`, followed by PR #1 scoping Glassblade and PR #2 implementing the
native SwiftUI/AppKit client and C FFI adapter) and refreshed the documentation
to match the current codebase.

## Changes

- Rewrote [README.md](../../README.md) with a full explanation of what
  Glassblade is, how it relates to upstream Twayblade, an architecture diagram,
  clear sections separating what works today from pending and deferred work,
  requirements, quick start, keyboard shortcuts, testing commands, repository
  layout and a documentation index.
- Updated [docs/architecture/MACOS.md](../architecture/MACOS.md) with a native
  target map, general file attachment and composer focus/hit-target details,
  and the Twayblade-aligned split-view/rail/header/inspector layout.
- Updated [PLAN.md](../../PLAN.md), [DEVELOPMENT.md](../../DEVELOPMENT.md) and
  [docs/compatibility/STATUS.md](../compatibility/STATUS.md) to reflect the
  2026-12-16 and 2026-12-17 composer, attachment, layout and focus work without
  modifying archived Twayblade records.
- Updated stale references to a "planned" FFI or native build in
  [docs/architecture/GPUI.md](../architecture/GPUI.md),
  [docs/architecture/CALLS.md](../architecture/CALLS.md),
  [packaging/README.md](../../packaging/README.md),
  [vendor/README.md](../../vendor/README.md) and
  [tests/integration/README.md](../../tests/integration/README.md).

## Checks

- Documentation-only change on branch `docs/refresh-readme-and-docs` (branched
  from `origin/main` `9bdc532`). No Rust, Swift, shell or configuration source
  files were modified.
- `git diff --check` passed, and a local Markdown link/anchor verification
  script confirmed all 112 local links and anchors across the 12 modified/added
  documentation files resolve cleanly.
- No Rust, Swift, integration or hardware UI builds/tests were run as part of
  this documentation-only update.
