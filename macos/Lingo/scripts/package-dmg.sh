#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REPO="$(cd "$ROOT/../.." && pwd)"
BUILD="$ROOT/build"
APP="$BUILD/Build/Products/Release/Lingo.app"
STAGE="$BUILD/dmg-root"
DMG_DIR="$REPO/release"
DMG="$DMG_DIR/Lingo-Mac-1.1.1.dmg"
IDENTITY="Apple Development: zxckidakoev@icloud.com (9KW4KL9556)"
TEAM="4X82F68BG9"

LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

cd "$ROOT"
mkdir -p "$BUILD"
# Keep Xcode products out of Spotlight / Raycast — only /Applications/Lingo.app should show.
touch "$BUILD/.metadata_never_index"
xcodegen generate
xcodebuild \
  -project Lingo.xcodeproj \
  -scheme Lingo \
  -configuration Release \
  -derivedDataPath "$BUILD" \
  -destination 'platform=macOS' \
  DEVELOPMENT_TEAM="$TEAM" \
  CODE_SIGN_STYLE=Automatic \
  CODE_SIGN_IDENTITY="Apple Development" \
  build

# Keep a STABLE Apple Development signature so Automation/TCC grants stick.
# Do NOT ad-hoc re-sign (that resets permissions every build).
codesign --force --deep --options runtime \
  --sign "$IDENTITY" \
  --entitlements "$ROOT/Lingo/Lingo.entitlements" \
  "$APP"
codesign --verify --verbose=2 "$APP"
xattr -cr "$APP" || true

# Install to /Applications so TCC remembers this bundle path + team.
rm -rf /Applications/Lingo.app
cp -R "$APP" /Applications/Lingo.app
codesign --verify --verbose=2 /Applications/Lingo.app
echo "Installed: /Applications/Lingo.app"
codesign -dv --verbose=2 /Applications/Lingo.app 2>&1 | rg "Authority|TeamIdentifier|Identifier|flags" || true
"$LSREGISTER" -u "$APP" >/dev/null 2>&1 || true
"$LSREGISTER" -f /Applications/Lingo.app >/dev/null 2>&1 || true

rm -rf "$STAGE"
mkdir -p "$STAGE" "$DMG_DIR"
cp -R "$APP" "$STAGE/Lingo.app"
ln -sf /Applications "$STAGE/Applications"

rm -f "$DMG"
hdiutil create \
  -volname "Lingo" \
  -srcfolder "$STAGE" \
  -ov \
  -format UDZO \
  "$DMG"

rm -rf "$STAGE"
"$LSREGISTER" -u "$APP" >/dev/null 2>&1 || true

echo "DMG ready: $DMG"
echo "Launch only: /Applications/Lingo.app"
ls -lh "$DMG"
