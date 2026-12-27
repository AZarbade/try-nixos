#!/usr/bin/env python3
from __future__ import annotations

import json
import os
from pathlib import Path
import stat
import subprocess
import sys
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
CLI = ROOT / "guest/nixos/install/install.py"
FAKE_NIX = r'''#!/usr/bin/env python3
import json, os, sys
from pathlib import Path

args = sys.argv[1:]
log = Path(os.environ["FAKE_NIX_LOG"])
with log.open("a", encoding="utf-8") as handle:
    handle.write(json.dumps(args) + "\n")

state_path = Path(os.environ["FAKE_NIX_STATE"])
state = json.loads(state_path.read_text()) if state_path.exists() else {}

def profile_value():
    if "--profile" in args:
        return args[args.index("--profile") + 1]
    return None

def operands():
    result = []
    skip = False
    for arg in args[2:]:
        if skip:
            skip = False
            continue
        if arg == "--profile":
            skip = True
            continue
        result.append(arg)
    return result

if len(args) >= 2 and args[0] == "profile":
    command = args[1]
    if command == "list":
        elements = {
            name: {
                "attrPath": f"legacyPackages.aarch64-linux.{value['attr']}",
                "storePaths": [f"/nix/store/fake-{name}-1.0"],
            }
            for name, value in state.items()
        }
        print(json.dumps({"elements": elements, "version": 3}))
        sys.exit(0)
    if command == "add":
        profile = Path(profile_value())
        for ref in operands():
            attr = ref.split("#", 1)[1]
            state[attr] = {"attr": attr}
            desktop = profile / "share/applications" / f"{attr}.desktop"
            desktop.parent.mkdir(parents=True, exist_ok=True)
            desktop.write_text(f"[Desktop Entry]\nName={attr}\nExec={attr}\n", encoding="utf-8")
        state_path.write_text(json.dumps(state))
        sys.exit(0)
    if command == "remove":
        profile = Path(profile_value())
        for name in operands():
            if name not in state:
                print(f"error: {name} is not installed", file=sys.stderr)
                sys.exit(1)
            del state[name]
            desktop = profile / "share/applications" / f"{name}.desktop"
            if desktop.exists():
                desktop.unlink()
        state_path.write_text(json.dumps(state))
        sys.exit(0)
    if command == "upgrade":
        sys.exit(0)

if len(args) >= 2 and args[0] == "search":
    query = args[2] if len(args) > 2 else ""
    if query == "nothing":
        print("{}")
    else:
        print(json.dumps({
            "legacyPackages.aarch64-linux.firefox": {
                "pname": "firefox",
                "version": "128.0",
                "description": "Web browser",
            },
            "legacyPackages.aarch64-linux.firefox-esr": {
                "pname": "firefox-esr",
                "version": "115.0",
                "description": "Extended support browser",
            },
            "legacyPackages.aarch64-linux.python3Packages.firefox": {
                "pname": "firefox",
                "version": "1.0",
                "description": "Nested package",
            },
        }))
    sys.exit(0)

print(f"unexpected nix arguments: {args}", file=sys.stderr)
sys.exit(64)
'''


class InstallAppsTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temp = tempfile.TemporaryDirectory(prefix="try-install-test.")
        self.root = Path(self.temp.name)
        self.fake_nix = self.write_script("nix", FAKE_NIX)
        self.log = self.root / "nix.log"
        self.state = self.root / "state.json"
        self.profile = self.root / "home/.local/state/nix/profiles/profile"
        self.env = os.environ.copy()
        self.env.update(
            {
                "HOME": str(self.root / "home"),
                "TRY_NIXOS_INSTALL_PROFILE": str(self.profile),
                "TRY_NIXOS_INSTALL_NIX_BIN": str(self.fake_nix),
                "FAKE_NIX_LOG": str(self.log),
                "FAKE_NIX_STATE": str(self.state),
            }
        )

    def tearDown(self) -> None:
        self.temp.cleanup()

    def write_script(self, name: str, content: str) -> Path:
        path = self.root / name
        path.write_text(content, encoding="utf-8")
        path.chmod(path.stat().st_mode | stat.S_IXUSR)
        return path

    def run_cli(self, *arguments: str, check: bool = True) -> subprocess.CompletedProcess[str]:
        result = subprocess.run(
            [sys.executable, str(CLI), *arguments],
            text=True,
            capture_output=True,
            env=self.env,
            cwd=ROOT,
            check=False,
        )
        if check and result.returncode != 0:
            self.fail(f"command failed ({result.returncode}): {result.args}\nstdout: {result.stdout}\nstderr: {result.stderr}")
        return result

    def calls(self) -> list[list[str]]:
        if not self.log.exists():
            return []
        return [json.loads(line) for line in self.log.read_text(encoding="utf-8").splitlines()]

    def test_install_adds_packages_and_mirrors_desktop_entries(self) -> None:
        result = self.run_cli("install", "firefox", "nixpkgs#hello")
        self.assertIn("Installed 2 package(s)", result.stdout)
        self.assertIn("Super+Space launcher", result.stdout)
        calls = self.calls()
        self.assertEqual(
            calls[0],
            ["profile", "add", "--profile", str(self.profile), "nixpkgs#firefox", "nixpkgs#hello"],
        )
        self.assertEqual(json.loads(self.state.read_text()), {"firefox": {"attr": "firefox"}, "hello": {"attr": "hello"}})
        local_apps = self.root / "home/.local/share/applications"
        self.assertTrue((local_apps / "firefox.desktop").is_symlink())
        self.assertTrue((local_apps / "hello.desktop").is_symlink())

    def test_search_formats_results_and_strips_flake_prefix(self) -> None:
        result = self.run_cli("search", "firefox")
        lines = result.stdout.strip().splitlines()
        self.assertEqual(len(lines), 3)
        self.assertIn("firefox (128.0) - Web browser", lines)
        self.assertIn("python3Packages.firefox (1.0) - Nested package", lines)
        empty = self.run_cli("search", "nothing")
        self.assertIn("No packages found", empty.stdout)
        self.assertEqual(self.calls()[0], ["search", "nixpkgs", "firefox", "--json"])

    def test_list_shows_installed_packages(self) -> None:
        self.run_cli("install", "firefox")
        self.log.unlink()
        result = self.run_cli("list")
        self.assertIn("firefox\tfirefox · fake-firefox-1.0", result.stdout)
        empty_env = dict(self.env)
        empty_env["TRY_NIXOS_INSTALL_PROFILE"] = str(self.root / "other-profile")
        empty_env["FAKE_NIX_STATE"] = str(self.root / "other-state.json")
        empty = subprocess.run(
            [sys.executable, str(CLI), "list"],
            text=True,
            capture_output=True,
            env=empty_env,
            cwd=ROOT,
            check=False,
        )
        self.assertEqual(empty.returncode, 0)
        self.assertEqual(empty.stdout.strip(), "No user applications installed.")

    def test_remove_resolves_names_and_rejects_unknown(self) -> None:
        self.run_cli("install", "firefox", "hello")
        result = self.run_cli("remove", "nixpkgs#firefox")
        self.assertIn("Removed firefox", result.stdout)
        self.assertEqual(json.loads(self.state.read_text()), {"hello": {"attr": "hello"}})
        self.assertEqual(
            self.calls()[-1],
            ["profile", "remove", "--profile", str(self.profile), "firefox"],
        )
        missing = self.run_cli("remove", "missing", check=False)
        self.assertNotEqual(missing.returncode, 0)
        self.assertIn("is not installed", missing.stderr)

    def test_upgrade_all_and_specific_package(self) -> None:
        self.run_cli("install", "firefox")
        self.run_cli("upgrade")
        self.assertEqual(
            self.calls()[-1],
            ["profile", "upgrade", "--profile", str(self.profile), "--all"],
        )
        self.run_cli("upgrade", "firefox")
        self.assertEqual(
            self.calls()[-1],
            ["profile", "upgrade", "--profile", str(self.profile), "firefox"],
        )
        missing = self.run_cli("upgrade", "missing", check=False)
        self.assertNotEqual(missing.returncode, 0)
        self.assertIn("is not installed", missing.stderr)

    def test_invalid_package_names_fail_before_calling_nix(self) -> None:
        for value in ("", "bad name", "nixpkgs#", "foo/bar", "..", "pkg;rm"):
            result = self.run_cli("install", value, check=False)
            self.assertNotEqual(result.returncode, 0, value)
            self.assertIn("invalid package name", result.stderr)
        self.assertEqual(self.calls(), [])
        self.assertFalse((self.root / "home/.local/share/applications/firefox.desktop").exists())

    def test_desktop_entries_are_mirrored_and_removed(self) -> None:
        local_apps = self.root / "home/.local/share/applications"
        local_apps.mkdir(parents=True)
        existing = local_apps / "firefox.desktop"
        existing.write_text("user file", encoding="utf-8")
        self.run_cli("install", "firefox", "hello")
        self.assertEqual(existing.read_text(encoding="utf-8"), "user file")
        self.assertTrue((local_apps / "hello.desktop").is_symlink())
        self.run_cli("remove", "hello")
        self.assertFalse((local_apps / "hello.desktop").is_symlink())
        self.assertTrue(existing.exists())

    def test_help_lists_commands(self) -> None:
        result = self.run_cli("--help")
        for command in ("install", "search", "list", "remove", "upgrade"):
            self.assertIn(command, result.stdout)


if __name__ == "__main__":
    unittest.main()
