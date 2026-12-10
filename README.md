# Trainer core

The shared code of the Trainer family of Elder Scrolls Online (PC) addons, which level a skill line
as cheaply as possible:

- [Alchemy Trainer](https://github.com/mounirlamouri/eso-alchemy-trainer) (`/alchtrain`)
- [Provisioning Trainer](https://github.com/mounirlamouri/eso-provisioning-trainer) (`/provtrain`)

**Players: install one of the addons above, not this.** It is not an addon or a library on its
own: each addon repo includes it as a git submodule at `core/`, and the build copies the files the
addon's manifest lists into the addon, so every addon ships self-contained.

## What is here

| Path | What it is |
|---|---|
| `*.lua` | game glue shared by the addons: chat commands (including the shared `/train`), settings and the settings panel, prices (LibPrice, TTC or MM first), skill line and passives, inspiration bonus, inventory, the station loop, the plan window |
| `logic/*.lua` | pure Lua, no game calls: the cheapest-path planner, the XP model, reports, the `/train` dispatcher |
| `testing/` | a fake ESO client (`fake_eso.lua`), test helpers and `harness.py`, which every addon's `tests/run.py` uses |
| `tests/` | the core's own tests |
| `tools/` | `build.py`, `check_api.py` and `import_xp.py`, run from an addon repo as `core/tools/...` |
| `docs/` | the design notes for the family |

## Using it in an addon repo
The addon sits at the repo root, with this repo at `core/`:
```
git submodule add ../eso-trainer-core core
```
- The addon's `Namespace.lua` sets `TrainerCore_Target` to the addon's table before any core file
  loads; its `Main.lua` clears it. The manifest lists the core files it needs as `core/...`.
- `py -3 core/tools/build.py [--install] [--zip]` builds `build/<Addon>`.
- `py -3 core/tools/check_api.py` checks every game global against a clone of
  [esoui/esoui](https://github.com/esoui/esoui) (default `C:/src/esoui`, or `$ESOUI_DIR`).
- `tests/run.py` in the addon repo calls `core/testing/harness.py`.

## Development
```
py -3 tests/run.py   # needs lupa: py -3 -m pip install lupa
```
After changing the core, update the submodule in each addon repo and run its tests too.

## Licence
GPL-3.0: see [LICENSE](LICENSE).
