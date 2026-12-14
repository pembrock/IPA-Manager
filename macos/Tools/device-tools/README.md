# Device tools source kit

Requires Apple Xcode and macOS SDK 27 or newer, Python 3, GNU Autoconf,
Automake, GNU Libtool (glibtoolize), pkg-config and CMake on the builder.
The exact tested versions are recorded in toolchain.txt by build.py.
Install missing development tools with Homebrew if desired. Verify that
the listed commands resolve before building. The build uses SDK-provided
system libraries, including zlib and curl.

    python3 build.py /absolute/new/output --arch arm64 --cache archives

Use --arch x86_64 to build Intel tools in a separate directory. The macOS app packaging stages only the arm64 build. Omit --cache outside this archive
to fetch the pinned upstream archives directly over HTTPS. Review the runtime
directory and toolchain.txt. Builds pin source bytes and use an isolated
dependency prefix. Byte-identical Mach-O output across different Xcode/macOS
versions is not promised.

Each original archive contains its own source, copyright notices and license
texts. The recipe verifies and applies the two source patches in patches/
before compiling. They scope empty-issuer compatibility and pairing key
verification to USB lockdown (usbmuxd, port 62078). The recipe disables unused
features, builds shared libraries and rewrites Mach-O load paths to
@loader_path in the packaged copies. Mbed TLS is used under its GPL-2.0-or-later
option for this distribution. libzip uses the system zlib and CommonCrypto.

To use a modified LGPL library, rebuild the corresponding archive with the
same ABI and compile/link options, rebuild the runtime, and replace the
library of the matching name and architecture inside a copy of the app.
Use install_name_tool as in build.py to keep loader paths local and sign
the modified code and copied app ad hoc, inside out. This project uses
ad hoc signing without hardened library validation. A locally modified
bundle is separate from official Sparkle-signed update archives. Keep
the source kit together with the corresponding distributed runtime.

For TLS validation, build the read-only lockdown probe against the
candidate build (replace BUILD with the actual directory):

    mkdir -p probe
    cp BUILD/runtime/*.dylib probe/
    xcrun clang -I BUILD/prefix/include lockdown-probe.c \
      probe/libimobiledevice-1.0.6.dylib probe/libusbmuxd-2.0.7.dylib \
      probe/libplist-2.0.12.dylib -o probe/lockdown-probe
    python3 check-lockdown-tls.py probe/lockdown-probe

The synthetic test uses a temporary socket and test-only certificates.
A direct probe invocation reads the active USB pairing and the two
lockdown properties without printing their values or invoking Pair.
