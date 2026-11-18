#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
if [[ ! -d Vendor/Sparkle/Sparkle.framework ]]; then
  print -u2 "Missing Sparkle. Run Tools/prepare-sparkle.sh first."
  exit 1
fi
if [[ ! -x Runtime/pwsh/pwsh ]]; then
  print -u2 'Missing local PowerShell runtime. Run Tools/prepare-runtime.sh first.'
  exit 1
fi
xcodebuild -project 'IPA Manager.xcodeproj' -scheme 'IPA Manager' -configuration Release -derivedDataPath .DerivedData build
mkdir -p build
# Replace the generated product, rather than merge obsolete runtime resources.
python3 - <<'PYTHON'
from pathlib import Path
import shutil
product = Path('build/IPA Manager.app')
if product.exists(): shutil.rmtree(product)
PYTHON
ditto '.DerivedData/Build/Products/Release/IPA Manager.app' 'build/IPA Manager.app'
python3 Tools/check-bundle.py 'build/IPA Manager.app'
print "Built and verified: $PWD/build/IPA Manager.app"
