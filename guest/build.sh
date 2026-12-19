#!/bin/bash
#
# Builds the NixOS factory disk image.
#
#   guest/build.sh [--output DIR]
#
# Output defaults to dist/guest: factory.json, try-nixos-aarch64.img.zst and
# SHA256SUMS.

set -euo pipefail

guest_dir=$(cd "$(dirname "$0")" && pwd)
output="$guest_dir/../dist/guest"
while (($#)); do
  case $1 in
    --output) output=${2:?}; shift 2 ;;
    *) echo "Usage: guest/build.sh [--output DIR]" >&2; exit 64 ;;
  esac
done

mkdir -p "$output"
output=$(cd "$output" && pwd)
"$guest_dir/nixos/build-container.sh" --output "$output"
