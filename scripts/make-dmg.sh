#!/bin/bash
# Builds the app and packs it into build/Glup.dmg, to drag into Applications.
set -euo pipefail
cd "$(dirname "$0")/.."

scripts/build-app.sh

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
cp -R build/Glup.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -quiet -ov -volname Glup -srcfolder "$STAGE" -format ULMO build/Glup.dmg
hdiutil verify -quiet build/Glup.dmg
echo "build/Glup.dmg"
