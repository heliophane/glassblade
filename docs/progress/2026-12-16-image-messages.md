# Image messages and screenshot paste

The user confirmed Mozilla sign-in and text sending in the previous build.
Images appeared as “Attachment” because the bridge grouped images with
generic files, and the Swift composer accepted only text. The reported
session had not been verified. These two UI gaps applied even to rooms
without encryption.

## Changes

- Native timeline rows now distinguish images, stickers, other files and
  undecryptable events. Photos have an inline preview, caption, retry
  action and a larger still-image viewer. The sidebar labels photo and
  sticker previews. Other files can show their sanitized names.
- The [Mac editor](../../macos/Sources/Glassblade/MessageEditor.swift) handles
  ⌘V through NSTextView. The plus menu also offers Paste Image. PNG, TIFF
  and JPEG clipboard images are converted to PNG off the main actor. One
  removable image stays with the room draft until the user sends it.
  Draft text becomes the caption. Edits made while queueing survive.
- The [adapter](../../crates/glassblade-ffi/src/images.rs) uses one-shot
  cancellable reads and up to three preview operations. No URLs, keys or
  image bytes enter timeline JSON. One image upload can be prepared at a
  time. Core reuses its SDK media handling, accepts an optional caption
  and keeps dimensions from one background decode. GPUI was unchanged.
- Paste limits are 96 MiB of clipboard input, 8,192 pixels per side,
  16,777,216 total pixels and 24 MiB of PNG data. The homeserver can set
  a lower upload limit. Timeline previews and the larger still use core’s
  existing decode budgets.

## Verification

On Apple silicon with macOS 27.2.1, SDK 27.2, Swift 6.4.2 and authorized
local Rust 1.99.1, Rust formatting, locked workspace check and strict
Clippy passed. Clippy also checked the standalone adapter. The locked
all-features Rust test run with an 8 MiB stack passed 435 tests and
ignored 41. The Twayblade test linker warned about compact unwind size.

Swift format lint passed. The offline run passed 16 Swift tests and skipped
the two opt-in cases. The arm64 release bundle passed deep strict signature
verification. The linker warned about two Command Line Tools search paths.
One fresh process in offline preview mode reached an on-screen window in
832 ms. Cold start and signed-in responsiveness remain unmeasured.

Swift tests used an isolated pasteboard with generated TIFF data and a
SwiftUI hosting view with a 350-point-wide composer. They checked text
entry, draft isolation, image removal, invalid input and event kinds.

`bash macos/test-integration.sh` used generated local Synapse accounts.
A separate sender posted a captionless photo in an unencrypted room.
The native client loaded a preview and the 320 × 240 larger image. It
then sent text and a captioned screenshot to an encrypted room, loaded
the 512 × 256 preview, rejected an earlier room generation and reopened
the 640 × 320 image after restoring the session. The sender’s server
records showed two encrypted events and zero plaintext message events.
Both stored uploads were binary octet streams without PNG signatures.
The fixture signed out and stopped.

## Remaining checks

The clipboard test exercised the editor’s paste path with a private board.
The live ⌘V shortcut, appearance, VoiceOver, Mozilla media and decryption
by a second device remain unverified. Device verification and recovery
of historical encryption keys are separate work. No user account or
system clipboard was used in these checks.
