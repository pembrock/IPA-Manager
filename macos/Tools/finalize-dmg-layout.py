#!/usr/bin/env python3
"""Normalize Finder's existing fixed-size Iloc records after it closes the window.

Finder on recent macOS can write stale default icon coordinates on close even
when its AppleScript position getters reported the requested coordinates.
Only replace the two existing 16-byte Iloc values; never rebuild the B-tree.
"""
from pathlib import Path
import struct
import sys
p = Path(sys.argv[1]) / '.DS_Store'
data = bytearray(p.read_bytes())
for name, x, y in [('IPA Manager.app', 180, 220), ('Applications', 540, 220)]:
    marker = struct.pack('>I', len(name)) + name.encode('utf-16be') + b'Ilocblob' + struct.pack('>I', 16)
    if data.count(marker) != 1:
        raise SystemExit(f'Expected exactly one Finder Iloc record for {name}')
    offset = data.index(marker) + len(marker)
    data[offset:offset+8] = struct.pack('>II', x, y)
p.write_bytes(data)
