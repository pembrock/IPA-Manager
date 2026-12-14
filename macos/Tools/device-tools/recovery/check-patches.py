"""Reproduce the two historical diffs in isolation, using verified local archives."""
from pathlib import Path
import argparse, hashlib, json, shutil, subprocess, sys, tempfile

here = Path(__file__).resolve().parent
tools = here.parent
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("archives", type=Path)
args = parser.parse_args()
specs = json.loads((tools / "sources.json").read_text())
names = ("mbedtls", "libimobiledevice")
with tempfile.TemporaryDirectory() as tmp:
    work = Path(tmp)
    recipe = work / "recipe"
    patches = recipe / "patches"
    patches.mkdir(parents=True)
    # The second historical generator updates its input lock. Use only a scratch copy.
    shutil.copyfile(tools / "sources.json", recipe / "sources.json")
    original, modified = work / "arm-fixed/src", work / "arm-tls/src"
    for name in names:
        spec = specs[name]
        archive = args.archives / spec["file"]
        if hashlib.sha256(archive.read_bytes()).hexdigest() != spec["sha256"]:
            raise SystemExit(f"Archive mismatch: {name}")
        src = original / name
        src.mkdir(parents=True)
        subprocess.run(["/usr/bin/tar", "-xf", archive, "--strip-components", "1", "-C", src], check=True)
    subprocess.run([sys.executable, here / "generator-1935.py", original, patches], check=True)
    shutil.copytree(original, modified)
    for name in names:
        subprocess.run(["/usr/bin/patch", "-p1", "-F", "0", "-i", patches / (name+".patch")],
                       cwd=modified / name, check=True)
    subprocess.run([sys.executable, here / "generator-1975.py", recipe, work], check=True)
    for name in names:
        filename = name + ".patch"
        result = (patches / filename).read_bytes()
        digest = hashlib.sha256(result).hexdigest()
        if digest != specs[name]["patch_sha256"] or result != (tools / "patches" / filename).read_bytes():
            raise SystemExit(f"Patch mismatch: {filename} {digest}")
        print("PASS:", filename, digest)
