#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
python3 Tests/fixtures.py
xcrun swiftc -parse-as-library -module-cache-path .DerivedData/TestModuleCache Sources/Models.swift Sources/ProcessService.swift Sources/IPAInspector.swift Tests/LocalChecks.swift -o /tmp/ipa-manager-local-checks
/tmp/ipa-manager-local-checks
Runtime/pwsh/pwsh -NoLogo -NoProfile -File Tests/HistoryChecks.ps1
python3 - <<'PY'
import hashlib,json
from pathlib import Path
lock=json.load(open('UPSTREAM.lock.json'))
for name,expected in lock['downloader']['binaries'].items():
    assert hashlib.sha256(Path('Resources',name).read_bytes()).hexdigest()==expected,name
print('PASS: unchanged pinned macOS binaries')
PY

xcrun swiftc -parse-as-library -module-cache-path .DerivedData/TestModuleCache Sources/ProcessService.swift Sources/LoginPrompts.swift Tests/LoginChecks.swift -o /tmp/ipa-login-checks
/tmp/ipa-login-checks
python3 Tests/UpstreamSmoke.py

xcrun swiftc -parse-as-library -module-cache-path .DerivedData/TestModuleCache Sources/ProcessService.swift Sources/InstallationState.swift Tests/InstallationChecks.swift -o /tmp/ipa-installation-checks
/tmp/ipa-installation-checks

xcrun swiftc -parse-as-library -module-cache-path .DerivedData/TestModuleCache Sources/Models.swift Sources/IPAInspector.swift Sources/AppearanceSupport.swift Sources/AppInformation.swift Tests/SettingsChecks.swift -o /tmp/ipa-settings-checks
/tmp/ipa-settings-checks

xcrun swiftc -parse-as-library -module-cache-path .DerivedData/TestModuleCache Sources/EmptyStatePresentation.swift Tests/EmptyStateChecks.swift -o /tmp/ipa-empty-state-checks
/tmp/ipa-empty-state-checks
