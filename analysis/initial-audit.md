# Initial technical audit — supplied APK set

Date: 2026-12-01

## Files and integrity

All four APK files in the supplied archive passed ZIP integrity checks.

| APK | Bytes | SHA-256 |
|---|---:|---|
| base.apk | 14,348,141 | 7dfa2e3c693865ae2209c83fea48585ea16dd38b76c682ea570c69b2a04a5397 |
| split_config.arm64_v8a.apk | 24,957,833 | 1ecbdad514bc56cd61e93bb957818dde221f84ea421abf553ec115f72e69aa2a |
| split_config.es.apk | 29,081 | c534f899d4ecf6bea273071a34c2cd3fad3fe1174351e799afb79b425aa5dead |
| split_config.xxhdpi.apk | 148,142 | 0764255a516b46841322e5a5e8ba640fb799e5f28b4b2b284153fa7291798bfb |

## Native ABI findings

- `base.apk`: no native `lib/` entries; contains `classes.dex`.
- `split_config.arm64_v8a.apk`: contains seven native shared libraries, all ELF64 / AArch64 (ELF machine value 183).
- ARM64 libraries: `libapp.so`, `libbarhopper_v3.so`, `libdartjni.so`, `libdatastore_shared_counter.so`, `libflutter.so`, `libimage_processing_util_jni.so`, `libsurface_util_jni.so`.
- No `armeabi-v7a` / ARMv7 native libraries are present in this input.

## Consequence for ARMv7

A 32-bit ARM device cannot load these ELF64 AArch64 native binaries. ARMv7 support requires a compatible 32-bit native build or an official/source-based package that contains ARMv7 binaries. Renaming files, changing split names, or modifying metadata cannot convert machine code from 64-bit to 32-bit.

## Tooling limitation in this workspace

At this initial pass, Java/Javac are available; `adb`, `apksigner`, and `apktool` are not installed. Android metadata/decompilation and device install testing remain pending until Android tooling is available.

## Next steps

1. Install Android SDK Platform Tools and Build Tools (including `adb`, `aapt`, `zipalign`, `apksigner`).
2. Inspect package ID, min/target SDK, Flutter version, manifest, and signing certificates.
3. Identify the official ARMv7 build/split or establish whether native source is available to rebuild.
4. Only then create a repackaged/test package and verify it on real ARMv7 and ARM64 devices.
