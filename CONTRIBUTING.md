# Contributing

Try Nixos runs a minimal NixOS guest in a virtual machine on an Apple Silicon Mac. Read the principles before you change anything. [AGENTS.md](AGENTS.md) covers the workflow and rules. It is written for coding agents, and it works for people too.

## Principles

1. **The guest is NixOS.** Its system is defined by the flake in [`guest/nixos`](guest/nixos). The Arch/Omarchy guest is removed; do not add Arch packages or host package installs back.
2. **Do the minimum.** Change only what the NixOS guest needs to work well in a VM on a Mac.
3. **Two places.** Everything inside the guest is under `guest/nixos`. Everything on the Mac is the app and its VM runtime in `macos/`.
4. **Shells all the way down.** Try is a shell for NixOS, and [Omarchy Installer](https://github.com/omacom/omarchy-mac-installer) can be a shell for Try. This repository is the source of Try: the kit, the client that starts it and the guest configuration. The installer embeds and fetches the kit and adds nothing of its own to the VM ([one app plan](docs/one-app.md)).
5. **Stable boundaries.** The app and the guest update separately. Keep the `tryomarchy.host` credential, the `dev.tryomarchy.*` ports and the status protocol compatible across old and new versions.
6. **Pin the guest inputs.** The guest's nixpkgs revision lives in `guest/nixos/flake.lock` and is recorded in `factory.json`. Update the pin with its validation.
7. **Fix upstream when you can.** Report bugs to NixOS, nixpkgs, QEMU or VirGL. Carry a local fix only until upstream has its own.

## Where things belong

| Problem | Where |
| --- | --- |
| The VM, its devices or the app | `macos/` |
| The NixOS guest, boot, services and factory image | `guest/nixos/` |
| Deferred guest features and design decisions | [docs/nixos-roadmap.md](docs/nixos-roadmap.md) |

## Pull requests

- **One concern per PR.** A fix and a cleanup are two PRs. Small fixes don't need an issue. For larger behavioural or architecture changes, open an issue first.
- **Commit subjects and PR titles say what changes for the user.**
- **Use the [PR template](.github/pull_request_template.md).** Say what you tested, and what you couldn't.
- **Update the docs:** the [manual](manual/README.md) when users will notice the change, and [docs/](docs/README.md) when the design changes.
- **Coding agents are welcome.** You still own every line they write, and you must have tested it.

## Writing

- No code comments, unless they say something the code can't, such as why a workaround exists and its upstream link.
- Keep docs, commits and PRs short and plain. Say what something does, not how good it is.
- Write Markdown in full lines, with no hard wrapping.
- Docs explain intent and behaviour. Implementation lives in the code.

## Build from source

You need an Apple Silicon Mac with macOS 15 or newer and these tools:

- Xcode command-line tools;
- Python 3;
- `pkg-config`;
- Docker for the ARM64 guest builder;
- about 40 GB of free space.

```sh
make build run   # first build, then launch
make run         # rebuild what changed, then launch
make help        # every target
```

- **Builds are incremental and pinned.** Update a pinned input together with its validation.
- **`make clean` removes build output.** `make clean-all` also deletes your VMs.
- **Releases** follow [docs/releasing.md](docs/releasing.md).

## Tests and CI

| Level | Where | Covers |
| --- | --- | --- |
| `make test` | Any Mac, and CI on macOS 15, 26 and 27 | Swift unit tests, Python contract tests, and shell suites with a launcher that runs no VM (`run-mode.test.sh`) |
| Build | CI on macOS 15, 26 and 27 | The runtime (`make runtime`), and the kit built from it and checked with `make test-kit` |
| Guest build | An Apple Silicon Mac with ARM64 Docker | `make guest` builds the NixOS factory image; automated guest boot checks are deferred |

Every mechanism ships with its check in CI. A PR that adds a build step, a protocol, a file format or a script adds a CI check for it. Automated NixOS guest boot checks are not wired up yet; see the [roadmap](docs/nixos-roadmap.md).

## Issues and security

Search existing issues first. Say whether the problem is in the Mac app or inside the NixOS guest, and include your app version, your macOS version and your Mac. Report vulnerabilities privately through [SECURITY.md](SECURITY.md).

By contributing, you agree to license your contribution under the [MIT License](LICENSE).
