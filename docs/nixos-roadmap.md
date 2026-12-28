# Try NixOS roadmap

What comes after the first minimal NixOS guest. Each item can be picked up on its own; open decisions say so and are not settled by this document.

The first milestone is deliberately small: a NixOS guest built from a flake in the ARM64 Docker builder, launched through the existing app, with console autologin, the `tryomarchy.host` credential, and a guest status report carrying the NixOS release, generation and kernel. The Arch/Omarchy guest is replaced. Checked items record what that milestone or the current documentation pass completed; unchecked items are future work.

## Guest foundation

- [ ] **Guest update model (open decision).** NixOS systems are declarative, so the Arch model of installing a newer package at boot does not carry over. Options include rebuilding the guest from a flake over the network with `nixos-rebuild`, or having the app ship a prebuilt integration closure/module that the guest activates as a new generation offline. Whichever is chosen must say how the app and guest stay compatible when each updates independently.
- [ ] **Rollback and boot generations.** Decide how system generations and btrfs snapshots are exposed. The launcher may offer booting a previous generation or snapshot, and the guest should report which generation is running.
- [ ] **Onboarding and accounts.** Replace the console autologin and fixed user with a first-boot flow: username, password, locale, time zone, keyboard layout and hostname. The flow must fit NixOS's declarative user model and keep no secrets in the image.
- [ ] **Factory sealing and identity.** Ensure each VM gets its own machine ID, SSH host keys and other per-machine state on first boot. Keep secrets out of the world-readable Nix store.
- [x] **Factory provenance.** Pin nixpkgs in `guest/nixos/flake.lock` and record the NixOS release, nixpkgs revision, image size and digests in `factory.json`. `scripts/factory-freshness.py` checks the pin, and the build cache keys off the guest sources.
- [x] **User application installation.** Install packages into a persistent per-user Nix profile from the NixOS 26.11 stable branch through `try-nixos-install`, and expose them in the Quickshell launcher.
- [ ] **Input refresh policy.** Decide when to move the pinned nixpkgs revision and how the build cache and CI validate a refreshed factory.
- [x] **Disk layout and growth.** Use a GPT disk with a 1 GiB ESP and ext4 root, with `boot.growPartition` and `autoResize` growing the root to the virtual disk size at boot. Verify APFS sparse growth and cloning in a real VM.
- [ ] **Import from earlier VMs.** The current Arch guest had `try-omarchy-import-previous`, which copied files and reinstalled packages from an older disk. Decide whether to import only user data or drop the feature, since Arch packages have no direct NixOS equivalent. The previous disk is still attached read-only as `omarchy-previous`.
- [x] **Remove bundled-package reporting.** Remove the pacman version comparison, package offer and `tryomarchy.package` delivery from the app.
- [ ] **Guest update reporting.** Extend the status protocol for update results, integration versions and the details of the chosen guest update model.
- [ ] **Full internal rename (open decision).** User-visible names and docs are Try NixOS now; wire identifiers, bundle ID and storage paths stay stable. Decide later whether to rename `tryomarchy.*`, `dev.tryomarchy.*`, the bundle identity and storage folders, with a migration plan if existing VMs matter.
- [x] **Update architecture docs and manual.** Rewrite `docs/architecture.md`, `manual/`, `CONTRIBUTING.md` and `AGENTS.md` for the current minimal NixOS guest, marking deferred integrations clearly.

## Desktop environment

There is no upstream Omarchy for NixOS. The desktop and everything built around Omarchy's shell, menus and scripts need a NixOS-native design.

