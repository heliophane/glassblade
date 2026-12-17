# Packaging in Glassblade

## Glassblade native macOS packaging

The native [Glassblade Mac client](../docs/architecture/MACOS.md) uses its own
packaging scripts and Homebrew tap, separate from Twayblade’s inherited GPUI
packaging below:

- `macos/build-glassblade.sh`: builds the arm64 `macos/build/Glassblade.app`
  bundle against the macOS 26+ SDK, bundling `libglassblade_ffi.dylib` and the
  app icon, and ad hoc signs it by default (`GLASSBLADE_VERSION`,
  `GLASSBLADE_BUILD_NUMBER`, and `GLASSBLADE_SIGN_IDENTITY` are optional
  overrides).
- `macos/make-glassblade-dmg.sh`: packs `Glassblade.app` with an
  `/Applications` shortcut into `dist/Glassblade-<version>-arm64.dmg` using
  `ditto` and `hdiutil`.
- `packaging/homebrew/glassblade.rb`: cask template for Glassblade’s own tap
  (`heliophane/homebrew-glassblade`). Because the app is ad hoc signed (no paid
  Developer ID notarization), it stays out of `homebrew/cask` and explains
  `System Settings › Privacy & Security → Open Anyway` in its caveat without
  stripping quarantine. Render a release cask from `SHA256SUMS` with:
  ```sh
  python3 scripts/glassblade-homebrew-cask.py --version 0.1.0-alpha.1 --sums dist/SHA256SUMS > glassblade.rb
  ```
  (Tests: `python3 scripts/test_glassblade_homebrew_cask.py`.)
- `.github/workflows/glassblade-release.yml`: separate macOS 26 workflow
  triggered manually or by `glassblade-v*` tags (avoiding collision with
  Twayblade’s `v*` workflow in `build.yml`). Publishing releases, pushing tags,
  or updating the tap repository requires explicit authorization.

## Twayblade packaging retained in Glassblade

The remaining inputs package the [upstream GPUI application](../docs/architecture/GPUI.md).
They retain Twayblade’s name, identifiers, icons and release URLs.
On macOS, `macos/build.sh` creates `Twayblade.app` from the Cargo binary, and
its deployment metadata applies only to that bundle. Do not submit changes to
upstream package channels without explicit authorization.

## Upstream packaging reference

- The app icon's source is `assets/twayblade-icon-transparent.png` (1254 px,
  raster; `assets/Twayblade.icns` is the macOS bundle icon). `icons/render.sh`
  regenerates the 512 px Linux PNG and the Windows `twayblade.ico` from it.
  The `.ico` is also embedded in `twayblade.exe` (`crates/app/twayblade.rc`).
- `linux/com.twayblade.desktop.desktop` and `linux/com.twayblade.desktop.metainfo.xml`:
  desktop entry and AppStream data, validated in CI. The window's Wayland
  `app_id` is the same ID, so docks match it to the entry and icon. The
  `matrix:` URI handler is left out until the app accepts a URI on launch.
- Linux packages (#53), built by the Linux job in `build.yml` from the same
  stripped release binary, unsigned:
  - `.deb` with `cargo deb` and `.rpm` with `cargo generate-rpm`, configured
    in `crates/app/Cargo.toml`. Library dependencies are detected from the
    binary; a Secret Service provider and `xdg-desktop-portal` are recommended.
  - AppImage with `linux/build-appimage.sh` (linuxdeploy pinned by tag and
    SHA-256).
  - `aur/PKGBUILD`: template for `twayblade-bin` from the release tarball
    (binary, desktop entry, AppStream data, icon). For a release:
    ```sh
    python3 scripts/aur-pkgbuild.py --version 0.1.1-rc.1 --sums SHA256SUMS > PKGBUILD
    makepkg --printsrcinfo > .SRCINFO   # on Arch
    ```
    Upstream tags become Arch versions without `-` (`0.1.1-rc.1` → `0.1.1rc.1`).
  - Versions: a `v*` tag's version, otherwise `<Cargo version>+git<sha>`;
    `-` becomes `~` so pre-releases sort before the final release.
- Windows installer (#54): `windows/twayblade.wxs`, built by the Windows job
  in `build.yml` with WiX 5 into `Twayblade-<version>-x86_64.msi`. Per-machine
  install in Program Files with a Start menu shortcut carrying the
  AppUserModelID `com.twayblade.desktop`, which Windows needs before it shows
  the app's toast notifications. A Shortcuts page asks whether to add a
  desktop shortcut too (ticked by default; `DESKTOPSHORTCUT=""` skips it in a
  silent install). The installer UI uses the WixToolset.UI extension. Major upgrades replace older versions (and a
  pre-release of the same version). Unsigned. No MSIX: it cannot be
  installed at all without a trusted signature. WiX 6 and later need a
  decision on the Open Source Maintenance Fee EULA, so the build stays on 5.
- `winget/`: manifest templates for `zerw0.Twayblade`. VERSION and SHA256 come
  from a published release; submitting to winget-pkgs needs the signed MSI and
  explicit authorization.
- The Nix package (`nix/package.nix`) writes its own desktop entry.
- The macOS bundle comes from `macos/Info.plist` and `macos/build.sh`;
  `macos/make-dmg.sh` packs it into a compressed disk image with an
  Applications shortcut (`dist/Twayblade-<version>-<arch>.dmg`).
- `homebrew/twayblade.rb`: cask for Twayblade’s tap (#52). The app is ad hoc
  signed, so it stays out of homebrew/cask, which requires notarisation. Its
  caveat explains Open Anyway on first launch, and it does not strip
  quarantine. `scripts/homebrew-cask.py --version X --sums SHA256SUMS` fills
  the version and the DMG's SHA-256 (tests: `python3
  scripts/test_homebrew_cask.py`). Creating and pushing the tap repository
  (`zerw0/homebrew-twayblade`) needs explicit authorization.
- Release flow: pushing a `v*` tag builds every platform and creates a **draft
  pre-release** with the zips, tarball, DMG, `SHA256SUMS` and notes drafted by
  `scripts/release-notes.py` from the PRs merged since the previous tag. A
  person reviews and rewords the notes, then publishes; stable is a separate
  promotion. Pushing a tag needs explicit authorization.

See the [update service](../docs/architecture/UPDATES.md) for the distinction
between downloading an upstream installer and replacing a running app.
