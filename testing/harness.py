"""Runs Trainer addons' Lua tests outside the game (lupa's Lua 5.1, ESO's dialect).

Used by each addon repo's tests/run.py and by the core's own tests/run.py. An addon repo has the
addon at its root and this core as the `core/` submodule, so every path is relative to that root,
exactly as in the addon's manifest.

  - Unit suites load the pure core modules (core/Core.lua, core/logic/*) plus the addon's pure
    files into a bare Lua runtime, then run test files.
  - Simulations load core/testing/fake_eso.lua (a fake client), a setup file, every Lua file the
    manifest lists, in order, and a scenario.
  - Every .lua file is compiled, so syntax errors surface here instead of in the client.

Needs: py -3 -m pip install lupa
"""

import io
import os
import sys

try:
    from lupa.lua51 import LuaRuntime
except ImportError:
    sys.exit("lupa (with its Lua 5.1 runtime) is not installed. Run: py -3 -m pip install lupa")

CORE_LOGIC = [
    "Core.lua",
    "logic/Planner.lua",
    "logic/XpModel.lua",
    "logic/Report.lua",
    "logic/SharedSlash.lua",
]
SKIP_DIRS = {".git", "build", "__pycache__"}


class Repo:
    """root: the repo root; core: the core folder relative to it ("core" in an addon repo, "." in
    the core repo itself)."""

    def __init__(self, root, core="core"):
        self.root = os.path.abspath(root)
        self.core = core

    def path(self, rel):
        return os.path.join(self.root, rel)

    def core_path(self, rel):
        return rel if self.core == "." else "%s/%s" % (self.core, rel)

    def read(self, rel):
        with io.open(self.path(rel), encoding="utf-8") as handle:
            return handle.read()

    def manifest(self):
        """The addon's manifest file name (the .txt at the root with a ## Title line)."""
        for name in sorted(os.listdir(self.root)):
            if name.endswith(".txt") and "## Title:" in self.read(name):
                return name
        return None

    def manifest_files(self):
        """Lua files the manifest lists, in load order."""
        files = []
        for line in self.read(self.manifest()).splitlines():
            line = line.strip()
            if line and not line.startswith("#") and line.endswith(".lua"):
                files.append(line)
        return files


def _runner(lua):
    return lua.eval("""
        function(src, name)
            local fn, err = loadstring(src, name)
            if not fn then return "load: " .. tostring(err) end
            local ok, runErr = pcall(fn)
            if not ok then return tostring(runErr) end
            return ""
        end
    """)


def compile_all(repo):
    lua = LuaRuntime()
    check = lua.eval("""
        function(src, name)
            local fn, err = loadstring(src, name)
            if not fn then return tostring(err) end
            return ""
        end
    """)
    failures = []
    for dirpath, dirnames, files in os.walk(repo.root):
        dirnames[:] = [d for d in dirnames if d not in SKIP_DIRS]
        for name in files:
            if name.endswith(".lua"):
                rel = os.path.relpath(os.path.join(dirpath, name), repo.root).replace("\\", "/")
                err = check(repo.read(rel), "@" + rel)
                if err:
                    failures.append(err)
    return failures


def _load(repo, lua, paths):
    run = _runner(lua)
    for path in paths:
        if not os.path.exists(repo.path(path)):
            print("missing: " + path)
            return False
        error = run(repo.read(path), "@" + path)
        if error:
            print("%s: %s" % (path, error))
            return False
    return True


def run_suite(repo, namespace, extra, tests):
    """Pure core modules + `extra` (the addon's pure files) + test files, under `namespace`."""
    lua = LuaRuntime()
    lua.execute("%s = { name = '%s' } TrainerCore_Target = %s" % (namespace, namespace, namespace))
    paths = [repo.core_path("testing/helpers.lua")] + [repo.core_path(f) for f in CORE_LOGIC] + extra + tests
    if not _load(repo, lua, paths):
        return False
    print("%-20s %d checks passed" % (namespace, lua.eval("TEST_PASSED")))
    return True


def run_sim(repo, addon, setup, sim):
    """The whole addon, as the manifest loads it, against the fake client."""
    lua = LuaRuntime()
    paths = [repo.core_path("testing/helpers.lua"), repo.core_path("testing/fake_eso.lua"), setup]
    paths += repo.manifest_files() + [sim]
    if not _load(repo, lua, paths):
        return False
    print("%-20s %d checks passed (%s)" % (addon, lua.eval("TEST_PASSED"), os.path.basename(sim)))
    return True


def main(repo, suites=(), sims=(), extra_checks=()):
    """suites: (namespace, extra files, test files); sims: (addon, setup, sim); extra_checks:
    functions returning True on success. Exits non-zero on any failure."""
    failures = compile_all(repo)
    for f in failures:
        print("syntax: " + f)
    ok = not failures
    for namespace, extra, tests in suites:
        ok = run_suite(repo, namespace, extra, tests) and ok
    for addon, setup, sim in sims:
        ok = run_sim(repo, addon, setup, sim) and ok
    for check in extra_checks:
        ok = check() and ok
    if not ok:
        sys.exit(1)
    print("all tests passed")
