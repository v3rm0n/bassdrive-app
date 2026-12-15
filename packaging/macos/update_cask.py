"""Update an existing Bassdrive cask from a published release."""

import hashlib
from pathlib import Path
import re
import sys

DMG = "Bassdrive-Radio-macOS.dmg"
VERSION = r"(\d+\.\d+\.\d+)"
BUILD = r"(\d+)"


def update(tag, release, cask):
    pubspec = (release / "pubspec.yaml").read_text()
    versions = re.findall(rf"^version: +{VERSION}\+{BUILD} *$", pubspec, re.M)
    if len(versions) != 1 or tag != "v" + versions[0][0]:
        raise ValueError(f"{tag} does not match the tagged pubspec version")
    version, build = versions[0]

    manifest = (release / "SHA256SUMS.txt").read_text()
    hashes = re.findall(rf"^([0-9a-f]{{64}}) +{re.escape(DMG)}$", manifest, re.M)
    digest = hashlib.sha256((release / DMG).read_bytes()).hexdigest()
    if hashes != [digest]:
        raise ValueError(f"Missing, duplicate or incorrect checksum for {DMG}")

    original = cask.read_text()
    version_line = rf'^  version "{VERSION},{BUILD}"$'
    hash_line = r'^  sha256 "[0-9a-f]{64}"$'
    current = re.findall(version_line, original, re.M)
    if len(current) != 1 or len(re.findall(hash_line, original, re.M)) != 1:
        raise ValueError("Unexpected Homebrew cask format")

    # A previous release may finish or be retried after a newer one.
    def order(pair):
        number, revision = pair
        return (*map(int, number.split(".")), int(revision))

    if order(versions[0]) < order(current[0]):
        print(f"Skipping {tag} because the tap is newer")
        return

    updated = re.sub(version_line, f'  version "{version},{build}"', original, flags=re.M)
    updated = re.sub(hash_line, f'  sha256 "{digest}"', updated, flags=re.M)
    if updated != original:
        cask.write_text(updated)


if __name__ == "__main__":
    update(sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3]))
