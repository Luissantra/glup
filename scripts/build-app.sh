#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

# SwiftUI macros (@State, #Preview) used by dependencies only exist in full Xcode, not in the CLT.
if [ -z "${DEVELOPER_DIR:-}" ] && [ -d /Applications/Xcode.app ]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

swift build -c release
BIN=$(swift build -c release --show-bin-path)

APP=build/Wormhole.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN"/Wormhole "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/"
[ -f Resources/AppIcon.icns ] && cp Resources/AppIcon.icns "$APP/Contents/Resources/"
for b in "$BIN"/*.bundle; do
    [ -e "$b" ] && cp -R "$b" "$APP/Contents/Resources/"
done

codesign --force --sign - --entitlements Resources/Wormhole.entitlements --options runtime "$APP"
