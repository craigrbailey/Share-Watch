#!/usr/bin/env bash
set -euo pipefail

APP_NAME="ShareWatch"
VERSION="1.0.0"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DERIVED_DATA="$ROOT_DIR/build/ReleaseDerivedData"
BUILT_APP="$DERIVED_DATA/Build/Products/Release/$APP_NAME.app"
DIST_DIR="$ROOT_DIR/dist"
DMG_PATH="$DIST_DIR/$APP_NAME-$VERSION-macOS-universal.dmg"
CHECKSUM_PATH="$DMG_PATH.sha256"
STAGING_DIR="$(mktemp -d "${TMPDIR:-/tmp}/sharewatch-release.XXXXXX")"

cleanup() {
  /bin/rm -rf "$STAGING_DIR"
}
trap cleanup EXIT

xcodebuild \
  -project "$ROOT_DIR/ShareWatch.xcodeproj" \
  -scheme "$APP_NAME" \
  -configuration Release \
  -destination "generic/platform=macOS" \
  -derivedDataPath "$DERIVED_DATA" \
  ARCHS="arm64 x86_64" \
  ONLY_ACTIVE_ARCH=NO \
  build

/usr/bin/ditto "$BUILT_APP" "$STAGING_DIR/$APP_NAME.app"
/usr/bin/codesign \
  --force \
  --deep \
  --sign - \
  --options runtime \
  --timestamp=none \
  "$STAGING_DIR/$APP_NAME.app"

/bin/ln -s /Applications "$STAGING_DIR/Applications"
/usr/bin/ditto "$ROOT_DIR/RELEASE_NOTES.md" "$STAGING_DIR/Install ShareWatch.txt"

/bin/mkdir -p "$DIST_DIR"
/bin/rm -f "$DMG_PATH" "$CHECKSUM_PATH"
/usr/bin/hdiutil create \
  -volname "$APP_NAME $VERSION" \
  -srcfolder "$STAGING_DIR" \
  -ov \
  -format UDZO \
  "$DMG_PATH"

(
  cd "$DIST_DIR"
  /usr/bin/shasum -a 256 "$(basename "$DMG_PATH")" > "$(basename "$CHECKSUM_PATH")"
)

/usr/bin/codesign --verify --deep --strict --verbose=2 "$STAGING_DIR/$APP_NAME.app"
/usr/bin/lipo -info "$STAGING_DIR/$APP_NAME.app/Contents/MacOS/$APP_NAME"
/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" \
  "$STAGING_DIR/$APP_NAME.app/Contents/Info.plist"

echo "Created $DMG_PATH"
echo "Created $CHECKSUM_PATH"
