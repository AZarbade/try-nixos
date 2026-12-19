#!/usr/bin/env python3
"""The factory provenance report printed after make build."""

from __future__ import annotations

from datetime import datetime, timedelta, timezone
import importlib.util
import json
from pathlib import Path
import subprocess
import tempfile
import unittest

REPOSITORY = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("factory_freshness", REPOSITORY / "scripts/factory-freshness.py")
assert SPEC is not None and SPEC.loader is not None
freshness = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(freshness)

BUILT = datetime(2026, 10, 16, 10, 0, tzinfo=timezone.utc)
PINNED = "d33083e70a19ddc785e800fe616d5458c4651efb"
OLDER = "0" * 40


class FactoryFreshnessTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.guest = self.root / "dist/guest"
        self.guest.mkdir(parents=True)
        self.lock = self.root / "guest/nixos/flake.lock"
        self.lock.parent.mkdir(parents=True)
        self.write_lock(PINNED)
        self.write_factory()

    def write_lock(self, revision: str) -> None:
        self.lock.write_text(json.dumps({
            "nodes": {"nixpkgs": {"locked": {"rev": revision}}},
            "root": "root", "version": 7,
        }))

    def write_factory(self, **overrides: object) -> None:
        factory = {
            "format": 1,
            "kind": "try-nixos-factory",
            "platform": "aarch64",
            "boot": "uefi-systemd-boot",
            "nixos": "26.11",
            "nixpkgs_revision": PINNED,
            "built": BUILT.strftime("%Y-%m-%dT%H:%M:%SZ"),
        }
        factory.update(overrides)
        (self.guest / "factory.json").write_text(json.dumps(factory))

    def report(self, after: timedelta) -> list[str]:
        return freshness.report(self.root, BUILT + after)

    def test_a_factory_built_from_the_pinned_revision_is_current(self) -> None:
        self.assertEqual([], freshness.check(self.root))
        self.assertEqual(
            [f"[factory] Matches the pinned nixpkgs {PINNED[:12]} "
             "(built 3 h ago; NixOS 26.11)."],
            self.report(timedelta(hours=3)),
        )

    def test_a_changed_pin_is_reported_with_a_refresh_hint(self) -> None:
        self.write_factory(nixpkgs_revision=OLDER)
        self.assertEqual(
            [f"the factory was built from nixpkgs {OLDER}, "
             f"but guest/nixos/flake.lock pins {PINNED}"],
            freshness.check(self.root),
        )
        lines = self.report(timedelta(hours=1, minutes=5))
        self.assertIn(f"Built 1 h 5 min ago from nixpkgs {OLDER[:12]}", lines[0])
        self.assertIn(f"pins {PINNED[:12]}", lines[0])
        self.assertIn("Run `make refresh`", lines[0])

    def test_a_changed_lock_invalidates_the_factory(self) -> None:
        self.write_lock(OLDER)
        reasons = freshness.check(self.root)
        self.assertEqual(1, len(reasons))
        self.assertIn(f"flake.lock pins {OLDER}", reasons[0])
        self.assertIn("Run `make refresh`", self.report(timedelta(days=2))[0])

    def test_unrecorded_revision_and_wrong_kind_need_a_rebuild(self) -> None:
        self.write_factory(nixpkgs_revision=None)
        self.assertEqual(
            ["the factory does not record the nixpkgs revision it was built from"],
            freshness.check(self.root),
        )
        self.assertIn("without a recorded nixpkgs revision", self.report(timedelta(minutes=30))[0])

        self.write_factory(kind="upstream-shell-factory")
        self.assertEqual(
            ["the factory manifest is not a try-nixos-factory"],
            freshness.check(self.root),
        )

    def test_missing_or_unreadable_inputs_fail_closed(self) -> None:
        (self.guest / "factory.json").unlink()
        self.assertEqual(["no factory has been built"], freshness.check(self.root))
        self.assertEqual([], self.report(timedelta(hours=1)))

        self.lock.write_text("not json")
        self.write_factory()
        self.assertTrue(freshness.check(self.root)[0].startswith("could not read guest/nixos/flake.lock"))
        self.assertIn("could not read the pinned nixpkgs revision", self.report(timedelta(minutes=30))[0])

        self.lock.write_text(json.dumps({"nodes": {"nixpkgs": {"locked": {"rev": "short"}}}}))
        self.assertIn("no valid nixpkgs revision", freshness.check(self.root)[0])

    def test_check_command_exit_status(self) -> None:
        script = str(REPOSITORY / "scripts/factory-freshness.py")
        current = subprocess.run([script, "--root", str(self.root), "--check"],
                                 capture_output=True, text=True)
        self.assertEqual(0, current.returncode, current.stderr)
        self.assertIn("Factory matches the pinned nixpkgs revision", current.stdout)
        self.write_lock(OLDER)
        stale = subprocess.run([script, "--root", str(self.root), "--check"],
                               capture_output=True, text=True)
        self.assertEqual(1, stale.returncode, stale.stderr)
        self.assertIn("flake.lock pins", stale.stdout)

    def test_ages_read_naturally(self) -> None:
        self.assertEqual(freshness.age_text(20), "under a minute")
        self.assertEqual(freshness.age_text(59 * 60), "59 min")
        self.assertEqual(freshness.age_text(3600), "1 h")
        self.assertEqual(freshness.age_text(26 * 3600), "1 d 2 h")

    def test_make_build_reports_and_make_refresh_forces_the_factory(self) -> None:
        build = subprocess.run(["make", "-n", "build"], cwd=REPOSITORY, check=True,
                               capture_output=True, text=True).stdout
        self.assertIn("scripts/factory-freshness.py", build)
        refresh = subprocess.run(["make", "-n", "refresh"], cwd=REPOSITORY, check=True,
                                 capture_output=True, text=True).stdout
        self.assertIn("guest FORCE=1", refresh)
        self.assertLess(refresh.index("guest FORCE=1"), refresh.index(" build"))


if __name__ == "__main__":
    unittest.main()
