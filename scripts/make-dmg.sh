#!/bin/bash
# Builds the app and packs it into build/Wormhole.dmg, to drag into Applications.
set -euo pipefail
cd "$(dirname "$0")/.."

scripts/build-app.sh

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
cp -R build/Wormhole.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -quiet -ov -volname Wormhole -srcfolder "$STAGE" -format UDZO build/Wormhole.dmg
hdiutil verify -quiet build/Wormhole.dmg
echo "build/Wormhole.dmg"
