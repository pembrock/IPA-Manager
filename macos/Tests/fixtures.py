import zipfile, plistlib
from pathlib import Path
p = Path('/tmp/ipa-manager-tests'); p.mkdir(exist_ok=True)
plist = plistlib.dumps({'CFBundleIdentifier':'test.unicode','CFBundleDisplayName':'Тест 🎵 العربية','CFBundleShortVersionString':'2.7','MinimumOSVersion':'15.0'})
with zipfile.ZipFile(p/'valid.ipa','w',zipfile.ZIP_DEFLATED) as z:
    z.writestr('Payload/Test.app/Info.plist',plist)
    link=zipfile.ZipInfo('Payload/Test.app/Frameworks/Example.framework/Versions/Current');link.create_system=3;link.external_attr=0o120777<<16;z.writestr(link,'A')
with zipfile.ZipFile(p/'bad.ipa','w') as z:
    link=zipfile.ZipInfo('Payload/Test.app/Info.plist');link.create_system=3;link.external_attr=0o120777<<16;z.writestr(link,'/etc/passwd')
