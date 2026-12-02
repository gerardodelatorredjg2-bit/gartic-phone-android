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
mapfile -t FLUTTER_ENTRIES < <(
  unzip -Z1 "$TMP/base.apk" |
    grep -E '^assets/flutter_assets/(assets|fonts|shaders|packages)/|^assets/flutter_assets/FontManifest\\.jsonif [[ "$FILE_COUNT" -eq 0 ]]; then
  echo "ERROR: asset extraction produced no files." >&2
  exit 5
fi
echo "Recovered original Flutter visual/audio assets into $DEST"
echo "Recovered asset file count: $FILE_COUNT"
echo "Recovered top-level folders:"
find "$DEST" -mindepth 1 -maxdepth 1 -type d -printf '  %f\\n' | sort
if [[ -s "$DEST/FontManifest.json" ]]; then
  echo "Original Flutter font manifest recovered."
fi
 || true
)
if [[ ${#FLUTTER_ENTRIES[@]} -eq 0 ]]; then
  echo "ERROR: no Flutter assets, fonts or shaders found in base APK." >&2
  exit 5
fi
unzip -q "$TMP/base.apk" "${FLUTTER_ENTRIES[@]}" -d "$TMP/extracted"

# Flatten the app asset subtree into assets/original, and preserve the
# original fonts/shaders and their manifest for the local Flutter rebuild.
FLUTTER_ROOT="$TMP/extracted/assets/flutter_assets"
if [[ -d "$FLUTTER_ROOT/assets" ]]; then
  cp -R "$FLUTTER_ROOT/assets/." "$DEST/"
fi
for folder in fonts shaders packages; do
  if [[ -d "$FLUTTER_ROOT/$folder" ]]; then
    mkdir -p "$DEST/$folder"
    cp -R "$FLUTTER_ROOT/$folder/." "$DEST/$folder/"
  fi
done
if [[ -s "$FLUTTER_ROOT/FontManifest.json" ]]; then
  cp "$FLUTTER_ROOT/FontManifest.json" "$DEST/FontManifest.json"
fi

FILE_COUNT="$(find "$DEST" -type f | wc -l | tr -d ' ')"
if [[ "$FILE_COUNT" -eq 0 ]]; then
  echo "ERROR: asset extraction produced no files." >&2
  exit 5
fi
echo "Recovered original Flutter visual/audio assets into $DEST"
echo "Recovered asset file count: $FILE_COUNT"
echo "Recovered top-level folders:"
find "$DEST" -mindepth 1 -maxdepth 1 -type d -printf '  %f\\n' | sort
