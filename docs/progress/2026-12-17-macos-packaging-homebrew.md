# Native macOS DMG packaging and Homebrew tap (2026-12-17)

Added standalone macOS `.dmg` packaging, a Homebrew Cask template and generator,
a separate `macos-26` GitHub Actions release workflow, and published the first
ad hoc signed pre-release (`0.1.0-alpha.1`) along with the
`heliophane/homebrew-glassblade` tap.

## What changed

- **Native `.app` bundle polish and versioning**
  - [macos/Glassblade-Info.plist](../../macos/Glassblade-Info.plist): added
    `LSApplicationCategoryType` (`public.app-category.social-networking`),
    `LSFileQuarantineEnabled`, and `NSHighResolutionCapable`.
  - [macos/build-glassblade.sh](../../macos/build-glassblade.sh): cleans stale
    bundle output before staging, supports optional `GLASSBLADE_VERSION`,
    `GLASSBLADE_BUILD_NUMBER`, and `GLASSBLADE_SIGN_IDENTITY` (default `-`),
    strips both `libglassblade_ffi.dylib` and `Glassblade`, and verifies with
    `codesign --verify --strict --deep`.
  - [.gitignore](../../.gitignore): ignores local `/dist/` build artifacts.
- **DMG packager and Homebrew cask**
  - [macos/make-glassblade-dmg.sh](../../macos/make-glassblade-dmg.sh): stages
    `Glassblade.app` via `ditto` with an `/Applications` symlink into a verified
    UDZO disk image (`dist/Glassblade-<version>-arm64.dmg`).
  - [packaging/homebrew/glassblade.rb](../../packaging/homebrew/glassblade.rb):
    cask template for `heliophane/homebrew-glassblade` targeting `arch: :arm64`,
    `macos: :tahoe` (macOS 26+), Glassblade’s GitHub Release tag scheme
    (`glassblade-v<version>`), Glassblade’s `zap` paths, and the Gatekeeper
    `Open Anyway` caveat without stripping quarantine.
  - [scripts/glassblade-homebrew-cask.py](../../scripts/glassblade-homebrew-cask.py)
    and
    [scripts/test_glassblade_homebrew_cask.py](../../scripts/test_glassblade_homebrew_cask.py):
    version/SHA-256 stamping from `SHA256SUMS` and unit tests.
- **Separate release workflow and documentation**
  - [.github/workflows/glassblade-release.yml](../../.github/workflows/glassblade-release.yml):
    separate `macos-26` workflow triggered manually or by `glassblade-v*` tags,
    leaving Twayblade’s `.github/workflows/build.yml` and packaging intact.
  - Updated [README.md](../../README.md) and [packaging/README.md](../../packaging/README.md).
- **Published artifacts (authorized by user)**
  - GitHub pre-release: `heliophane/glassblade` tag `glassblade-v0.1.0-alpha.1`
    with `Glassblade-0.1.0-alpha.1-arm64.dmg` (27 MiB, SHA-256
    `a8ec11c5ea2a20e1def1d91f9c343771d81e38a8b80237fb9842efd3b0b1977f`) and
    `SHA256SUMS`.
  - Homebrew tap repo: `heliophane/homebrew-glassblade` (`Casks/glassblade.rb`
    and `README.md`).

## Verification

Environment: Apple silicon (`arm64`), macOS 27.3 (`26C62`), Apple Swift 6.4.4
(Command Line Tools; `actool` not installed), local Rust toolchain (`nix` not
installed on host).

- **Offline Python cask tests:** `python3 scripts/test_glassblade_homebrew_cask.py`
  (3/3 passed) and `python3 scripts/test_homebrew_cask.py` (3/3 passed).
- **Native Swift & icon tests:** `bash macos/test-icon.sh` passed;
  `bash macos/test-glassblade.sh` passed 23/23 offline tests across 4 suites
  (2 opt-in isolated Matrix tests skipped).
- **Release build, DMG, and launch baseline:**
  - `GLASSBLADE_VERSION=0.1.0-alpha.1 bash macos/build-glassblade.sh` and
    `GLASSBLADE_VERSION=0.1.0-alpha.1 bash macos/make-glassblade-dmg.sh`
    produced `dist/Glassblade-0.1.0-alpha.1-arm64.dmg` (27 MiB).
  - Read-only DMG mount verified `Applications -> /Applications`,
    `Glassblade.app`, `Info.plist`, and `codesign --verify --strict --deep`.
  - `ruby -c dist/glassblade.rb` returned `Syntax OK`.
  - `xcrun swift macos/measure-launch.swift` launched `--preview` to an
    on-screen window in `0.742 s`.
- **End-to-end Homebrew install:**
  - `brew tap heliophane/glassblade`, `brew trust heliophane/glassblade`,
    `brew info --cask heliophane/glassblade/glassblade`,
    `brew livecheck --cask heliophane/glassblade/glassblade`
    (`0.1.0-alpha.1 ==> 0.1.0-alpha.1`), and
    `brew install --cask heliophane/glassblade/glassblade` succeeded, installing
    `/Applications/Glassblade.app` (verified with
    `codesign --verify --strict --deep`).

## Remaining gaps

- **First-launch Gatekeeper UX on a clean Mac:** Installing via Homebrew
  preserves quarantine; launching `/Applications/Glassblade.app` via Finder
  after `Open Anyway` and verifying session restore across a Homebrew upgrade
  still need physical user verification.
- **Liquid Glass compiled icon (`Assets.car`):** Local build used Command Line
  Tools (`Glassblade.icns` fallback); building with full Xcode / `actool` on a
  `macos-26` runner has not been executed yet.
- **GitHub Actions workflow run:** `.github/workflows/glassblade-release.yml`
  has not been executed on hosted GitHub Actions yet.
- **Signing and notarization:** Builds remain ad hoc signed; paid Developer ID
  signing, notarization, and in-app update checks remain pending.
