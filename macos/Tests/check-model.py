#!/usr/bin/env python3
"""Compile real AppModel with a strictly local fake backend and existing IPA fixture."""
import os
from pathlib import Path
import plistlib
import subprocess
import tempfile

here = Path(__file__).resolve().parent
root = here.parent
subprocess.run(['python3', str(root / 'Tests/fixtures.py')], check=True)
with tempfile.TemporaryDirectory(prefix='backend01-model-') as temp:
    home = Path(temp)
    app = home / 'Harness.app'
    executable = app / 'Contents/MacOS/Harness'
    resources = app / 'Contents/Resources'
    executable.parent.mkdir(parents=True)
    backend = resources / 'MainApp/macOS_arm64/ipatool-cpp-macOS-arm64'
    backend.parent.mkdir(parents=True)
    for name in ['AppsList.txt', 'Warning.txt']:
        (resources / name).write_text('')
    (app / 'Contents/Info.plist').write_bytes(plistlib.dumps({'CFBundleIdentifier': 'ru.pembrock.Backend01.ModelFixture', 'CFBundleExecutable': 'Harness', 'CFBundlePackageType': 'APPL'}))
    backend.write_text('''#!/bin/sh
set -eu
case "$1" in
  auth) test "$2" = info; echo "email=offline-fixture storefront=US success=true" ;;
  list-versions) printf '%s\\n' '{"externalVersionIdentifiers":["111",222,"111","invalid"]}' ;;
  download)
    shift
    target=''
    while [ "$#" -gt 0 ]; do
      if [ "$1" = '-o' ]; then shift; target="$1"; fi
      shift
    done
    test -n "$target"
    printf 'PROGRESS:51\\r51%% (428 MB/843 MB, 5.2 MB/s)\\r' >&2
    /bin/cp /tmp/ipa-manager-tests/valid.ipa "$target"
    printf 'PROGRESS:100\\n' >&2 ;;
  *) echo 'Fixture refuses this command' >&2; exit 97 ;;
esac
''')
    (home / '.ipatool').mkdir()
    backend.chmod(0o755)
    sources = ['AppModel.swift', 'Models.swift', 'ProcessService.swift', 'IPAInspector.swift', 'InstallationState.swift', 'LoginPrompts.swift']
    # Compile the real DownloadState verbatim without unrelated SwiftUI views
    # (which require the full application and its Page/UpdateService graph).
    shell = (root / 'Sources/ShellDesign.swift').read_text()
    start = shell.index('@MainActor final class DownloadState:')
    end = shell.index('\nstruct DownloadPanel:', start)
    state_source = home / 'DownloadState.swift'
    state_source.write_text('import SwiftUI\n' + shell[start:end])
    command = ['xcrun', 'swiftc', '-parse-as-library', '-module-cache-path', str(home / 'ModuleCache')]
    command += [str(root / 'Sources' / name) for name in sources]
    command += [str(state_source), str(root / 'Tests/BackendModelChecks.swift'), '-o', str(executable)]
    subprocess.run(command, check=True)
    env = dict(os.environ, HOME=temp, CFFIXED_USER_HOME=temp)
    subprocess.run([str(executable)], env=env, check=True, timeout=30)
