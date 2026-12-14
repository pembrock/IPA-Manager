# Bundled component notices and source provenance

The arm64 ipatool-cpp 1.3.8 is an unchanged copy from IPA Downloader 4.6.5.
https://github.com/kda2495/IPA_Downloader/releases/tag/4.6.5
For the original CLI see UPSTREAM.lock.json. For the arm64 device tools see
DEVICE-01-sources.json (source URLs, commits or tags and hashes) and
DEVICE-02-runtime.json (build hashes). The source recipe in Tools/device-tools
patches Mbed TLS 3.6.7 and libimobiledevice for USB lockdown with a paired key.
IPA Downloader MIT notice is included as ../LICENSE.

Device commands run as separate processes. Included for arm64:
- idevice_id, ideviceinfo: libimobiledevice tools, GPL-2.0-or-later.
- ideviceinstaller: reports 1.2.0, GPL-2.0-or-later.
- libimobiledevice-1.0.6.dylib: reports 1.4.0-9-gfa0f791; library LGPL-2.1-or-later.
- libplist-2.0.12.dylib: embedded version 2.8.0; LGPL-2.1-or-later.

The runtime also includes shared libusbmuxd, libimobiledevice-glue, Mbed TLS
and libzip. See the accompanying DEVICE-01 license files and source kit notes.
Upstream sources (retain all original copyright headers):
https://github.com/libimobiledevice/libimobiledevice/tree/fa0f791
https://github.com/libimobiledevice/ideviceinstaller/tree/1.2.0
https://github.com/libimobiledevice/libplist/tree/2.8.0
https://github.com/libimobiledevice/libusbmuxd
https://github.com/libimobiledevice/libimobiledevice-glue
https://github.com/Mbed-TLS/mbedtls/tree/mbedtls-3.6.7
https://github.com/nih-at/libzip

License download URLs and SHA-256 values are recorded in manifest.json.
PowerShell 7.5.4 (osx-arm64) is bundled from Microsoft's official release:
https://github.com/PowerShell/PowerShell/releases/tag/v7.5.4
Its LICENSE.txt and ThirdPartyNotices.txt are preserved in ../pwsh/.
The copied libpsl-native.dylib LC_ID_DYLIB is normalized to
@loader_path/libpsl-native.dylib and that copy is ad-hoc signed. Universal Sparkle and PowerShell components are thinned to arm64 and signed locally.

Sparkle 2.10.1: https://github.com/sparkle-project/Sparkle/releases/tag/2.10.1
Official framework archive SHA-256: 1a856d2a9edb8e628de88121d7be04cf0e2167f8641650b78fca00b14244cf27
License and bundled third-party notices: Sparkle.txt.

## ipatool-cpp 1.3.8

Binary redistribution is unconfirmed. The IPA Downloader MIT notice alone
does not establish the terms for this separate executable. Before distributing
a bundle, verify the CLI license and redistribution permission for the exact
arm64 build, identify the matching source revision and build instructions,
and inventory linked and embedded components, versions, licenses and notices.
Resolve applicable source and relinking obligations, including any required
object files or source offers. The device-tools recipe covers USB tools only.
This source repository includes no ipatool-cpp executable.
