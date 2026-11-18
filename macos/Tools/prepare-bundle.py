#!/usr/bin/env python3
"""Finalize copies inside .app; pinned upstream inputs are never patched."""
from pathlib import Path
import subprocess, sys
app = Path(sys.argv[1])
resources = app / 'Contents/Resources'
native = resources / 'pwsh/libpsl-native.dylib'
if not native.is_file(): raise SystemExit('Bundled PowerShell runtime missing')
# The upstream LC_ID_DYLIB contains its CI checkout path (not a dependency).
# Normalize even this identifier so no load command carries a machine path.
subprocess.run(['install_name_tool', '-id', '@loader_path/libpsl-native.dylib', str(native)], check=True)
subprocess.run(['codesign', '--force', '--sign', '-', str(native)], check=True)
for architecture in ['macOS_arm64', 'macOS_amd64']:
    for name in ['idevice_id', 'ideviceinfo', 'ideviceinstaller']:
        tool = resources / 'MainApp' / architecture / name
        if not tool.is_file(): raise SystemExit(f'Bundled component missing: {tool}')
        tool.chmod(tool.stat().st_mode | 0o111)
