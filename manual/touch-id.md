# Touch ID

Touch ID for `sudo` and 1Password is deferred until the NixOS guest has the authentication bridge, PAM integration and desktop menu.

The launcher and host helper still contain the Touch ID authentication channel from the Arch/Omarchy guest, but the current NixOS configuration does not configure the guest side. The guest uses passwordless `sudo` for its fixed `nixos` user for now.

See the [Try Nixos roadmap](../docs/nixos-roadmap.md).
