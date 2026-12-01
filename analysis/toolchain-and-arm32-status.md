# Progress — toolchain setup and ABI research

## Work performed (2026-12-01)

- Rechecked the provided `Gartic Phone.apks.zip` directly in the workspace.
- All four embedded APKs passed ZIP integrity checks.
- Verified hashes and inspected native ELF headers.
- Confirmed the ARM64 split contains seven AArch64 (ELF64, machine 183) shared libraries.
- Confirmed the base APK has no native `lib/` entries and has Flutter assets, including `AssetManifest.bin`, `FontManifest.json`, `NativeAssetsManifest.json`, and compressed `NOTICES.Z`.
- `NativeAssetsManifest.json` reports an empty native-assets map.
- Extracted Dart AOT strings from `libapp.so` indicate Flutter framework code and plugins such as `flutter_web_auth_2`, `recaptcha_enterprise_flutter`, and `qr_flutter`. This is a string-level identification, not a complete dependency inventory.
- Confirmed the supplied archive does not include an `armeabi-v7a` split.

## Tool installation status

The workspace has Java, but `adb`, `aapt`, `apktool`, and `jadx` were not available in PATH. Attempted to download official Android command-line tools; this environment's DNS/network access failed (`dl.google.com` could not resolve). No installation is claimed.

The repository now includes a reproducible SDK setup script and a Python APK/ELF inventory script. They can be run on a computer with the Android SDK downloaded.

## ARMv7 assessment

Flutter officially supports Android ARM32 (`armeabi-v7a`) and ARM64 (`arm64-v8a`). Flutter's release build can emit separate APKs for those ABIs when source and matching SDK dependencies are available.

However, this particular input is a compiled, ARM64-only split APK set. Flutter support for ARM32 does **not** make this app's existing ARM64 AOT binary convertible into ARM32. The realistic routes are:

1. obtain the app's original Flutter source/build project and rebuild for ARM32 + ARM64; or
2. obtain a legitimate original ARM32-compatible APK/split set for this app.

A binary-only conversion is not currently feasible. The existing ARM64 package will be preserved and remains the baseline for ARM64.

## Next pending actions

- Obtain Android CLI tools in a network-enabled environment.
- Decode all binary manifests to read package name, version, min/target SDK, permissions, and split metadata.
- Inspect Flutter engine/version details and enumerate Dart/plugin dependencies as far as the compiled artifacts permit.
- Locate source or official ARM32 artifacts.
- Validate installation on physical ARMv7 and ARM64 devices. No device/emulator test has been run yet.
