# Guest

The guest is a minimal NixOS system defined by the flake in `nixos/`. `make guest` builds its factory disk image in a privileged ARM64 Docker container and writes the result to `dist/guest`.

| Path | Contents |
| --- | --- |
| `nixos/flake.nix` | NixOS configuration, disk image and build tools |
| `nixos/configuration.nix` | The guest system: boot, disks, user, services and udev rules |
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

The fixed user `nixos` is in `wheel`, gets passwordless sudo, and logs in automatically on the console. The hostname is `try-nixos`, networking uses DHCP, and documentation and man pages are disabled.

`try-omarchy-host-config.service` runs early, reads the `tryomarchy.host` systemd credential (up to 16 KiB, no newlines, printable characters only) and atomically writes it to `/run/try-omarchy/cmdline`. A boot without the credential leaves the file absent and succeeds. `try-omarchy-guest-status.service` writes a protocol 1 JSON line every 10 seconds to `/dev/virtio-ports/dev.tryomarchy.guest` with the NixOS release, system generation number and running and installed kernel versions.

The desktop environment, onboarding, shared folder, host bridges, guest update model and other deferred work are listed in the [Try Nixos roadmap](../docs/nixos-roadmap.md).

## Supported guest

The app ships one factory and launches one VM per storage folder. VMs created by earlier direct-boot versions of the app are not launched; their disks stay in the storage folder untouched and are attached read-only. Importing files from those disks is deferred with the NixOS desktop work.
