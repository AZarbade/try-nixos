# Updates and your data

## How updates work

The app and the NixOS guest update separately.

| What | How |
| --- | --- |
| The app | The launcher checks for new releases once a day, or use **Check for Updates…**. To update, quit the app and replace it with the new download. Your VM stays as it is |
| The NixOS guest | The NixOS guest update model is not implemented yet. The factory pins nixpkgs in `guest/nixos/flake.lock` |

Replacing the app preserves the VM disk. The factory disk is used only for a new VM or an ephemeral boot. The NixOS guest does not currently run `nixos-rebuild` or fetch updates. See the [Try Nixos roadmap](../docs/nixos-roadmap.md) for the update and rollback decisions.

The launcher's **NixOS** row reports the release, generation and kernel of the running guest. It is advisory status, not an update offer.

## Where your VM lives

The VM lives in `~/Library/Application Support/Try Omarchy/VM/v1`. Deleting or updating the app leaves it in place.

To manage it, shut down the VM and open **Manage…** in the launcher's **Virtual Machine** pane. From there you can:

- **switch** to a VM in another folder;
- **move** the VM to another folder or drive. The copy is checked before the original goes to the Trash;
- **create** a separate VM in an empty folder;
- **delete** the VM. It goes to the Trash, so **Put Back** undoes it.

Each VM keeps its settings in its own folder, so they move with it, and switching to another VM switches to its settings.

The VM's drive must be APFS. Don't unplug an external drive while the VM is running.

## Resources

Set CPU cores, memory and the maximum disk size in **Resources → Configure…**. Changes apply at the next launch.

- **Memory** defaults to 8 GiB on Macs with 16 GiB or more, and 4 GiB otherwise. At least 4 GiB always stays with macOS. Memory the guest isn't using goes back to macOS.
- **Disk** defaults to 64 GiB. It takes space on the Mac only as the guest fills it. You can make it bigger later, but not smaller. The NixOS root filesystem grows to fill the disk at boot.

## Starting over

- **Reset settings:** **Virtual Machine → Reset Settings…** returns every setting to its default. The VM is not touched.
- **Fresh VM:** delete the VM in **Manage VMs**. The next launch creates a new one from the latest factory image, with default settings.

## VMs from older versions

Versions of the app before 1.0 used a different kind of VM, which this version can't launch. Your old VM's files stay where they were. The launcher attaches the old disk read-only as `omarchy-previous`, but the NixOS guest does not include an import tool yet. See the [Try Nixos roadmap](../docs/nixos-roadmap.md).

### Removing the old VM

Once you no longer need the old VM, shut down the VM and delete the old `disks`, `boot` and `locks` folders in the VM folder, or move them to the Trash from Finder. Leave `shell`, `shell-factory` and `settings.json` alone.
