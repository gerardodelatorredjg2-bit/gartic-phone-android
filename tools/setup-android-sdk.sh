#!/usr/bin/env bash
set -euo pipefail

# Set ANDROID_HOME before running this script if you want a custom SDK location.
SDK_ROOT="${ANDROID_HOME:-$HOME/Android/Sdk}"
TOOLS_DIR="$SDK_ROOT/cmdline-tools/latest/bin"

if ! command -v java >/dev/null 2>&1; then
  echo "Java is required. Install a supported JDK first." >&2
  exit 1
fi

if [ ! -x "$TOOLS_DIR/sdkmanager" ]; then
  echo "Android SDK command-line tools not found at: $TOOLS_DIR" >&2
  echo "Install Android command-line tools from https://developer.android.com/studio#command-line-tools-only" >&2
  exit 1
fi

export ANDROID_HOME="$SDK_ROOT"
export PATH="$SDK_ROOT/platform-tools:$SDK_ROOT/build-tools/36.0.0:$TOOLS_DIR:$PATH"

sdkmanager --sdk_root="$SDK_ROOT" "platform-tools" "platforms;android-36" "build-tools;36.0.0"
echo "Android CLI SDK packages installed."
echo "Available tools:"
command -v adb || true
command -v aapt || true
command -v apksigner || true
command -v zipalign || true
