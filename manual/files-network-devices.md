# Files, network and devices

## Networking

By default the NixOS guest shares the Mac's connection through QEMU user networking and gets an address by DHCP. Port forwards configured in the launcher's **Network** pane forward a `127.0.0.1` port on the Mac to a port in the guest.

- **From the guest to the Mac:** connect to `10.0.2.2:<port>`.
- **From the Mac to the guest:** add a port forward in the launcher's **Network** pane. Forwards listen only on the Mac's `127.0.0.1`, so other devices can't reach them. A service in the guest must listen on `0.0.0.0`, not only on localhost.

## Bridged networking

**Bridged** gives the VM its own address on your network instead of sharing the Mac's connection.

- The first time, approve the networking helper in System Settings.
- Port forwards don't apply in bridged mode.
- The VM keeps the same MAC address across updates and moves, so you can reserve its IP in your router.
- If you copy a VM to run beside the original, generate a new MAC address for the copy first.
- Only one bridged VM can run at a time.

## Deferred

- **Shared folder:** the launcher can export a folder over virtio-9p, but the NixOS guest does not mount it yet.
- **SSH:** the NixOS guest does not enable `sshd` yet. The **Add SSH** preset creates a port forward for when it does.
- **USB passthrough:** the launcher setting remains, but passing devices through to the NixOS guest is not validated yet.

See the [Try Nixos roadmap](../docs/nixos-roadmap.md).
