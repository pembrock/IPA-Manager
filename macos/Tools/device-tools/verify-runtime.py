#!/usr/bin/env python3
"""Verify staged device runtime provenance and file integrity."""
import hashlib
import json
from pathlib import Path
import sys
import subprocess

root = Path(__file__).resolve().parents[2]
resources = Path(sys.argv[1]) if len(sys.argv) > 1 else root / "Resources"
manifest_path = resources / "ThirdPartyNotices/DEVICE-02-runtime.json"
if not manifest_path.is_file():
    raise SystemExit("DEVICE-02 runtime missing. Run python3 Tools/prepare-device-tools.py")
manifest = json.loads(manifest_path.read_text())
def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

lock = json.loads((root / "UPSTREAM.lock.json").read_text())
recipe = Path(__file__).with_name("sources.json")
pinned = lock["device_tools"]["sources_sha256"]
for name, spec in json.loads(recipe.read_text()).items():
    if "patch_sha256" in spec and digest(recipe.parent / "patches" / (name + ".patch")) != spec["patch_sha256"]:
        raise SystemExit(f"Wrong device patch: {name}")
if (manifest["recipe_sha256"] != pinned or digest(recipe) != pinned
        or digest(resources / "ThirdPartyNotices/DEVICE-01-sources.json") != pinned):
    raise SystemExit("Device tools source lock changed. Prepare the runtime again.")
if {p.name for p in (resources / "MainApp").iterdir()} != {"macOS_arm64"}:
    raise SystemExit("MainApp must contain only macOS_arm64. Prepare the runtime again.")
files = {str(path.relative_to(resources)): digest(path)
         for path in (resources / "MainApp").glob("macOS_*/*") if path.is_file()}
if files != manifest["files"]:
    raise SystemExit("Staged device runtime differs from the verified build manifest.")
for relative in files:
    binary = resources / relative
    if binary.is_symlink() or subprocess.check_output(["/usr/bin/lipo", "-archs", binary], text=True).split() != ["arm64"]:
        raise SystemExit(f"Expected a local arm64 binary: {relative}")
    subprocess.run(["/usr/bin/codesign", "--verify", "--strict", binary], check=True)
backend = lock["downloader"]["binaries"]
name = "MainApp/macOS_arm64/ipatool-cpp-macOS-arm64"
if files.get(name) != backend[name]:
    raise SystemExit(f"IPA Downloader binary mismatch: {name}")
print("PASS: DEVICE-02 runtime matches its source lock and staging hashes; IPA Downloader unchanged")
