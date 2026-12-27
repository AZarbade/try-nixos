# Docs

How Try NixOS works, for contributors. User guides are in the [manual](../manual/README.md).

## How it works

- [Architecture](architecture.md)
- Guest specifics: [Try NixOS roadmap](nixos-roadmap.md), [guest README](../guest/README.md), [Arch-era guest integration documents](#deferred-arch-era-guest-integrations)
- [App updates](app-updates.md) and [integration updates](integration-updates.md)
- [The VM kit and run mode](vm-kit.md): how another app embeds and runs the VM
- Integrations:
  - [audio continuity](audio-continuity.md)
  - [camera notch](camera-notch.md)
  - [multiple displays](multi-display.md)
  - [host battery](host-battery.md)
  - [USB FIDO keys](fido.md)
  - [time zone](host-timezone.md)
  - [clock recovery](guest-clock-recovery.md)
  - [Mac keyboard](mac-keyboard.md)
  - [pinch zoom](pinch-zoom.md)
  - [trackpad scrolling](trackpad-scrolling.md)
  - [memory reclamation](memory-reclamation.md)
  - [shared-folder safety](shared-folder-safety.md)
- Networking: [ICMP replies](nat-icmp-reply-matching.md), [UDP replies](nat-udp-reply-translation.md), and [socket-close stalls](nat-socket-close.md)

## Working on it

- [Known VM issues and backlog](vm-issues.md)
- [Performance](performance.md)
- [Runtime validation](runtime-validation.md)
- [Releasing](releasing.md)
- [One app plan](one-app.md): Omarchy Installer as the one app, with Install and Try modes, on the kit this repository builds
- [Desktop customization](desktop-customization.md): design for an agent inside the guest to customize the desktop through settings, a CLI and overlays

## Deferred Arch-era guest integrations

The following documents describe integrations or design records from the Arch/Omarchy guest. They are not implemented in the current minimal NixOS guest yet; see the [Try NixOS roadmap](nixos-roadmap.md).

- [Ghostty](ghostty.md)
- [Japanese input](japanese-input.md)
- [Touch ID for 1Password](onepassword-touch-id.md)
- [Shell plan](shell-plan.md): design record behind the move to stock Omarchy
- [Known VM issues](vm-issues.md)
- [Runtime validation](runtime-validation.md)
