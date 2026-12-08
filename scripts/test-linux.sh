#!/bin/bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT

odin test "$root/core" -out:"$scratch/core-tests"
odin build "$root/core" -build-mode:shared -no-entry-point -out:"$scratch/libsalat.so"
cc -std=c11 -Wall -Wextra -Werror -I "$root/core" "$root/tests/abi.c" \
  -L "$scratch" -lsalat -Wl,-rpath,"$scratch" -o "$scratch/abi"
"$scratch/abi"
echo "Shared library interface passed."
