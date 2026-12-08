"""Compares XP measured in game with a Trainer addon's built-in table, and adds what it lacks.

Reads the addon's saved variables (its manifest names them) from the SavedVariables folder and
takes every XP sample recorded on any account there. Samples are stored as base XP (the addon divides out the
bonus it reads from the game), like the built-in table (XpDefaults.lua). For keys the table
already lists, it prints measured / built-in: about 1 everywhere means the table is right; a
steady ratio above 1 means a bonus the game does not expose (an event) was active while
measuring; a single outlier is a wrong table entry worth a look. Keys the table lacks are written
between its BEGIN IMPORTED / END IMPORTED markers. Run core/tools/build.py --install afterwards.

Run from the addon repo:
    py -3 core/tools/import_xp.py [path/to/SavedVariables]
"""

import io
import re
import sys
from pathlib import Path
from statistics import median

from lupa.lua51 import LuaRuntime

ROOT = Path(__file__).resolve().parents[2]  # the addon repo holding this core
DEFAULT_SV = Path.home() / "Documents" / "Elder Scrolls Online" / "live" / "SavedVariables"

BEGIN = "-- BEGIN IMPORTED"
END = "-- END IMPORTED"
ENTRY = re.compile(r'\["([^"]+)"\]\s*=\s*(\d+)')


def samples_from(sv_file: Path, global_name: str):
    """{key: (xp, n, rank)} merged across every account and profile in the file."""
    lua = LuaRuntime()
    with io.open(sv_file, encoding="utf-8", errors="replace") as handle:
        lua.execute(handle.read())
    root = lua.globals()[global_name]
    merged = {}
    if root is None:
        return merged
    for _, profile in root.items():
        for _, account in profile.items():
            for _, scope in account.items():
                xp_store = scope["xp"] if hasattr(scope, "items") else None
                samples = xp_store["samples"] if xp_store is not None else None
                if samples is None:
                    continue
                for key, s in samples.items():
                    xp, n = s["xp"], s["n"] or 0
                    if not xp or xp <= 0 or n <= 0:
                        continue
                    old = merged.get(key)
                    if old is None:
                        merged[key] = (xp, n, s["rank"])
                    else:  # weighted average across accounts
                        total = old[1] + n
                        merged[key] = ((old[0] * old[1] + xp * n) / total, total, old[2] or s["rank"])
    return merged


def read_defaults(text: str):
    """(built-in {key: xp} outside the imported block, imported {key: xp})."""
    head, _, rest = text.partition(BEGIN)
    block, _, tail = rest.partition(END)
    builtin = {k: int(v) for k, v in ENTRY.findall(head + tail)}
    imported = {k: int(v) for k, v in ENTRY.findall(block)}
    return builtin, imported


def addon_of(root: Path):
    """(addon name, saved variables global) from the manifest at the repo root."""
    for p in sorted(root.glob("*.txt")):
        text = p.read_text(encoding="utf-8")
        if "## Title:" in text:
            m = re.search(r"^## SavedVariables:\s*(\S+)", text, re.M)
            return p.stem, (m.group(1) if m else None)
    raise SystemExit("no addon manifest in %s" % root)


def write_defaults(merged, root: Path = ROOT, report=print):
    """Rewrites the imported block of XpDefaults.lua; returns (path, median ratio, written keys)."""
    path = root / "XpDefaults.lua"
    text = path.read_text(encoding="utf-8")
    if BEGIN not in text or END not in text:
        raise SystemExit("%s has no %s / %s markers" % (path, BEGIN, END))
    builtin, imported = read_defaults(text)

    ratios = []
    for key in sorted(merged, key=str):
        if key in builtin:
            xp, n, _ = merged[key]
            ratio = xp / builtin[key]
            ratios.append(ratio)
            report("  %s: measured %d, built-in %d, ratio %.2f (%d sample(s))" % (key, round(xp), builtin[key], ratio, n))
    ratio = median(ratios) if ratios else 1.0
    if ratios:
        report("  measured vs built-in: x%.2f (median of %d)" % (ratio, len(ratios)))

    for key, (xp, n, rank) in merged.items():
        if key not in builtin:
            imported[key] = (round(xp), n, rank)
    lines = []
    for key in sorted(imported, key=str):
        value = imported[key]
        if isinstance(value, tuple):
            xp, n, rank = value
            note = "%d sample(s)" % n + (", rank %d" % rank if rank else "")
        else:
            xp, note = value, "imported earlier"
        lines.append('    ["%s"] = %d, -- %s\n' % (key, xp, note))

    head, _, rest = text.partition(BEGIN)
    first_line, _, _ = rest.partition("\n")
    _, _, tail = rest.partition(END)
    new_text = head + BEGIN + first_line + "\n" + "".join(lines) + "    " + END + tail
    path.write_text(new_text, encoding="utf-8", newline="\n")
    return path, ratio, sorted(k for k in merged if k not in builtin)


def main(argv=None, root: Path = ROOT):
    argv = sys.argv[1:] if argv is None else argv
    sv_dir = Path(argv[0]) if argv else DEFAULT_SV
    addon, global_name = addon_of(root)
    sv_file = sv_dir / ("%s.lua" % addon)
    if not sv_file.is_file():
        print("%s: no saved variables at %s" % (addon, sv_file))
        return
    merged = samples_from(sv_file, global_name)
    print("%s: %d measured key(s)" % (addon, len(merged)))
    out, _, added = write_defaults(merged, root)
    print("%s: %d key(s) added to %s" % (addon, len(added), out))


if __name__ == "__main__":
    main()
