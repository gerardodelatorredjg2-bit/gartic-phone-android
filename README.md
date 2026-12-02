# Gartic Phone — local-only Android rebuild (ARMv7 + ARM64)

This repository preserves the supplied Gartic Phone APKs and reconstructs a local-only version for Android. The intended multiplayer transport is **the same Wi-Fi network or a phone hotspot**, with no cloud server and no Internet requirement.

## Current reverse-engineering findings

- Original package: `com.gartic.garticphone`, version `1.0.12`.
- Original app is Flutter with Android embedding v2.
- Four original APK splits were validated and decoded with apktool.
- 11,079 decoded files were recovered, including Android resources, Flutter assets, translations, Smali output, icons, drawing images and sounds.
- The original ABI split contains seven AArch64 native libraries and no ARMv7 libraries.
- The compiled Dart application logic is in `libapp.so`; apktool cannot turn that AOT binary into original Dart source.
- Original online game code contains a server-discovery endpoint and Socket.IO/WebSocket transport. The local rebuild must bypass those services.

See [the APK audit](analysis/audit-results-2026-12-02.md), [decompilation findings](analysis/flutter-static-analysis.md), and [decompilation workflow](https://github.com/gerardodelatorredjg2-bit/gartic-phone-android/actions/workflows/decompile-apks.yml).

## Local-only networking prototype

The new `local-lan/` directory contains a pure-Dart host/client transport and a Flutter test UI.

**Host flow**
1. Turn on the phone's Personal Hotspot in Android Quick Settings, or connect to a Wi-Fi router.
2. Tap **Crear sala local**. The server binds to `0.0.0.0:38741`.
3. The app scans for private IPv4 addresses and displays the actual IP, room ID and four-digit PIN. It keeps scanning, so the hotspot can also be activated after the room is created.

**Guest flow**
1. Connect the guest phone to the host's hotspot or the same Wi-Fi.
2. Open the same app, choose **Unirse por IP**, enter the host's private IP and room PIN, then tap **Conectarme**.
3. The host immediately receives a room-state event and the guest appears in its connected-player list.

The transport uses direct numeric IPv4 addresses and a local WebSocket. The server rejects non-private remote addresses. There is no DNS lookup, Firebase room, remote API, or cloud dependency in this prototype. It is designed to keep working with mobile data disabled and no Internet connection.

Read [the local Wi-Fi / hotspot guide](local-lan/README.md).

### Important Android network behavior

The first version does not silently toggle Android's Personal Hotspot. Android and phone manufacturers restrict programmatic tethering control. The host activates it through Quick Settings; the app then discovers and displays the IP automatically.

All phones must be on the same local subnet. Some Wi-Fi routers enable client isolation and block device-to-device traffic; in that case, use the phone hotspot instead. Keep the host app open in the first version so Android does not suspend its local server.

## Build and verification status

- [x] Preserve original APK splits and audit their integrity.
- [x] Decode the original four APK splits and recover Flutter assets.
- [x] Identify the original online Socket.IO/server-discovery path.
- [x] Implement local host/client WebSocket transport with direct IP.
- [x] Add a Flutter host/join screen, player list and local chat.
- [x] Add a local touch drawing canvas with undo/clear and size-bounded stroke payloads.
- [x] Reconstruct the parallel-book structure: each player starts a book (or all draw the same shared prompt), books rotate privately in parallel, and the final reveal shows every book.
- [x] Reconstruct seven task-flow presets found in the original lobby: normal, draw-first, only-draw, only-write/story, write-start/end, write-start, write-end, plus same-prompt.
- [x] Add nine LAN tests for IP joining, roster presence, host/guest events, private turn delivery, secret-submission isolation, guest spoofing prevention, ready status, PIN rejection and rejecting public/DNS destinations.
- [x] Add CI workflows for Dart tests and ARMv7/ARM64 demo APK builds.
- [x] Pass static analysis on the parallel-book build and all nine local networking tests, including private routing and rejecting forged host-control events.
- [x] Configure the release workflow to generate only one universal APK containing both `armeabi-v7a` and `arm64-v8a` native libraries.
- [ ] Complete the current universal build after task-flow and guest-authority changes; verify both ABI folders, original resources and typefaces before publishing.
- [ ] Test two physical Android phones on a hotspot with mobile data disabled.
- [x] Add a local game UI with private per-player books, configurable task flow, simultaneous phrase-writing where applicable, private book rotation, draw/guess/story turns, and final reveal of all books.
- [ ] Recover and implement the complete original Gartic Phone round set, multi-book rotation, original game UI, and all drawing/guess payload formats.
- [ ] Replace the original AOT-only UI/logic with the rebuilt source and create the complete local-only APK.

**Important:** the current `local-lan/demo_flutter` app is an early offline telephone-chain reconstruction, not yet the complete original Gartic Phone. It alternates private drawing and description turns from one opening phrase and reveals the chain at the end. The complete original modes, multi-book flow, and original interface remain unfinished. The original Dart source has not been recovered; AOT analysis is being run to recover class/method metadata, annotated native code and best-effort Dart-like pseudocode. Real two-phone hotspot testing is still required; CI tests use loopback networking.