- [x] **Choose the desktop.** Use Hyprland with a lightweight Quickshell shell from pinned nixpkgs for the basic desktop.
- [x] **Basic session and display manager.** Greetd autologin as `nixos` into Hyprland through UWSM, with tuigreet fallback; portals, polkit and PipeWire are enabled.
- [~] **Shell, notch, launcher and menus.** Quickshell wallpaper, top-center workspace/time notch, expanded workspace/network/volume/tray panel and application launcher are in place; notification daemon, OSD, settings, richer themes, menus and Try NixOS features remain deferred.
- [x] **Agent desktop customization.** Add the versioned user settings, `try-nixos-desktop` CLI, live reload, overlays and agent guide designed in [desktop customization](desktop-customization.md).
- [ ] **Themes, wallpapers and defaults.** Default theme, project wallpaper, fonts, icon and cursor themes, and idle/screensaver defaults that suit a VM.
- [ ] **First-run desktop setup.** Time zone, keyboard, locale and user choices from onboarding applied to the desktop session. The time zone picker should offer **Same as macOS** when that integration exists.
- [ ] **Display synchronization.** Apply the QEMU window's backing-pixel size and layout to the Wayland outputs, including scale changes, configuration reloads, window resizes, fullscreen, multiple displays and pointer placement. Port the current display-layout port and notch/cutout support or replace them.
- [ ] **Cursor and pointer behavior.** Hide the guest cursor when the Mac draws it, keep absolute pointer placement aligned across scale and mode changes, and handle multi-display pointer mapping.
- [ ] **Keyboard and input.** Mac keyboard geometry (ANSI, ISO, JIS), Command as Super, host shortcut routing, media keys, the release shortcut, JIS 英数/かな input switching, the Italian Apple keyboard layout, Caps Lock behavior, pinch zoom and two-finger trackpad scrolling.
- [ ] **Idle, lock and power.** VM-appropriate defaults for screensaver and lock, power-key handling, disabled suspend/hibernate where the VM cannot wake, Stay Awake from the guest, and battery-aware UI when the host battery is available.
- [ ] **Software-rendering wrappers.** If the chosen desktop includes Ghostty, Kitty or similar apps, decide whether they still need VirGL software-rendering wrappers and D-Bus service adjustments.
- [ ] **Screen recording and screenshots.** Verify GPU and software capture paths on the NixOS packages, including portal-based screen sharing.

## Mac host integrations

These exist in the Arch guest package and need a NixOS module and derivations rather than a pacman package and drop-ins.

- [x] **Host settings publication.** Read the `tryomarchy.host` systemd credential early and write it atomically to `/run/try-omarchy/cmdline`.
- [ ] **Host settings consumers.** Parse and apply the current settings (keyboard, locale, time zone, shared folder name, SSH, VirGL flags, camera housing, display layout, panel output) for the NixOS desktop and services.
- [x] **Guest status.** Report the NixOS release, generation and kernel over `dev.tryomarchy.guest` and show them in the launcher's NixOS row.
- [ ] **Guest status extensions.** Add integration version and update result fields once the guest update model is chosen.
- [ ] **Shared folder.** Mount the 9p share at `/mnt/mac` before the graphical session, link `~/<folder name>` into the home directory, honor the host ownership mapping, and keep the readahead safety behavior.
- [ ] **Clipboard.** Bidirectional text and PNG clipboard bridge over `dev.tryomarchy.clipboard`, with echo suppression and the Mac pasteboard change watcher.
- [ ] **Audio.** Host audio output and microphone routing, live device switching, PipeWire configuration, latency compensation, and the audio continuity fixes around stalls, sleep and wake.
- [ ] **Camera.** Host camera bridge and frames over `dev.tryomarchy.camera`, the `Mac Camera` video device, on-demand capture, bridge restart without restarting the VM, and permissions.
- [ ] **Battery.** Port the host battery snapshot protocol and present `BAT0`/`ADP0` to UPower. Build the power-supply kernel module against the NixOS kernel instead of DKMS, and wire charge limit, AC state, critical-battery policy and the guest's refresh request.
- [ ] **Time zone and clock.** Follow the Mac's time zone live through a root-only channel, offer **Same as macOS** in the time zone picker, keep clock recovery and NTP behavior working.
- [ ] **Touch ID for sudo and 1Password.** Port the guest PAM module and broker, enrollment, Secure Enclave pairing, host authentication protocol, sudo opt-in menu, 1Password Touch ID agent and prompt, and password fallback. Keep keys and pairing state out of the Nix store.
- [ ] **FIDO USB keys.** Opt-in FIDO forwarding over `dev.tryomarchy.fido.v2`, temporary UHID device, lease handling and security constraints.
- [ ] **SSH on demand.** Start `sshd` and open the firewall only for boots with SSH forwarding, using the NixOS firewall and service configuration.
- [ ] **Stay Awake.** Send the guest's Stay Awake state over `dev.tryomarchy.awake` so the Mac can hold a power assertion.
- [ ] **Settings window.** Open Try NixOS Settings from the guest, with a desktop entry and the settings port.
- [ ] **Display layout reporting.** Send output layout over `dev.tryomarchy.display` so QEMU places the pointer correctly across displays.
- [ ] **Notifications and system services.** Replace the Arch-specific tuning: rtkit behavior, logind power key, sleep configuration, udev/uaccess rules for user-facing ports and the camera device, libinput quirks, font configuration and any user/group membership assumptions.

