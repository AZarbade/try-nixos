#!/usr/bin/env python3
from __future__ import annotations

import json
import os
from pathlib import Path
import stat
import subprocess
import sys
import tempfile
import textwrap
import unittest


ROOT = Path(__file__).resolve().parents[1]
CLI = ROOT / "guest/nixos/desktop/agent/cli.py"


class DesktopCustomizationTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temp = tempfile.TemporaryDirectory(prefix="try-desktop-test.")
        self.root = Path(self.temp.name)
        self.home = self.root / "home"
        self.home.mkdir()
        self.log = self.root / "reload.log"
        self.fake_hyprctl = self.write_script(
            "hyprctl",
            f'#!/bin/sh\necho "hyprctl $*" >> {self.log}\n',
        )
        self.fake_quickshell = self.write_script(
            "quickshell",
            f'#!/bin/sh\necho "quickshell $*" >> {self.log}\n',
        )
        self.env = os.environ.copy()
        self.env.update(
            {
                "HOME": str(self.home),
                "TRY_NIXOS_DESKTOP_HYPRCTL_BIN": str(self.fake_hyprctl),
                "TRY_NIXOS_DESKTOP_QUICKSHELL_BIN": str(self.fake_quickshell),
                "TRY_NIXOS_DESKTOP_FOOT_BIN": "foot",
            }
        )

    def tearDown(self) -> None:
        self.temp.cleanup()

    def write_script(self, name: str, content: str) -> Path:
        path = self.root / name
        path.write_text(content, encoding="utf-8")
        path.chmod(path.stat().st_mode | stat.S_IXUSR)
        return path

    def run_cli(self, *arguments: str, stdin: str | None = None, check: bool = True) -> subprocess.CompletedProcess[str]:
        result = subprocess.run(
            [sys.executable, str(CLI), *arguments],
            input=stdin,
            text=True,
            capture_output=True,
            env=self.env,
            cwd=ROOT,
            check=False,
        )
        if check and result.returncode != 0:
            self.fail(f"command failed ({result.returncode}): {result.args}\nstdout: {result.stdout}\nstderr: {result.stderr}")
        return result

    @property
    def config_dir(self) -> Path:
        return self.home / ".config/try-nixos/desktop"

    @property
    def config_path(self) -> Path:
        return self.config_dir / "config.json"

    @property
    def hyprland_path(self) -> Path:
        return self.home / ".cache/try-nixos/desktop/hyprland.lua"

    def test_schema_and_defaults_are_valid(self) -> None:
        schema = json.loads(self.run_cli("schema").stdout)
        self.assertEqual(schema["properties"]["schemaVersion"]["const"], 1)
        notch = schema["properties"]["notch"]["properties"]
        for field in ("compactWidth", "expandedWidth", "clockFormat", "showSystemStatus", "hideInFullscreen"):
            self.assertIn(field, notch)
        self.assertNotIn("bar", schema["properties"])
        self.run_cli("validate")
        shown = json.loads(self.run_cli("show").stdout)
        self.assertEqual(shown["schemaVersion"], 1)
        self.assertEqual(shown["theme"]["fontFamily"], "DejaVu Sans")
        self.assertEqual(shown["notch"]["clockFormat"], "ddd HH:mm")
        self.assertFalse(self.config_path.exists())

    def test_set_patch_reload_and_render(self) -> None:
        self.run_cli("set", "theme.accent", "#cba6f7")
        settings = json.loads(self.config_path.read_text(encoding="utf-8"))
        self.assertEqual(settings["theme"]["accent"], "#cba6f7")
        self.assertEqual(stat.S_IMODE(self.config_path.stat().st_mode), 0o600)
        self.assertTrue(self.hyprland_path.is_file())
        self.assertIn('hl.bind("SUPER + Space"', self.hyprland_path.read_text(encoding="utf-8"))

        result = self.run_cli(
            "patch",
            stdin=json.dumps(
                {
                    "theme": {"radius": 14},
                    "windows": {"gapsIn": 11, "rounding": 18},
                    "notch": {"compactHeight": 40, "expandedWidth": 420, "clockFormat": "HH:mm"},
                    "keybindings": {
                        "custom": [
                            {
                                "keys": "SUPER + E",
                                "command": "foot",
                                "locked": True,
                                "description": "Open terminal",
                            }
                        ]
                    },
                }
            ),
        )
        self.assertIn("Patched configuration", result.stdout)
        rendered = self.hyprland_path.read_text(encoding="utf-8")
        self.assertIn("gaps_in  = 11", rendered)
        self.assertIn("rounding       = 18", rendered)
        self.assertIn('hl.bind("SUPER + E", hl.dsp.exec_cmd("foot"), { locked = true })', rendered)
        settings = json.loads(self.config_path.read_text(encoding="utf-8"))
        self.assertEqual(settings["notch"]["compactHeight"], 40)
        self.assertEqual(settings["notch"]["expandedWidth"], 420)
        self.assertEqual(settings["notch"]["clockFormat"], "HH:mm")
        self.assertEqual(settings["theme"]["radius"], 14)

        log = self.log.read_text(encoding="utf-8")
        self.assertIn("hyprctl reload", log)
        self.assertIn("quickshell -c try-nixos ipc call desktop reload", log)
        status = json.loads(self.run_cli("status").stdout)
        self.assertEqual(status["lastReload"]["hyprland"]["returncode"], 0)
        self.assertEqual(status["lastReload"]["shell"]["returncode"], 0)
        self.assertTrue(status["backupExists"])

    def test_apply_file_and_wallpaper_image_validation(self) -> None:
        config_dir = self.config_dir
        image = config_dir / "wallpapers/photo.png"
        image.parent.mkdir(parents=True)
        image.write_bytes(b"not-a-real-image")
        candidate = self.root / "candidate.json"
        candidate.write_text(
            json.dumps(
                {
                    "wallpaper": {
                        "kind": "image",
                        "image": "wallpapers/photo.png",
                    }
                }
            ),
            encoding="utf-8",
        )
        self.run_cli("validate", str(candidate))
        self.run_cli("apply", str(candidate))
        shown = json.loads(self.run_cli("show").stdout)
        self.assertEqual(shown["wallpaper"]["kind"], "image")
        self.assertEqual(shown["wallpaper"]["image"], "wallpapers/photo.png")

        missing = self.root / "missing.json"
        missing.write_text(json.dumps({"wallpaper": {"kind": "image", "image": "wallpapers/missing.png"}}), encoding="utf-8")
        failed = self.run_cli("validate", str(missing), check=False)
        self.assertNotEqual(failed.returncode, 0)
        self.assertIn("file does not exist", failed.stderr)

    def test_invalid_changes_are_rejected_without_writing(self) -> None:
        self.run_cli("set", "theme.accent", "#cba6f7")
        before = self.config_path.read_text(encoding="utf-8")
        cases = [
            (["set", "theme.accent", "purple"], "must match"),
            (["set", "theme.unknownColor", "#ffffff"], "unknown setting"),
            (["set", "notch.compactHeight", "5"], "must be at least 24"),
            (["set", "notch.expandedWidth", "200"], "must be at least 240"),
            (["set", "notch.expandedHeight", "40"], "must be at least 100"),
            (["set", "keybindings.close", "SUPER + Space"], "duplicates"),
        ]
        for arguments, message in cases:
            result = self.run_cli(*arguments, check=False)
            self.assertNotEqual(result.returncode, 0, arguments)
            self.assertIn(message, result.stderr)
            self.assertEqual(self.config_path.read_text(encoding="utf-8"), before)

        failed_patch = self.run_cli("patch", stdin=json.dumps({"theme": {"accent": "#12345"}}), check=False)
        self.assertNotEqual(failed_patch.returncode, 0)
        self.assertIn("theme.accent", failed_patch.stderr)
        narrow = self.run_cli("set", "notch.expandedWidth", "280", check=False)
        self.assertNotEqual(narrow.returncode, 0)
        self.assertIn("at least compactWidth", narrow.stderr)

    def test_reset_and_rollback(self) -> None:
        self.run_cli("set", "theme.accent", "#cba6f7")
        self.run_cli("set", "theme.radius", "19")
        self.run_cli("reset", "theme.radius")
        shown = json.loads(self.run_cli("show").stdout)
        self.assertEqual(shown["theme"]["radius"], 10)
        self.assertEqual(shown["theme"]["accent"], "#cba6f7")

        self.run_cli("set", "theme.accent", "#f5c2e7")
        self.run_cli("rollback")
        shown = json.loads(self.run_cli("show").stdout)
        self.assertEqual(shown["theme"]["accent"], "#cba6f7")

        self.run_cli("reset")
        self.assertFalse(self.config_path.exists())
        shown = json.loads(self.run_cli("show").stdout)
        self.assertEqual(shown["theme"]["accent"], "#89b4fa")

    def test_hyprland_overlay_is_embedded_with_error_isolation(self) -> None:
        self.run_cli("set", "theme.accent", "#cba6f7")
        overlay = self.config_dir / "hyprland.lua"
        overlay.write_text(
            textwrap.dedent(
                """\
                -- custom binding
                hl.bind("SUPER + E", hl.dsp.exec_cmd("foot"))
                local text = [=[ a ]=] closes safely
                """
            ),
            encoding="utf-8",
        )
        self.run_cli("reload")
        rendered = self.hyprland_path.read_text(encoding="utf-8")
        self.assertIn('hl.bind("SUPER + E", hl.dsp.exec_cmd("foot"))', rendered)
        self.assertIn("local overlayChunk, overlayLoadError = load(overlaySource", rendered)
        self.assertIn("local overlayOk, overlayRunError = pcall(overlayChunk)", rendered)
        self.assertEqual(rendered.count("try-nixos-desktop: hyprland overlay"), 2)

    def test_render_uses_defaults_when_saved_config_is_invalid(self) -> None:
        self.config_dir.mkdir(parents=True)
        self.config_path.write_text("{not json", encoding="utf-8")
        result = self.run_cli("render-hyprland")
        self.assertIn("using defaults for Hyprland", result.stderr)
        rendered = self.hyprland_path.read_text(encoding="utf-8")
        self.assertIn('active_border   = { colors = { "rgba(33ccffff)", "rgba(00ff99ff)" }', rendered)
        failed = self.run_cli("show", check=False)
        self.assertNotEqual(failed.returncode, 0)

    def test_instructions_describe_the_cli(self) -> None:
        result = self.run_cli("instructions")
        self.assertIn("try-nixos-desktop schema", result.stdout)
        self.assertIn("try-nixos-desktop rollback", result.stdout)
        self.assertIn("overlay.qml", result.stdout)


if __name__ == "__main__":
    unittest.main()
