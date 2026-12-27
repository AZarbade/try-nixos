#!/usr/bin/env python3
from __future__ import annotations

import argparse
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
from typing import Any

from config import (
    DEFAULT_CONFIG,
    GUIDE_PATH,
    SCHEMA,
    ValidationError,
    deep_merge,
    get_path,
    load_defaults,
    render_hyprland,
    set_path,
    validate_config,
)


STATE_DIR_NAME = ".state"
BACKUP_NAME = "config.json.bak"
STATUS_NAME = "status.json"


def home_dir() -> Path:
    return Path(os.environ.get("HOME") or Path.home()).expanduser()


def config_dir() -> Path:
    override = os.environ.get("TRY_NIXOS_DESKTOP_CONFIG_DIR")
    if override:
        return Path(override).expanduser()
    base = Path(os.environ.get("XDG_CONFIG_HOME") or home_dir() / ".config").expanduser()
    return base / "try-nixos" / "desktop"


def cache_dir() -> Path:
    override = os.environ.get("TRY_NIXOS_DESKTOP_CACHE_DIR")
    if override:
        return Path(override).expanduser()
    base = Path(os.environ.get("XDG_CACHE_HOME") or home_dir() / ".cache").expanduser()
    return base / "try-nixos" / "desktop"


def state_dir() -> Path:
    return config_dir() / STATE_DIR_NAME


def config_file() -> Path:
    return config_dir() / "config.json"


def overlay_file() -> Path:
    return config_dir() / "overlay.qml"


def hyprland_overlay_file() -> Path:
    return config_dir() / "hyprland.lua"


def backup_file() -> Path:
    return state_dir() / BACKUP_NAME


def status_file() -> Path:
    return state_dir() / STATUS_NAME


def generated_hyprland_file() -> Path:
    return cache_dir() / "hyprland.lua"


def ensure_dir(path: Path, mode: int = 0o700) -> None:
    path.mkdir(parents=True, exist_ok=True, mode=mode)
    try:
        path.chmod(mode)
    except OSError:
        pass


def atomic_write_text(path: Path, text: str, mode: int = 0o600) -> None:
    ensure_dir(path.parent)
    descriptor, temp_name = tempfile.mkstemp(prefix=f".{path.name}.", dir=path.parent)
    temp_path = Path(temp_name)
    try:
        with os.fdopen(descriptor, "w", encoding="utf-8") as handle:
            handle.write(text)
            handle.flush()
            os.fsync(handle.fileno())
        temp_path.chmod(mode)
        os.replace(temp_path, path)
    except BaseException:
        try:
            temp_path.unlink()
        except OSError:
            pass
        raise


def atomic_write_json(path: Path, value: Any, mode: int = 0o600) -> None:
    atomic_write_text(path, json.dumps(value, indent=2, ensure_ascii=False) + "\n", mode=mode)


def read_json_text(text: str, source: str) -> Any:
    try:
        return json.loads(text)
    except json.JSONDecodeError as error:
        raise ValidationError("$", f"{source} is not valid JSON: {error.msg} at line {error.lineno}, column {error.colno}") from error


def read_json_file(path: Path) -> Any:
    try:
        text = path.read_text(encoding="utf-8")
    except OSError as error:
        raise ValidationError("$", f"cannot read {path}: {error.strerror}") from error
    return read_json_text(text, str(path))


def read_user_config() -> dict[str, Any]:
    path = config_file()
    if not path.exists():
        return {}
    value = read_json_file(path)
    if not isinstance(value, dict):
        raise ValidationError("$", "configuration must be a JSON object")
    return value


def load_effective(*, check_files: bool = True) -> dict[str, Any]:
    defaults = load_defaults()
    user = read_user_config()
    merged = deep_merge(defaults, user)
    validate_config(merged, desktop_dir=config_dir() if check_files else None)
    return merged


def resolve_executable(env_name: str, names: list[str], fallback: str | None = None) -> str | None:
    configured = os.environ.get(env_name)
    if configured:
        return configured
    for name in names:
        located = shutil.which(name)
        if located:
            return located
    if fallback and Path(fallback).is_file():
        return fallback
    return None


def foot_binary() -> str:
    return resolve_executable(
        "TRY_NIXOS_DESKTOP_FOOT_BIN",
        ["foot"],
        "/run/current-system/sw/bin/foot",
    ) or "foot"


def quickshell_binary() -> str:
    return resolve_executable(
        "TRY_NIXOS_DESKTOP_QUICKSHELL_BIN",
        ["quickshell"],
        "/run/current-system/sw/bin/quickshell",
    ) or "quickshell"


def materialize_hyprland(config: dict[str, Any]) -> Path:
    overlay_path = hyprland_overlay_file()
    try:
        overlay_source = overlay_path.read_text(encoding="utf-8") if overlay_path.is_file() else ""
    except OSError:
        overlay_source = ""
    rendered = render_hyprland(
        config,
        foot_bin=foot_binary(),
        quickshell_bin=quickshell_binary(),
        overlay_source=overlay_source,
    )
    target = generated_hyprland_file()
    atomic_write_text(target, rendered, mode=0o644)
    return target


