# Troubleshooting

## Common problems

| Problem | What to do |
| --- | --- |
| Command-Space and similar shortcuts go to macOS | Grant Accessibility in the launcher |
| The VM doesn't boot, or hangs | Read the console log: `~/Library/Application Support/Try Omarchy/VM/v1/shell/console.log`. The previous launch's log is `console.log.1` |
| The launcher doesn't show NixOS status | The guest reports status after the `dev.tryomarchy.guest` port appears. Check `shell/guest-status.json` and the console log |
| The guest has no network | Check that the VM is using shared networking and that the Mac has a connection. Check the console for DHCP errors |
| SSH doesn't work | The minimal NixOS guest does not enable `sshd` yet. See the [roadmap](../docs/nixos-roadmap.md) |
| The VM's external drive isn't connected | Connect it again, or switch back to the default folder when the app offers to |

## Report a problem

- **If it also happens on NixOS on real hardware or in another VM,** report it to [NixOS](https://github.com/NixOS/nixpkgs/issues).
- **Otherwise,** open an [issue](https://github.com/omacom/try-omarchy/issues). Include your app version, macOS version and Mac model. Attach the console log if the guest failed to boot, after you've checked it for personal information.
- **Security problems** go through [SECURITY.md](../SECURITY.md), not a public issue.
