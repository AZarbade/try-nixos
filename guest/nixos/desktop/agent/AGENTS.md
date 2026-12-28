# Try NixOS desktop customization

You are running inside the Try NixOS guest as the `nixos` user. Use `try-nixos-desktop` to inspect and change the desktop. Do not edit `/etc`, `/nix/store`, or the base Quickshell or Hyprland files in the Nix store.

Run these commands before changing anything:

```sh
try-nixos-desktop instructions
try-nixos-desktop schema
try-nixos-desktop show
```

## Structured changes

Use structured settings for theme colors, fonts, wallpaper, the top notch, the launcher, window decorations and keybindings.

```sh
try-nixos-desktop set theme.accent '#cba6f7'
try-nixos-desktop set notch.clockFormat '"HH:mm"'
try-nixos-desktop set wallpaper.kind solid
try-nixos-desktop set wallpaper.color '#101820'
try-nixos-desktop patch <<'JSON'
{"theme":{"radius":16},"notch":{"compactHeight":40,"expandedWidth":420}}
JSON
try-nixos-desktop apply
```

`set` and `patch` validate, save, render the Hyprland configuration and reload the desktop. `show` prints the effective settings, including defaults.

The configuration file is `~/.config/try-nixos/desktop/config.json`. You can read it directly, but make changes through the CLI so they are validated, saved atomically and reloaded. To put a new wallpaper image in place, copy it into `~/.config/try-nixos/desktop/wallpapers/` and set `wallpaper.kind` to `image` and `wallpaper.image` to its path.

The top notch shows occupied workspaces and the clock. Hover expands it and clicking pins it open; the expanded panel shows a workspace overview, date and time, network, volume and system tray. Configure dimensions, colors, corner radii, clock formats, animation timing, system status and fullscreen hiding under `notch`.

## Installing applications

Use `try-nixos-install` to install applications into the persistent per-user Nix profile:

```sh
try-nixos-install search firefox
try-nixos-install install firefox
try-nixos-install list
try-nixos-install upgrade
try-nixos-install remove firefox
```

Installed applications appear in the existing Quickshell launcher on `Super+Space` (Command+Space) and their commands become available in new and existing terminals. Installation uses the NixOS 26.11 stable Nixpkgs branch and needs network access. Do not edit `/etc` or `/nix/store` directly.

## Overlays

Use overlays only for changes the structured schema cannot express.

- `~/.config/try-nixos/desktop/overlay.qml` is a Quickshell overlay loaded above the desktop. Its root must be an `Item`. Declare `property var desktopTheme` and `property var desktopConfig` to receive the effective theme and settings. It loads per screen inside a full-screen transparent layer. Errors are isolated and leave the base desktop running.
- `~/.config/try-nixos/desktop/hyprland.lua` is loaded after the generated Hyprland configuration. It can add or replace bindings and settings using the `hl` API. Errors are isolated and leave the session running.

After editing an overlay, run:

```sh
try-nixos-desktop validate
try-nixos-desktop reload
```

## Recovering

If a change breaks the desktop or looks wrong:

```sh
try-nixos-desktop status
try-nixos-desktop rollback
try-nixos-desktop reset theme.accent
try-nixos-desktop reset
```

`rollback` restores the previous valid configuration. `reset` restores one setting or all settings to the factory defaults. Existing user files are never touched by the desktop service unless you use the CLI.
