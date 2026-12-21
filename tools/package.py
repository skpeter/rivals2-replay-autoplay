#!/usr/bin/env python3
"""Build the release zips.

    python tools/package.py --version r12 [--ue4ss UE4SS_v4.0.0.zip] [--out dist]

Makes, in --out:
  ReplayAutoPlay-<version>.zip           UE4SS + its working settings + the mod.
                                         Extract into the game's Win64 folder.
  ReplayAutoPlay-<version>-mod-only.zip  same without UE4SS, for people who
                                         already have UE4SS v4.0.0 installed.

Both zips are laid out exactly like the Win64 folder, so extracting is the
whole install. The full zip is skipped when --ue4ss isn't given.
"""
import argparse
import os
import sys
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# project file -> path inside the zip (relative to Win64)
MOD_FILES = {
    "mod/ReplayAutoPlay/Scripts/main.lua": "ue4ss/Mods/ReplayAutoPlay/Scripts/main.lua",
    "ue4ss-config/UE4SS-settings.ini": "ue4ss/UE4SS-settings.ini",
    "ue4ss-config/mods.txt": "ue4ss/Mods/mods.txt",
    "README.md": "ue4ss/Mods/ReplayAutoPlay/README.md",
}
# files the UE4SS zip must provide
UE4SS_REQUIRED = ["dwmapi.dll", "ue4ss/UE4SS.dll"]


def check_main_lua():
    with open(os.path.join(ROOT, "mod/ReplayAutoPlay/Scripts/main.lua"), encoding="utf-8") as f:
        src = f.read()
    if "DevREPL              = false," not in src:
        sys.exit("main.lua has DevREPL turned on; refusing to package it")


def write_zip(path, ue4ss_zip=None):
    names = set()
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as out:
        if ue4ss_zip:
            with zipfile.ZipFile(ue4ss_zip) as src:
                src_names = [i.filename for i in src.infolist() if not i.is_dir()]
                missing = [n for n in UE4SS_REQUIRED if n not in src_names]
                if missing:
                    sys.exit(f"{ue4ss_zip} doesn't look like UE4SS (missing {', '.join(missing)})")
                for info in src.infolist():
                    if info.is_dir() or info.filename in MOD_FILES.values():
                        continue  # our settings/mods.txt replace UE4SS's own
                    out.writestr(info, src.read(info))
                    names.add(info.filename)
        for src_rel, dst in MOD_FILES.items():
            out.write(os.path.join(ROOT, src_rel), dst)
            names.add(dst)
    return names


def verify(path, expect):
    with zipfile.ZipFile(path) as z:
        bad = z.testzip()
        if bad:
            sys.exit(f"{path}: corrupt entry {bad}")
        have = set(z.namelist())
    missing = [n for n in expect if n not in have]
    if missing:
        sys.exit(f"{path}: missing {', '.join(missing)}")
    stray = [n for n in have if n.endswith(("cmd.lua", "out.txt")) or "\\" in n]
    if stray:
        sys.exit(f"{path}: unexpected entries {', '.join(stray)}")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--version", required=True, help="version label used in the file names")
    ap.add_argument("--ue4ss", help="path to UE4SS_v4.0.0.zip (omit to build only the mod-only zip)")
    ap.add_argument("--out", default=os.path.join(ROOT, "dist"))
    a = ap.parse_args()

    check_main_lua()
    os.makedirs(a.out, exist_ok=True)

    mod_only = os.path.join(a.out, f"ReplayAutoPlay-{a.version}-mod-only.zip")
    write_zip(mod_only)
    verify(mod_only, MOD_FILES.values())
    print("built", mod_only)

    if a.ue4ss:
        full = os.path.join(a.out, f"ReplayAutoPlay-{a.version}.zip")
        write_zip(full, a.ue4ss)
        verify(full, list(MOD_FILES.values()) + UE4SS_REQUIRED)
        print("built", full)


if __name__ == "__main__":
    main()
