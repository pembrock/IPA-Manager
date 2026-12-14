"""Offline only: help text and immutable release payload. No account/device commands."""
import hashlib,json,subprocess
from pathlib import Path
lock=json.loads(Path('UPSTREAM.lock.json').read_text())['downloader']
assert lock['release']=='4.6.5'
assert hashlib.sha256(Path('Vendor/IPA_Downloader.ps1').read_bytes()).hexdigest()==lock['script_sha256']
for name, expected in lock['payload_sha256'].items():
    assert hashlib.sha256(Path(name).read_bytes()).hexdigest()==expected,name
base=Path('Resources/MainApp/macOS_arm64')
for name in ['ipatool-cpp-macOS-arm64','idevice_id','ideviceinfo','ideviceinstaller']:
    result=subprocess.run([str(base/name),'--help'],capture_output=True,timeout=10)
    text=(result.stdout+result.stderr).decode(errors='replace')
    assert result.returncode in [0,1], (name,result.returncode)
    assert 'Usage' in text or 'usage' in text,name
    if name.startswith('ipatool'):
        for token in ['auth login','--auth-code','--all','--external-version-id','--purchase','get-version-metadata']:
            assert token in text,token
    if name=='ideviceinstaller':
        assert 'install PATH' in text and 'upgrade PATH' in text
strings=subprocess.check_output(['/usr/bin/strings',str(base/'ipatool-cpp-macOS-arm64')]).decode(errors='replace')
for prompt in ['Enter email:','Enter password:','Enter 2FA code:']:
    assert prompt in strings,prompt
print('PASS: 4.6.5 script hash, offline arm64 help, installer argv, original auth prompt literals')
