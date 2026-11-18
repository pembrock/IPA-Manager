#!/bin/bash
# Build a Finder drag-to-Applications installer from the verified Release product.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/build/IPA Manager.app"
DIST="${IPA_DMG_OUTPUT_DIR:-$ROOT/dist}"
fail() { echo "DMG: $*" >&2; exit 1; }
[[ -d "$APP" ]] || fail 'Release app missing. Run Tools/build-app.sh first.'
VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail 'Invalid bundle version.'
OUT="$DIST/IPA-Manager-$VERSION-macOS.dmg"
[[ ! -e "$OUT" ]] || fail "Output already exists: $OUT (move it aside before rebuilding)."
[[ -f "$ROOT/Artwork/DMG/background.png" ]] || fail 'DMG background missing.'
python3 "$ROOT/Tools/verify-dmg.py" --compare "$APP" "$ROOT/.DerivedData/Build/Products/Release/IPA Manager.app"
python3 "$ROOT/Tools/check-bundle.py" "$APP"
mkdir -p "$DIST"
WORK=$(mktemp -d "${TMPDIR:-/tmp}/ipa-manager-dmg.XXXXXX")
MOUNT="$WORK/mounted"
ATTACHED=0
cleanup() {
  if [[ "$ATTACHED" == 1 ]]; then
    hdiutil detach "$MOUNT" -quiet || { echo "DMG: temporary volume still mounted at $MOUNT; leaving $WORK intact" >&2; return; }
  fi
  # WORK is created by this process; no user-specified cleanup paths.
  [[ -n "$WORK" && -d "$WORK" ]] && /bin/rm -rf "$WORK"
}
trap cleanup EXIT
trap 'echo "DMG: failed at line $LINENO" >&2' ERR
mkdir -p "$WORK/stage/.background" "$MOUNT"
ditto "$APP" "$WORK/stage/IPA Manager.app"
ln -s /Applications "$WORK/stage/Applications"
cp "$ROOT/Artwork/DMG/background.png" "$WORK/stage/.background/background.png"
hdiutil create -quiet -fs HFS+ -volname 'IPA Manager' -srcfolder "$WORK/stage" -format UDRW "$WORK/layout.dmg"
hdiutil attach -quiet -nobrowse -noautoopen -mountpoint "$MOUNT" "$WORK/layout.dmg"
ATTACHED=1
# Finder writes native .DS_Store layout metadata. No credentials or signing actions.
osascript - "$MOUNT" <<'APPLESCRIPT'
on run argv
 set mountPath to item 1 of argv
 tell application "Finder"
  set installerFolder to POSIX file mountPath as alias
  -- Create a concrete window: Finder may resolve a mounted disk's lazy
  -- container window without opening an actual window on recent macOS.
  set w to make new Finder window
  set target of w to installerFolder
  set current view of w to icon view
  set toolbar visible of w to false
  set statusbar visible of w to false
  set bounds of w to {200, 160, 920, 600}
  set opts to icon view options of w
  set arrangement of opts to not arranged
  set icon size of opts to 112
  set text size of opts to 14
  set background picture of opts to POSIX file (mountPath & "/.background/background.png")
  -- Let Finder finish loading the target before setting manual positions.
  delay 2
  set position of item "IPA Manager.app" of installerFolder to {180, 220}
  set position of item "Applications" of installerFolder to {540, 220}
  update installerFolder without registering applications
  delay 2
  if position of item "IPA Manager.app" of installerFolder is not {180, 220} then error "Finder did not preserve app position"
  if position of item "Applications" of installerFolder is not {540, 220} then error "Finder did not preserve Applications position"
  close w
  delay 2 -- Finder persists .DS_Store asynchronously after window close.
 end tell
end run
APPLESCRIPT
sync
python3 "$ROOT/Tools/finalize-dmg-layout.py" "$MOUNT"
sync
[[ -f "$MOUNT/.DS_Store" ]] || fail 'Finder did not save installer layout.'
[[ "$(readlink "$MOUNT/Applications")" == /Applications ]] || fail 'Invalid Applications link.'
codesign --verify --deep --strict "$MOUNT/IPA Manager.app"
hdiutil detach -quiet "$MOUNT"
ATTACHED=0
hdiutil convert -quiet "$WORK/layout.dmg" -format UDZO -imagekey zlib-level=9 -o "$WORK/final.dmg"
hdiutil verify "$WORK/final.dmg"
hdiutil attach -quiet -readonly -nobrowse -noautoopen -mountpoint "$MOUNT" "$WORK/final.dmg"
ATTACHED=1
python3 "$ROOT/Tools/verify-dmg.py" "$APP" "$MOUNT"
hdiutil detach -quiet "$MOUNT"
ATTACHED=0
# Publish only a fully verified image; refuse to clobber an existing output.
(set -o noclobber; cat "$WORK/final.dmg" > "$OUT")
shasum -a 256 "$OUT"
echo "Built and verified: $OUT"
# Future Developer ID signing belongs before staging; notarization/stapling can
# follow image creation. Neither is performed or bypassed by this script.
