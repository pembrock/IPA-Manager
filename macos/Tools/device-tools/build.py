#!/usr/bin/env python3
"""Build a relocatable device-tools candidate in a new directory."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess

here = Path(__file__).resolve().parent
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("output", type=Path)
parser.add_argument("--arch", choices=["arm64", "x86_64"], required=True)
parser.add_argument("--cache", type=Path, help="Optional directory with upstream archives")
args = parser.parse_args()
root = args.output.resolve()
root.mkdir(parents=True)
archives = root / "archives"
archives.mkdir()
src = root / "src"
src.mkdir()
prefix = root / "prefix"
bundle = root / "runtime"
bundle.mkdir()
(root / "tmp").mkdir()

def capture(*command):
    return subprocess.check_output(command, text=True).strip()

sdk = capture("xcrun", "--sdk", "macosx", "--show-sdk-path")
clang = capture("xcrun", "--find", "clang")
path = os.environ["PATH"]
env = {
    "PATH": path, "TMPDIR": str(root / "tmp"), "HOME": str(root), "LC_ALL": "C", "TZ": "UTC",
    "SDKROOT": sdk, "MACOSX_DEPLOYMENT_TARGET": "27.0", "CC": clang,
    "CFLAGS": f"-O2 -arch {args.arch} -ffile-prefix-map={root}=.",
    "CXX": capture("xcrun", "--find", "clang++"),
    "CXXFLAGS": f"-O2 -arch {args.arch} -ffile-prefix-map={root}=.",
    "CPPFLAGS": f"-I{prefix / 'include'}",
    "LDFLAGS": f"-arch {args.arch}",
    "PKG_CONFIG_LIBDIR": str(prefix / "lib/pkgconfig") + ":" + sdk + "/usr/lib/pkgconfig",
    "PKG_CONFIG_PATH": "", "CONFIG_SITE": "/dev/null",
}

def run(*command, cwd=root, extra=None):
    print("+", *command, flush=True)
    subprocess.run(command, cwd=cwd, env=env | (extra or {}), check=True)

versions = [capture("xcodebuild", "-version"), capture(clang, "--version"),
            capture("xcrun", "--show-sdk-version")]
for tool in ("make", "autoconf", "automake", "glibtoolize", "pkg-config", "cmake"):
    versions.append(capture(tool, "--version").splitlines()[0])
(root / "toolchain.txt").write_text("\n".join(versions) + "\n")

sources = {}
for name, spec in json.loads((here / "sources.json").read_text()).items():
    archive = archives / spec["file"]
    cached = args.cache / archive.name if args.cache else None
    if cached and cached.is_file():
        shutil.copyfile(cached, archive)
    else:
        run("/usr/bin/curl", "-fsSL", "--proto", "=https", spec["url"], "-o", str(archive))
    if hashlib.sha256(archive.read_bytes()).hexdigest() != spec["sha256"]:
        raise SystemExit(f"Archive checksum mismatch: {name}")
    dest = src / name
    dest.mkdir()
    run("/usr/bin/tar", "-xf", str(archive), "--strip-components", "1", "-C", str(dest))
    if "autotools_version" in spec:
        (dest / ".tarball-version").write_text(spec["autotools_version"] + "\n")
    if "patch_sha256" in spec:
        patch = here / "patches" / (name + ".patch")
        if hashlib.sha256(patch.read_bytes()).hexdigest() != spec["patch_sha256"]:
            raise SystemExit(f"Patch checksum mismatch: {name}")
        run("/usr/bin/patch", "-F", "0", "-p1", "-i", str(patch), cwd=dest)
    sources[name] = dest

def autotools(name, *options, extra=None):
    source = sources[name]
    run("autoreconf", "-fi", cwd=source)
    run("./configure", f"--prefix={prefix}", "--enable-shared", "--disable-static",
        f"--host={args.arch}-apple-darwin", *options, cwd=source, extra=extra)
    run("make", "-j4", cwd=source)
    run("make", "install", cwd=source)

def cmake(name, *options):
    output = root / (name + "-build")
    run("cmake", "-S", str(sources[name]), "-B", str(output),
        f"-DCMAKE_INSTALL_PREFIX={prefix}", f"-DCMAKE_OSX_ARCHITECTURES={args.arch}",
        f"-DCMAKE_OSX_SYSROOT={sdk}", "-DCMAKE_BUILD_TYPE=Release", *options)
    run("cmake", "--build", str(output), "--parallel", "4")
    run("cmake", "--install", str(output))

cmake("mbedtls", "-DENABLE_PROGRAMS=OFF", "-DENABLE_TESTING=OFF",
      "-DUSE_SHARED_MBEDTLS_LIBRARY=ON", "-DUSE_STATIC_MBEDTLS_LIBRARY=OFF")
cmake("libzip", "-DENABLE_OPENSSL=OFF", "-DENABLE_GNUTLS=OFF", "-DENABLE_MBEDTLS=OFF",
      "-DENABLE_BZIP2=OFF", "-DENABLE_LZMA=OFF", "-DENABLE_ZSTD=OFF", "-DBUILD_TOOLS=OFF",
      "-DBUILD_REGRESS=OFF", "-DBUILD_EXAMPLES=OFF", "-DBUILD_DOC=OFF")
autotools("libplist", "--without-cython")
autotools("libimobiledevice-glue")
autotools("libusbmuxd")
autotools("libtatsu", extra={"libcurl_CFLAGS": f"-I{sdk}/usr/include", "libcurl_LIBS": "-lcurl"})
autotools("libimobiledevice", "--without-cython", "--without-readline", "--with-mbedtls",
          extra={"mbedtls_INCLUDES": str(prefix / "include"), "mbedtls_LIBDIR": str(prefix / "lib")})
autotools("ideviceinstaller")

def dependencies(binary):
    return [line.strip().split(" (", 1)[0] for line in capture("otool", "-L", str(binary)).splitlines()[1:]]

pending = {name: prefix / "bin" / name for name in ("idevice_id", "ideviceinfo", "ideviceinstaller")}
while pending:
    name, source = pending.popitem()
    dest = bundle / name
    if dest.exists():
        continue
    shutil.copy2(source.resolve(), dest)
    edits = []
    for dep in dependencies(dest):
        if dep.startswith(("/usr/lib/", "/System/Library/")):
            continue
        library = Path(dep).name
        library_source = prefix / "lib" / library
        if not library_source.is_file():
            raise SystemExit(f"Unexpected runtime dependency: {name}: {dep}")
        if library_source.resolve() == source.resolve():
            edits.extend(("-id", "@loader_path/" + name))
        else:
            edits.extend(("-change", dep, "@loader_path/" + library))
            pending[library] = library_source
    for line in capture("otool", "-l", str(dest)).splitlines():
        if line.strip().startswith("path ") and " (offset " in line:
            edits.extend(("-delete_rpath", line.strip()[5:].split(" (offset ", 1)[0]))
    if edits:
        run("install_name_tool", *edits, str(dest))
    run("codesign", "--force", "--sign", "-", str(dest))
    if capture("lipo", "-archs", str(dest)) != args.arch:
        raise SystemExit(f"Incorrect architecture: {name}")
