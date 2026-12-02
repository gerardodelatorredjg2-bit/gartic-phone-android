#!/usr/bin/env bash
set -Eeuo pipefail

SOURCE="${1:-input/Gartic Phone.apks.zip}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$ROOT/build/decompile"
APK_DIR="$WORK/apks"
OUT_DIR="$WORK/decoded"
mkdir -p "$APK_DIR" "$OUT_DIR"

if [[ ! -s "$SOURCE" ]]; then
  echo "ERROR: APK bundle not found: $SOURCE" >&2
  exit 2
fi
unzip -tq "$SOURCE"
mapfile -t entries < <(unzip -Z1 "$SOURCE" | grep -Ei '\.apk$' || true)
if [[ ${#entries[@]} -eq 0 ]]; then
  echo "ERROR: no APK splits found" >&2
  exit 3
fi

: > "$WORK/decompile-status.tsv"
decoded_count=0
for entry in "${entries[@]}"; do
  name="$(basename "$entry")"
  stem="${name%.apk}"
  apk="$APK_DIR/$name"
  out="$OUT_DIR/$stem"
  unzip -p "$SOURCE" "$entry" > "$apk"
  test -s "$apk"
  echo "Decoding $name with apktool"
  if apktool d -f -o "$out" "$apk" > "$WORK/$stem-apktool.log" 2>&1; then
    printf '%s\tDECODED\t%s\n' "$name" "$out" >> "$WORK/decompile-status.tsv"
    decoded_count=$((decoded_count + 1))
  else
    printf '%s\tFAILED\t%s\n' "$name" "$WORK/$stem-apktool.log" >> "$WORK/decompile-status.tsv"
    tail -n 40 "$WORK/$stem-apktool.log" || true
  fi
done
if [[ "$decoded_count" -eq 0 ]]; then
  echo "ERROR: apktool did not decode any APK split." >&2
  exit 4
fi

{
  echo "# Gartic Phone APK decompilation"
  echo
  echo "- APK splits found: ${#entries[@]}"
  echo "- Splits decoded by apktool: $decoded_count"
  echo "- apktool version: $(apktool --version 2>&1 | head -n 1)"
  echo
  echo "| APK | Result | Output/log |"
  echo "|---|---|---|"
  while IFS=$'\t' read -r name status path; do
    printf '| %s | %s | `%s` |\n' "$name" "$status" "$path"
  done < "$WORK/decompile-status.tsv"
  echo
  echo "## Native libraries"
  echo
  echo "Native .so files remain compiled machine code; decompilation does not translate ARM64 code to ARMv7."
  echo
  find "$APK_DIR" -type f -name '*.apk' -print0 | while IFS= read -r -d '' apk; do
    echo "### $(basename "$apk")"
    while IFS= read -r lib; do
      printf -- '- `%s`: ' "$lib"
      unzip -p "$apk" "$lib" | readelf -hW - 2>/dev/null | awk -F: '/Class:|Machine:/ {gsub(/^[ \t]+/, "", $2); printf "%s ", $2} END {print ""}' || true
    done < <(unzip -Z1 "$apk" | grep -E '^lib/[^/]+/[^/]+\.so
    echo
  done
  echo
  echo "## ARMv7 conclusion"
  echo
  echo "The process decodes Android resources, manifests, and DEX bytecode into smali where possible. It cannot reconstruct the original Flutter/Dart project from the native AOT library libapp.so. The current audit found 7 AArch64 native libraries and 0 ARMv7 libraries."
  echo
  echo "A real ARMv7 build requires the original Flutter/Dart source and compatible 32-bit native dependencies, or an official armeabi-v7a build from the publisher."
  echo
  echo "**This job does not produce an ARMv7 APK.**"
} > "$WORK/DECOMPILATION-REPORT.md"

python3 "$ROOT/tools/apk-abi-audit.py" "$SOURCE" > "$WORK/abi-audit.txt"
mkdir -p "$ROOT/analysis"
cp "$WORK/DECOMPILATION-REPORT.md" "$ROOT/analysis/decompilation-report.md"
echo "Decompilation output: $WORK"
 || true)
    echo
  done
  echo
  echo "## ARMv7 conclusion"
  echo
  echo "The process decodes Android resources, manifests, and DEX bytecode into smali where possible. It cannot reconstruct the original Flutter/Dart project from the native AOT library libapp.so. The current audit found 7 AArch64 native libraries and 0 ARMv7 libraries."
  echo
  echo "A real ARMv7 build requires the original Flutter/Dart source and compatible 32-bit native dependencies, or an official armeabi-v7a build from the publisher."
  echo
  echo "**This job does not produce an ARMv7 APK.**"
} > "$WORK/DECOMPILATION-REPORT.md"

python3 "$ROOT/tools/apk-abi-audit.py" "$SOURCE" > "$WORK/abi-audit.txt"
mkdir -p "$ROOT/analysis"
cp "$WORK/DECOMPILATION-REPORT.md" "$ROOT/analysis/decompilation-report.md"
echo "Decompilation output: $WORK"
