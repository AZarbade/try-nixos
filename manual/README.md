# Try NixOS manual

These guides cover what is specific to running NixOS inside Try NixOS. For NixOS itself, see [the NixOS manual](https://nixos.org/manual/nixos/stable/).

The current guest is a NixOS system with a basic Hyprland desktop and Quickshell shell. Notifications, OSDs, settings, onboarding, shared folder, SSH, Touch ID, USB security keys and other Mac host integrations are deferred; see the [Try NixOS roadmap](../docs/nixos-roadmap.md).

- [Getting started](getting-started.md): install, first launch, the launcher, permissions
- [NixOS on a Mac](omarchy-on-a-mac.md): what works in the virtual machine and what is deferred
- [Customizing the desktop](customizing-desktop.md): use OpenCode or `try-nixos-desktop` to change the desktop live
- [Installing applications](installing-apps.md): install, search, upgrade and remove applications with `try-nixos-install`
- [Files, network and devices](files-network-devices.md): networking, port forwards, and deferred sharing features
- [Touch ID](touch-id.md): deferred until the NixOS guest supports it
- [USB security keys](security-key.md): deferred until the NixOS guest supports it
- [Updates and your data](updates-and-data.md): app updates, the guest update model, where the VM lives, resources, starting over
- [Troubleshooting](troubleshooting.md): what to check, and where to report a problem
