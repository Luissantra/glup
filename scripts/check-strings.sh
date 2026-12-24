#!/bin/bash
# Fails when the localized strings in the code and the Spanish translation do not match.
set -euo pipefail
cd "$(dirname "$0")/.."

if [ -z "${DEVELOPER_DIR:-}" ] && [ -d /Applications/Xcode.app ]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

OUT="$PWD/build/strings"
# Data of deleted files would stay, and an incremental build does not write it again for unchanged ones.
rm -rf "$OUT"
mkdir -p "$OUT/data"
swift build --scratch-path "$OUT/build" -Xswiftc -emit-localized-strings \
    -Xswiftc -emit-localized-strings-path -Xswiftc "$OUT/data"

# Dependencies emit their own keys too: only ours count.
# Through files: a command that fails inside <( ) would leave two empty lists, which match.
jq -r --arg src "$PWD/Sources/" 'select(.source | startswith($src)) | .tables.Localizable[]?.key' "$OUT"/data/*.stringsdata |
    sort -u > "$OUT/code.txt"
plutil -convert json -o - Resources/es.lproj/Localizable.strings | jq -r 'keys[]' | sort -u > "$OUT/spanish.txt"
[ -s "$OUT/code.txt" ] || { echo "No localized strings found in Sources" >&2; exit 1; }
diff "$OUT/code.txt" "$OUT/spanish.txt"
