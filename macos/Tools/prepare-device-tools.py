#!/usr/bin/env python3
"""Fetch the pinned upstream archive and install only verified macOS tools locally."""
import hashlib
import json
from pathlib import Path, PurePosixPath
import subprocess
import sys
import tempfile
from zipfile import ZipFile

root = Path(__file__).resolve().parents[1]
lock = json.loads((root / "UPSTREAM.lock.json").read_text())["downloader"]
with tempfile.TemporaryDirectory() as temporary:
    archive = Path(temporary) / "upstream.zip"
    if len(sys.argv) == 2:
        archive = Path(sys.argv[1])
    elif len(sys.argv) == 1:
        subprocess.run(["curl", "--fail", "--location", "--proto", "=https",
                        lock["archive_url"], "--output", str(archive)], check=True)
    else:
        raise SystemExit("Usage: prepare-device-tools.py [official-release.zip]")
    if hashlib.sha256(archive.read_bytes()).hexdigest() != lock["archive_sha256"]:
        raise SystemExit("Upstream archive checksum mismatch")
    payload = {}
    with ZipFile(archive) as package:
        for name, expected in lock["binaries"].items():
            parts = PurePosixPath(name).parts
            matches = [item for item in package.infolist()
                       if PurePosixPath(item.filename).parts[-len(parts):] == parts]
            if len(matches) != 1:
                raise SystemExit(f"Expected one upstream entry for {name}")
            data = package.read(matches[0])
            if hashlib.sha256(data).hexdigest() != expected:
                raise SystemExit(f"Checksum mismatch: {name}")
            payload[name] = data
    for name, data in payload.items():
        destination = root / "Resources" / name
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(data)
        destination.chmod(0o755)
