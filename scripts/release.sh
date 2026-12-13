#!/bin/bash
# Builds a Release app and zips it for a GitHub release.
# Usage: scripts/release.sh
# Output: dist/MildlyInterestingNotch-<version>.zip and its SHA-256 (for the Homebrew cask).
set -euo pipefail
cd "$(dirname "$0")/.."

BUILD_DIR="$(pwd)/build"
xcodebuild -scheme boringNotch -configuration Release -destination 'platform=macOS' \
    -derivedDataPath "$BUILD_DIR" clean build | tail -3

APP="$BUILD_DIR/Build/Products/Release/Mildly Interesting Notch.app"
[ -d "$APP" ] || { echo "App not found at: $APP" >&2; exit 1; }

codesign --verify --deep --strict "$APP"
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")

mkdir -p dist
ZIP="dist/MildlyInterestingNotch-$VERSION.zip"
rm -f "$ZIP"
# ditto keeps the code signature intact, unlike a plain zip.
ditto -c -k --keepParent "$APP" "$ZIP"

echo
echo "Version: $VERSION"
echo "Zip:     $ZIP"
shasum -a 256 "$ZIP"
