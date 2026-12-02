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

# .apks archives commonly store base.apk under an internal directory.
# Locate the APK by its Flutter asset bundle instead of assuming its path.
mapfile -t APK_ENTRIES < <(unzip -Z1 "$SOURCE" | grep -Ei '(^|/)[^/]+\.apk$' || true)
if [[ ${#APK_ENTRIES[@]} -eq 0 ]]; then
  echo "ERROR: no APK entries found inside $SOURCE" >&2
  unzip -Z1 "$SOURCE" | sed -n '1,80p' >&2
  exit 3
fi

FOUND_APK=""
for entry in "${APK_ENTRIES[@]}"; do
  candidate="$TMP/candidate.apk"
  if ! unzip -p "$SOURCE" "$entry" > "$candidate"; then
    continue
  fi
  if [[ -s "$candidate" ]] && unzip -Z1 "$candidate" 2>/dev/null | grep -q '^assets/flutter_assets/assets/'; then
    cp "$candidate" "$TMP/base.apk"
    FOUND_APK="$entry"
    break
  fi
done

if [[ -z "$FOUND_APK" ]]; then
  echo "ERROR: no APK with assets/flutter_assets/assets was found." >&2
  printf 'APK entries inspected:\n' >&2
  printf '  %s\n' "${APK_ENTRIES[@]}" >&2
  exit 4
fi

echo "Using Flutter asset APK entry: $FOUND_APK"
mkdir -p "$TMP/extracted" "$DEST"
unzip -q "$TMP/base.apk" 'assets/flutter_assets/assets/*' -d "$TMP/extracted"
cp -R "$TMP/extracted/assets/flutter_assets/assets/." "$DEST/"
FILE_COUNT="$(find "$DEST" -type f | wc -l | tr -d ' ')"
if [[ "$FILE_COUNT" -eq 0 ]]; then
  echo "ERROR: asset extraction produced no files." >&2
  exit 5
fi
echo "Recovered original Flutter visual/audio assets into $DEST"
echo "Recovered asset file count: $FILE_COUNT"
echo "Recovered top-level folders:"
find "$DEST" -mindepth 1 -maxdepth 1 -type d -printf '  %f\\n' | sort
