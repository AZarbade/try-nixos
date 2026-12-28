# Customizing the desktop

The guest includes `try-nixos-desktop` for changing the desktop without rebuilding the guest. Changes apply to the running session and stay in the VM across reboots and app updates. Deleting or recreating the VM returns the desktop to its defaults.

## Use an agent

Open `foot` with **Command+Return** and install and run OpenCode as `nixos`. The guest seeds `~/AGENTS.md` on first boot when the file does not already exist. OpenCode reads it and knows to use `try-nixos-desktop`.

Ask OpenCode for the change you want, such as:

- “Make the accent purple and make the notch expanded panel wider.”
- “Use a 24-hour clock without the weekday in the notch.”
- “Use a dark solid wallpaper.”
- “Change the terminal shortcut to Command+T.”

The agent reads the schema, uses the CLI to validate and save the change, and reloads Quickshell and Hyprland.

## Commands

Run these from a terminal in the guest:

```sh
try-nixos-desktop instructions
try-nixos-desktop schema
try-nixos-desktop show
try-nixos-desktop set theme.accent '#cba6f7'
try-nixos-desktop patch <<'JSON'
{"notch":{"compactHeight":40,"expandedWidth":420},"wallpaper":{"kind":"solid","color":"#101820"}}
JSON
try-nixos-desktop validate
try-nixos-desktop reload
try-nixos-desktop status
```

`set` and `patch` validate, save, regenerate the Hyprland configuration and reload the desktop. Invalid values are rejected without changing the saved configuration.

Supported structured settings cover theme colors, fonts and corner radius; solid, gradient and image wallpapers; the top notch dimensions, colors, corner radii, clock/date formats, system status and fullscreen hiding; launcher size and colors; Hyprland window gaps, borders, rounding, opacity, shadow and blur; and keybindings.

The notch shows occupied workspaces and the clock at the top center of each screen. Hovering expands it, clicking pins it open, clicking outside or pressing Escape closes it, and the expanded panel shows workspace controls, date/time, network, volume and system tray. It hides while the focused workspace has a fullscreen window.

## Files and overlays

User files live in `~/.config/try-nixos/desktop/`:

| Path | Purpose |
| --- | --- |
| `config.json` | Structured settings |
| `overlay.qml` | Optional Quickshell overlay |
| `hyprland.lua` | Optional Hyprland Lua overlay |
| `wallpapers/` | Images for image wallpapers |

Use `overlay.qml` for changes the structured settings do not cover. Its root is an `Item` loaded above the desktop. Declare `property var desktopTheme` and `property var desktopConfig` to receive the active theme and settings.

Use `hyprland.lua` for extra Hyprland bindings or settings. It loads after the generated configuration. Both overlays run as `nixos`, and errors in either leave the base desktop usable.

After copying a wallpaper image into `wallpapers/`, set `wallpaper.kind` to `image` and `wallpaper.image` to its path.

## Undo or repair

```sh
try-nixos-desktop rollback
try-nixos-desktop reset theme.accent
try-nixos-desktop reset
```

`rollback` restores the previous valid configuration saved by the CLI. `reset` restores one setting or all settings to defaults. The desktop keeps the last valid settings when `config.json` becomes invalid.
