#!/bin/sh
set -eu

fail() {
  echo "nixos-image: $*" >&2
  exit 1
}

log() {
  printf '\n==> %s\n' "$*"
}

output=
work=
while [ $# -gt 0 ]; do
  case $1 in
    --output) [ $# -ge 2 ] || fail "--output needs a directory"; output=$2; shift 2 ;;
    --work) [ $# -ge 2 ] || fail "--work needs a directory"; work=$2; shift 2 ;;
    *) fail "unknown option: $1" ;;
  esac
done

[ -d "$output" ] && [ -d "$work" ] || fail "--output and --work must be existing directories"
[ "$(uname -m)" = aarch64 ] || fail "the builder must run on aarch64"

nix=${NIX:-/nix/var/nix/profiles/default/bin/nix}
[ -x "$nix" ] || nix=$(command -v nix) || fail "nix is required"

log "Resolving build tools"
tools=$("$nix" build --no-link --print-out-paths /workspace/guest/nixos#tools)
PATH="$tools/bin:$PATH"
export PATH

state=$(mktemp -d "$work/nixos-image.XXXXXX")
trap 'rm -rf "$state"' EXIT HUP INT TERM

log "Building the NixOS disk image"
image_out=$("$nix" build --no-link --print-out-paths /workspace/guest/nixos#disk-image)
disk_image="$image_out/try-nixos-aarch64.img"
[ -f "$disk_image" ] || fail "the disk image build produced no $disk_image"

log "Reading provenance"
release=$("$nix" eval --raw /workspace/guest/nixos#nixosConfigurations.try-nixos.config.system.nixos.release)
revision=$(jq -r '.nodes.nixpkgs.locked.rev // empty' /workspace/guest/nixos/flake.lock)
[ -n "$release" ] || fail "could not read the NixOS release"
[ -n "$revision" ] || fail "could not read the pinned nixpkgs revision"
built=$(date -u +%Y-%m-%dT%H:%M:%SZ)

image_name=try-nixos-aarch64.img
compressed_name=$image_name.zst
disk_sha256=$(sha256sum "$disk_image" | cut -d' ' -f1)
disk_bytes=$(stat -c %s "$disk_image")

log "Compressing the disk image"
zstd -q -T0 -10 "$disk_image" -o "$state/$compressed_name"
compressed_sha256=$(sha256sum "$state/$compressed_name" | cut -d' ' -f1)

jq -n \
  --arg release "$release" \
  --arg revision "$revision" \
  --arg built "$built" \
  --arg image "$image_name" \
  --arg sha "$disk_sha256" \
  --argjson bytes "$disk_bytes" \
  --arg compressed "$compressed_name" \
  --arg csha "$compressed_sha256" \
  '{
    format: 1,
    kind: "try-nixos-factory",
    platform: "aarch64",
    boot: "uefi-systemd-boot",
    nixos: $release,
    nixpkgs_revision: $revision,
    built: $built,
    disk: { path: $image, bytes: $bytes, sha256: $sha },
    compressed: { path: $compressed, sha256: $csha }
  }' >"$state/factory.json"

(cd "$state" && sha256sum "$compressed_name" factory.json >SHA256SUMS)
mv "$state/$compressed_name" "$output/$compressed_name"
mv "$state/factory.json" "$output/factory.json"
mv "$state/SHA256SUMS" "$output/SHA256SUMS"
log "Factory image: $output/$compressed_name (NixOS $release, nixpkgs $revision)"
