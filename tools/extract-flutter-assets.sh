#!/usr/bin/env bash
set -Eeuo pipefail

SOURCE="${1:-input/Gartic Phone.apks.zip}"
DEST="${2:-local-lan/demo_flutter/assets/original}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

if [[ ! -s "$SOURCE" ]]; then
  echo "ERROR: original APKS archive not found: $SOURCE" >&2
  exit 2
fi

unzip -p "$SOURCE" base.apk > "$TMP/base.apk"
test -s "$TMP/base.apk"
if ! unzip -Z1 "$TMP/base.apk" | grep -q '^assets/flutter_assets/assets/'; then
  echo "ERROR: Flutter asset bundle was not found inside base.apk" >&2
  exit 3
fi

mkdir -p "$TMP/extracted" "$DEST"
unzip -q "$TMP/base.apk" 'assets/flutter_assets/assets/*' -d "$TMP/extracted"
cp -R "$TMP/extracted/assets/flutter_assets/assets/." "$DEST/"
echo "Recovered original Flutter visual/audio assets into $DEST"
find "$DEST" -type f | wc -l
