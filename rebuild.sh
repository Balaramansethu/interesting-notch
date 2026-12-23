#!/bin/bash
# Builds Interesting Notch and installs it to /Applications.
set -euo pipefail
cd "$(dirname "$0")"
xcodebuild -project InterestingNotch.xcodeproj -scheme InterestingNotch -configuration Release -derivedDataPath build \
  CODE_SIGN_IDENTITY="-" CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM="" PROVISIONING_PROFILE_SPECIFIER="" build | grep -E " error:|\*\* BUILD"
APP="build/Build/Products/Release/Interesting Notch.app"
# Optional lock/unlock sounds: put lock.<mp3|m4a|wav|aiff> and unlock.<...> in ./sounds or ../sounds (not kept in git).
for dir in sounds ../sounds; do
  [ -d "$dir" ] && find "$dir" -type f \( -name "lock.*" -o -name "unlock.*" \) -exec cp {} "$APP/Contents/Resources/" \;
done
# The bundled MediaRemoteAdapter is pre-signed by its own team; everything must share one local signature.
codesign --force --deep --sign - --preserve-metadata=entitlements "$APP"
codesign --verify --deep --strict "$APP"
osascript -e 'quit app "Interesting Notch"' || true; sleep 2; pkill -x "Interesting Notch" || true
rm -rf "/Applications/Interesting Notch.app"
ditto "$APP" "/Applications/Interesting Notch.app"
open "/Applications/Interesting Notch.app"
