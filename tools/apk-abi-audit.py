#!/usr/bin/env python3
"""Inspect APK ZIP entries and ELF ABI headers without modifying the input."""
import argparse, hashlib, io, zipfile

ABI_BY_MACHINE = {3: "x86", 40: "armeabi-v7a", 62: "x86_64", 183: "arm64-v8a"}

def inspect_apk(apk_bytes, label):
    print(f"\\n== {label} ==")
    print("APK SHA-256:", hashlib.sha256(apk_bytes).hexdigest())
    with zipfile.ZipFile(io.BytesIO(apk_bytes)) as apk:
        names = apk.namelist()
        print("ZIP integrity:", "OK" if apk.testzip() is None else "FAILED")
        print("AndroidManifest.xml present:", "AndroidManifest.xml" in names)
        native = [n for n in names if n.startswith("lib/") and n.endswith(".so")]
        if not native:
            print("Native libraries: none in this APK")
        for path in native:
            data = apk.read(path)
            machine = int.from_bytes(data[18:20], "little") if data[:4] == b"\\x7fELF" else None
            elf_class = data[4] if data[:4] == b"\\x7fELF" else None
            print(f"{path}: ELF class={elf_class}, machine={machine}, ABI={ABI_BY_MACHINE.get(machine, 'unknown')}")

def main():
    parser = argparse.ArgumentParser(description="Inventory an APK or .apks archive.")
    parser.add_argument("input", help="APK or ZIP containing APK splits")
    args = parser.parse_args()
    with zipfile.ZipFile(args.input) as bundle:
        entries = [n for n in bundle.namelist() if n.lower().endswith(".apk")]
        if entries:
            for name in entries:
                inspect_apk(bundle.read(name), name)
        else:
            inspect_apk(open(args.input, "rb").read(), args.input)

if __name__ == "__main__":
    main()
