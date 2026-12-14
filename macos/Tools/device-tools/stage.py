#!/usr/bin/env python3
"""Stage built tools and upstream notices in a fresh macOS source copy."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("candidate", type=Path)
parser.add_argument("arm64", type=Path)
args = parser.parse_args()
resources = args.candidate / "Resources"
lock = json.loads((args.candidate / "UPSTREAM.lock.json").read_text())
recipe = Path(__file__).with_name("sources.json")
manifest = json.loads(recipe.read_text())
build, cpu = args.arm64, "arm64"
for name, spec in manifest.items():
    patch_hash = spec.get("patch_sha256")
    if patch_hash:
        patch = recipe.parent / "patches" / (name + ".patch")
        if hashlib.sha256(patch.read_bytes()).hexdigest() != patch_hash:
            raise SystemExit(f"Patched source lock mismatch: {name}")
        subprocess.run(["/usr/bin/patch", "--dry-run", "-R", "-F", "0", "-p1", "-i", str(patch)],
                       cwd=build / "src" / name, check=True, capture_output=True)
runtime = build / "runtime"
if not all((runtime / name).is_file() for name in ("idevice_id", "ideviceinfo", "ideviceinstaller")):
    raise SystemExit(f"Incomplete candidate build: {build}")
folder = resources / "MainApp" / f"macOS_{cpu}"
backend = folder / f"ipatool-cpp-macOS-{cpu}"
if list(folder.iterdir()) != [backend]:
    raise SystemExit(f"Expected only the unchanged IPA Downloader executable in {folder}")
expected = lock["downloader"]["binaries"][str(backend.relative_to(resources))]
if hashlib.sha256(backend.read_bytes()).hexdigest() != expected:
    raise SystemExit(f"IPA Downloader hash mismatch: {backend}")

folder = resources / "MainApp" / f"macOS_{cpu}"
for file in sorted((build / "runtime").iterdir()):
    shutil.copy2(file, folder / file.name)

notices = resources / "ThirdPartyNotices"
for name in manifest:
    source = args.arm64 / "src" / name
    license_paths = ["COPYING", "COPYING.LESSER", "LICENSE", "framework/LICENSE"]
    if name == "libimobiledevice":
        license_paths.extend(("3rd_party/ed25519/LICENSE", "3rd_party/libsrp6a-sha512/LICENSE",
                              "3rd_party/README.md"))
    for relative in license_paths:
        license_file = source / relative
        if license_file.is_file():
            label = relative.replace("/", "-")
            shutil.copyfile(license_file, notices / f"DEVICE-01-{name}-{label}.txt")
shutil.copyfile(Path(__file__).with_name("README.md"), notices / "DEVICE-01-source-kit.txt")
shutil.copyfile(Path(__file__).with_name("sources.json"), notices / "DEVICE-01-sources.json")
files = {str(path.relative_to(resources)): hashlib.sha256(path.read_bytes()).hexdigest()
         for path in sorted((resources / "MainApp").glob("macOS_*/*")) if path.is_file()}
(notices / "DEVICE-02-runtime.json").write_text(json.dumps({
    "recipe_sha256": hashlib.sha256(recipe.read_bytes()).hexdigest(),
    "files": files,
}, indent=2) + "\n")
