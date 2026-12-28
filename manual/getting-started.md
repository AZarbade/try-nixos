# Getting started

## Install

You need an Apple Silicon Mac with macOS 15 or newer and free space for the VM.

1. Download the latest `.dmg` from [Releases](https://github.com/omacom/try-omarchy/releases).
2. Drag the app to **Applications** and open it.
3. Choose **Launch NixOS**.

The first launch downloads the NixOS factory image. An interrupted download resumes where it stopped. The launcher then verifies and unpacks the image, and shows each step and its progress.

The guest boots into a basic Hyprland desktop logged in as `nixos`, with a Quickshell notch at the top center showing occupied workspaces and the time, wallpaper and launcher. Hover the notch to expand workspace, clock, network, volume and tray details; click it to pin it open. It includes Firefox, Neovim and the `foot` terminal using JetBrainsMono Nerd Font. On a Mac keyboard, Super is the Command key: press **Command+Space** for the launcher and **Command+Return** for the `foot` terminal. Notifications, OSDs, full settings, onboarding, shared folder, SSH and Mac host integrations are deferred; see the [Try NixOS roadmap](../docs/nixos-roadmap.md).

## The launcher

The launcher opens every time you open the app. It holds the VM's settings: resources, sharing, network, permissions and display.

- **Skip launcher** starts the VM straight away with your saved settings. To see the launcher again, hold **Option** while opening the app.
- **Shut Down** from the launcher stops the VM. From **Manage VMs** you can move, switch or delete a VM.
- Settings that depend on the deferred guest desktop or host integrations are not active inside the guest yet.

After an update, the launcher shows once what changed, with switches for the new settings.

## Full screen or a window

**Immersive** is on by default: the VM opens full screen and hides the Mac's menu bar and Dock. Turn it off to use a resizable window. Either way, the guest follows the window's size and the display's scaling.

**All Displays**, off by default, puts the VM on every display connected to the Mac in Immersive mode, arranged as in System Settings. It's in **Startup** and in **Quick Settings**, under Immersive. The NixOS guest does not use the extra displays yet; see [NixOS on a Mac](omarchy-on-a-mac.md).

## Permissions

All of these are optional. The guest starts without any of them.

| Permission | What it's for |
| --- | --- |
| Accessibility | Lets Command shortcuts that macOS would take, such as Command-Space, reach the VM |
| Microphone | Lets guest apps record. The Mac's microphone turns on only while one is recording |
| Camera | Shows the Mac's camera to guest apps. It turns on only while an app is using it |
| Networking helper | Needed only for bridged networking. You approve it once in System Settings |
