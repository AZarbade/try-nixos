#!/usr/bin/env python3
"""Write a stand-in for dist/guest, so CI can build the app and the kit on macOS.

The factory needs privileged ARM64 Docker and Nix, and a kit carries only the
image's download manifest. This writes the files build-app.sh reads, with a
small placeholder image. Nothing here boots.
"""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import sys


IMAGE = "try-nixos-aarch64.img"
NIXPKGS_REVISION = "d33083e70a19ddc785e800fe616d5458c4651efb"


def write(output: Path) -> None:
    output.mkdir(parents=True, exist_ok=True)
    compressed = output / f"{IMAGE}.zst"
    compressed.write_bytes(hashlib.sha256(b"fixture factory").digest() * 32768)
    factory = {
        "format": 1,
        "kind": "try-nixos-factory",
        "platform": "aarch64",
        "boot": "uefi-systemd-boot",
        "nixos": "26.11",
        "nixpkgs_revision": NIXPKGS_REVISION,
        "built": "2026-12-19T00:00:00Z",
        "disk": {"path": IMAGE, "bytes": 21474836480, "sha256": hashlib.sha256(b"fixture disk").hexdigest()},
        "compressed": {"path": compressed.name, "sha256": hashlib.sha256(compressed.read_bytes()).hexdigest()},
    }
    (output / "factory.json").write_text(json.dumps(factory, indent=2) + "\n")
    names = [compressed.name, "factory.json"]
    (output / "SHA256SUMS").write_text("".join(
        f"{hashlib.sha256((output / name).read_bytes()).hexdigest()}  {name}\n" for name in names))
    print(f"[fixture] {output}: {compressed.name}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    write(parser.parse_args().output)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError) as error:
        print(f"fixture-guest: {error}", file=sys.stderr)
        raise SystemExit(1)
