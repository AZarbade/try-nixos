#!/usr/bin/env python3
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile


NIXPKGS_REF = "nixpkgs"
PACKAGE_PATTERN = re.compile(r"^[A-Za-z0-9_+-]+(?:\.[A-Za-z0-9_+-]+)*$")
LEGACY_PREFIX = re.compile(r"^(?:legacyPackages|packages)\.[^.]+\.(.+)$")


class CliError(Exception):
    def __init__(self, message: str, code: int = 1) -> None:
        super().__init__(message)
        self.code = code


def home_dir() -> Path:
    return Path(os.environ.get("HOME") or Path.home()).expanduser()


def xdg_state_home() -> Path:
    return Path(os.environ.get("XDG_STATE_HOME") or home_dir() / ".local/state").expanduser()


def xdg_data_home() -> Path:
    return Path(os.environ.get("XDG_DATA_HOME") or home_dir() / ".local/share").expanduser()


def state_dir() -> Path:
    return xdg_state_home() / "nix" / "profiles" / "profile"


def configured_profile() -> Path:
    override = os.environ.get("TRY_NIXOS_INSTALL_PROFILE")
    return Path(override).expanduser() if override else state_dir()


def nix_binary() -> str:
    configured = os.environ.get("TRY_NIXOS_INSTALL_NIX_BIN")
    if configured:
        return configured
    located = shutil.which("nix")
    if located:
        return located
    fallback = Path("/run/current-system/sw/bin/nix")
    if fallback.is_file():
        return str(fallback)
    return "nix"


def package_ref(value: str) -> tuple[str, str]:
    text = value.strip()
    attr = text[len(NIXPKGS_REF) + 1 :] if text.startswith(f"{NIXPKGS_REF}#") else text
    if not attr or PACKAGE_PATTERN.fullmatch(attr) is None:
        raise CliError(f"invalid package name: {value!r} (use an attribute such as firefox or python3Packages.foo)")
    return attr, f"{NIXPKGS_REF}#{attr}"


def run_nix(arguments: list[str], *, capture: bool = True) -> subprocess.CompletedProcess[str]:
    command = [nix_binary(), *arguments]
    try:
        result = subprocess.run(
            command,
            capture_output=capture,
            text=True,
            check=False,
        )
    except FileNotFoundError as error:
        raise CliError("nix was not found") from error
    except OSError as error:
        raise CliError(f"could not run nix: {error}") from error
    if result.returncode != 0:
        detail = ((result.stderr or "") + (result.stdout or "")).strip()
        if detail:
            print(detail, file=sys.stderr)
        raise CliError(f"nix command failed with exit status {result.returncode}", result.returncode)
    return result


def profile_arguments() -> list[str]:
    return ["--profile", str(configured_profile())]


def parse_list_json(text: str) -> dict[str, dict[str, object]]:
    try:
        data = json.loads(text or "{}")
    except json.JSONDecodeError as error:
        raise CliError(f"could not read nix profile list output: {error}") from error
    elements = data.get("elements", {})
    if isinstance(elements, dict):
        return {str(name): value if isinstance(value, dict) else {} for name, value in elements.items()}
    if isinstance(elements, list):
        result: dict[str, dict[str, object]] = {}
        for index, value in enumerate(elements):
            if isinstance(value, dict):
                name = str(value.get("name") or value.get("attrPath") or index)
                result[name] = value
        return result
    raise CliError("unexpected nix profile list output")


def installed_elements() -> dict[str, dict[str, object]]:
    profile = configured_profile()
    profile.parent.mkdir(parents=True, exist_ok=True)
    result = run_nix(["profile", "list", "--json", *profile_arguments()])
    return parse_list_json(result.stdout)


def display_attr(attr: str) -> str:
    match = LEGACY_PREFIX.match(attr)
    return match.group(1) if match else attr


def resolve_installed(name: str, elements: dict[str, dict[str, object]]) -> str:
    attr, _ = package_ref(name)
    if attr in elements:
        return attr
    matches = []
    for key, element in elements.items():
        attr_path = str(element.get("attrPath", ""))
        short_attr = display_attr(attr_path)
        if key == attr or attr_path == attr or short_attr == attr or short_attr.endswith("." + attr):
            matches.append(key)
    if len(matches) == 1:
        return matches[0]
    if len(matches) > 1:
        raise CliError(f"{name!r} matches multiple installed packages: {', '.join(sorted(matches))}")
    raise CliError(f"{name!r} is not installed in the user profile")


