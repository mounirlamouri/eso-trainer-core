"""Builds the Trainer addon whose repo holds this core (as its `core/` submodule).

The addon's manifest decides what ships: the manifest itself, every file it lists (its own files
and the core files under core/), and LICENSE. Nothing else (tests, tools, docs, the core's own
tests and tools) reaches players. A listed file that does not exist fails the build.

Run from the addon repo:
    py -3 core/tools/build.py              # build into build/<Addon>
    py -3 core/tools/build.py --install    # build, then copy into the live AddOns folder
    py -3 core/tools/build.py --zip        # build, then write build/<Addon>-<version>.zip
    --dest "<AddOns dir>"                  # explicit AddOns folder (or set ESO_ADDONS_DIR)
    --root "<addon repo>"                  # default: the folder that contains this core
"""

import argparse
import os
import re
import shutil
import sys
import zipfile
from pathlib import Path

DEFAULT_ROOT = Path(__file__).resolve().parents[2]
EXTRA_FILES = ["LICENSE"]


def find_manifest(root: Path) -> Path:
    for p in sorted(root.glob("*.txt")):
        if "## Title:" in p.read_text(encoding="utf-8"):
            return p
    sys.exit(f"error: no addon manifest (.txt with ## Title) in {root}")


def manifest_entries(manifest: Path):
    entries = []
    for line in manifest.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if line and not line.startswith("#"):
            entries.append(line)
    return entries


def version_of(manifest: Path) -> str:
    m = re.search(r"^## Version:\s*(\S+)", manifest.read_text(encoding="utf-8"), re.M)
    return m.group(1) if m else "0"


def build(root: Path):
    manifest = find_manifest(root)
    addon = manifest.stem
    out = root / "build" / addon
    if out.exists():
        shutil.rmtree(out)
    out.mkdir(parents=True)
    missing = []
    for entry in [manifest.name] + manifest_entries(manifest) + EXTRA_FILES:
        src = root / entry
        if not src.is_file():
            if entry not in EXTRA_FILES:
                missing.append(entry)
            continue
        dst = out / entry
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src, dst)
    if missing:
        sys.exit(f"error: {addon} manifest lists missing files: {', '.join(missing)}"
                 " (is the core submodule checked out? git submodule update --init)")
    return addon, out, manifest


def addons_dir(explicit):
    if explicit:
        return Path(explicit)
    if os.environ.get("ESO_ADDONS_DIR"):
        return Path(os.environ["ESO_ADDONS_DIR"])
    candidates = [
        Path.home() / "Documents" / "Elder Scrolls Online" / "live" / "AddOns",
        Path.home() / "OneDrive" / "Documents" / "Elder Scrolls Online" / "live" / "AddOns",
    ]
    for c in candidates:
        if c.is_dir():
            return c
    sys.exit("error: could not find the AddOns folder; pass --dest or set ESO_ADDONS_DIR")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--install", action="store_true")
    parser.add_argument("--zip", action="store_true")
    parser.add_argument("--dest")
    parser.add_argument("--root", default=str(DEFAULT_ROOT))
    args = parser.parse_args()

    root = Path(args.root).resolve()
    addon, out, manifest = build(root)
    print(f"built {out.relative_to(root)}")
    if args.zip:
        zpath = root / "build" / f"{addon}-{version_of(manifest)}.zip"
        with zipfile.ZipFile(zpath, "w", zipfile.ZIP_DEFLATED) as z:
            for f in sorted(out.rglob("*")):
                if f.is_file():
                    z.write(f, Path(addon) / f.relative_to(out))
        print(f"wrote {zpath.relative_to(root)}")
    if args.install:
        dest = addons_dir(args.dest) / addon
        if dest.exists():
            shutil.rmtree(dest)
        shutil.copytree(out, dest)
        print(f"installed {dest}")


if __name__ == "__main__":
    main()
