#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REPO="$(cd "$ROOT/../.." && pwd)"
BUILD="$ROOT/build"
APP="$BUILD/Build/Products/Release/Lingo.app"
STAGE="$BUILD/dmg-root"
DMG_DIR="$REPO/release"
DMG="$DMG_DIR/Lingo-Mac-1.0.dmg"

cd "$ROOT"
xcodegen generate
xcodebuild \
  -project Lingo.xcodeproj \
  -scheme Lingo \
  -configuration Release \
  -derivedDataPath "$BUILD" \
  -destination 'platform=macOS' \
  DEVELOPMENT_TEAM=4X82F68BG9 \
  CODE_SIGN_STYLE=Automatic \
  build

# Soften Gatekeeper for local testing if automatic signing didn't stick.
codesign --force --deep --sign - --timestamp=none "$APP" 2>/dev/null || true
xattr -cr "$APP" || true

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

echo "DMG ready: $DMG"
ls -lh "$DMG"
