# Gartic Phone Android — ARMv7 + ARM64 investigation

This repository tracks inspection and packaging work for the supplied Gartic Phone split-APK set, with the goal of investigating **ARMv7 (32-bit)** compatibility alongside **ARMv8/arm64 (64-bit)**.

## Original package set

Input archive: \`input/Gartic Phone.apks.zip\`.

| APK | Purpose |
|---|---|
| \`base.apk\` | Main app package |
| \`split_config.arm64_v8a.apk\` | Native libraries for ARM64 only |
| \`split_config.es.apk\` | Spanish language resources |
| \`split_config.xxhdpi.apk\` | Screen-density resources |

## Verified audit — 2026-12-02

- Application ID: \`com.gartic.garticphone\`
- Version: \`1.0.12\` (versionCode \`10012\`)
- Minimum Android: 7.0 / API 24
- Target / compile SDK: 36
- APK ZIP integrity: passed
- APK signature verification: passed on all 4 splits
- ZIP alignment verification: passed on all 4 splits
- Native ABI inventory: **7 ARM64 libraries, 0 ARMv7 libraries**

The native libraries in \`split_config.arm64_v8a.apk\` are Flutter/Dart-related binaries, including \`libapp.so\` and \`libflutter.so\`. See [the verified audit report](analysis/audit-results-2026-12-02.md) and [the successful GitHub Actions run](https://github.com/gerardodelatorredjg2-bit/gartic-phone-android/actions/runs/46775888703).

## Compatibility status

- [x] Preserve the original split APK archive.
- [x] Install Android SDK inspection tools in GitHub Actions.
- [x] Verify APK ZIP integrity, signatures and alignment.
- [x] Confirm ARM64 native libraries are present.
- [x] Confirm no ARMv7 native libraries are present.
- [ ] Obtain the Flutter source project or a legitimate ARMv7 build from the developer.
- [ ] Build and package \`armeabi-v7a\` plus \`arm64-v8a\`.
- [ ] Test installation and launch on real ARMv7 and ARM64 devices.

**Important:** this repository does not yet contain an ARMv7-compatible APK. Renaming \`arm64-v8a\`, changing metadata or re-signing the current files cannot convert AArch64 machine code into 32-bit ARM code. A split APK set must also be installed together, and its splits must share the same signing certificate.

## Next technical route

The input appears to be a compiled Flutter application. A real ARMv7 rebuild requires the original Flutter/Dart source plus compatible versions of every native plugin/dependency, or a separately supplied official ARMv7 split. Without one of those, only the ARM64 original can be preserved and validated.
