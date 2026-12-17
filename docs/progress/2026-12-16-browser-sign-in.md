# Native browser sign-in for Matrix SSO and OAuth

The native Mac client now discovers each homeserver’s sign-in options.
For [Mozilla Matrix](https://wiki.mozilla.org/Matrix%3AJoin), enter
`mozilla.org`, select Continue and choose Sign In with SSO. The browser
handles provider selection. An optional `-Homeserver mozilla.org` launch
argument prefills the editable field for that launch.

Swift opens an HTTPS authorization URL once through NSWorkspace. The
Rust profile uses the existing SDK flows, validates the handoff, requires
S256 PKCE for OAuth and keeps callbacks and token exchange inside core.
Both flows use the Glassblade account store and Keychain namespace. The
sign-in window supports cancellation, a five-minute callback timeout and
retry. The shared callback page now refers to the Matrix app generically.
Twayblade retains its own client and device names. No GPUI changes were needed.

## Compilation and offline checks

Apple silicon, macOS 27.2.1, SDK 27.2, Swift 6.4.2, authorized local Rust 1.99.1.

- Locked workspace check, Rust formatting, Swift format lint and strict
  Clippy passed. Clippy covered both the workspace with all features and
  the standalone adapter. The locked all-features workspace tests recorded
  434 passed and 41 ignored with an 8 MiB Rust test stack.
- New tests cover SSO without named providers or passwords, OAuth-only
  discovery, unsupported flows, HTTPS handoff and required S256 PKCE.
  The Swift decoder accepts a server offering both browser methods.
- `bash macos/test-glassblade.sh` passed 12 offline Swift tests and skipped
  two opt-in tests. `bash macos/build-glassblade.sh` built the arm64 release
  app. Deep strict signature verification passed. The running app loaded
  its bundled Rust library and acquired the Glassblade profile lock.

## Isolated integration

- `bash tests/integration/run.sh glassblade-browser` passed both Swift cases
  against local Synapse and Matrix Authentication Service. Each used a
  generated account, its own loopback-only test profile and the real C
  boundary. The tests simulated a failed browser launch, then cancelled a
  second attempt and retried. The third attempt used the local form driver
  to exercise registration, consent, the loopback callback and token exchange.
  Both restored the same user through a new bridge in the same process and
  signed out. The form driver replaces the macOS browser handoff in this test.
- `bash macos/test-integration.sh` passed the password and messaging check
  with live login-method discovery against the local fixture. Synapse
  counted one encrypted event and zero plaintext messages. Both scripts
  stopped their test services.

## Mozilla and remaining checks

Anonymous discovery through the packaged adapter resolved `mozilla.org` to
`https://mozilla.modular.im/` and reported SSO and OAuth without a password
option. The release app was launched with `-Homeserver mozilla.org`.
Native UI automation failed to start, so the visible controls and browser
handoff could not be checked interactively. No public account was used. Completing Mozilla’s live browser flow,
verifying a device and recovering encrypted history remain unverified.