def save_backup(config: dict[str, Any]) -> None:
    atomic_write_json(backup_file(), config, mode=0o600)


def run_reload_command(command: list[str] | None, *, timeout: int = 10) -> dict[str, Any]:
    if not command:
        return {"skipped": True, "returncode": None, "stdout": "", "stderr": "command not found"}
    try:
        result = subprocess.run(
            command,
            capture_output=True,
            text=True,
            timeout=timeout,
            check=False,
        )
    except FileNotFoundError:
        return {"skipped": True, "returncode": None, "stdout": "", "stderr": "command not found"}
    except subprocess.TimeoutExpired:
        return {"skipped": False, "returncode": None, "stdout": "", "stderr": "timed out"}
    except OSError as error:
        return {"skipped": False, "returncode": None, "stdout": "", "stderr": str(error)}
    return {
        "skipped": False,
        "returncode": result.returncode,
        "stdout": result.stdout[-2000:],
        "stderr": result.stderr[-2000:],
    }


def reload_desktop() -> dict[str, Any]:
    hyprctl = resolve_executable(
        "TRY_NIXOS_DESKTOP_HYPRCTL_BIN",
        ["hyprctl"],
        "/run/current-system/sw/bin/hyprctl",
    )
    quickshell = resolve_executable(
        "TRY_NIXOS_DESKTOP_QUICKSHELL_BIN",
        ["quickshell"],
        "/run/current-system/sw/bin/quickshell",
    )
    status = {
        "time": datetime.now(timezone.utc).isoformat(),
        "hyprland": run_reload_command([hyprctl, "reload"] if hyprctl else None),
        "shell": run_reload_command(
            [quickshell, "-c", "try-nixos", "ipc", "call", "desktop", "reload"]
            if quickshell
            else None
        ),
    }
    atomic_write_json(status_file(), status, mode=0o600)
    return status


def print_reload_summary(status: dict[str, Any]) -> None:
    for label, key in (("Hyprland", "hyprland"), ("Quickshell", "shell")):
        result = status[key]
        if result.get("skipped"):
            print(f"{label} reload skipped: {result.get('stderr') or 'command not found'}", file=sys.stderr)
        elif result.get("returncode") == 0:
            print(f"{label} reloaded")
        else:
            detail = (result.get("stderr") or result.get("stdout") or "").strip()
            code = result.get("returncode")
            print(f"{label} reload warning: {detail or f'exit {code}'}", file=sys.stderr)


def commit_config(config: dict[str, Any], *, previous: dict[str, Any] | None = None) -> dict[str, Any]:
    validate_config(config, desktop_dir=config_dir())
    if previous is not None:
        save_backup(previous)
    atomic_write_json(config_file(), config)
    materialize_hyprland(config)
    status = reload_desktop()
    print_reload_summary(status)
    return status


def parse_value(text: str) -> Any:
    try:
        return json.loads(text)
    except json.JSONDecodeError:
        return text


def command_schema() -> int:
    print(json.dumps(SCHEMA, indent=2, ensure_ascii=False))
    return 0


def command_instructions() -> int:
    print(GUIDE_PATH.read_text(encoding="utf-8"), end="")
    return 0


def command_show() -> int:
    print(json.dumps(load_effective(), indent=2, ensure_ascii=False))
    return 0


def command_validate(file: str | None) -> int:
    defaults = load_defaults()
    if file:
        candidate = read_json_file(Path(file).expanduser())
        if not isinstance(candidate, dict):
            raise ValidationError("$", "configuration must be a JSON object")
        merged = deep_merge(defaults, candidate)
    else:
        merged = load_effective()
    validate_config(merged, desktop_dir=config_dir())
    print("ok")
    return 0


def command_set(path: str, value_text: str) -> int:
    current = load_effective()
    value = parse_value(value_text)
    updated = set_path(current, path, value)
    validate_config(updated, desktop_dir=config_dir())
    commit_config(updated, previous=current)
    print(f"Set {path}")
    return 0


def command_patch(file: str | None) -> int:
    if file:
        patch_value = read_json_file(Path(file).expanduser())
    else:
        text = sys.stdin.read()
        if not text.strip():
            raise ValidationError("$", "patch input is empty; pass a file or provide JSON on standard input")
        patch_value = read_json_text(text, "standard input")
    if not isinstance(patch_value, dict):
        raise ValidationError("$", "patch must be a JSON object")
    current = load_effective()
    updated = deep_merge(current, patch_value)
    validate_config(updated, desktop_dir=config_dir())
    commit_config(updated, previous=current)
    print("Patched configuration")
    return 0


def command_apply(file: str | None) -> int:
    current = load_effective()
    previous = current
    if file:
        candidate = read_json_file(Path(file).expanduser())
        if not isinstance(candidate, dict):
            raise ValidationError("$", "configuration must be a JSON object")
        updated = deep_merge(load_defaults(), candidate)
    else:
        updated = current
    validate_config(updated, desktop_dir=config_dir())
    commit_config(updated, previous=previous)
    print(f"Applied configuration to {config_file()}")
    return 0