## Build, packaging and tests

- [ ] **NixOS module and derivations.** Put the guest configuration and all integration scripts, units, udev rules and helpers in a NixOS module and packages built from this repo. Keep runtime files independent of network access and writable system directories where NixOS expects immutable configuration.
- [ ] **Out-of-tree modules.** Package the battery power-supply module and `v4l2loopback` against the NixOS kernel, with rebuilds tied to kernel updates instead of DKMS.
- [x] **Initial boot configuration.** Set `console=hvc0`, `tty0`, `arm64.nosme`, virtio initrd modules, systemd-boot with EFI variable updates disabled, and generation boot entries.
- [ ] **Boot polish.** Add quiet boot and splash behavior, and decide how generation and rollback entries are exposed in the launcher.
- [x] **Factory builder.** Define the ARM64 Nix builder image, pin inputs and emit `factory.json`, the compressed disk image and `SHA256SUMS` in the `dist/guest` contract through `make guest` and the build cache.
- [ ] **Binary cache.** Use a binary cache in the guest builder to speed up clean builds.
- [ ] **Automated contract tests.** Add checks for flake evaluation, module options, status JSON compatibility, factory metadata and launch-script expectations to `make test` and CI.
- [ ] **Automated guest boot checks.** Add a Linux CI job that builds the factory in Docker and boots it under QEMU, asserting credential delivery, guest status, services and the graphical session when there is one.
- [ ] **Nightly and upstream freshness.** Track the pinned nixpkgs revision and guest boot on refreshed inputs so kernel, Mesa and VirGL regressions are seen early.
- [ ] **Real-VM end-to-end checks.** Add automated checks that boot the NixOS guest through the app and verify console login, status reporting, networking, a second boot and generation rollback.
- [ ] **Runtime capability checks.** Recheck VirGL, Mesa, nested virtualization, memory balloon page reporting, 9p, audio capture, USB passthrough and the MAC address behavior on NixOS packages.
- [x] **Release and publish flow.** Update build scripts, app bundling, factory download/splitting, kit manifest and release docs for the NixOS factory artifact format.

## Open decisions

These are deliberately not answered yet and should be decided before the related work starts.

- Guest update model and whether integration updates work offline.
- Desktop polish and how much of Omarchy's experience to recreate on Hyprland.
- First-boot onboarding scope and account model.
- Whether to support or import existing Try NixOS (Arch) VMs.
- NixOS channel strategy: stable vs unstable, and how often the factory pin moves.
- Whether the guest configuration stays in this repository or is consumed as a separate flake input.
- Whether to fully rename wire identifiers, bundle identity and storage paths, with migration if needed.
