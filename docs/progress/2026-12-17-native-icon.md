# Native app icon and screenshots

The native bundle uses [Glassblade.icon](../../Glassblade.icon) through
Xcode’s asset compiler. With standalone Command Line Tools, the build
creates a multi-resolution ICNS from the same macOS export used in the
README. Sign-in displays the application icon. Twayblade keeps its own
artwork and packaging.

After editing the Icon Composer document, refresh the export from the
repository root and check the active packaging path.

```sh
"/Applications/Icon Composer.app/Contents/Executables/ictool" Glassblade.icon \
  --export-image --output-file "$PWD/macos/Glassblade.png" \
  --platform macOS --rendition Default --width 1024 --height 1024 --scale 1
bash macos/test-icon.sh
```

## Verification on Apple silicon, macOS 27.3

- Built with `xcrun swift build -c release --arch arm64` in macos and
  packaged with the existing release FFI library. Nix was unavailable,
  so the Rust build step was skipped. The standalone tools icon test
  extracted the 1024-pixel rendition. The packaged app passed
  `codesign --verify --strict macos/build/Glassblade.app`.
- Captured the [conversation](../glassblade/conversation.png) and
  [inspector](../glassblade/inspector.png) with ScreenCaptureKit in a
  temporary build of the SwiftUI app. Capture code selected the appearance,
  sized the window and opened the inspector. Both use offline sample data.
- The full Xcode asset compiler path, Finder and Dock rendering, sign-in
  appearance, accessibility, live Matrix integration and interoperability
  were not tested in this change.
