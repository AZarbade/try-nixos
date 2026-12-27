# Installing applications

The guest includes `try-nixos-install` to install applications into a persistent per-user Nix profile. No root access or guest rebuild is needed.

Installed applications appear in the existing Quickshell launcher on **Command+Space** (`Super+Space`). Their commands are available in `foot` and new terminals.

## Commands

```sh
try-nixos-install search firefox
try-nixos-install install firefox
try-nixos-install list
try-nixos-install upgrade
try-nixos-install remove firefox
```

- `search QUERY` searches the NixOS 26.11 stable Nixpkgs branch.
- `install PACKAGE...` adds packages to the per-user profile.
- `list` shows installed packages.
- `upgrade [PACKAGE...]` updates installed packages from the branch.
- `remove PACKAGE...` removes packages from the profile.

Package names are Nixpkgs attribute names, such as `firefox`, `vscode`, `obsidian` or `python3Packages.numpy`. Use `search` when unsure of the name.

## Where applications live

Applications install under `~/.local/state/nix/profiles/profile` and `/nix/store`, inside the VM disk. They stay installed through reboots and app updates. Deleting or recreating the VM removes them.

The guest system itself stays pinned in `guest/nixos/flake.lock`. User applications come from the NixOS 26.11 stable branch and need network access the first time they are downloaded. Installed applications take space in the VM disk; remove applications you no longer use and use the VM's disk capacity settings if needed.

System services and kernel changes still belong in the guest flake, not in the user installer.
