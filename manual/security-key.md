# A USB security key connected to the Mac

FIDO forwarding is deferred until the NixOS guest implements the `dev.tryomarchy.fido.v2` guest device and lease handling.

The host helper still carries the experimental FIDO bridge from the Arch/Omarchy guest. The current NixOS configuration does not start a guest-side FIDO agent or connect the forwarded interface.

See the [Try Nixos roadmap](../docs/nixos-roadmap.md) and the [FIDO bridge design](../docs/fido.md) for the earlier design.