def command_reset(path: str | None) -> int:
    if path is None:
        previous = None
        if config_file().exists():
            try:
                previous = load_effective()
            except ValidationError:
                previous = None
        if previous is not None:
            save_backup(previous)
        try:
            config_file().unlink()
        except FileNotFoundError:
            pass
        defaults = load_defaults()
        materialize_hyprland(defaults)
        status = reload_desktop()
        print_reload_summary(status)
        print("Reset all settings to defaults")
        return 0
    current = load_effective()
    default_value = get_path(DEFAULT_CONFIG, path)
    updated = set_path(current, path, default_value)
    validate_config(updated, desktop_dir=config_dir())
    commit_config(updated, previous=current)
    print(f"Reset {path} to default")
    return 0


def command_rollback() -> int:
    path = backup_file()
    if not path.is_file():
        raise ValidationError("$", "there is no previous configuration to roll back to")
    restored = read_json_file(path)
    if not isinstance(restored, dict):
        raise ValidationError("$", "saved configuration is not a JSON object")
    validate_config(restored, desktop_dir=config_dir())
    atomic_write_json(config_file(), restored)
    materialize_hyprland(restored)
    status = reload_desktop()
    print_reload_summary(status)
    print("Restored previous configuration")
    return 0


def command_reload() -> int:
    current = load_effective()
    materialize_hyprland(current)
    status = reload_desktop()
    print_reload_summary(status)
    return 0


def command_render_hyprland() -> int:
    try:
        current = load_effective(check_files=False)
    except ValidationError as error:
        print(f"try-nixos-desktop: using defaults for Hyprland: {error}", file=sys.stderr)
        current = deep_merge(load_defaults(), {})
    target = materialize_hyprland(current)
    print(target)
    return 0


def command_status() -> int:
    effective = None
    config_error = None
    try:
        effective = load_effective()
    except ValidationError as error:
        config_error = str(error)
    last_reload = None
    if status_file().is_file():
        try:
            last_reload = read_json_file(status_file())
        except ValidationError:
            last_reload = None
    payload: dict[str, Any] = {
        "configDir": str(config_dir()),
        "configFile": str(config_file()),
        "overlayFile": str(overlay_file()),
        "hyprlandOverlayFile": str(hyprland_overlay_file()),
        "hyprlandConfigFile": str(generated_hyprland_file()),
        "configExists": config_file().is_file(),
        "overlayExists": overlay_file().is_file(),
        "hyprlandOverlayExists": hyprland_overlay_file().is_file(),
        "backupExists": backup_file().is_file(),
        "schemaVersion": effective["schemaVersion"] if effective is not None else None,
        "configError": config_error,
        "lastReload": last_reload,
    }
    print(json.dumps(payload, indent=2, ensure_ascii=False))
    return 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="try-nixos-desktop",
        description="Inspect and customize the Try NixOS desktop.",
    )
    subparsers = parser.add_subparsers(dest="command", required=True)

    subparsers.add_parser("instructions", help="print the agent guide")
    subparsers.add_parser("schema", help="print the JSON schema and supported IDs")
    subparsers.add_parser("show", help="print the effective desktop settings")

    validate = subparsers.add_parser("validate", help="validate a file or the current settings")
    validate.add_argument("file", nargs="?")

    set_parser = subparsers.add_parser("set", help="change one setting")
    set_parser.add_argument("path")
    set_parser.add_argument("value")

    patch = subparsers.add_parser("patch", help="merge a JSON object into the current settings")
    patch.add_argument("file", nargs="?")

    apply_parser = subparsers.add_parser("apply", help="validate, save and reload settings")
    apply_parser.add_argument("file", nargs="?")

    subparsers.add_parser("reload", help="reload the current files")

    reset = subparsers.add_parser("reset", help="reset one setting or all settings")
    reset.add_argument("path", nargs="?")

    subparsers.add_parser("rollback", help="restore the previous configuration")
    subparsers.add_parser("status", help="print paths, session state and last reload result")
    subparsers.add_parser("render-hyprland", help=argparse.SUPPRESS)

    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    try:
        if args.command == "instructions":
            return command_instructions()
        if args.command == "schema":
            return command_schema()
        if args.command == "show":
            return command_show()
        if args.command == "validate":
            return command_validate(args.file)
        if args.command == "set":
            return command_set(args.path, args.value)
        if args.command == "patch":
            return command_patch(args.file)
        if args.command == "apply":
            return command_apply(args.file)
        if args.command == "reload":
            return command_reload()
        if args.command == "reset":
            return command_reset(args.path)
        if args.command == "rollback":
            return command_rollback()
        if args.command == "status":
            return command_status()
        if args.command == "render-hyprland":
            return command_render_hyprland()
    except ValidationError as error:
        print(f"try-nixos-desktop: {error}", file=sys.stderr)
        return 1
    except KeyboardInterrupt:
        return 130
    parser.print_help()
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
