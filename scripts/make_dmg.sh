#!/bin/bash
# Builds the app and packages it as dist/Interesting-Notch.dmg for sharing.
# Unlike rebuild.sh, it never bundles the personal lock/unlock sounds and does not touch /Applications.
set -euo pipefail
cd "$(dirname "$0")/.."
xcodebuild -project boringNotch.xcodeproj -scheme boringNotch -configuration Release -derivedDataPath build \
  CODE_SIGN_IDENTITY="-" CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM="" PROVISIONING_PROFILE_SPECIFIER="" build | grep -E " error:|\*\* BUILD"
rm -rf dist && mkdir -p dist/stage
ditto build/Build/Products/Release/boringNotch.app "dist/stage/Interesting Notch.app"
APP="dist/stage/Interesting Notch.app"
rm -f "$APP"/Contents/Resources/lock.* "$APP"/Contents/Resources/unlock.*
# The bundled MediaRemoteAdapter is pre-signed by the original team; everything must share one local signature.
codesign --force --deep --sign - --preserve-metadata=entitlements "$APP"
codesign --verify --deep --strict "$APP"
ln -s /Applications dist/stage/Applications
hdiutil create -volname "Interesting Notch" -srcfolder dist/stage -ov -format UDZO dist/Interesting-Notch.dmg >/dev/null
rm -rf dist/stage
echo "made dist/Interesting-Notch.dmg ($(du -h dist/Interesting-Notch.dmg | cut -f1))"
