#!/usr/bin/env python3
"""Prepare the accepted USB lockdown runtime and retain the upstream ipatool binaries."""
import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import shutil
import subprocess
import sys
import tempfile
from zipfile import ZipFile

root = Path(__file__).resolve().parents[1]
lock = json.loads((root / "UPSTREAM.lock.json").read_text())["downloader"]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("archive", nargs="?", type=Path, help="Local official release ZIP")
parser.add_argument("--arm-build", type=Path, help="Reuse a verified arm64 build directory")
args = parser.parse_args()
tools = root / "Tools/device-tools"
resources = root / "Resources"
names = ("MainApp/macOS_arm64/ipatool-cpp-macOS-arm64",)

def run(script, *arguments):
    subprocess.run([sys.executable, str(tools / script), *map(str, arguments)], check=True)

(root / ".DerivedData").mkdir(exist_ok=True)
with tempfile.TemporaryDirectory(prefix="device-runtime-", dir=root / ".DerivedData") as temporary:
    work = Path(temporary)
    staged = work / "Resources"
    staged.mkdir()
    (staged / "ThirdPartyNotices").mkdir()
    shutil.copyfile(root / "UPSTREAM.lock.json", work / "UPSTREAM.lock.json")
    binaries = {}
    for name in names:
        existing = resources / name
        if existing.is_file() and hashlib.sha256(existing.read_bytes()).hexdigest() == lock["binaries"][name]:
            binaries[name] = existing.read_bytes()
    if args.archive is not None or len(binaries) != len(names):
        archive = args.archive or work / "upstream.zip"
        if args.archive is None:
            subprocess.run(["curl", "--fail", "--location", "--proto", "=https",
                            lock["archive_url"], "--output", str(archive)], check=True)
        if hashlib.sha256(archive.read_bytes()).hexdigest() != lock["archive_sha256"]:
            raise SystemExit("Upstream archive checksum mismatch")
        with ZipFile(archive) as package:
            for name in names:
                parts = PurePosixPath(lock["cli_entry"]).parts
                matches = [entry for entry in package.infolist()
                           if PurePosixPath(entry.filename).parts[-len(parts):] == parts]
                if len(matches) != 1:
                    raise SystemExit(f"Expected one upstream entry for {name}")
                binaries[name] = package.read(matches[0])
                if hashlib.sha256(binaries[name]).hexdigest() != lock["binaries"][name]:
                    raise SystemExit(f"IPA Downloader checksum mismatch: {name}")
    for name, data in binaries.items():
        destination = staged / name
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(data)
        destination.chmod(0o755)
    arm = args.arm_build or work / "arm64"
    if args.arm_build is None:
        run("build.py", arm, "--arch", "arm64")
    run("stage.py", work, arm)
    run("verify-runtime.py", staged)
    old = work / "previous"
    current = resources / "MainApp"
    if current.exists():
        current.rename(old)
    try:
        (staged / "MainApp").rename(current)
        for notice in (staged / "ThirdPartyNotices").iterdir():
            shutil.copyfile(notice, resources / "ThirdPartyNotices" / notice.name)
    except BaseException:
        if current.exists():
            current.rename(staged / "MainApp")
        if old.exists():
            old.rename(current)
        raise
