#!/usr/bin/env python3
"""Verify the module tree and build the flashable zip.

Replaces upstream's validate.sh, which asserted a stale module id and needed
the author's local fixtures plus a host busybox. This one needs python3 only.

    python3 scripts/build.py            # verify, then write dist/<zip>
    python3 scripts/build.py --check    # verify only
"""

import argparse
import hashlib
import stat
import subprocess
import sys
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MODULE = ROOT / "module"
DIST = ROOT / "dist"

MODULE_ID = "coloros_euicc_restore"
FEATURE = "android.hardware.telephony.euicc"
HAL = "vendor.oplus.hardware.esim"
HAL_INSTANCE = f"{HAL}.IOplusEsim/default"

# Everything that ships, and the mode it must have inside the zip.
FILES = {
    "module.prop": 0o644,
    "system.prop": 0o644,
    "customize.sh": 0o755,
    "action.sh": 0o755,
    "common/install.sh": 0o755,
    "common/xml_patch.sh": 0o755,
    "initrc/esim@1.0-service.rc": 0o644,
    "system/odm/bin/hw/vendor.oplus.hardware.esim@1.0-service": 0o755,
    "system/odm/etc/permissions/android.hardware.telephony.euicc.xml": 0o644,
    "system/odm/etc/vintf/manifest/manifest_oplus_esim.xml": 0o644,
    "system/odm/lib64/vendor.oplus.hardware.esim-V1-ndk.so": 0o644,
    "system/system_ext/etc/default-permissions/default-permissions-euicc.xml": 0o644,
    "system/system_ext/etc/permissions/euicc-restoration.xml": 0o644,
    "system/system_ext/etc/permissions/privapp_whitelist_com.google.android.euicc.xml": 0o644,
    "system/system_ext/priv-app/EuiccGoogle/EuiccGoogle.apk": 0o644,
}

SCRIPTS = ["customize.sh", "action.sh", "common/install.sh", "common/xml_patch.sh"]
XMLS = [p for p in FILES if p.endswith(".xml")]

# The eSIM spoof: the service getter always answers 1, and three Bp stubs
# return without a binder call. Same asserts as upstream's validate.sh.
SERVICE = "system/odm/bin/hw/vendor.oplus.hardware.esim@1.0-service"
AIDL = "system/odm/lib64/vendor.oplus.hardware.esim-V1-ndk.so"
PATCHES = {
    SERVICE: {0x753C: "20 00 80 52"},
    AIDL: {
        0x5280: "5f2403d5e87bbfa929008052290000b9a00e0094e87bc1a8000100f9c0035fd6",
        0x55D0: "5f2403d5e87bbfa9ce0d0094e87bc1a8000100f9c0035fd6",
        0x58E4: "5f2403d5e87bbfa929008052490000b9070d0094e87bc1a8000100f9c0035fd6",
    },
}

SYSTEM_PROPS = [
    "ro.vendor.oplus.radio.esim.feature=2",
    "setupwizard.feature.esim_enabled=true",
    # Settings entry gate. The HAL publishes it at boot, which never happens
    # under temporary root, so the module has to.
    "ro.vendor.oplus.esim.support=2",
]

problems = []


def check(cond, message):
    if cond:
        print(f"  ok   {message}")
    else:
        print(f"  FAIL {message}")
        problems.append(message)


def read_props(text):
    props = {}
    for line in text.splitlines():
        if "=" in line:
            key, value = line.split("=", 1)
            props[key] = value
    return props


