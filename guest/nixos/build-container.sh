#!/bin/bash
#
# Builds the NixOS factory image in a privileged ARM64 container.
#
#   guest/nixos/build-container.sh [--output DIR]
#
# Output defaults to dist/guest. Nix's store cache lives in a project-scoped
# Docker volume so repeated builds reuse downloads.

set -euo pipefail

fail() {
  echo "guest-build: $*" >&2
  exit 1
}

nixos_dir=$(cd "$(dirname "$0")" && pwd)
repo_dir=$(cd "$nixos_dir/../.." && pwd)
output="$repo_dir/dist/guest"

while (($#)); do
  case $1 in
    --output) output=${2:?}; shift 2 ;;
    -h | --help) sed -n '2,9p' "$0"; exit 0 ;;
    *) fail "unknown option: $1" ;;
  esac
done

command -v docker >/dev/null || fail "docker is required"
mkdir -p "$output"
output=$(cd "$output" && pwd)

repo_checksum=$(printf '%s' "$repo_dir" | cksum)
work_volume="try-nixos-work-${repo_checksum%% *}"
nix_volume=try-nixos-nix
builder_image=${GUEST_BUILDER_IMAGE:-try-nixos-guest-builder}

if [[ -z ${GUEST_BUILDER_IMAGE:-} ]]; then
  docker build --platform linux/arm64 -f "$nixos_dir/Containerfile" -t "$builder_image" "$repo_dir"
fi
docker volume create --label dev.tryomarchy.role=guest-work "$work_volume" >/dev/null
docker volume create --label dev.tryomarchy.role=guest-work "$nix_volume" >/dev/null
docker run --rm --platform linux/arm64 --privileged \
  -v "$repo_dir:/workspace:ro" \
  -v "$output:/output" \
  -v "$work_volume:/work" \
  -v "$nix_volume:/nix" \
  "$builder_image" \
  --output /output --work /work
