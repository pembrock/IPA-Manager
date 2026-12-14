#!/usr/bin/env python3
"""Audit Mach-O closure and execute safe offline help with a controlled PATH."""
import os, platform, plistlib, re, struct, subprocess, sys, tempfile
from pathlib import Path
app = Path(sys.argv[1]).resolve()
resources = app / 'Contents/Resources'
sparkle = app / 'Contents/Frameworks/Sparkle.framework'
for helper in ['Updater.app/Contents/MacOS/Updater', 'Autoupdate',
               'XPCServices/Installer.xpc/Contents/MacOS/Installer',
               'XPCServices/Downloader.xpc/Contents/MacOS/Downloader']:
    assert os.access(sparkle / helper, os.X_OK), helper
print('PASS: Sparkle updater and both XPC services')
subprocess.run([sys.executable, str(Path(__file__).with_name('device-tools') / 'verify-runtime.py'),
                str(resources)], check=True)
# Every distributed build must resolve its Finder/Dock icon from the bundle.
info = plistlib.loads((app / 'Contents/Info.plist').read_bytes())
assert info.get('CFBundleIconFile') == 'AppIcon.icns', 'Missing app icon metadata'
icon = (resources / info['CFBundleIconFile']).read_bytes()
assert icon[:4] == b'icns' and struct.unpack('>I', icon[4:8])[0] == len(icon)
chunks = set()
offset = 8
while offset < len(icon):
    kind, length = struct.unpack('>4sI', icon[offset:offset + 8])
    assert length >= 8 and offset + length <= len(icon), 'Invalid ICNS chunk'
    chunks.add(kind)
    offset += length
assert {b'ic07', b'ic08', b'ic09', b'ic10', b'ic11', b'ic12', b'ic13', b'ic14'} <= chunks, chunks
assert chunks & {b'ic04', b'icp4'} and chunks & {b'ic05', b'icp5'}, chunks
assert icon == (Path(__file__).resolve().parent.parent / 'Resources/AppIcon.icns').read_bytes()
print('PASS: app icon metadata, ICNS resolutions, bundled resource identity')
def run(*args, **kwargs):
    return subprocess.check_output(args, text=True, stderr=subprocess.STDOUT, **kwargs)
def macho(path):
    with path.open('rb') as f:
        return f.read(4).hex() in {'feedface','cefaedfe','feedfacf','cffaedfe','cafebabe','bebafeca','cafebabf','bfbafeca'}
files = [p for p in app.rglob('*') if p.is_file() and macho(p)]
for p in files:
    architectures = run('/usr/bin/lipo', '-archs', str(p)).split()
    assert architectures == ['arm64'], (p, architectures)
    print('Mach-O:', p.relative_to(app), architectures)
    libs = run('/usr/bin/otool', '-L', str(p))
    commands = run('/usr/bin/otool', '-l', str(p))
    ids = run('/usr/bin/otool', '-D', str(p)).splitlines()[1:]
    ids = {s.strip() for s in ids if s.strip() and not s.endswith(':')}
    rpaths = re.findall(r'cmd LC_RPATH\n.*?\n\s*path (.*?) \(offset', commands)
    for rp in rpaths:
        assert rp.startswith(('@loader_path', '@executable_path')), (p, 'external rpath', rp)
    for line in libs.splitlines():
        if not line.startswith('\t'): continue
        dep = line.strip().split(' (')[0]
        assert not dep.startswith(('/opt/', '/usr/local/', '/Users/')), (p, dep)
        if dep in ids or dep.startswith(('/usr/lib/', '/System/Library/')): continue
        def expand(value):
            return Path(value.replace('@loader_path', str(p.parent)).replace('@executable_path', str(p.parent)))
        if dep.startswith('@rpath/'):
            candidates = [expand(rp) / dep[len('@rpath/'):] for rp in rpaths]
            # .NET's diagnostic library inherits the host's same-directory rpath.
            if p.parent == resources / 'pwsh': candidates.append(p.parent / dep[len('@rpath/'):])
        else: candidates = [expand(dep)] if dep.startswith(('@loader_path/', '@executable_path/')) else []
        assert any(c.is_file() and c.resolve().is_relative_to(app) for c in candidates), (p, 'unresolved', dep)
    print('Mach-O:', p.relative_to(app), run('/usr/bin/lipo', '-archs', str(p)).strip(), 'rpaths=', rpaths)
assert platform.machine() == 'arm64'
architecture = 'macOS_arm64'
env = {'PATH': '/usr/bin:/bin:/usr/sbin:/sbin', 'HOME': str(Path.home()), 'LANG': 'en_US.UTF-8', 'DYLD_PRINT_LIBRARIES': '1'}
with tempfile.TemporaryDirectory(prefix='ipa-runtime-') as temp:
    env['HOME'] = temp
    env['DOTNET_CLI_HOME'] = temp
    env['TMPDIR'] = temp
    for name in ['idevice_id', 'ideviceinfo', 'ideviceinstaller', 'ipatool-cpp-' + architecture.replace('_', '-')]:
        cli = resources / 'MainApp' / architecture / name
        assert os.access(cli, os.X_OK), cli
        result = subprocess.run([str(cli), '--help'], env=env, cwd=temp, timeout=20, text=True, capture_output=True)
        out = result.stdout + result.stderr
        assert result.returncode in ([0, 1] if name.startswith('ipatool') else [0]), (name, result.returncode, out)
        assert 'usage' in out.lower(), (name, out)
        loaded = [line for line in out.splitlines() if line.startswith('dyld[')]
        assert not any('/opt/homebrew/' in s or '/usr/local/' in s for s in loaded), loaded
        if name != 'ipatool-cpp-' + architecture.replace('_', '-'):
            assert any(str(resources / 'MainApp' / architecture) in line and '.dylib' in line for line in loaded), 'No dyld evidence'
        print('PASS controlled PATH + dyld:', name)
        for line in loaded: print(line)
    ps = resources / 'pwsh/pwsh'
    out = run(str(ps), '-NoLogo', '-NoProfile', '-Command', "$PSVersionTable.PSVersion.ToString(); $x = '{\"apps\":[{\"name\":\"Тест\"}]}' | ConvertFrom-Json; if ($x.apps[0].name -ne 'Тест') { throw 'JSON' }; $rsa = [System.Security.Cryptography.RSA]::Create(2048); $null = $rsa.ExportRSAPublicKey(); $rsa.Dispose(); [System.Globalization.CultureInfo]::GetCultureInfo('ru-RU').Name", env=env, cwd=temp, timeout=30)
    assert '7.5.4' in out
    assert not any('/opt/homebrew/' in s or '/usr/local/' in s for s in out.splitlines() if s.startswith('dyld['))
    for line in out.splitlines():
        if line.startswith('dyld['): print(line)
    print('PASS controlled PATH + dyld: PowerShell 7.5.4, Unicode JSON, RSA, globalization')
print(run('/usr/bin/codesign', '--verify', '--deep', '--strict', '--verbose=2', str(app)).strip())
print('PASS: bundle runtime closure, executable permissions, architectures, safe CLI launches, signature')
