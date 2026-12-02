#!/usr/bin/env python3
"""Inspect APK ZIP entries and ELF ABI headers without modifying the input."""
import argparse
import hashlib
import io
import sys
import zipfile
from pathlib import Path

ELF_MAGIC = b"\x7fELF"
ABI_BY_MACHINE = {
    3: "x86",
    40: "armeabi-v7a",
    62: "x86_64",
    183: "arm64-v8a",
}


def inspect_apk(apk_bytes: bytes, label: str, totals: dict[str, int]) -> None:
    print(f"\n== {label} ==")
    print("APK SHA-256:", hashlib.sha256(apk_bytes).hexdigest())

    try:
        with zipfile.ZipFile(io.BytesIO(apk_bytes)) as apk:
            names = apk.namelist()
            bad_entry = apk.testzip()
            print("ZIP integrity:", "OK" if bad_entry is None else f"FAILED ({bad_entry})")
            print("AndroidManifest.xml present:", "AndroidManifest.xml" in names)

            native = [name for name in names if name.startswith("lib/") and name.endswith(".so")]
            if not native:
                print("Native libraries: none in this APK")
                return

            for path in native:
                data = apk.read(path)
                if data[:4] != ELF_MAGIC or len(data) < 20:
                    print(f"{path}: not a valid ELF shared library header")
                    continue

                elf_class = {1: "ELF32", 2: "ELF64"}.get(data[4], f"class-{data[4]}")
                byte_order = {1: "little", 2: "big"}.get(data[5])
                if byte_order is None:
                    print(f"{path}: invalid ELF byte order ({data[5]})")
                    continue

                machine = int.from_bytes(data[18:20], byteorder=byte_order)
                abi = ABI_BY_MACHINE.get(machine, "unknown")
                print(f"{path}: {elf_class}, machine={machine}, ABI={abi}")
                if abi != "unknown":
                    totals[abi] = totals.get(abi, 0) + 1
    except zipfile.BadZipFile as exc:
        print(f"ERROR: {label} is not a valid APK/ZIP: {exc}")
        raise


def main() -> int:
    parser = argparse.ArgumentParser(description="Inventory an APK or .apks archive.")
    parser.add_argument("input", help="APK or ZIP containing APK splits")
    args = parser.parse_args()
    path = Path(args.input)

    if not path.is_file():
        print(f"ERROR: input file not found: {path}", file=sys.stderr)
        return 2

    totals: dict[str, int] = {}
    try:
        if zipfile.is_zipfile(path):
            with zipfile.ZipFile(path) as bundle:
                entries = [name for name in bundle.namelist() if name.lower().endswith(".apk")]
                if entries:
                    print(f"Archive: {path} ({len(entries)} APK split(s))")
                    for name in entries:
                        inspect_apk(bundle.read(name), name, totals)
                else:
                    inspect_apk(path.read_bytes(), str(path), totals)
        else:
            inspect_apk(path.read_bytes(), str(path), totals)
    except (OSError, zipfile.BadZipFile, KeyError) as exc:
        print(f"ERROR: unable to inspect package: {exc}", file=sys.stderr)
        return 2

    print("\n== ABI summary ==")
    print("ARMv7 / armeabi-v7a libraries:", totals.get("armeabi-v7a", 0))
    print("ARM64 / arm64-v8a libraries:", totals.get("arm64-v8a", 0))
    for abi, count in sorted(totals.items()):
        if abi not in ("armeabi-v7a", "arm64-v8a"):
            print(f"{abi} libraries:", count)

    if not totals.get("armeabi-v7a"):
        print("RESULT: ARMv7 native libraries NOT FOUND")
    if not totals.get("arm64-v8a"):
        print("RESULT: ARM64 native libraries NOT FOUND")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
