# Gartic Phone Android — ARMv7 + ARM64 investigation

This repository tracks inspection and reconstruction of the supplied Gartic Phone split-APK set, with the goals of investigating **ARMv7 (32-bit)** compatibility and creating a **local/offline mode** alongside the original online experience.

## Original package set

Input archive: `input/Gartic Phone.apks.zip`.

| APK | Purpose |
|---|---|
| `base.apk` | Main app package |
| `split_config.arm64_v8a.apk` | Native libraries for ARM64 only |
| `split_config.es.apk` | Spanish language resources |
| `split_config.xxhdpi.apk` | Screen-density resources |

## Verified audit — 2026-12-02

- Application ID: `com.gartic.garticphone`
- Version: `1.0.12` (versionCode `10012`)
- Minimum Android: 7.0 / API 24
- Target / compile SDK: 36
- APK ZIP integrity: passed
- APK signature verification: passed on all 4 splits
- ZIP alignment verification: passed on all 4 splits
- Native ABI inventory: **7 ARM64 libraries, 0 ARMv7 libraries**

The native libraries in `split_config.arm64_v8a.apk` are Flutter/Dart-related binaries, including `libapp.so` and `libflutter.so`. See [the verified audit report](analysis/audit-results-2026-12-02.md) and [the successful GitHub Actions run](https://github.com/gerardodelatorredjg2-bit/gartic-phone-android/actions/runs/46775888703).

## Reverse-engineering progress

- [x] Preserve the original split APK archive.
- [x] Verify APK ZIP integrity, signatures and alignment.
- [x] Confirm ARM64 native libraries are present and ARMv7 libraries are absent.
- [x] Decode all four APK splits using apktool.
- [x] Recover Android resources, manifest, DEX-to-Smali output and Flutter assets.
- [x] Identify the app's drawing, playback, state and network-protocol module names from retained Dart metadata.
- [x] Identify Socket.IO/WebSocket and server-discovery markers in the AOT string table.
- [ ] Recover and review the Dart AOT logic as best-effort Dart-like pseudocode.
- [ ] Determine whether the existing solo mode can run without the online protocol.
- [ ] Implement and test a standalone local drawing/round mode.
- [ ] Implement and test LAN play without depending on Gartic's remote session server.
- [ ] Build and package `armeabi-v7a` plus `arm64-v8a`.
- [ ] Test installation and launch on real ARMv7 and ARM64 devices.

The completed apktool pass produced 11,079 decoded files (about 193 MB expanded), including the bundled screens, drawing assets, translations and audio. See [the static-analysis report](analysis/flutter-static-analysis.md).

## Important technical constraints

The core Dart application is compiled into `libapp.so` as ARM64 AOT code. The current binary cannot become ARMv7 through re-signing, changing package metadata, or repackaging. A genuine ARMv7 app must be rebuilt with a Flutter toolchain targeting `armeabi-v7a` and compatible 32-bit native plugin libraries.

The package contains drawing-engine modules (raster processing, flood fill, stroke encoding and playback), plus a `gameSolo` identifier and `solo.svg` asset. Those are useful leads for a local mode, but do **not** prove that the existing solo mode is offline. The string table also shows a server-discovery endpoint and Socket.IO transport for network sessions. The reconstructed logic must be examined before removing or replacing that transport.

## Next technical route

The decompilation workflow now attempts `flutterdec` against the extracted `libapp.so`. That tool can reconstruct best-effort Dart-like pseudocode and structured reports, but it does not recreate the original developer project verbatim. Check the latest [decompilation workflow runs](https://github.com/gerardodelatorredjg2-bit/gartic-phone-android/actions/workflows/decompile-apks.yml) and their artifact for the actual recovery count, quality report and any unsupported snapshot errors.

No ARMv7 APK or offline multiplayer build is claimed until it has been built and tested.
