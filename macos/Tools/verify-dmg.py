#!/usr/bin/env python3
"""Verify installer contents and lossless bundle copy (including symlinks/modes)."""
import hashlib
import os
from pathlib import Path
import stat
import struct
import sys

def manifest(root):
    result = {}
    for p in root.rglob('*'):
        s = p.lstat()
        mode = stat.S_IMODE(s.st_mode)
        if p.is_symlink(): value = ('link', mode, os.readlink(p))
        elif p.is_file(): value = ('file', mode, s.st_size, hashlib.sha256(p.read_bytes()).hexdigest())
        elif p.is_dir(): value = ('directory', mode)
        else: raise ValueError(f'Unexpected entry: {p}')
        result[str(p.relative_to(root))] = value
    return result

if __name__ == '__main__':
    if sys.argv[1] == '--compare':
        a, b = map(Path, sys.argv[2:])
        assert a.is_dir() and b.is_dir(), 'Release product missing; run Tools/build-app.sh'
        assert manifest(a) == manifest(b), 'build app differs from Xcode Release product'
        print('PASS: verified Release product identity')
        sys.exit(0)
    source, volume = map(Path, sys.argv[1:])
    allowed = {'IPA Manager.app', 'Applications', '.background', '.DS_Store', '.Trashes', '.fseventsd', '.Spotlight-V100', '.HFS+ Private Directory Data\r'}
    assert {p.name for p in volume.iterdir()} <= allowed, 'Unexpected DMG contents'
    assert {p.name for p in volume.iterdir() if not p.name.startswith('.')} == {'IPA Manager.app', 'Applications'}
    assert (volume/'Applications').is_symlink() and os.readlink(volume/'Applications') == '/Applications'
    assert (volume/'.background/background.png').is_file() and (volume/'.DS_Store').is_file()
    layout = (volume/'.DS_Store').read_bytes()
    for name, position in [('IPA Manager.app', (180, 220)), ('Applications', (540, 220))]:
        marker = struct.pack('>I', len(name)) + name.encode('utf-16be') + b'Ilocblob' + struct.pack('>I', 16)
        assert layout.count(marker) == 1, ('Missing/ambiguous Finder layout', name)
        offset = layout.index(marker) + len(marker)
        assert struct.unpack('>II', layout[offset:offset+8]) == position, ('Incorrect icon position', name)
    assert manifest(source) == manifest(volume/'IPA Manager.app'), 'Bundle copy differs'
    print('PASS: DMG root, Applications symlink, background/layout, all bundle bytes/modes/symlinks')
