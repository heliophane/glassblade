# Twayblade conversation layout

The native Mac window now follows the [upstream chat reference](../screenshots/chat.png)
and Twayblade’s navigation hierarchy. The rail uses existing conversation
filters while Matrix space membership remains unavailable through the Mac
adapter. Home groups favorites, rooms and direct messages without repeating
favorites. Each group keeps the source ordering. Toolbar search opens the
first visible match. Compact rows leave room for the account menu below
the list.

A room header shows the topic, favorite control, available member count,
confirmed encryption and a details inspector. The bridge caps the member
list at 256. Grouped messages use rounded corners, top-aligned avatars and
colored sender names. Membership changes appear as timeline notices. The
shared glass composer includes a direct paperclip action and paper-plane
send button. No changes to Rust, GPUI or call support were needed.

## Checks

On arm64 macOS 27.3 with Swift 6.4.4 and SDK 27.3, strict Swift format
lint and whitespace checks passed. The offline native suite
(`bash macos/test-glassblade.sh`) passed 20 tests with two integration
tests skipped. Tests cover section ordering, unique favorites, search,
keyboard input and alignment of the four composer controls at 350 and
700 points. The linker warned about two missing Command Line Tools search
paths. The release build (`bash macos/build-glassblade.sh`) and deep strict
signature check passed.

One run of `xcrun swift macos/measure-launch.swift` took 679 ms from process
launch to an on-screen offline preview window. Cold start, input readiness
and authenticated startup remain unmeasured. No live account, server
integration or interoperability checks were run. Visual review, VoiceOver,
keyboard navigation and reduced effects checks remain open.
