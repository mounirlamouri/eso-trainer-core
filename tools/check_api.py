"""Checks that every global a Trainer addon references exists in the game's API.

Collects identifiers that look like ESO globals (CamelCase function calls, UPPER_CASE constants,
ZO_* names) from the addon's shipped .lua files (its own and core/), then looks each one up in a
clone of the esoui source mirror (github.com/esoui/esoui): ESOUIDocumentation.txt (engine
functions, events, enums) and the Lua/XML source (ZOS-defined globals such as
ZO_Dialogs_ShowDialog or SKILLS_DATA_MANAGER). Anything not found is reported, along with any
engine function the documentation marks *protected* or *private*. The addon's own globals (its
name, saved variables, global functions, dependencies) are read from its files.

Run from the addon repo:
    py -3 core/tools/check_api.py [path/to/esoui-clone]   (default $ESOUI_DIR or C:/src/esoui)
"""

import io
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ESOUI = sys.argv[1] if len(sys.argv) > 1 else os.environ.get("ESOUI_DIR", "C:/src/esoui")
SKIP_DIRS = {".git", "build", "tests", "testing", "tools", "docs", "__pycache__"}

# Globals shared by the Trainer family, and other addons the core only checks for.
SHARED = {"TrainerCore_Target", "TrainerSlash", "MasterMerchant", "ArkadiusTradeTools", "TamrielTradeCentre",
          "LibLazyCrafting", "LibAddonMenu2"}  # LibLazyCrafting: only checked for, to avoid
# crafting at the same time; LibAddonMenu2: the global of the optional LibAddonMenu-2.0
LUA = {
    "assert", "error", "ipairs", "pairs", "pcall", "print", "select", "setmetatable", "tonumber",
    "tostring", "type", "unpack", "next", "rawget", "rawset", "string", "table", "math", "os",
}
# Words in comments/strings that the regex may pick up are filtered by stripping those first.


def strip_comments_and_strings(src):
    src = re.sub(r"--\[\[.*?\]\]", "", src, flags=re.S)
    src = re.sub(r"--[^\n]*", "", src)
    src = re.sub(r'"(\\.|[^"\\])*"', '""', src)
    src = re.sub(r"'(\\.|[^'\\])*'", "''", src)
    return src


def addon_files():
    for dirpath, dirnames, files in os.walk(ROOT):
        dirnames[:] = [d for d in dirnames if d not in SKIP_DIRS]
        for name in files:
            if name.endswith(".lua"):
                yield os.path.join(dirpath, name)


def own_names():
    """The addon's name, saved variables and dependencies (manifest), and its global functions."""
    own = set(SHARED)
    for name in os.listdir(ROOT):
        if not name.endswith(".txt"):
            continue
        with io.open(os.path.join(ROOT, name), encoding="utf-8") as handle:
            text = handle.read()
        if "## Title:" not in text:
            continue
        own.add(name[:-4])
        for m in re.finditer(r"^## (SavedVariables|DependsOn|OptionalDependsOn|PCDependsOn):(.*)$", text, re.M):
            own |= {w.split(">=")[0] for w in m.group(2).split()}
    for path in addon_files():
        with io.open(path, encoding="utf-8") as handle:
            own |= set(re.findall(r"^function ([A-Za-z_][\w]*)\s*\(", handle.read(), re.M))
    return own


def collect():
    OWN = own_names()
    names = {}
    for path in addon_files():
        with io.open(path, encoding="utf-8") as handle:
            src = strip_comments_and_strings(handle.read())
        locals_ = set(re.findall(r"local\s+function\s+(\w+)", src))
        for decl in re.findall(r"local[ \t]+([\w \t,]+)", src):
            locals_ |= {n.strip() for n in decl.split("=")[0].split(",") if n.strip()}
        for m in re.finditer(r"(?<![\w.:])([A-Z][A-Za-z0-9_]*)\b", src):
            name = m.group(1)
            if name in OWN or name in LUA or name in locals_:
                continue
            names.setdefault(name, set()).add(os.path.relpath(path, ROOT))
    return names


def main():
    doc_path = os.path.join(ESOUI, "ESOUIDocumentation.txt")
    with io.open(doc_path, encoding="utf-8", errors="replace") as handle:
        doc = handle.read()
    source_text = []
    for dirpath, _, files in os.walk(os.path.join(ESOUI, "esoui")):
        for name in files:
            if name.endswith((".lua", ".xml")):
                with io.open(os.path.join(dirpath, name), encoding="utf-8", errors="replace") as handle:
                    source_text.append(handle.read())
    source = "\n".join(source_text)

    missing, protected = [], []
    names = collect()
    for name in sorted(names):
        in_doc = re.search(r"(^\* %s[ (]|\b%s\b)" % (re.escape(name), re.escape(name)), doc, re.M)
        if not in_doc and not re.search(r"\b%s\b" % re.escape(name), source):
            missing.append(name)
        m = re.search(r"^\* %s \*(protected|private)\*" % re.escape(name), doc, re.M)
        if m:
            protected.append((name, m.group(1)))
    for name in missing:
        print("NOT FOUND: %s  (%s)" % (name, ", ".join(sorted(names[name]))))
    for name, kind in protected:
        print("%s: %s  (%s)" % (kind.upper(), name, ", ".join(sorted(names[name]))))
    print("%d globals checked, %d not found, %d protected/private" % (len(names), len(missing), len(protected)))
    sys.exit(1 if missing else 0)


if __name__ == "__main__":
    main()
