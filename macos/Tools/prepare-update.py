#!/usr/bin/env python3
"""Prepare signed GitHub Release assets locally. Never uploads or edits releases."""
import argparse, pathlib, plistlib, re, subprocess, xml.etree.ElementTree as ET
from urllib.parse import urlparse
p = argparse.ArgumentParser(description=__doc__)
p.add_argument('app', type=pathlib.Path)
p.add_argument('output', type=pathlib.Path, help='new directory, must not exist')
p.add_argument('--repository', required=True, help='owner/repository')
p.add_argument('--tag', required=True, help='new release tag')
p.add_argument('--previous-build', required=True, type=int)
a = p.parse_args()
assert re.fullmatch(r'[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+', a.repository)
assert re.fullmatch(r'[A-Za-z0-9_.-]+', a.tag)
root = pathlib.Path(__file__).resolve().parent.parent
tools = root / 'Vendor/Sparkle/bin'
info = plistlib.loads((a.app/'Contents/Info.plist').read_bytes())
build = info['CFBundleVersion']
assert build.isdigit() and int(build) > a.previous_build, 'Build number must increase'
assert urlparse(info.get('SUFeedURL', '')).scheme == 'https', 'Configure production HTTPS feed first'
key = subprocess.check_output([str(tools/'generate_keys'), '--account', 'ru.pembrock.IPAManager', '-p'], text=True).strip()
assert key == info['SUPublicEDKey'], 'Keychain public key does not match app'
subprocess.run(['codesign', '--verify', '--deep', '--strict', str(a.app)], check=True)
a.output.mkdir(parents=True, exist_ok=False)
archive = a.output / f'IPA-Manager-{build}.zip'
subprocess.run(['ditto', '-c', '-k', '--sequesterRsrc', '--keepParent', str(a.app), str(archive)], check=True)
subprocess.run([str(tools/'sign_update'), '--account', 'ru.pembrock.IPAManager', str(archive)], check=True)
prefix = f'https://github.com/{a.repository}/releases/download/{a.tag}/'
subprocess.run([str(tools/'generate_appcast'), '--account', 'ru.pembrock.IPAManager', '--download-url-prefix', prefix, '--maximum-deltas', '0', str(a.output)], check=True)
ns = '{http://www.andymatuschak.org/xml-namespaces/sparkle}'
feed = ET.parse(a.output/'appcast.xml')
for enc in feed.findall('.//enclosure'):
    assert enc.attrib.get(ns+'edSignature'), 'Missing Ed25519 signature'
    assert enc.attrib['url'].startswith(prefix), 'Unexpected archive URL'
print('Prepared only. Review appcast.xml and upload assets manually to the NEW release.')
