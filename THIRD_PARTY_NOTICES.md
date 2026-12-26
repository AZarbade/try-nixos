# Third-party notices

Try Nixos builds and redistributes third-party components under their own licenses. The repository's MIT license applies only to this project's original code.

- **NixOS and nixpkgs** — the factory disk is built from the nixpkgs revision pinned in `guest/nixos/flake.lock`, recorded in `dist/guest/factory.json` as `nixpkgs_revision`. The NixOS system closure, kernel, systemd-boot and other packages retain their own licenses; each package's license material is in its Nix store path. Release maintainers must review the closure's licenses and corresponding-source obligations for the built image.
- **Hyprland example configuration** — BSD-3-Clause. `guest/nixos/desktop/hyprland/hyprland.lua` is adapted from `example/hyprland.lua` at Hyprland v0.57.2 (`hyprwm/Hyprland`) for the guest terminal, launcher, keybinds and VM defaults.
- **QEMU** — GPL-2.0 and other component licenses. Release maintainers must provide the corresponding source and notices required by the exact bundled build.
- **edk2 UEFI firmware** — BSD-2-Clause-Patent and the other licenses listed in QEMU's `pc-bios/edk2-licenses.txt`, bundled beside the firmware as `Contents/Resources/firmware/edk2-licenses.txt`. It is extracted unchanged from the pinned QEMU source archive.
- **ANGLE, VirGLRenderer, libepoxy, SDL, libslirp, GLib, Pixman, and other QEMU dependencies** — retain their respective upstream licenses.
- **OmacVM** — MIT, Copyright (c) 2026 Gilles Goetsch, [github.com/gillesgoetsch/OmacVM](https://github.com/gillesgoetsch/OmacVM). The QEMU patches `qemu-hda-no-catch-up`, `qemu-sdl-audio-capture-thread`, `qemu-sdl-audio-playback-thread` and `qemu-darwin-main-loop-qos` are adapted from OmacVM's; each says so in its header. The App Nap patch follows OmacVM's approach.
- **Software added inside the VM** — packages a user adds to the NixOS configuration or store come from their own sources under their own licenses and are not redistributed by Try Nixos.

See `macos/build-qemu-gpu-runtime.sh` and `macos/stage-uefi-firmware.sh` for exact host source identities and checksums. Before distributing a release, follow `docs/releasing.md` and audit the assembled bundle's notices and corresponding-source obligations.
