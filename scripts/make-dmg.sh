#!/bin/bash
# Builds the app and packs it into build/Glup.dmg, to drag into Applications. Needs uv, which fetches dmgbuild.
set -euo pipefail
cd "$(dirname "$0")/.."

scripts/build-app.sh

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
# One image with both sizes, for normal and Retina displays. Uncompressed, because the DMG compresses it far better.
sips -s format png Resources/dmg-background.svg --out "$STAGE/background@2x.png" > /dev/null
sips -z 440 660 "$STAGE/background@2x.png" --out "$STAGE/background.png" > /dev/null
tiffutil -cathidpicheck "$STAGE/background.png" "$STAGE/background@2x.png" -out "$STAGE/lzw.tiff" 2> /dev/null
tiffutil -none "$STAGE/lzw.tiff" -out "$STAGE/background.tiff" 2> /dev/null

rm -f build/Glup.dmg
uvx dmgbuild@2.0.0 -s scripts/dmg-settings.py -D background="$STAGE/background.tiff" Glup build/Glup.dmg
hdiutil verify -quiet build/Glup.dmg
echo "build/Glup.dmg"
