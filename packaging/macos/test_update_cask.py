import hashlib
from pathlib import Path
import tempfile
import unittest

from update_cask import DMG, update


class CaskUpdateTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.release = Path(tmp.name)
        (self.release / "pubspec.yaml").write_text("version: 0.10.0+21\n")
        (self.release / DMG).write_bytes(b"test dmg")
        self.digest = hashlib.sha256(b"test dmg").hexdigest()
        self.manifest = self.release / "SHA256SUMS.txt"
        self.manifest.write_text(f"{self.digest}  {DMG}\n")
        self.cask = self.release / "bassdrive-radio.rb"
        self.original = '  version "0.9.9,20"\n  sha256 "' + "a" * 64 + '"\n  app "Bassdrive Radio.app"\n'
        self.cask.write_text(self.original)

    def test_update_and_retry(self):
        expected = self.original.replace("0.9.9,20", "0.10.0,21").replace("a" * 64, self.digest)
        for _ in range(2):
            update("v0.10.0", self.release, self.cask)
            self.assertEqual(self.cask.read_text(), expected)

    def test_no_downgrade(self):
        for version in ("0.10.0,22", "0.11.0,1"):
            newer = self.original.replace("0.9.9,20", version)
            self.cask.write_text(newer)
            update("v0.10.0", self.release, self.cask)
            self.assertEqual(self.cask.read_text(), newer)

    def test_tag_mismatch(self):
        with self.assertRaises(ValueError):
            update("v0.10.1", self.release, self.cask)
        self.assertEqual(self.cask.read_text(), self.original)

    def test_invalid_checksums(self):
        valid = self.manifest.read_text()
        for contents in ("", valid * 2, valid.replace(self.digest, "b" * 64)):
            self.manifest.write_text(contents)
            with self.assertRaises(ValueError):
                update("v0.10.0", self.release, self.cask)
            self.assertEqual(self.cask.read_text(), self.original)

    def test_unexpected_cask_format(self):
        invalid = self.original.replace("sha256", "sha512")
        self.cask.write_text(invalid)
        with self.assertRaises(ValueError):
            update("v0.10.0", self.release, self.cask)
        self.assertEqual(self.cask.read_text(), invalid)
