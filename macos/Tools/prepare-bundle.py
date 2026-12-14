#!/usr/bin/env python3
"""Finalize copies inside .app; pinned upstream inputs are never patched."""
from pathlib import Path
import subprocess, sys
app = Path(sys.argv[1])
resources = app / 'Contents/Resources'
subprocess.run([sys.executable, str(Path(__file__).with_name('device-tools') / 'verify-runtime.py'),
                str(resources)], check=True)
native = resources / 'pwsh/libpsl-native.dylib'
if not native.is_file(): raise SystemExit('Bundled PowerShell runtime missing')
if subprocess.check_output(['lipo', '-archs', str(native)], text=True).split() != ['arm64']:
    subprocess.run(['lipo', str(native), '-thin', 'arm64', '-output', str(native)], check=True)
# The upstream LC_ID_DYLIB contains its CI checkout path (not a dependency).
# Normalize even this identifier so no load command carries a machine path.
subprocess.run(['install_name_tool', '-id', '@loader_path/libpsl-native.dylib', str(native)], check=True)
subprocess.run(['codesign', '--force', '--sign', '-', str(native)], check=True)
for architecture in ['macOS_arm64']:
    for name in ['idevice_id', 'ideviceinfo', 'ideviceinstaller']:
        tool = resources / 'MainApp' / architecture / name
        if not tool.is_file(): raise SystemExit(f'Bundled component missing: {tool}')
        tool.chmod(tool.stat().st_mode | 0o111)

# Sparkle ships universal helpers. Thin only the embedded copies and re-sign inside out.
framework = app / 'Contents/Frameworks/Sparkle.framework'
if not framework.is_dir():
    raise SystemExit('Sparkle is missing')
for path in framework.rglob('*'):
    if not path.is_file() or path.is_symlink():
        continue
    with path.open('rb') as binary:
        if binary.read(4) not in (b'\xca\xfe\xba\xbe', b'\xca\xfe\xba\xbf'):
            continue
    subprocess.run(['lipo', str(path), '-thin', 'arm64', '-output', str(path)], check=True)
    subprocess.run(['codesign', '--force', '--sign', '-', '--preserve-metadata=entitlements,identifier', str(path)], check=True)
subprocess.run(['codesign', '--force', '--deep', '--sign', '-', '--preserve-metadata=entitlements,identifier', str(framework)], check=True)
