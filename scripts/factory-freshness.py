#!/usr/bin/env python3
"""Say whether the factory matches the pinned NixOS inputs.

The factory is built from the nixpkgs revision locked in
guest/nixos/flake.lock and records that revision in dist/guest/factory.json.
This compares the recorded revision with the lock file. `make build` prints
the report; `make refresh` rebuilds the factory.

--check is the strict form `make release` uses to decide whether the cached
factory can ship: it exits 0 only when factory.json was built from the
pinned revision.
"""

from __future__ import annotations

import argparse
from datetime import datetime, timezone
import json
from pathlib import Path
import re
import sys

LOCK_PATH = Path("guest/nixos/flake.lock")
FACTORY_PATH = Path("dist/guest/factory.json")


def age_text(seconds: float) -> str:
    minutes = int(seconds // 60)
    if minutes < 1:
        return "under a minute"
    if minutes < 60:
        return f"{minutes} min"
    hours, minutes = divmod(minutes, 60)
    if hours < 24:
        return f"{hours} h {minutes} min" if minutes else f"{hours} h"
    days, hours = divmod(hours, 24)
    return f"{days} d {hours} h" if hours else f"{days} d"


def read_locked_revision(root: Path) -> str:
    try:
        lock = json.loads((root / LOCK_PATH).read_text())
        revision = lock["nodes"]["nixpkgs"]["locked"]["rev"]
    except (OSError, ValueError, KeyError, TypeError) as error:
        raise ValueError(f"could not read {LOCK_PATH}: {error}") from error
    if not isinstance(revision, str) or re.fullmatch(r"[0-9a-f]{40}", revision) is None:
        raise ValueError(f"{LOCK_PATH} has no valid nixpkgs revision")
    return revision


def read_factory(root: Path) -> dict | None:
    path = root / FACTORY_PATH
    try:
        factory = json.loads(path.read_text())
    except FileNotFoundError:
        return None
    except (OSError, ValueError) as error:
        raise ValueError(f"could not read {FACTORY_PATH}: {error}") from error
    if not isinstance(factory, dict):
        raise ValueError(f"{FACTORY_PATH} is not a JSON object")
    return factory


def check(root: Path) -> list[str]:
    """Why the factory does not match the pinned inputs; empty when it does."""
    try:
        factory = read_factory(root)
    except ValueError as error:
        return [str(error)]
    if factory is None:
        return ["no factory has been built"]
    if factory.get("format") != 1 or factory.get("kind") != "try-nixos-factory":
        return ["the factory manifest is not a try-nixos-factory"]
    try:
        locked = read_locked_revision(root)
    except ValueError as error:
        return [str(error)]
    recorded = factory.get("nixpkgs_revision")
    if not isinstance(recorded, str) or not recorded:
        return ["the factory does not record the nixpkgs revision it was built from"]
    if recorded != locked:
        return [
            f"the factory was built from nixpkgs {recorded}, "
            f"but {LOCK_PATH} pins {locked}"
        ]
    return []


def report(root: Path, now: datetime) -> list[str]:
    try:
        factory = read_factory(root)
    except ValueError:
        return []
    if factory is None:
        return []
    try:
        built = datetime.strptime(factory["built"], "%Y-%m-%dT%H:%M:%SZ").replace(
            tzinfo=timezone.utc
        )
    except (KeyError, TypeError, ValueError):
        return []
    age = age_text((now - built).total_seconds())
    summary = f"NixOS {factory.get('nixos', '?')}"
    recorded = factory.get("nixpkgs_revision")
    try:
        locked = read_locked_revision(root)
    except ValueError as error:
        return [
            f"[factory] Built {age} ago ({summary}); could not read the pinned "
            f"nixpkgs revision: {error}."
        ]
    if recorded == locked:
        return [
            f"[factory] Matches the pinned nixpkgs {locked[:12]} "
            f"(built {age} ago; {summary})."
        ]
    if not isinstance(recorded, str) or not recorded:
        return [
            f"[factory] Built {age} ago ({summary}) without a recorded nixpkgs revision. "
            "Run `make refresh` to rebuild the factory."
        ]
    return [
        f"[factory] Built {age} ago from nixpkgs {recorded[:12]}, but {LOCK_PATH} "
        f"pins {locked[:12]} ({summary}). Run `make refresh` to rebuild the factory."
    ]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", required=True, type=Path)
    parser.add_argument(
        "--check",
        action="store_true",
        help="exit 1 unless the factory matches the pinned nixpkgs revision",
    )
    args = parser.parse_args()
    if args.check:
        reasons = check(args.root)
        for reason in reasons:
            print(f"[factory] {reason[0].upper()}{reason[1:]}.")
        if not reasons:
            print("[factory] Factory matches the pinned nixpkgs revision.")
        return 1 if reasons else 0
    for line in report(args.root, datetime.now(timezone.utc)):
        print(line)
    return 0


if __name__ == "__main__":
    sys.exit(main())
