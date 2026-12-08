"""The core's own tests: planner, XP model and other pure modules, and the XP import tool.

Usage: py -3 tests/run.py   (from the core repo; needs lupa)
Each addon repo runs these modules again, with its own tests, through core/testing/harness.py.
"""

import os
import sys
import tempfile
from pathlib import Path

CORE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(CORE, "testing"))
sys.path.insert(0, os.path.join(CORE, "tools"))
import harness  # noqa: E402
from lupa.lua51 import LuaRuntime  # noqa: E402

SAMPLE_SV = """SampleTrainer_SV =
{
    ["Default"] =
    {
        ["@someone"] =
        {
            ["$AccountWide"] =
            {
                ["xp"] = { ["samples"] = {
                    ["L10"] = { ["xp"] = 3900, ["n"] = 3, ["rank"] = 12 },
                    ["L20"] = { ["xp"] = 7800, ["n"] = 1 },
                    ["CP10"] = { ["xp"] = 19500.4, ["n"] = 1 },
                    ["L30"] = { ["xp"] = 0, ["n"] = 0 },
                } },
            },
        },
        ["@other"] = { ["$AccountWide"] = { ["xp"] = { ["samples"] = {
            ["L10"] = { ["xp"] = 3900, ["n"] = 1 },
        } } } },
    },
}
"""

SAMPLE_DEFAULTS = """local NS = TrainerCore_Target
NS.XP_DEFAULTS = {
    ["L10"] = 3000,
    ["L20"] = 6000,
    ["L30"] = 9000,
    -- BEGIN IMPORTED (test)
    ["CP5"] = 111, -- 1 sample(s)
    -- END IMPORTED
}
"""

SAMPLE_MANIFEST = """## Title: Sample Trainer
## SavedVariables: SampleTrainer_SV
Namespace.lua
"""


def test_import_xp():
    """import_xp.py keeps the built-in values, reports the ratio, adds only missing keys."""
    import import_xp
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp) / "repo"
        root.mkdir()
        (root / "SampleTrainer.txt").write_text(SAMPLE_MANIFEST, encoding="utf-8")
        (root / "XpDefaults.lua").write_text(SAMPLE_DEFAULTS, encoding="utf-8")
        sv_dir = Path(tmp) / "sv"
        sv_dir.mkdir()
        (sv_dir / "SampleTrainer.lua").write_text(SAMPLE_SV, encoding="utf-8")
        addon, global_name = import_xp.addon_of(root)
        merged = import_xp.samples_from(sv_dir / "SampleTrainer.lua", global_name)
        out, ratio, added = import_xp.write_defaults(merged, root, report=lambda *_: None)

        def load():
            lua = LuaRuntime()
            lua.execute("T = {} TrainerCore_Target = T")
            lua.execute(out.read_text(encoding="utf-8"))
            return lua.eval("T.XP_DEFAULTS")
        table = load()
        import_xp.main([str(sv_dir)], root)  # the command itself, run twice in total
        again = load()
        checks = [
            ((addon, global_name) == ("SampleTrainer", "SampleTrainer_SV"), "addon and saved variables from the manifest"),
            (abs(ratio - 1.3) < 1e-9, "median of measured / built-in"),
            (table["L10"] == 3000 and table["L20"] == 6000, "built-in values kept"),
            (table["CP10"] == 19500, "missing key added (samples are base XP), rounded"),
            (table["CP5"] == 111, "earlier imports kept"),
            (table["L30"] == 9000, "empty samples ignored"),
            (added == ["CP10"], "reports what it added"),
            (again["CP10"] == 19500 and again["CP5"] == 111 and again["L10"] == 3000, "idempotent"),
            (out.read_text(encoding="utf-8").count("END IMPORTED") == 1, "markers kept once"),
        ]
    bad = [msg for ok, msg in checks if not ok]
    for msg in bad:
        print("import_xp: " + msg)
    if not bad:
        print("%-20s %d checks passed (import_xp.py)" % ("tools", len(checks)))
    return not bad


if __name__ == "__main__":
    repo = harness.Repo(CORE, core=".")
    harness.main(repo, suites=[("TrainerCoreTest", [], ["tests/core_test.lua", "tests/planner_test.lua"])],
                 extra_checks=[test_import_xp])
