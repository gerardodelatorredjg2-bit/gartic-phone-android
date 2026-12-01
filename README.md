# Gartic Phone Android — ARMv7 + ARMv8 investigation

This repository tracks analysis and packaging work for the supplied Gartic Phone split-APK set, with the goal of investigating compatibility with **ARMv7 (32-bit)** as well as **ARMv8/arm64 (64-bit)**.

## Original package set

Source archive: `Gartic Phone.apks.zip` (provided locally; not redistributed here yet).

| File | Purpose |
|---|---|
| `base.apk` | Main app package |
| `split_config.arm64_v8a.apk` | Native libraries for ARM64 only |
| `split_config.es.apk` | Spanish language resources |
| `split_config.xxhdpi.apk` | Screen-density resources |

Initial inventory: the base APK contains no `lib/` native libraries. The ARM64 split contains Flutter-related native libraries, including `libapp.so`, `libflutter.so`, `libdartjni.so`, and `libbarhopper_v3.so`. **No ARMv7 native-library split was present in the supplied archive.**

## Compatibility status

- [x] Preserve and inventory original APK splits.
- [x] Confirm repository is public.
- [x] Confirm ARM64 native split is present.
- [ ] Locate or build a legitimate ARMv7-compatible set of native libraries.
- [ ] Inspect package metadata, Flutter version, and native dependencies.
- [ ] Determine a safe repackaging/install strategy.
- [ ] Test installation and launch on ARMv7 and ARM64 devices.
- [ ] Record results and distribute verified artifacts only.

**Important:** ARMv7 support cannot be added by simply renaming the ARM64 split or changing a manifest flag. Native 32-bit libraries must be available or rebuilt from compatible source. A split APK set must also be installed together and all splits must share a signing certificate.

## Working notes

Initial archive contents and sizes (approximate):

- `base.apk`: 14.35 MB
- `split_config.arm64_v8a.apk`: 24.96 MB
- `split_config.es.apk`: 29 KB
- `split_config.xxhdpi.apk`: 148 KB

Tooling needed for the next analysis pass: Android SDK build tools (`aapt`), APK signing/alignment tools, `adb`, and a decompiler/inspection tool (e.g. JADX or apktool).
