#!/bin/bash
set -euo pipefail
[[ $# == 2 ]] || { echo 'Usage: package-source.sh BUILD_DIR OUTPUT.tar.gz' >&2; exit 1; }
build="$1"
out="$2"
here="$(cd "$(dirname "$0")" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cp "$here"/{build.py,sources.json,package-source.sh,check-offline.py,check-lockdown-tls.py,lockdown-probe.c,stage.py,verify-runtime.py,check-arm64.sh,process-arch.c,README.md} "$work/"
cp -R "$here/patches" "$here/recovery" "$work/"
cp "$build/toolchain.txt" "$work/"
mkdir "$work/archives"
python3 - "$work" "$build" <<'PY'
import hashlib, json, shutil, sys
from pathlib import Path
stage, build = map(Path, sys.argv[1:])
for spec in json.loads((stage / 'sources.json').read_text()).values():
    filename = spec['file']
    source = build / 'archives' / filename
    if hashlib.sha256(source.read_bytes()).hexdigest() != spec['sha256']:
        raise SystemExit(f'Invalid source archive: {filename}')
    shutil.copyfile(source, stage / 'archives' / filename)
PY
(set -o noclobber; tar -czf - -C "$work" . > "$out")
shasum -a 256 "$out"