def atomic_write_text(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    descriptor, name = tempfile.mkstemp(prefix=f".{path.name}.", dir=path.parent)
    temp_path = Path(name)
    try:
        with os.fdopen(descriptor, "w", encoding="utf-8") as handle:
            handle.write(text)
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(temp_path, path)
    except BaseException:
        try:
            temp_path.unlink()
        except OSError:
            pass
        raise


def managed_entries_file() -> Path:
    return xdg_state_home() / "try-nixos-install" / "desktop-entries.json"


def sync_desktop_entries() -> None:
    local_apps = xdg_data_home() / "applications"
    local_apps.mkdir(parents=True, exist_ok=True)
    manifest = managed_entries_file()
    managed: list[str] = []
    if manifest.is_file():
        try:
            value = json.loads(manifest.read_text(encoding="utf-8"))
            if isinstance(value, list):
                managed = [str(item) for item in value]
        except (OSError, json.JSONDecodeError):
            managed = []
    profile_apps = configured_profile() / "share" / "applications"
    for relative in managed:
        link = local_apps / relative
        if link.is_symlink():
            try:
                if os.readlink(link).startswith(str(profile_apps)):
                    link.unlink()
            except OSError:
                pass
    current: list[str] = []
    if profile_apps.is_dir():
        for desktop_file in sorted(profile_apps.rglob("*.desktop")):
            relative = str(desktop_file.relative_to(profile_apps))
            link = local_apps / relative
            try:
                link.parent.mkdir(parents=True, exist_ok=True)
                if link.is_symlink():
                    if not os.readlink(link).startswith(str(profile_apps)):
                        print(f"try-nixos-install: leaving existing desktop entry {link}", file=sys.stderr)
                        continue
                    link.unlink()
                elif link.exists():
                    print(f"try-nixos-install: leaving existing desktop entry {link}", file=sys.stderr)
                    continue
                link.symlink_to(desktop_file)
                current.append(relative)
            except OSError as error:
                print(f"try-nixos-install: could not link {desktop_file}: {error}", file=sys.stderr)
    atomic_write_text(manifest, json.dumps(current, indent=2) + "\n")


def command_install(values: list[str]) -> int:
    refs = [package_ref(value)[1] for value in values]
    profile = configured_profile()
    profile.parent.mkdir(parents=True, exist_ok=True)
    run_nix(["profile", "add", *profile_arguments(), *refs], capture=False)
    sync_desktop_entries()
    print(f"Installed {len(refs)} package(s) into {profile}.")
    print("Applications appear in the Super+Space launcher.")
    return 0


def command_search(query: str) -> int:
    if not query.strip():
        raise CliError("search query must not be empty")
    result = run_nix(["search", NIXPKGS_REF, query, "--json"])
    try:
        payload = json.loads(result.stdout or "{}")
    except json.JSONDecodeError as error:
        raise CliError(f"could not read nix search output: {error}") from error
    if not isinstance(payload, dict):
        raise CliError("unexpected nix search output")
    items: list[tuple[str, str, str, str]] = []
    for key, value in payload.items():
        if not isinstance(value, dict):
            continue
        name = display_attr(str(key))
        pname = str(value.get("pname") or name.rsplit(".", 1)[-1])
        version = str(value.get("version") or "")
        description = " ".join(str(value.get("description") or "").split())
        items.append((name, pname, version, description))
    items.sort(key=lambda item: (item[1].casefold(), item[0].casefold()))
    if not items:
        print(f"No packages found for {query!r}.")
        return 0
    limit = 30
    for name, _pname, version, description in items[:limit]:
        suffix = f" ({version})" if version else ""
        line = f"{name}{suffix}"
        if description:
            if len(description) > 120:
                description = description[:117] + "..."
            line += f" - {description}"
        print(line)
    if len(items) > limit:
        print(f"... {len(items) - limit} more results; narrow the query to see them.")
    return 0


def command_list() -> int:
    elements = installed_elements()
    if not elements:
        print("No user applications installed.")
        return 0
    for name in sorted(elements):
        element = elements[name]
        attr = str(element.get("attrPath") or "")
        store_paths = element.get("storePaths")
        stores = ", ".join(str(path).rsplit("/", 1)[-1] for path in store_paths) if isinstance(store_paths, list) else ""
        details = " · ".join(part for part in (display_attr(attr) if attr else "", stores) if part)
        print(f"{name}\t{details}" if details else name)
    return 0


def command_remove(values: list[str]) -> int:
    elements = installed_elements()
    targets = [resolve_installed(value, elements) for value in values]
    run_nix(["profile", "remove", *profile_arguments(), *targets], capture=False)
    sync_desktop_entries()
    print(f"Removed {', '.join(targets)} from {configured_profile()}.")
    return 0


def command_upgrade(values: list[str]) -> int:
    profile = configured_profile()
    if values:
        elements = installed_elements()
        targets = [resolve_installed(value, elements) for value in values]
        run_nix(["profile", "upgrade", *profile_arguments(), *targets], capture=False)
        print(f"Upgraded {', '.join(targets)}.")
    else:
        run_nix(["profile", "upgrade", *profile_arguments(), "--all"], capture=False)
        print("Upgraded all user applications.")
    sync_desktop_entries()
    return 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="try-nixos-install",
        description="Install applications into your Try NixOS user profile.",
    )
    subparsers = parser.add_subparsers(dest="command", required=True)

    install = subparsers.add_parser("install", help="install one or more packages")
    install.add_argument("packages", nargs="+")

    search = subparsers.add_parser("search", help="search Nixpkgs for packages")
    search.add_argument("query")

    subparsers.add_parser("list", help="list installed packages")

    remove = subparsers.add_parser("remove", help="remove installed packages")
    remove.add_argument("packages", nargs="+")

    upgrade = subparsers.add_parser("upgrade", help="upgrade installed packages")
    upgrade.add_argument("packages", nargs="*")
    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    try:
        if args.command == "install":
            return command_install(args.packages)
        if args.command == "search":
            return command_search(args.query)
        if args.command == "list":
            return command_list()
        if args.command == "remove":
            return command_remove(args.packages)
        if args.command == "upgrade":
            return command_upgrade(args.packages)
    except CliError as error:
        print(f"try-nixos-install: {error}", file=sys.stderr)
        return error.code
    except KeyboardInterrupt:
        return 130
    parser.print_help()
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
