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
# Symbols are most of the binary; the dSYM keeps them to read crash reports.
rm -rf build/Wormhole.dSYM
dsymutil "$BIN"/Wormhole -o build/Wormhole.dSYM
strip -rSTx "$APP/Contents/MacOS/Wormhole"
cp Resources/Info.plist "$APP/Contents/"
# Assets.car for current systems, AppIcon.icns for older ones. actool only takes absolute paths, and reports errors
# without failing.
xcrun actool "$PWD/Resources/AppIcon.icon" --compile "$PWD/$APP/Contents/Resources" --app-icon AppIcon \
    --platform macosx --minimum-deployment-target 15.0 --optimization space --output-partial-info-plist /dev/null --errors > build/actool.log
[ -f "$APP/Contents/Resources/Assets.car" ] || { cat build/actool.log; exit 1; }
cp Resources/THIRD-PARTY-NOTICES.txt "$APP/Contents/Resources/"
cp -R Resources/es.lproj "$APP/Contents/Resources/"
for b in "$BIN"/*.bundle; do
    [ -e "$b" ] && cp -R "$b" "$APP/Contents/Resources/"
done

codesign --force --sign - --entitlements Resources/Wormhole.entitlements --options runtime "$APP"
