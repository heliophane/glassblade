"""Tests for glassblade-homebrew-cask.py: `python3 scripts/test_glassblade_homebrew_cask.py`."""
import importlib.util
import unittest
from pathlib import Path

spec = importlib.util.spec_from_file_location(
    "glassblade_homebrew_cask", Path(__file__).with_name("glassblade-homebrew-cask.py")
)
cask = importlib.util.module_from_spec(spec)
spec.loader.exec_module(cask)

HASH = "ab" * 32


class GlassbladeHomebrewCask(unittest.TestCase):
    def template(self):
        return cask.TEMPLATE.read_text()

    def test_fills_version_and_the_dmg_checksum(self):
        sums = f"{'cd' * 32}  Glassblade-0.1.0-alpha.1-arm64.zip\n{HASH}  Glassblade-0.1.0-alpha.1-arm64.dmg\n"
        out = cask.render(self.template(), "0.1.0-alpha.1", sums)
        self.assertIn('version "0.1.0-alpha.1"', out)
        self.assertIn(f'sha256 "{HASH}"', out)
        self.assertIn("depends_on arch: :arm64", out)
        self.assertIn("depends_on macos: :tahoe", out)
        self.assertIn('app "Glassblade.app"', out)
        self.assertIn("heliophane/glassblade/releases/download/glassblade-v#{version}/Glassblade-#{version}-arm64.dmg", out)
        self.assertNotIn('"VERSION"', out)
        self.assertNotIn('"SHA256"', out)

    def test_accepts_binary_mode_lines_and_stable_versions(self):
        out = cask.render(self.template(), "0.2.0", f"{HASH} *Glassblade-0.2.0-arm64.dmg\n")
        self.assertIn('version "0.2.0"', out)

    def test_refuses_missing_dmg_bad_hash_and_bad_versions(self):
        with self.assertRaises(ValueError):
            cask.render(self.template(), "0.1.0-alpha.1", f"{HASH}  Twayblade-0.1.0-alpha.1-arm64.dmg\n")
        with self.assertRaises(ValueError):
            cask.render(self.template(), "0.1.0-alpha.1", "short  Glassblade-0.1.0-alpha.1-arm64.dmg\n")
        for version in ["v0.1.0", "glassblade-v0.1.0", "0.1", "0.1.0; rm -rf /", ""]:
            with self.assertRaises(ValueError):
                cask.render(self.template(), version, f"{HASH}  Glassblade-{version}-arm64.dmg\n")


if __name__ == "__main__":
    unittest.main()
