#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
[[ $(uname -m) == arm64 ]] || { print -u2 'This runtime is pinned for Apple Silicon. Intel runtime has not been validated.'; exit 1; }
archive=$(mktemp -t ipa-pwsh)
trap 'rm -f "$archive"' EXIT
curl --fail --location --max-time 180 'https://github.com/PowerShell/PowerShell/releases/download/v7.5.4/powershell-7.5.4-osx-arm64.tar.gz' --output "$archive"
print '3aaadd7ca62f1e4dbe59145b6af24e926d61f8da8a4782bc535e500c184135f0  '"$archive" | shasum -a 256 -c -
mkdir -p Runtime/pwsh
tar -xzf "$archive" -C Runtime/pwsh
chmod +x Runtime/pwsh/pwsh
Runtime/pwsh/pwsh -NoLogo -NoProfile -File Tools/extract-core.ps1
