#!/bin/bash
# Builds a Release app, zips it for a GitHub release, and writes the Homebrew cask for it.
#
# Usage: scripts/release.sh
# Output:
#   dist/MildlyInterestingNotch-<version>.zip     upload this to the GitHub release v<version>
#   packaging/homebrew-tap/Casks/*.rb             copy this into the homebrew-tap repo
set -euo pipefail
cd "$(dirname "$0")/.."

REPO="Anshrk/Mildly-Interesting-Notch"
APP_NAME="Mildly Interesting Notch"
CASK="mildly-interesting-notch"

BUILD_DIR="$(pwd)/build"
xcodebuild -scheme boringNotch -configuration Release -destination 'platform=macOS' \
    -derivedDataPath "$BUILD_DIR" clean build | tail -3

APP="$BUILD_DIR/Build/Products/Release/$APP_NAME.app"
[ -d "$APP" ] || { echo "App not found at: $APP" >&2; exit 1; }

codesign --verify --deep --strict "$APP"
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")

mkdir -p dist
ZIP="dist/MildlyInterestingNotch-$VERSION.zip"
rm -f "$ZIP"
# ditto keeps the code signature intact, unlike a plain zip.
ditto -c -k --keepParent "$APP" "$ZIP"
SHA=$(shasum -a 256 "$ZIP" | awk '{print $1}')

mkdir -p packaging/homebrew-tap/Casks
cat > "packaging/homebrew-tap/Casks/$CASK.rb" <<CASKFILE
cask "$CASK" do
  version "$VERSION"
  sha256 "$SHA"

  url "https://github.com/$REPO/releases/download/v#{version}/MildlyInterestingNotch-#{version}.zip"
  name "$APP_NAME"
  desc "Notch utilities: notes, window snapping, volume mixer and more"
  homepage "https://github.com/$REPO"

  depends_on macos: :sonoma

  app "$APP_NAME.app"

  # The app is signed with a free Apple Development certificate and is not notarized,
  # so macOS would block it on first launch. Clear the quarantine flag after install.
  postflight_steps do
    run "/usr/bin/xattr",
        args:           ["-dr", "com.apple.quarantine", "{{appdir}}/$APP_NAME.app"],
        writable_paths: ["{{appdir}}/$APP_NAME.app"]
  end

  zap trash: [
    "~/Library/Application Support/boringNotch",
    "~/Library/Containers/mildlyinteresting.notch",
    "~/Library/Containers/mildlyinteresting.notch.BoringNotchXPCHelper",
    "~/Library/Preferences/mildlyinteresting.notch.plist",
  ]
end
CASKFILE

echo
echo "Version: $VERSION"
echo "Zip:     $ZIP"
echo "SHA-256: $SHA"
echo "Cask:    packaging/homebrew-tap/Casks/$CASK.rb"
