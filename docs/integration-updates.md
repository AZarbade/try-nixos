# Integration updates

The Mac app builds its factory from a pinned nixpkgs revision and reports NixOS guest status separately.

| Piece | Ships through | Who triggers it |
| --- | --- | --- |
| Mac app | DMG ([app updates](app-updates.md)) | The user installs the app |
| NixOS factory disk | Bundled in the app or downloaded from its release | A new VM or an ephemeral boot |
| NixOS guest system | Pinned nixpkgs revision in `guest/nixos/flake.lock` | Future guest update model |

Replacing the app never touches a VM's disk. The NixOS guest update model is an open decision in the [Try Nixos roadmap](nixos-roadmap.md).

## Guest package delivery removed

The Arch-era app bundled a `try-omarchy` pacman package in `Contents/Resources/guest-packages/`, passed it as the `tryomarchy.package` systemd credential, and shared it over a read-only 9p mount tagged `tryomarchy-packages`. That mechanism is removed. The NixOS guest has no pacman package and the app no longer carries or offers one.

The launcher still passes per-boot host settings as the `tryomarchy.host` credential, which `try-omarchy-host-config.service` publishes at `/run/try-omarchy/cmdline`. It also retains the previous-disk attachment for older direct-boot disks: `disks/current/rootfs.ext4` (or another `disks/*/` root) is attached read-only with serial `omarchy-previous`. The Arch-era `try-omarchy-import-previous` tool is removed; importing from those disks is deferred with the desktop work.

## Status

`try-omarchy-guest-status.service` sends one JSON line every 10 seconds on `dev.tryomarchy.guest` (protocol 1):

```json
{"protocol":1,"nixos":"26.11","generation":3,"kernel":{"running":"6.12.0","installed":"6.12.0"}}
```

The fields are `nixos` (release), `generation` (system generation number) and `kernel.running` and `kernel.installed`. Unknown fields are ignored.

The app keeps the last report in `<VM storage>/shell/guest-status.json`. The start menu's **NixOS** row shows the release, generation and kernel on separate facts when reported, and shows **Reported** when a report is present. Before the first report the row says that versions appear after NixOS starts. Reports are advisory: they decide only what the start menu shows.

## Compatibility

Every virtio port keeps its protocol. A guest ignores ports it does not know, and the app reads only the report fields it knows, so either the app or the guest can be updated first.

VMs created by earlier direct-boot versions of the app are not launched or migrated by this version. Their disks stay in the storage folder untouched and are attached read-only for a future importer.
