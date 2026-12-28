# Architecture

The principles behind these choices are in [CONTRIBUTING.md](../CONTRIBUTING.md#principles).

Try NixOS packages three pieces into one macOS app:

1. A Swift/AppKit launcher and helper for the macOS side.
2. A patched QEMU runtime and the edk2 UEFI firmware that create and run the virtual machine.
3. A NixOS factory disk built from the flake in `guest/nixos/`.

```text
Try NixOS.app
└── Swift/AppKit launcher
    └── QEMU + Apple Hypervisor Framework + edk2 UEFI firmware
        └── systemd-boot on the ESP
            └── NixOS generation on the ext4 root filesystem
                └── greetd autologin → Hyprland (UWSM) → Quickshell shell
```

The guest is a NixOS system from a pinned nixpkgs revision. It owns its kernel, boot entry and system generations. The app delivers per-boot host settings as a systemd credential and reads an advisory status report from the guest. A basic Hyprland desktop with a lightweight Quickshell shell starts automatically. Notifications, OSDs, richer theming, onboarding, shared folder, host bridges and guest updates are deferred; see the [Try NixOS roadmap](nixos-roadmap.md).

## What happens when the app opens

The Swift launcher presents a start menu on every app open. It reports optional macOS Accessibility, Microphone and Camera permission state, handles confirmed factory resets, startup, shutdown, storage moves, and host audio devices. It prepares a writable copy of the factory disk and starts QEMU. QEMU's Cocoa input layer uses the shared Accessibility grant to capture system-wide Command chords and deliver Command as guest Super. Swift does not replace QEMU or run the guest desktop.

The launcher runs the VM through a session that the helper's headless run mode shares: the image download, the launch script, QMP readiness, Mac sleep and the exit. Another app embeds the same core as a kit and starts the run mode (see [the VM kit and run mode](vm-kit.md)).

The launcher's settings are versioned files, not app preferences: the VM's settings in its storage folder, and the choice of folder under `~/Library/Application Support/Try Omarchy`. The full app and the run mode read the same files, whichever app identity runs the kit.

## Virtual hardware and boot

QEMU presents the hardware that Linux expects: CPUs, memory, storage, networking, graphics, audio, keyboard and pointer devices. Because both the Mac and the guest are ARM64, Apple Hypervisor Framework runs guest CPU instructions on the Apple Silicon processor. QEMU provides the virtual devices around that CPU.

The balloon device enables free-page reporting. Linux keeps the selected RAM capacity but reports unused ranges, which the patched HVF runtime unmaps from the hypervisor, replaces with fresh anonymous host backing, and maps again before acknowledging the report. This releases macOS physical memory without waiting for host pressure. See [memory reclamation](memory-reclamation.md).

QEMU starts the edk2 firmware from a read-only pflash, with a 64 MiB variable store per VM. The firmware loads systemd-boot from the disk's ESP. `boot.loader.efi.canTouchEfiVariables` is false, so the guest does not modify UEFI variables from NixOS; the VM's variable store belongs to the launcher. The NixOS generation on the root filesystem supplies the kernel and initrd. Graphics travel from Linux through virtio-gpu and VirGL to the native Cocoa window. The display selects native macOS OpenGL (`gl=on`), with VirGL replaying commands in an Apple OpenGL 4.1 core context. Its local multisample patch preserves real samples and mutable texture allocation, allowing default browser ES 3 contexts without browser-specific overrides. Native Apple drivers select integer vertex attributes automatically, and alpha and BGRA texture paths avoid duplicate channel conversions. The kernel's virtual console reaches the host as 2D uploads in VirGL's context 0, and VirGL flushes context 0 after each upload. VirGL leaves capability bit 19 clear: Mesa 26.3 reads it as support for GBM format and layout queries, which a Mac has no GBM to answer. Storage, networking, audio and input use their matching QEMU virtual devices and host backends.

The edk2 firmware has no virtio keyboard driver, so the VM also has a USB keyboard on an xHCI controller for the firmware and the systemd-boot menu. QEMU sends keys to the USB keyboard until Linux starts its virtio keyboard driver, and to the virtio keyboard after that. Each reset hands the keys back to the USB keyboard.

The guest starts at EL1 with QEMU's GICv3 by default. Nested virtualization is opt-in (`OMARCHY_QEMU_GPU_NESTED_VIRT=1`) because the UEFI firmware also runs at EL2, where its virtual-timer interrupt never arrives under HVF, so boot hangs in its first timer wait. When opted in on macOS 26 or newer, the launcher first asks the bundled QEMU to create a tiny disposable HVF machine with ARM virtualization extensions and Apple's platform GICv3. When that probe succeeds on M3 and newer Apple Silicon, the real guest starts at EL2 and Linux exposes `/dev/kvm`; otherwise the launcher keeps the EL1 configuration. The launcher rejects hosts older than macOS 15 before probing or starting QEMU. The updated VirGL renderer is source-built for macOS 15.0, including the dual-source shader fix used by accelerated terminals. The pinned QEMU 11.1.1 runtime contains the upstream HVF vGIC and nested-virtualization implementation.

Trackpad magnification and two-finger scrolling use a dedicated indirect virtio touchpad alongside the ordinary pointer tablet. The Cocoa bridge reconstructs two contacts from each pinch and releases them on cancellation or focus loss. The guest-side desktop and touchpad settings are deferred with the desktop; see [pinch zoom](pinch-zoom.md) and [trackpad scrolling](trackpad-scrolling.md).

## Desktop session

The NixOS desktop module enables Hyprland with UWSM, greetd autologin, Quickshell 0.3.2 from the pinned nixpkgs, NetworkManager, PipeWire, UPower, polkit, Firefox, Neovim, foot configured with JetBrainsMono Nerd Font, and DejaVu fonts. A separate software module enables flakes and pins the `nixpkgs` registry alias to the NixOS 26.11 stable branch for user applications. The `try-nixos-install` CLI writes a per-user Nix profile under `~/.local/state/nix/profiles/profile`; the session adds its `bin` and `share` paths so installed commands, desktop entries and icons work in foot and the Quickshell launcher. These user packages live on the VM disk and do not change the pinned guest system. Hyprland starts Quickshell from its generated Lua config with `quickshell -c try-nixos`. The base Quickshell files and the Hyprland config template stay in the Nix store. `try-nixos-desktop` renders the Hyprland config from defaults and the user settings at login and on reload; Quickshell reads the user settings and optional overlay live. User customization lives in `~/.config/try-nixos/desktop/`; an agent guide is seeded at `~/AGENTS.md` when absent. See [desktop customization](desktop-customization.md). The shell provides a top-center notch for occupied workspaces and time, an expanded hover/click panel with workspace and system status, wallpaper and the application launcher; notifications, OSDs, settings windows and host bridge integrations are deferred.

## Host settings

The launcher never writes the guest's kernel command line. It passes its per-boot settings as the systemd credential `tryomarchy.host` over SMBIOS type 11: one line of tokens such as `tryomarchy.keyboard=jis`, `tryomarchy.locale=ja_JP.UTF-8`, `tryomarchy.timezone=Asia/Tokyo`, `tryomarchy.ssh_access=1`, `omarchy.shared_folder_name=<base64url>`, `tryomarchy.display_layout=...`, `tryomarchy.display_cutouts=...` and the VirGL flags. systemd imports credentials natively and they have no length limit.

In the guest, `try-omarchy-host-config.service` is an early oneshot that reads `tryomarchy.host`, validates it (at most 16 KiB, no newlines, printable characters only), and atomically writes it to `/run/try-omarchy/cmdline` with mode 0644. A boot without the credential leaves the file absent and succeeds. The NixOS guest does not yet parse most settings from that line; the deferred host integrations below will read them.

The macOS helper opens an authenticated connection to QEMU's private, single-client machine protocol socket before host sleep and retains that control session through wake. Before macOS sleeps it synchronously pauses the guest vCPUs, and after wake it resumes them only when that sleep handler observed the pause transition. The bundled Cocoa runtime removes its in-process Pause and Resume menu actions because they cannot participate in QMP connection ownership. Abnormal QEMU states such as an I/O error are never overridden. This preserves in-memory guest state across lid close while leaving safety stops untouched.

## Guest status

`try-omarchy-guest-status.service` starts when the virtio-serial port `dev.tryomarchy.guest` appears. It sends one JSON line every 10 seconds on that port (protocol 1):

```json
{"protocol":1,"nixos":"26.11","generation":3,"kernel":{"running":"6.12.0","installed":"6.12.0"}}
```

The bridge keeps the last report in `<VM storage>/shell/guest-status.json`. The start menu's **NixOS** row shows the NixOS release, generation and kernel when a report has arrived, and **Reported** when it has. The report is advisory. Either side ignores fields and ports it does not know, so the app and the guest can be updated in either order.

## Deferred guest integrations

The launcher and QEMU still carry the host-side channels and patches from the Arch/Omarchy era: audio, clipboard, camera, authentication, battery, timezone, display layout, Stay Awake, settings, FIDO and the 9p shared folder. The NixOS guest only implements host settings publication and guest status reporting. The following documents describe those earlier designs and remain deferred until ported: [audio continuity](audio-continuity.md), [camera notch](camera-notch.md), [multiple displays](multi-display.md), [host battery](host-battery.md), [USB FIDO keys](fido.md), [time zone](host-timezone.md), [clock recovery](guest-clock-recovery.md), [Mac keyboard](mac-keyboard.md), [shared-folder safety](shared-folder-safety.md), [Touch ID for 1Password](onepassword-touch-id.md), [Japanese input](japanese-input.md), [Ghostty](ghostty.md), [pinch zoom](pinch-zoom.md) and [trackpad scrolling](trackpad-scrolling.md).

Optional port mappings are stored as a versioned launcher setting, validated again at every Swift-to-shell boundary, and translated into QEMU user-network `hostfwd` rules. The host side is always bound explicitly to `127.0.0.1`; the launcher never creates wildcard or LAN-facing listeners. TCP and UDP occupy separate host-port namespaces, matching QEMU's socket behavior. A service in the NixOS guest must listen on port 22 for the launcher's **Add SSH** preset to reach it; the minimal guest does not enable sshd.

When a folder is chosen on the start menu, QEMU exports it over virtio-9p with `security_model=none`, so every host file operation runs as the Mac user and the Mac keeps real modes and ownership. A small QEMU patch adds `guest_owner_uid`/`guest_owner_gid` fsdev options that report the Mac user's files as the first guest account (uid/gid 1000). The NixOS guest does not mount the tag yet. See [shared-folder safety](shared-folder-safety.md).

## The factory disk

The factory is built by this project from the flake in `guest/nixos/`; it is not a prebuilt upstream image. `make guest` runs `guest/nixos/build-container.sh`, which builds `guest/nixos/Containerfile` and runs it in a privileged `linux/arm64` Docker container. The container evaluates the flake against the pinned nixpkgs revision in `guest/nixos/flake.lock`, builds `packages.aarch64-linux.disk-image` with `make-disk-image.nix`, compresses the raw image with zstd, and writes `factory.json` and `SHA256SUMS` to `dist/guest/`.

The disk is a GPT image with a 1 GiB vfat ESP labeled `ESP` mounted at `/boot` and an ext4 root labeled `nixos` mounted at `/`. `boot.growPartition` and the root filesystem's `autoResize` grow the root to the virtual disk size at boot. systemd-boot is installed into the ESP with EFI variable updates disabled. `make-disk-image.nix` builds deterministically with no channel copy, so the image carries the NixOS store closure and no per-VM secrets.

The guest configuration sets:

- hostname `try-nixos`, DHCP networking and a fixed user `nixos` in `wheel` with passwordless sudo;
- greetd autologin as `nixos` into Hyprland through UWSM, with tuigreet fallback, and disabled documentation and man pages;
- a read-only Hyprland Lua config adapted from the pinned Hyprland v0.57.2 example, and a read-only Quickshell config at `/etc/xdg/quickshell/try-nixos` providing a gradient wallpaper, top-center workspace/time notch with an expanded workspace and system-status panel, and application launcher;
- Super+Space launcher and Super+Return `foot` terminal; Super is the Mac Command key;
- kernel parameters `console=hvc0`, `console=tty0` and `arm64.nosme`;
- initrd modules for virtio networking, block, SCSI, input, 9p, virtiofs and the virtio GPU, console, balloon and RNG drivers;
- the `try-omarchy-host-config` and `try-omarchy-guest-status` services and the udev rule that starts the status service when `dev.tryomarchy.guest` appears.

`factory.json` has format 1 and records:

- `kind` `try-nixos-factory`, `platform` `aarch64` and `boot` `uefi-systemd-boot`;
- `nixos`, the NixOS release, and `nixpkgs_revision`, the 40-character commit from `flake.lock`;
- `built`, the UTC build time;
- `disk`, the raw image's path, byte size and SHA-256;
- `compressed`, the compressed image's path and SHA-256.

`SHA256SUMS` covers the compressed image and `factory.json`. The build cache hashes the guest inputs under `guest/` (excluding README and tests) plus `LICENSE`, and only accepts the exact artifact set `{factory.json, try-nixos-aarch64.img.zst, SHA256SUMS}`. `scripts/factory-freshness.py` compares the manifest's `nixpkgs_revision` with `guest/nixos/flake.lock`.

## What this project changes

- The Swift code is a separate macOS launcher and helper.
- A few QEMU C and Objective-C files are patched before QEMU is compiled. These patches cover the Cocoa app identity, display behavior, graphics integration, host audio-device routing, and shared-folder ownership mapping. Nested virtualization uses QEMU's upstream Apple HVF implementation unchanged.
- The edk2 firmware is extracted unchanged from the same pinned QEMU source archive (`macos/stage-uefi-firmware.sh`).
- The guest configuration lives in `guest/nixos/`. NixOS packages are stock; the project adds its two services, scripts and udev rule.
- New QEMU and edk2 host code and the launcher's VM storage behavior remain as documented in their own sections.

## VM storage

Normal launches keep one VM under `~/Library/Application Support/Try Omarchy/VM/v1` (or a chosen folder):

| Path | Contents |
| --- | --- |
| `shell/disk.img` | The VM's disk, an APFS clone of the factory disk |
| `shell/efi-vars.fd` | The VM's UEFI variable store |
| `shell/vm.json` | The factory identity the VM was created from |
| `shell/lock` | The launcher's lock, held for as long as QEMU runs |
| `shell/console.log` | The guest's virtio console, with the previous boot in `console.log.1` |
| `shell/guest-status.json` | The guest's last status report |
| `shell-factory/<sha256>.img` | The decompressed factory disk, kept once per factory |
| `shell-factory/<sha256>.img.zst` | A release app's downloaded factory image (`.download` while incomplete), removed once the VM has started |
| `network-identities/` | The bridged-mode MAC address |

Development builds carry the compressed factory in `Resources/guest/`. Release builds carry `Resources/guest/download.json` instead: the compressed image is over GitHub's 2 GiB release-asset limit and only a new VM needs it, so it is published beside the DMG in 1 GiB parts. Before a launch that creates a VM without a decompressed factory to clone, the app downloads the parts into one `shell-factory/<sha256>.img.zst.download` file with HTTP range requests that start where the file ends, checks each part's SHA-256 digest (including parts already on disk when a download resumes), checks the whole image's digest, and renames the file into place. It passes the result to the launcher as `OMARCHY_QEMU_GPU_FACTORY_IMAGE`. Lost connections and server errors are retried with backoff; a download stops before the volume has less than 1 GB free. App instances share the download through a lock on `shell-factory/`.

On the first launch of a factory, the launcher verifies the compressed disk's digest, decompresses it into `shell-factory/`, and returns its zero blocks to APFS. The launcher window names each step, and shows how much of the disk is written while it decompresses. Each new VM is then an APFS clone of that file, so creating a VM costs no space. A disposable session clones the same file into its own temporary folder.

The factory disk applies only when no VM exists, such as after the VM is deleted, or in ephemeral mode. An app update never replaces an existing VM's disk. Disks from earlier direct-boot versions of the app (`disks/`, `boot/`) are left untouched and are not launched; the old root is attached read-only so a future NixOS importer can copy the user's files.

Resources set the virtual disk capacity, 64 GiB by default. The launcher grows the disk file sparsely and never shrinks it; `boot.growPartition` and `autoResize` grow the NixOS root partition and ext4 filesystem to fill the disk at boot. APFS allocates blocks as guest writes arrive, so the capacity does not reserve host space.

The workspace does not have to live in Application Support. The start menu can put it in any folder the user picks, including one on an external drive, and the launcher receives that choice as `OMARCHY_QEMU_GPU_STATE_ROOT`. The chosen folder is used as-is: it is never restructured with a folder created inside it, so it must already be empty (or already be a workspace Try NixOS has used) — a populated folder or a drive's top level is refused with an explanation instead. The volume must be APFS: the launcher clones the factory disk with `cp -c`, grows the VM disk sparsely, and serializes launches with a `lockf` advisory lock. On exFAT the same growth allocates the full working size immediately, and on a network share the lock is unreliable. Both layers check independently, the app when the folder is chosen and the launcher again at launch, because the volume can change in between. The **Selected VM → Manage** sheet separates switching to an existing VM, moving the selected VM, and choosing an empty folder for a new VM. Choices apply to the next launch; Done returns to the launcher. Moving runs a separate native helper that takes the launcher's lock on `shell/lock`, clones or sparsely copies the workspace to a private staging sibling (without `shell-factory/`, which the launcher rebuilds), hashes every regular file, checks for source and destination changes, flushes files and directories, and atomically publishes the copy. Only success changes the saved boot location. Phase and measured verification progress stream to the management sheet, which stays open until the transaction ends. After success the management sheet sends the original to Trash through the identity-checked `--trash-vm` helper below; unrecognized host files are never replaced. The lock file is recreated rather than opened for copying, because closing any descriptor for a locked inode would release the helper process's POSIX lock.

Deleting a VM, and retiring the original after a move, run a separate `--trash-vm` helper process bound to the folder and disk identity. The helper validates the workspace, holds the launcher lock, rejects a changed disk or unsafe tree, and moves the complete folder to macOS Trash, where Finder's Put Back can restore it. Failures never fall back to permanent removal.

## Build layout

- `guest/nixos/` defines the NixOS guest and its flake. `guest/build.sh` builds its factory disk in a privileged ARM64 Docker container and writes `dist/guest/`.
- `macos/` builds the Swift launcher, a patched QEMU runtime, and stages the edk2 firmware. The runtime is isolated, relocated, and signed before it enters the app bundle.
- `make kit` derives the kit other apps embed from a production app, in `dist/kit.noindex/`.
- `dist/` is the only public output directory. It is generated and ignored by Git.

## Trust model

The launcher validates the bundled `factory.json` (`kind`, `platform`, `boot`, NixOS release and `nixpkgs_revision`), the compressed disk's SHA-256 digest before decompressing it, the decompressed size, the bundled firmware, and the app's code signature and required QEMU features. Host settings reach the guest only as the `tryomarchy.host` credential; a stray environment value cannot add QEMU options or export an unsafe folder.

App releases and guest updates are separate channels. The current NixOS guest does not update itself; its factory is built from a pinned nixpkgs revision. Guest reports are advisory and cannot select host paths or run host code. Deleting the VM is the way to start again from the current factory.

The factory build uses the pinned `guest/nixos/flake.lock` revision. Release maintainers review the pinned inputs and the factory manifest before publishing.

### Guest display synchronization

QEMU publishes the Cocoa window's current backing-pixel dimensions through Virtio GPU EDID. The Arch-era guest package applied those timings to Hyprland and reported output placements on `dev.tryomarchy.display`; the NixOS guest has no display manager or layout reporter yet. The QEMU Cocoa display patches and launcher arguments remain in place for the future NixOS desktop port. See [multiple displays](multi-display.md) and [camera notch](camera-notch.md).