def verify():
    print("Checking module tree")

    present = sorted(
        str(p.relative_to(MODULE)) for p in MODULE.rglob("*") if p.is_file()
    )
    check(present == sorted(FILES), f"file set is exactly the {len(FILES)} expected files")
    for missing in sorted(set(FILES) - set(present)):
        check(False, f"missing {missing}")
    for extra in sorted(set(present) - set(FILES)):
        check(False, f"unexpected {extra}")
    if problems:
        return

    props = read_props((MODULE / "module.prop").read_text())
    check(props.get("id") == MODULE_ID, f"id is {MODULE_ID}")
    check(bool(props.get("name")) and bool(props.get("version")), "name and version are set")
    check(props.get("versionCode", "").isdigit(), "versionCode is an integer")
    check(len((MODULE / "system.prop").read_text().strip()) > 0, "system.prop is not empty")

    check(
        all(line in (MODULE / "system.prop").read_text().splitlines() for line in SYSTEM_PROPS),
        "system.prop carries the two HAL inputs and the Settings entry gate",
    )
    for line in (MODULE / "system.prop").read_text().splitlines():
        check("#" not in line, f"system.prop has no comments ({line})")

    for script in SCRIPTS:
        path = MODULE / script
        check(
            path.read_bytes().startswith(b"#!/system/bin/sh\n"),
            f"{script} has a /system/bin/sh shebang",
        )
        result = subprocess.run(["sh", "-n", str(path)], capture_output=True, text=True)
        check(result.returncode == 0, f"{script} parses ({result.stderr.strip()})")

    for name in XMLS:
        try:
            ET.parse(MODULE / name)
            check(True, f"{name} is well-formed XML")
        except ET.ParseError as error:
            check(False, f"{name} is well-formed XML ({error})")
    restoration = ET.parse(MODULE / "system/system_ext/etc/permissions/euicc-restoration.xml")
    check(
        any(node.get("name") == FEATURE for node in restoration.iter("feature")),
        f"euicc-restoration.xml declares {FEATURE}",
    )
    manifest = ET.parse(MODULE / "system/odm/etc/vintf/manifest/manifest_oplus_esim.xml")
    check(
        any(node.findtext("name") == HAL for node in manifest.iter("hal")),
        "VINTF manifest declares the Oplus eSIM HAL",
    )

    for name, patches in PATCHES.items():
        data = (MODULE / name).read_bytes()
        for offset, expected in patches.items():
            raw = bytes.fromhex(expected)
            check(data[offset : offset + len(raw)] == raw, f"{name} is patched at {offset:#x}")

    check(zipfile.is_zipfile(MODULE / "system/system_ext/priv-app/EuiccGoogle/EuiccGoogle.apk"), "EuiccGoogle.apk is a zip")

    for name, mode in FILES.items():
        actual = stat.S_IMODE((MODULE / name).stat().st_mode)
        check(actual == mode, f"{name} is {mode:o}")


def build():
    props = read_props((MODULE / "module.prop").read_text())
    DIST.mkdir(exist_ok=True)
    target = DIST / f"cos-esim-v{props['version']}.zip"

    entries = {}
    for name in FILES:
        parts = Path(name).parts
        for depth in range(1, len(parts)):
            entries.setdefault("/".join(parts[:depth]) + "/", 0o755)
        entries[name] = FILES[name]

    with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
        for name, mode in sorted(entries.items()):
            info = zipfile.ZipInfo(name, date_time=(2026, 1, 1, 0, 0, 0))
            info.create_system = 3
            info.external_attr = (stat.S_IFDIR | mode) << 16 if name.endswith("/") else (stat.S_IFREG | mode) << 16
            if name.endswith("/"):
                archive.writestr(info, b"")
            else:
                archive.writestr(info, (MODULE / name).read_bytes())

    with zipfile.ZipFile(target) as archive:
        if archive.testzip() is not None:
            sys.exit(f"corrupt entry in {target}")
    digest = hashlib.sha256(target.read_bytes()).hexdigest()
    print(f"\nBuilt {target.relative_to(ROOT)}  {target.stat().st_size} bytes")
    print(f"sha256 {digest}")
    (DIST / f"{target.name}.sha256").write_text(f"{digest}  {target.name}\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="verify only, do not write a zip")
    args = parser.parse_args()
    verify()
    if problems:
        print(f"\n{len(problems)} problem(s), nothing built")
        sys.exit(1)
    if args.check:
        print("\nAll checks passed")
    else:
        build()


if __name__ == "__main__":
    main()
