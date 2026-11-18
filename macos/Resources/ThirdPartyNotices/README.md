# Bundled component notices and source provenance

IPA Downloader binaries are unchanged copies from the official 4.4.3 archive:
https://github.com/kda2495/IPA_Downloader/releases/tag/4.4.3
Exact archive and binary SHA-256 values: UPSTREAM.lock.json in the IPA Manager source tree.
IPA Downloader MIT notice is included as ../LICENSE.

Device commands run as separate processes. Included for arm64 and x86_64:
- idevice_id, ideviceinfo: libimobiledevice tools, GPL-2.0-or-later.
- ideviceinstaller: reports 1.2.0, GPL-2.0-or-later.
- libimobiledevice-1.0.6.dylib: reports 1.4.0-9-gfa0f791; library LGPL-2.1-or-later.
- libplist-2.0.12.dylib: embedded version 2.8.0; LGPL-2.1-or-later.

Static symbols/version strings in the device payload additionally identify
libusbmuxd, libimobiledevice-glue, Mbed TLS 3.6.7, and libzip. Their notices are
included here; no additional copies of these libraries are needed at runtime.
Mbed TLS includes its dual Apache-2.0 OR GPL-2.0-or-later terms.

Upstream sources (retain all original copyright headers):
https://github.com/libimobiledevice/libimobiledevice/tree/fa0f791
https://github.com/libimobiledevice/ideviceinstaller/tree/1.2.0
https://github.com/libimobiledevice/libplist/tree/2.8.0
https://github.com/libimobiledevice/libusbmuxd
https://github.com/libimobiledevice/libimobiledevice-glue
https://github.com/Mbed-TLS/mbedtls/tree/mbedtls-3.6.7
https://github.com/nih-at/libzip

License download URLs and SHA-256 values are recorded in manifest.json.
These notices do not assert that release tags alone reproduce the supplied
binaries. The IPA Downloader binary archive does not include a complete matching
device-tool build recipe or all static component revisions/relinkable objects.
Before public redistribution, obtain the exact corresponding source/build inputs
and meet the included GPL/LGPL source/relinking terms. Do not treat this notice
as an offer of source that the distributor does not possess.

PowerShell 7.5.4 (osx-arm64) is bundled from Microsoft's official release:
https://github.com/PowerShell/PowerShell/releases/tag/v7.5.4
Its LICENSE.txt and ThirdPartyNotices.txt are preserved in ../pwsh/.
Only the copied libpsl-native.dylib LC_ID_DYLIB is normalized to
@loader_path/libpsl-native.dylib and that copy is ad-hoc signed. The original
runtime archive and upstream device binaries are not edited.

Sparkle 2.10.1: https://github.com/sparkle-project/Sparkle/releases/tag/2.10.1
Official framework archive SHA-256: 1a856d2a9edb8e628de88121d7be04cf0e2167f8641650b78fca00b14244cf27
License and bundled third-party notices: Sparkle.txt.
