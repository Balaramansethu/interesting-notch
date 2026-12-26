#!/bin/bash
# Builds the app and packages it as dist/Interesting-Notch.dmg for sharing.
# Unlike rebuild.sh, it never bundles the personal lock/unlock sounds and does not touch /Applications.
set -euo pipefail
cd "$(dirname "$0")/.."
xcodebuild -project InterestingNotch.xcodeproj -scheme InterestingNotch -configuration Release -derivedDataPath build \
  CODE_SIGN_IDENTITY="-" CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM="" PROVISIONING_PROFILE_SPECIFIER="" build | grep -E " error:|\*\* BUILD"
rm -rf dist && mkdir -p dist/stage
APP="dist/stage/Interesting Notch.app"
ditto "build/Build/Products/Release/Interesting Notch.app" "$APP"
rm -f "$APP"/Contents/Resources/lock.* "$APP"/Contents/Resources/unlock.*
# The build leaves this folder's full path (with the Mac user name) in each program's debug table; a shared copy must not carry it.
find "$APP" -path "*/MacOS/*" -type f -exec strip -S {} + 2>/dev/null
if grep -r -a -q "$HOME" "$APP"; then echo "error: the app still contains $HOME" >&2; exit 1; fi
# The bundled MediaRemoteAdapter is pre-signed by its own team; everything must share one local signature.
codesign --force --deep --sign - --preserve-metadata=entitlements "$APP"
codesign --verify --deep --strict "$APP"
ln -s /Applications dist/stage/Applications
hdiutil create -volname "Interesting Notch" -srcfolder dist/stage -ov -format UDZO dist/Interesting-Notch.dmg >/dev/null 2>&1
rm -rf dist/stage
echo "made dist/Interesting-Notch.dmg ($(du -h dist/Interesting-Notch.dmg | cut -f1))"
