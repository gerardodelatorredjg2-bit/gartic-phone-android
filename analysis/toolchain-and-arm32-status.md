# Progress — toolchain setup and ABI research

## Verified work — 2026-12-02

- The original archive is stored at \`input/Gartic Phone.apks.zip\`.
- Four APK splits were found and passed ZIP integrity checks.
- The Android SDK inspection toolchain was installed successfully in GitHub Actions: platform-tools, Build Tools 35.0.0 and Android platform 35.
- \`aapt\` decoded package metadata and the binary manifest.
- \`apksigner verify\` passed on all four APKs.
- \`zipalign -c -v 4\` passed on all four APKs.
- Application ID: \`com.gartic.garticphone\`.
- Version: \`1.0.12\`, versionCode \`10012\`.
- minSdkVersion: 24 (Android 7.0); targetSdkVersion / compileSdkVersion: 36.
- The corrected ELF detector found 7 ELF64/AArch64 (machine 183) shared libraries in \`split_config.arm64_v8a.apk\`.
- It found 0 ARMv7/\`armeabi-v7a\` libraries.
- The base APK has no native \`lib/\` entries and contains Flutter assets, including \`AssetManifest.bin\`, \`FontManifest.json\`, \`NativeAssetsManifest.json\`, and compressed \`NOTICES.Z\`.
- \`NativeAssetsManifest.json\` reports an empty native-assets map.
- Dart AOT strings from \`libapp.so\` indicate Flutter framework code and plugins such as \`flutter_web_auth_2\`, \`recaptcha_enterprise_flutter\`, and \`qr_flutter\`. This is a string-level identification, not a complete dependency inventory.
- The first audit script had incorrectly escaped the ELF magic bytes; it was corrected and the new audit passed with the expected ARM64 result.

Detailed report: [analysis/audit-results-2026-12-02.md](audit-results-2026-12-02.md).

## Tool installation status

Android SDK tools were installed and used on the GitHub Actions runner. This does not mean they were installed into the user's phone or the local chat container. No physical Android device was attached to the runner, so no device installation or launch test was performed.

## ARMv7 assessment

The supplied package is a compiled, ARM64-only split APK set. Flutter support for ARM32 does **not** make this app's existing ARM64 AOT binary convertible into ARM32.

The realistic paths to ARMv7 support remain:

1. obtain the app's original Flutter source/build project and all compatible native plugin dependencies, then rebuild for \`armeabi-v7a\` and \`arm64-v8a\`; or
2. obtain a legitimate original ARMv7-compatible package/split set from the developer.

Changing split names, copying ARM64 libraries into an ARMv7 folder, modifying metadata or re-signing cannot convert AArch64 machine code into 32-bit ARM code. The original ARM64 set is preserved as the validated baseline.

## Pending work

- Locate the original Flutter source project or an official ARMv7 split set.
- Build the two ABIs from source if the required source and native dependencies become available.
- Install and launch the resulting packages on physical ARMv7 and ARM64 devices.
