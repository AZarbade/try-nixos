# NixOS on a Mac

Try NixOS runs a NixOS virtual machine on Apple Silicon. This is what works in the current minimal guest and what is deferred.

## What works

- **Boot:** edk2 UEFI firmware starts systemd-boot from the ESP, which boots the NixOS generation from the ext4 root filesystem.
- **Desktop:** after boot, Hyprland starts automatically as `nixos` with a Quickshell top-center notch, wallpaper, status panel and launcher. The notch shows occupied workspaces and the time; hover expands it and click pins it open. `sudo` works without a password.
- **Applications:** Firefox and Neovim are installed by default. Press **Command+Space** (`Super+Space`) for the application launcher.
- **Terminal:** press **Command+Return** (`Super+Return`) to open `foot`, configured with JetBrainsMono Nerd Font. `nvim` is the default editor.
- **Networking:** the guest uses DHCP through QEMU's virtual network.
- **Status:** the guest reports its NixOS release, generation and kernel to the launcher. The launcher's **NixOS** row shows the last report.
- **Host settings:** the launcher's `tryomarchy.host` credential is written to `/run/try-omarchy/cmdline` at boot. The minimal guest does not parse most settings yet.
- **Virtual hardware:** CPU virtualization, the GPU through virtio-gpu and VirGL, memory balloon reporting, storage, networking, audio devices and input devices are present.

## Deferred

The following belong to the NixOS guest roadmap and are not implemented yet:

- notifications, OSDs, settings windows, richer menus, themes and onboarding;
- display scaling, multiple displays and camera-notch handling;
- shared folder mounting and the clipboard, audio, camera, battery, Touch ID and FIDO guest bridges;
- Mac keyboard mapping, Japanese input and touchpad gestures;
- staying awake, time-zone following and clock recovery;
- SSH enabling and guest updates.

See the [Try NixOS roadmap](../docs/nixos-roadmap.md).

## Different from real hardware

- **No suspend.** When the Mac sleeps, the VM pauses with it.
- **Video decoding uses the CPU,** so high-resolution playback can stutter.
- **No Vulkan.**
- **Nested virtualization is off** unless opted in on supported Macs.
