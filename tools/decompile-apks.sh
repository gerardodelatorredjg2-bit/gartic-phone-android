#!/usr/bin/env bash
set -Eeuo pipefail

SOURCE="$1"
ROOT="$PWD"
WORK="$ROOT/build/decompile"
APK_DIR="$WORK/apks"
OUT_DIR="$WORK/decoded"
mkdir -p "$APK_DIR" "$OUT_DIR"

if [[ -z "$SOURCE" || ! -s "$SOURCE" ]]; then
  echo "ERROR: APK bundle not found: $SOURCE" >&2
  exit 2
fi
unzip -tq "$SOURCE"
if ! unzip -Z1 "$SOURCE" | grep -qiE '[.]apk$'; then
  echo "ERROR: no APK splits found in $SOURCE" >&2
  exit 3
fi

: > "$WORK/decompile-status.tsv"
decoded_count=0
while IFS= read -r entry; do
  [[ "$entry" == *.apk ]] || continue
  name="$(basename "$entry")"
  stem="$(basename "$entry" .apk)"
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
done < <(unzip -Z1 "$SOURCE")

if [[ "$decoded_count" -eq 0 ]]; then
  echo "ERROR: apktool did not decode any APK split." >&2
  exit 4
fi

python3 - "$APK_DIR" > "$WORK/native-libraries.txt" <<'PY'
from pathlib import Path
import sys
import zipfile

apk_dir = Path(sys.argv[1])
machine_names = {3: "x86", 40: "armeabi-v7a", 62: "x86_64", 183: "arm64-v8a"}
for apk_path in sorted(apk_dir.glob("*.apk")):
    print(f"### {apk_path.name}")
    with zipfile.ZipFile(apk_path) as apk:
        libraries = [n for n in apk.namelist() if n.startswith("lib/") and n.endswith(".so")]
        if not libraries:
            print("- No native libraries")
        for lib in libraries:
            data = apk.read(lib)
            if len(data) < 20 or data[:4] != b"\x7fELF":
                print(f"- {lib}: invalid ELF header")
                continue
            endian = "little" if data[5] == 1 else "big"
            machine = int.from_bytes(data[18:20], endian)
            elf_class = {1: "ELF32", 2: "ELF64"}.get(data[4], f"class-{data[4]}")
            print(f"- {lib}: {elf_class}, {machine_names.get(machine, 'unknown')} (e_machine={machine})")
    print()
PY

{
  echo "# Gartic Phone APK decompilation"
  echo
  echo "- APK splits found: $(grep -c . "$WORK/decompile-status.tsv")"
  echo "- Splits decoded by apktool: $decoded_count"
  echo "- apktool version: $(apktool --version 2>&1 | head -n 1)"
  echo
  echo "| APK | Result | Output/log |"
  echo "|---|---|---|"
  awk -F '\t' '{printf "| %s | %s | %s |\n", $1, $2, $3}' "$WORK/decompile-status.tsv"
  echo
  echo "## Native libraries"
  echo
  echo "Native .so files remain compiled machine code; decompilation does not translate ARM64 code to ARMv7."
  echo
  cat "$WORK/native-libraries.txt"
  echo "## ARMv7 conclusion"
  echo
  echo "This process decodes Android resources, manifests, assets, and DEX bytecode into smali where possible. It cannot reconstruct the original Flutter/Dart project from the native AOT library libapp.so."
  echo
  echo "The existing ABI audit found 7 AArch64 native libraries and 0 ARMv7 libraries. A working ARMv7 build requires the original Flutter/Dart source plus compatible 32-bit native dependencies, or an official armeabi-v7a build from the publisher."
  echo
  echo "**This decompilation does not produce an ARMv7 APK.**"
} > "$WORK/DECOMPILATION-REPORT.md"

python3 "$ROOT/tools/apk-abi-audit.py" "$SOURCE" > "$WORK/abi-audit.txt"
mkdir -p "$ROOT/analysis"
cp "$WORK/DECOMPILATION-REPORT.md" "$ROOT/analysis/decompilation-report.md"
echo "Decompilation output: $WORK"
