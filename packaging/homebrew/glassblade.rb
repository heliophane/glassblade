# Homebrew cask template for Glassblade's own tap,
# heliophane/homebrew-glassblade. `scripts/glassblade-homebrew-cask.py`
# fills VERSION and SHA256 from a release's SHA256SUMS. The app is ad hoc
# signed, so it is for our tap only: homebrew/cask requires apps that pass
# Gatekeeper. Gatekeeper asks on first launch; the caveat says how, and
# nothing here removes quarantine.
cask "glassblade" do
  version "VERSION"
  sha256 "SHA256"

  url "https://github.com/heliophane/glassblade/releases/download/glassblade-v#{version}/Glassblade-#{version}-arm64.dmg"
  name "Glassblade"
  desc "Native macOS Matrix client with end-to-end encryption"
  homepage "https://github.com/heliophane/glassblade"

  # Releases are pre-releases for now, which GitHub's "latest release" skips.
  livecheck do
    url :url
    regex(/^glassblade-v(\d+(?:\.\d+)+(?:-[0-9A-Za-z.]+)?)$/i)
    strategy :github_releases do |json, regex|
      json.map do |release|
        next if release["draft"]

        release["tag_name"]&.[](regex, 1)
      end
    end
  end

  depends_on arch: :arm64
  depends_on macos: :tahoe

  app "Glassblade.app"

  # Signed-in sessions live in the login Keychain (`dev.glassblade.matrix`)
  # and are not removed here.
  zap trash: [
    "~/Library/Application Support/Glassblade.Glassblade",
    "~/Library/Preferences/dev.glassblade.mac.plist",
    "~/Library/Saved Application State/dev.glassblade.mac.savedState",
  ]

  caveats <<~EOS
    Glassblade is not notarised. On first launch macOS refuses to open it:
    choose Done, then open System Settings › Privacy & Security and click
    Open Anyway next to Glassblade.
  EOS
end
