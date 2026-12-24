#!/bin/bash
# Builds the app and packs it into build/Glup.dmg, to drag into Applications. Needs uv, which fetches dmgbuild.
set -euo pipefail
cd "$(dirname "$0")/.."

scripts/build-app.sh

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
# dmgbuild joins both sizes into one image for normal and Retina displays.
sips -s format png Resources/dmg-background.svg --out "$STAGE/background@2x.png" > /dev/null
sips -z 440 660 "$STAGE/background@2x.png" --out "$STAGE/background.png" > /dev/null

rm -f build/Glup.dmg
uvx dmgbuild@2.0.0 -s scripts/dmg-settings.py -D background="$STAGE/background.png" Glup build/Glup.dmg
hdiutil verify -quiet build/Glup.dmg
echo "build/Glup.dmg"
