# 2026-12-18 · Green outgoing message bubbles

Frontend: native SwiftUI client (`macos/`).

## Change

Outgoing (your own) text bubbles in `Conversation.swift` now fill with
`#249E5C` through `Color.outgoingBubble` instead of the system accent color.
Incoming bubbles, the send button and sidebar selection still follow the
system accent.

## Verification

- `swift build` in `macos/` succeeded on Apple silicon.
- Not visually checked in a running app.

## Remaining gaps

- White body text on `#249E5C` has a contrast ratio of about 3.4:1, below
  WCAG AA (4.5:1) for body text. Check readability and Increase Contrast on a Mac.
- The color is fixed and does not adapt to dark mode.
