#!/bin/bash
# Official manual framework integration, pinned and verified before extraction.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ ! -e Vendor/Sparkle ]] || { echo 'Vendor/Sparkle already exists; refusing to replace it.' >&2; exit 1; }
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
curl --fail --location --proto '=https' --tlsv1.2 'https://github.com/sparkle-project/Sparkle/releases/download/2.10.1/Sparkle-2.10.1.tar.xz' -o "$WORK/Sparkle.tar.xz"
echo "1a856d2a9edb8e628de88121d7be04cf0e2167f8641650b78fca00b14244cf27  $WORK/Sparkle.tar.xz" | shasum -a 256 -c -
mkdir -p Vendor/Sparkle
tar -xf "$WORK/Sparkle.tar.xz" -C Vendor/Sparkle
codesign --verify --deep --strict Vendor/Sparkle/Sparkle.framework
