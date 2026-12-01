#!/usr/bin/env bash
set -u
ARCHIVE="${1:-input/Gartic Phone.apks.zip}"
OUT="build/apk-audit"
EXTRACT="$OUT/extracted"
REPORT="$OUT/report.txt"
mkdir -p "$OUT" "$EXTRACT"
: > "$REPORT"

say() { printf '%s\n' "$*" | tee -a "$REPORT"; }
check() {
  local label="$1"; shift
  local log="$OUT/${label//[^a-zA-Z0-9_-]/_}.log"
  say ""
  say "===== $label ====="
  "$@" >"$log" 2>&1
  local rc=$?
  cat "$log" | tee -a "$REPORT"
  say "EXIT CODE: $rc"
  return 0
}

say "GARTIC PHONE APK AUDIT"
say "UTC: $(date -u +%FT%TZ)"
say "Archive: $ARCHIVE"

if [[ ! -f "$ARCHIVE" ]]; then
  say "ERROR: no se encontró el archivo de entrada."
  say "Coloca el archivo original en: input/Gartic Phone.apks.zip"
  exit 2
fi

check "archive_integrity" unzip -t "$ARCHIVE"
unzip -oq "$ARCHIVE" -d "$EXTRACT"

say ""
say "===== APK / ABI inventory ====="
python3 tools/apk-abi-audit.py "$ARCHIVE" 2>&1 | tee -a "$REPORT"

SDK_ROOT="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-$HOME/.android/sdk}}"
AAPT="$SDK_ROOT/build-tools/35.0.0/aapt"
APKSIGNER="$SDK_ROOT/build-tools/35.0.0/apksigner"
ZIPALIGN="$SDK_ROOT/build-tools/35.0.0/zipalign"

while IFS= read -r -d '' apk; do
  name="$(basename "$apk")"
  say ""
  say "########################################"
  say "APK: $name"
  say "########################################"

  check "$name-badging" "$AAPT" dump badging "$apk"
  check "$name-manifest-tree" "$AAPT" dump xmltree "$apk" AndroidManifest.xml
  if command -v apkanalyzer >/dev/null 2>&1; then
    check "$name-manifest-readable" apkanalyzer manifest print "$apk"
    check "$name-min-sdk" apkanalyzer manifest min-sdk "$apk"
    check "$name-target-sdk" apkanalyzer manifest target-sdk "$apk"
    check "$name-package" apkanalyzer manifest application-id "$apk"
  fi
  check "$name-signature" "$APKSIGNER" verify --verbose --print-certs "$apk"
  check "$name-zipalign" "$ZIPALIGN" -c -v 4 "$apk"
done < <(find "$EXTRACT" -type f -name '*.apk' -print0)

say ""
say "===== RESULT ====="
if grep -q 'ABI=armeabi-v7a' "$REPORT"; then
  say "ARMv7 native libraries: FOUND"
else
  say "ARMv7 native libraries: NOT FOUND in the supplied APK set"
fi
if grep -q 'ABI=arm64-v8a' "$REPORT"; then
  say "ARM64 native libraries: FOUND"
else
  say "ARM64 native libraries: NOT FOUND"
fi
say "La auditoría inspecciona el paquete; no recompila ni transforma binarios ARM64 en ARMv7."
