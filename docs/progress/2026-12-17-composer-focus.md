# Composer focus and click targets

The user reported that typing N selected channels while attempting to start
a draft. Hosted AppKit tests reproduced clicks hitting the scroll clip view
when the editor was empty. The native text view now spans the full 40-point
field, with internal text insets. The scroll view redirects background hits
to its editor and leaves scrollbar handling alone.

Clicking a room, submitting a search result or choosing a recipient requests
focus for that live room's draft. The list keeps keyboard navigation when
deliberately focused. No global keystroke handlers or Rust changes were added.

On Apple silicon with Swift 6.4.4 and SDK 27.3, strict Swift format lint
and whitespace checks passed. `bash macos/test-glassblade.sh` passed 21
offline tests with two opt-in tests skipped. Hit tests covered empty and
populated fields at three vertical positions and two widths. A hosted window
moved focus from a table to the composer and delivered the full test phrase
through synthetic key events. `bash macos/build-glassblade.sh` produced an
arm64 build that passed deep strict signature verification. The test linker
warned about missing Command Line Tools search paths.

Manual sidebar clicks, input methods, accessibility and live Matrix sessions
were not exercised. No messages were sent.
