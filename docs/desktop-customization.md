# Desktop customization for agents

This is the design for letting an AI coding agent inside the NixOS guest customize the desktop. The first target is OpenCode installed by the user and run as the `nixos` user.

The agent changes user-owned files in the guest home directory and reloads the running desktop. It does not edit the Nix store, rebuild the guest image or gain access to the Mac.

## Goals

- Give an agent one documented interface for inspecting and changing the desktop.
- Apply common changes live, without restarting the VM.
- Keep changes through reboots and app updates.
- Let the user recover from a broken change without rebuilding the VM.
- Keep built-in defaults and infrastructure read-only in the Nix store.
- Leave room for deeper custom QML and Hyprland changes.

OpenCode installation, credentials, a built-in chat interface, an LLM provider and a host-to-guest agent bridge are outside this design.

## Files

User customization lives under `~/.config/try-nixos/desktop/`.

| Path | Purpose |
| --- | --- |
| `config.json` | Structured desktop settings, schema version 1 |
| `overlay.qml` | Optional Quickshell overlay |
| `hyprland.lua` | Optional Hyprland Lua overlay |
| `wallpapers/` | User-provided wallpaper files |
| `.state/` | CLI-managed previous valid configuration and reload state |

Defaults, the schema, the CLI and the agent guide are read-only in the Nix store. A fresh VM starts with no files in the user directory and uses the defaults. Deleting the VM clears the customization.

## Structured settings

`config.json` is the stable contract for common changes. Schema version 1 defines:

- `theme`: palette colors, opacity, font family, font sizes and corner radius.
- `wallpaper`: a solid color, gradient stops or image path.
- `notch`: top-center notch sizes, corner radii, background/border/text colors, clock and date formats, animation duration, expanded system status and fullscreen hiding.
- `launcher`: size, colors, placeholder text and result layout.
- `windows`: Hyprland gaps, borders, rounding, opacity, shadow and blur.
- `keybindings`: action IDs mapped to key chords, plus optional custom command actions.

The notch shows occupied workspaces and the clock when compact. Hover expands it, click pins it open until clicking outside or pressing Escape, and the expanded panel shows a workspace overview, date/time, network, volume and system tray. It hides on fullscreen workspaces.

The CLI rejects unknown keys when it changes a configuration, so an agent gets a clear error for a typo or an unsupported feature. The running shell ignores unknown keys so a newer user file does not break an older desktop.

## Overlays

Structured settings cover common customization. Two user-owned overlays cover changes outside the schema:

- `overlay.qml` loads in a full-screen transparent Quickshell layer. It can draw replacement desktop elements, wallpaper, panels or widgets and receives the active theme tokens. The base shell isolates load errors so the desktop remains usable.
- `hyprland.lua` loads after the base Hyprland configuration. It can add or replace bindings and settings. The base configuration loads it in a protected way so errors do not stop the session from starting.

Both overlays run as the normal `nixos` user. A broken overlay is skipped or reported, and the base desktop still starts.

## Agent CLI

The guest provides `try-nixos-desktop`:

| Command | Behaviour |
| --- | --- |
| `instructions` | Prints the agent guide |
| `schema` | Prints the JSON schema and supported IDs |
| `show` | Prints the effective settings |
| `validate` | Checks a file or current settings and reports errors with locations |
| `set PATH VALUE` | Changes one setting |
| `patch [FILE]` | Merges a JSON object or patch from standard input |
| `apply [FILE]` | Validates, saves and reloads |
| `reload` | Reloads the current files and reports what changed |
| `reset [PATH]` | Restores one setting or all settings to defaults |
| `rollback` | Restores the previous valid configuration |
| `status` | Reports paths, schema version, session state and the last reload result |

The CLI validates before replacing the active file, writes atomically and keeps the previous valid configuration for `rollback`. It is implemented in Python with the guest's pinned Python runtime.

If an agent edits `config.json` directly, Quickshell detects the change and keeps using the last valid settings when the new file is invalid.

## Reloading

Quickshell reads theme, wallpaper, notch and launcher settings reactively. Changing them or `overlay.qml` reloads the shell's user layer without restarting the session or Hyprland.

Hyprland reloads structured window settings and `hyprland.lua` through its reload mechanism. The implementation will verify Lua reload on the pinned Hyprland version in a disposable VM. If overlay reload is unreliable, structured window settings remain live and Lua overlay changes apply at the next login.

The base Quickshell and Hyprland configurations stay in the Nix store. Only the user directory and CLI state are writable.

## Agent guide

The guest ships a read-only agent guide and exposes it through `try-nixos-desktop instructions`. When `~/AGENTS.md` does not already exist, the guest seeds it with a short guide that tells the agent to:

1. Run `try-nixos-desktop instructions`.
2. Read the schema before editing.
3. Use the CLI for structured changes.
4. Use overlays only for changes outside the schema.
5. Validate and reload after changes.
6. Use `rollback` or `reset` when a change breaks the desktop.

Existing user files are left alone.

## Trust and recovery

Desktop customization is entirely inside the guest and runs as `nixos`. The host app does not read or execute guest customization files, so the host trust boundary does not change.

The base session never depends on a valid user file:

- Built-in defaults remain in the Nix store.
- Invalid structured settings fall back to the last valid settings, or to defaults at login.
- Quickshell and Hyprland isolate overlay errors.
- `try-nixos-desktop reset` returns to the defaults without touching other user files.
- `try-nixos-desktop rollback` restores the last configuration saved by the CLI.

## Verification

- Host tests cover schema validation, edits, atomic writes, backups, reset and rollback.
- Contract tests check that the base Quickshell and Hyprland configuration accepts the schema's settings.
- `make test` includes the CLI and guide checks.
- A disposable VM test applies theme colors, notch settings, a wallpaper and each overlay; confirms live reload, reboot persistence, invalid-file fallback, rollback and reset.
- The VM test checks that `~/AGENTS.md` is seeded only when absent.

## Delivery

1. Add the schema, defaults, CLI and host tests.
2. Make the Quickshell shell read the settings and react to reloads.
3. Add structured Hyprland settings and the Lua overlay.
4. Add the Quickshell overlay contract and error isolation.
5. Seed the agent guide, add user documentation and update the roadmap.
