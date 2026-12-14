#!/bin/bash
# Test only a simulated usbmuxd. Never run the probe directly.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
build="${1:?Supply the arm64 build directory}"
runtime="${2:-$build/runtime}"
temp="$(mktemp -d /private/tmp/ipa-usb.XXXXXXXX)"
trap 'rm -rf "$temp"' EXIT
export TMPDIR="$temp"
cp "$runtime"/*.dylib "$temp/"
xcrun clang -arch arm64 -I "$build/prefix/include" "$here/lockdown-probe.c" \
    "$temp/libimobiledevice-1.0.6.dylib" "$temp/libusbmuxd-2.0.7.dylib" \
    "$temp/libplist-2.0.12.dylib" -o "$temp/probe"
python3 "$here/check-lockdown-tls.py" "$temp/probe"
python3 "$here/check-offline.py" "$runtime"
