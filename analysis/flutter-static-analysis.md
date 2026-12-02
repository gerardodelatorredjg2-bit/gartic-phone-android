# Flutter / APK static-analysis findings

This report records what was recovered from the supplied four-split APK bundle. It is an analysis of the package, not a claim that a modified APK has been built or tested.

## Confirmed package facts

- Android application ID: `com.gartic.garticphone`
- App label: `Gartic Phone`
- Flutter embedding: v2
- Minimum Android version: 7.0 / API 24
- Required package splits in the supplied set: base, ARM64 ABI, Spanish resources, and xxhdpi density.
- The four APKs pass ZIP integrity and signature checks in the existing audit.
- The ARM64 split contains seven ELF64 / AArch64 native libraries, including `libapp.so` and `libflutter.so`.
- No `armeabi-v7a` native library was found.

## Recovered files and resources

The successful apktool pass decoded all four splits. The artifact contains 11,079 decoded files, occupying approximately 193 MB when expanded.

The Flutter asset bundle includes:

- 941 JSON files, including localization dictionaries and Lottie animations.
- 137 SVG files and 82 PNG files.
- 11 TTF font files and six MP3 sound effects.
- 186 files under the image asset tree, including drawing UI elements, player indicators, game-mode illustrations, share-card graphics and avatars.
- Spanish and English translation folders, alongside additional languages.

The Android resources, manifest, DEX-to-Smali output and Flutter assets are recoverable. The core app logic is compiled into the Flutter/Dart AOT snapshot in `libapp.so`.

## App modules identified from retained Dart metadata

The AOT snapshot retains package and library names for these app-owned areas:

- App entry and navigation: `main.dart`, `app.dart`, home, lobby, book and play screens.
- Drawing engine: canvas specification, raster pipeline, flood fill, eyedropper, drawing reproduction, stroke encoding and drawing history.
- Drawing playback: animation, player and player controller.
- Game state: actions, reducer, game store, session, locale and drawing tools.
- Network protocol: authentication, matchmaking, server events and Socket.IO service.
- Presentation: drawing canvas, color/tool menus, player strips, timers, turn headers, waiting screens and replay cards.

These names provide a useful map for deeper AOT reconstruction; they are not recovered source files.

## Network and local-mode findings

The AOT string table contains the following network markers:

- `https://garticphone.com/api/server?`
- `/socket.io`
- Socket.IO / WebSocket client implementation strings.
- Firebase Storage project host `gartic-phone-40dba.firebasestorage.app`.

The app therefore includes a server-discovery request and a Socket.IO transport for its network game flow.

There are also drawing-engine modules that can perform operations on the device, such as raster processing, flood fill, stroke encoding and playback. This is a credible foundation for a local drawing/replay mode.

The snapshot contains a `gameSolo` identifier and the bundled `solo.svg` illustration. The recovered Spanish and English lobby dictionaries describe this mode as creating an animation in five frames and say it can be played alone or with friends. This confirms a solo-oriented game mode exists in the app, but **does not prove that it works offline**: playing alone may still create a server-hosted room. The Dart reconstruction must show whether this mode bypasses matchmaking and the Socket.IO service before any offline claim can be made.

A LAN or offline mode will require changes to the reconstructed game/session and transport logic. Merely changing the manifest, adding files, or keeping the existing `solo.svg` cannot remove the server dependency.

## ARMv7 assessment

The current binary contains AArch64 machine code. Re-signing, changing package metadata, or repackaging the ARM64 split will not convert it to 32-bit ARM.

A real ARMv7 build needs either the original Flutter source and compatible 32-bit plugin libraries, or a separately supplied ARMv7 build from the publisher. AOT reconstruction may help recreate application logic, but the result still needs to be rebuilt with a Flutter toolchain targeting `armeabi-v7a`.

## Next analysis step

The workflow now attempts `flutterdec` against the extracted `libapp.so`. It can reconstruct best-effort Dart-like pseudocode and structured reports from Flutter AOT, but it does not recover the original developer project verbatim. See the workflow artifact for the actual recovery count, quality report and any unsupported snapshot errors.

No ARMv7 APK or offline multiplayer build is claimed at this stage.
