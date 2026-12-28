# Guest

The guest is a minimal NixOS system defined by the flake in `nixos/`. `make guest` builds its factory disk image in a privileged ARM64 Docker container and writes the result to `dist/guest`.

| Path | Contents |
| --- | --- |
| `nixos/flake.nix` | NixOS configuration, disk image and build tools |
| `nixos/configuration.nix` | The guest system: boot, disks, user, services and udev rules |
| `nixos/desktop.nix` | Graphical autologin, Hyprland + UWSM, Quickshell, desktop services and packages |
| `nixos/desktop/hyprland/hyprland.lua` | Hyprland Lua config adapted from the pinned Hyprland v0.57.2 example |
| `nixos/desktop/quickshell/shell.qml` | Configurable Quickshell wallpaper, top notch, expanded status panel, launcher and overlay loader |
| `nixos/desktop/agent/` | `try-nixos-desktop` CLI, schema defaults, agent guide and package |
| `nixos/software.nix` | Nix settings, pinned Nixpkgs registry alias and `try-nixos-install` package |
| `nixos/install/` | Per-user application installer CLI and package |
| `nixos/flake.lock` | The pinned nixpkgs revision |
| `nixos/Containerfile` | The ARM64 Nix builder image |
| `nixos/build-image.sh` | Builds the image and writes the manifest and checksums |
| `nixos/build-container.sh` | Runs the builder in Docker |
| `nixos/host-config` | Writes the `tryomarchy.host` credential to `/run/try-omarchy/cmdline` |
| `nixos/guest-status` | Reports NixOS release, generation and kernel on `dev.tryomarchy.guest` |
| `build.sh` | Calls the container builder for `make guest` |

From the repository root:

```sh
make guest           # dist/guest: the compressed factory disk, factory.json and SHA256SUMS
make build           # build the guest if needed, then the runtime and app
make guest FORCE=1   # rebuild the factory from the pinned inputs
```

The factory outputs are:

- `try-nixos-aarch64.img.zst`, the compressed raw disk image;
- `factory.json`, format 1 with `kind` `try-nixos-factory`;
- `SHA256SUMS`, covering the compressed image and `factory.json`.

The build cache skips `make guest` while the guest inputs are unchanged. `scripts/factory-freshness.py` checks that `nixos/flake.lock` still matches the pinned nixpkgs revision in the factory manifest. The build container uses `nixos/nix:2.35.4` (override with `GUEST_BUILDER_IMAGE`) and keeps its work and Nix store volumes in Docker volumes labeled `dev.tryomarchy.role=guest-work`.

## Disk and boot

The factory image is a GPT disk with a 1 GiB vfat ESP labeled `ESP` at `/boot` and an ext4 root labeled `nixos` at `/`. `boot.growPartition` and `autoResize` grow the root filesystem to the virtual disk size at boot. UEFI firmware loads systemd-boot from the ESP; the guest owns its kernel and NixOS generations.

The fixed user `nixos` is in `wheel`, gets passwordless sudo, and logs in automatically to a Hyprland desktop through greetd and UWSM; tuigreet is the fallback greeter. The hostname is `try-nixos`, networking uses NetworkManager with DHCP, and documentation and man pages are disabled.

The desktop uses Hyprland with a vendored, read-only Lua config from the pinned Hyprland v0.57.2 example, adapted for `foot`, Super/Command shortcuts and this VM. Quickshell 0.3.2 is installed from the pinned nixpkgs and starts from the session with `-c try-nixos`; its config is read-only at `/etc/xdg/quickshell/try-nixos`. The desktop shows a top-center notch with occupied workspaces and the clock; hovering expands it and clicking pins it, with workspace, system status, tray and a larger clock in the expanded panel. `Super+Space` opens the launcher and `Super+Return` opens `foot`. Since Super is the Mac Command key, those are Command+Space and Command+Return inside the VM. Firefox and Neovim are installed by default, and `foot` uses JetBrainsMono Nerd Font.

`try-omarchy-host-config.service` runs early, reads the `tryomarchy.host` systemd credential (up to 16 KiB, no newlines, printable characters only) and atomically writes it to `/run/try-omarchy/cmdline`. A boot without the credential leaves the file absent and succeeds. `try-omarchy-guest-status.service` writes a protocol 1 JSON line every 10 seconds to `/dev/virtio-ports/dev.tryomarchy.guest` with the NixOS release, system generation number and running and installed kernel versions.

The desktop reads user customization from `~/.config/try-nixos/desktop/` and exposes `try-nixos-desktop` for agents and users. The guest seeds `~/AGENTS.md` when absent. See [customizing the desktop](../manual/customizing-desktop.md). `try-nixos-install` manages applications in the per-user Nix profile from the NixOS 26.11 stable Nixpkgs branch; installed applications appear in the Quickshell launcher. See [installing applications](../manual/installing-apps.md).

Notifications, OSDs, full theming, onboarding, shared folder, host bridges, guest update model and other deferred work are listed in the [Try NixOS roadmap](../docs/nixos-roadmap.md).

## Supported guest

The app ships one factory and launches one VM per storage folder. VMs created by earlier direct-boot versions of the app are not launched; their disks stay in the storage folder untouched and are attached read-only. Importing files from those disks is deferred with the NixOS desktop work.
