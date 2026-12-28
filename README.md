<p align="center">
  <img src="macos/TryNixOSIcon.svg" width="128" height="128" alt="Try NixOS logo">
</p>

<h1 align="center">Try NixOS</h1>

<h3 align="center">NixOS on an Apple Silicon Mac.</h3>

Try NixOS is a Mac app that runs a NixOS guest in a fast virtual machine on an Apple Silicon Mac. The guest is a NixOS system built from a pinned flake, booting through UEFI and systemd-boot into a basic Hyprland desktop with a lightweight Quickshell shell. It logs in automatically as `nixos`, carries launcher settings as the `tryomarchy.host` credential, and reports the NixOS release, generation and kernel.

Notifications, OSDs, full theming, onboarding, shared folder, Mac host integrations and the guest update model are deferred. See the [Try NixOS roadmap](docs/nixos-roadmap.md) for what comes next.

The bundle identifier, wire identifiers (`tryomarchy.*`, `dev.tryomarchy.*`) and storage paths keep their existing names for compatibility.

## Get started

1. Download the latest `.dmg` from [Releases](https://github.com/omacom/try-omarchy/releases).
2. Drag the app to **Applications** and open it.
3. Click **Launch NixOS**.

The first launch downloads and unpacks the NixOS factory image. You need an Apple Silicon Mac with macOS 15 or newer and free space for the VM.

## How it works

- **The guest is NixOS.** Its configuration and pinned nixpkgs revision live in [`guest/nixos`](guest/nixos). The factory disk image is built in an ARM64 Docker container and shipped with the app.
- **The guest owns its boot.** UEFI firmware loads systemd-boot from the ESP, which starts the NixOS generation on the ext4 root filesystem. The launcher never passes a kernel or kernel command line.
- **Settings cross one way.** The launcher passes per-boot settings as the systemd credential `tryomarchy.host`. The guest publishes it at `/run/try-omarchy/cmdline`.
- **Status is advisory.** The guest reports its NixOS release, generation and kernel on `dev.tryomarchy.guest`. The launcher's **NixOS** row shows the last report.
- **The app updates separately.** Replacing the app preserves the VM disk. The NixOS guest update model is still an open decision.

## What you get

- Native CPU speed through Apple's Hypervisor framework
- UEFI boot through edk2 and systemd-boot, with the NixOS generation on an ext4 root
- A Hyprland desktop session that logs in automatically as `nixos`
- A Quickshell desktop shell with a top-center notch showing occupied workspaces and time, an expanded workspace/status panel, wallpaper, application launcher and `foot` terminal
- Firefox, Neovim and JetBrainsMono Nerd Font preinstalled, with `foot` using the Nerd Font
- DHCP networking through QEMU and a Super (Command) key layout
- Live desktop customization through `try-nixos-desktop`, with notch appearance and behavior settings, an agent guide for OpenCode and optional Quickshell and Hyprland overlays
- Per-user application installation through `try-nixos-install`, with installed apps appearing in the Quickshell launcher
- Guest status reporting for the NixOS release, generation and kernel
- The launcher's VM storage, resource, reset, ephemeral and download flows
- Port forwarding, bridged networking, display layout and USB passthrough settings in the launcher

**Deferred for the NixOS guest:**

- Notifications, OSDs, settings menus, richer theming and first-run onboarding
- Shared folder, clipboard, audio, camera, battery, Touch ID, FIDO and other Mac host bridges
- Guest updates and rollback generations
- Automated NixOS guest boot checks and end-to-end VM tests

See the [roadmap](docs/nixos-roadmap.md) for the full list.

## Manual

The [manual](manual/README.md) covers what is specific to running NixOS in Try NixOS:

- [Getting started](manual/getting-started.md)
- [Customizing the desktop](manual/customizing-desktop.md)
- [Installing applications](manual/installing-apps.md)
- [NixOS on a Mac](manual/omarchy-on-a-mac.md)
- [Files, network and devices](manual/files-network-devices.md)
- [Touch ID](manual/touch-id.md)
- [Updates and your data](manual/updates-and-data.md)
- [Troubleshooting](manual/troubleshooting.md)

## Help

- **Problems with Try NixOS:** see [troubleshooting](manual/troubleshooting.md), or open an [issue](https://github.com/omacom/try-omarchy/issues).
- **Security issues:** follow [SECURITY.md](SECURITY.md).

## Power users and contributors

- [Architecture](docs/architecture.md): how the app, QEMU, the factory image and the NixOS guest fit together.
- [Contributing](CONTRIBUTING.md): principles, building from source, tests and CI.
- [AGENTS.md](AGENTS.md): instructions for coding agents.
- [docs/](docs/README.md): how each part works.
- [Try NixOS roadmap](docs/nixos-roadmap.md): deferred work after the first minimal NixOS guest.

## License

[MIT](LICENSE). Created by [Eduardo Martinez](https://x.com/martiano). NixOS, nixpkgs, QEMU, edk2 and bundled components keep their own licenses; see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). The app icon comes from the [Omarchy brand kit](https://omarchy.org/brand/) and remains subject to Omarchy's trademark rights.
