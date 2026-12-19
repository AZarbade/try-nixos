# Test VMs

Use this guide to run or inspect a VM without touching the person's own VM.

## Pick a VM

- **`make run-ephemeral`** opens the built app with a throwaway VM. The VM is discarded when the app quits. Use it to look at a change by hand.
- **`make run`** uses the selected VM in the default storage folder or the folder chosen in the launcher.

Automated VM checks are not wired up yet; see [the roadmap](../../docs/nixos-roadmap.md).

## Get into a VM

The current NixOS guest logs in automatically on the console as `nixos`, with passwordless sudo. The console is visible in the QEMU window and is logged to `console.log` in the VM's folder. SSH is not enabled in the minimal guest yet.

To inspect a VM while the app is not running, look in its storage folder, by default:

```sh
~/Library/Application Support/Try Omarchy/VM/v1
```

The VM files are under `shell/`:

- `disk.img`: the VM disk;
- `efi-vars.fd`: the UEFI variable store;
- `console.log`: the guest console, with the previous boot in `console.log.1`;
- `guest-status.json`: the last report from the guest status service;
- `vm.json`: the factory identity the VM was created from.

## Read the logs

- **Boot problems:** read `console.log` in the VM's folder, or run `journalctl -b` in the guest console.
- **To see what the launcher would run:** `OMARCHY_QEMU_GPU_DRY_RUN=1` prints the QEMU command and the host settings without starting anything.

## Clean up

When you're done, shut down your test VMs and delete their folders.
