#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="GoogleTaskWidget"
VERSION="1.0"
BUILD_DIR="$ROOT_DIR/build/DerivedData"
DIST_DIR="$ROOT_DIR/dist"
STAGING_DIR="$ROOT_DIR/build/dmg_staging"
DMG_PATH="$DIST_DIR/${APP_NAME}-${VERSION}.dmg"
APP_BUNDLE="$BUILD_DIR/Build/Products/Release/${APP_NAME}.app"

cd "$ROOT_DIR"

echo "==> Regenerating Xcode project..."
python3 Scripts/generate_xcodeproj.py

echo "==> Building Release app..."
xcodebuild \
  -project "${APP_NAME}.xcodeproj" \
  -scheme "${APP_NAME}" \
  -configuration Release \
  -derivedDataPath "$BUILD_DIR" \
  build

echo "==> Preparing DMG staging folder..."
rm -rf "$STAGING_DIR" "$DMG_PATH"
mkdir -p "$STAGING_DIR" "$DIST_DIR"
cp -R "$APP_BUNDLE" "$STAGING_DIR/"
ln -s /Applications "$STAGING_DIR/Applications"

echo "==> Creating DMG at $DMG_PATH..."
hdiutil create \
  -volname "Google Tasks Widget" \
  -srcfolder "$STAGING_DIR" \
  -ov \
  -format UDZO \
  "$DMG_PATH"

rm -rf "$STAGING_DIR"

echo "==> Done!"
ls -lh "$DMG_PATH"
