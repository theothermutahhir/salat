#!/bin/bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

case "$1" in
  iphoneos) platform=iphone ;;
  iphonesimulator) platform=iphonesimulator ;;
  *) echo "Unsupported iOS platform: $1" >&2; exit 1 ;;
esac
case "$2" in
  arm64) arch=arm64 ;;
  x86_64) arch=amd64 ;;
  *) echo "Unsupported architecture: $2" >&2; exit 1 ;;
esac

output="$3"
mkdir -p "$(dirname "$output")"
odin build "$root/core" -build-mode:obj -no-entry-point -use-single-module \
  -target:"darwin_$arch" -subtarget:"$platform" -minimum-os-version:17.0 \
  -o:speed -out:"${output%.o}"
