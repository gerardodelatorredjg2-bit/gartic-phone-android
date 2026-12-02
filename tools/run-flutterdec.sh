#!/usr/bin/env bash
# Recover readable Dart-like source reconstruction from Flutter's ARM64 AOT snapshot.
# This is an analysis step only; it does not rebuild or translate the APK.
set -u

LIBAPP="${1:-}"
OUT="${2:-build/flutterdec}"
mkdir -p "$OUT"

if [[ -z "$LIBAPP" || ! -s "$LIBAPP" ]]; then
  echo "ERROR: libapp.so not found: $LIBAPP" | tee "$OUT/status.txt"
  exit 0
fi

if ! command -v nix >/dev/null 2>&1; then
  echo "SKIPPED: Nix is not installed; flutterdec could not be launched." | tee "$OUT/status.txt"
  exit 0
fi

CLI=(nix run github:caverav/flutterdec --)
INFO_STATUS=0
"${CLI[@]}" info "$LIBAPP" --json > "$OUT/info.json" 2> "$OUT/info.log" || INFO_STATUS=$?

SNAPSHOT_HASH=""
if [[ -s "$OUT/info.json" ]]; then
  SNAPSHOT_HASH="$(python3 - "$OUT/info.json" <<'PY'
import json, sys
try:
    data = json.load(open(sys.argv[1], encoding="utf-8"))
    print(data.get("snapshot_hash", ""))
except Exception:
    print("")
PY
)"
fi

ADAPTER_STATUS="not attempted"
if [[ -n "$SNAPSHOT_HASH" ]]; then
  if "${CLI[@]}" adapter install --dart-hash "$SNAPSHOT_HASH" > "$OUT/adapter-install.log" 2>&1; then
    ADAPTER_STATUS="installed or already present"
  else
    ADAPTER_STATUS="not available / install failed; core recovery will be attempted"
  fi
fi

DECOMPILE_STATUS=0
"${CLI[@]}" decompile "$LIBAPP" -o "$OUT" > "$OUT/decompile.log" 2>&1 || DECOMPILE_STATUS=$?

DART_FILES="$(find "$OUT/lib" "$OUT/packages" "$OUT/sdk" -type f -name '*.dart' 2>/dev/null | wc -l | tr -d ' ')"
REPORT_FOUND="no"
QUALITY_FOUND="no"
[[ -s "$OUT/report.json" ]] && REPORT_FOUND="yes"
[[ -s "$OUT/quality.json" ]] && QUALITY_FOUND="yes"

{
  echo "Flutter AOT analysis via flutterdec"
  echo "snapshot_hash: ${SNAPSHOT_HASH:-unavailable}"
  echo "info_exit_code: $INFO_STATUS"
  echo "adapter: $ADAPTER_STATUS"
  echo "decompile_exit_code: $DECOMPILE_STATUS"
  echo "recovered_dart_like_files: $DART_FILES"
  echo "report_json: $REPORT_FOUND"
  echo "quality_json: $QUALITY_FOUND"
} | tee "$OUT/status.txt"

cat > "$OUT/README-analysis.md" <<EOF
# Flutter AOT reconstruction result

Tool: https://github.com/caverav/flutterdec

This produces best-effort Dart-like source reconstruction from the compiled ARM64 snapshot. It is not the original Flutter source and it does not translate ARM64 native code into ARMv7.

- Snapshot hash: ${SNAPSHOT_HASH:-unavailable}
- Adapter: $ADAPTER_STATUS
- Decompile command exit code: $DECOMPILE_STATUS
- Recovered Dart-like files: $DART_FILES
- report.json present: $REPORT_FOUND
- quality.json present: $QUALITY_FOUND

A non-zero decompiler exit code can be a quality-gate result; inspect the reports and logs before treating it as a total failure.
EOF

# Preserve output even if flutterdec could not decode this particular snapshot.
exit 0
