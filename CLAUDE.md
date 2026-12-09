# Trainer core — working notes

Shared code of the Trainer addons (AlchemyTrainer, ProvisioningTrainer; a mount trainer is planned).
Each addon repo holds this repo as the `core/` submodule; the build copies the manifest-listed files
into the addon. Split on 2026-12-07 from the former monorepo C:/src/eso-frugal (kept locally, not
pushed), where the addons were first called FrugalAlchemy / FrugalProvisioning.

## Commands
```bash
py -3 tests/run.py   # core unit tests (planner, XP model, /train picker) + import_xp tool test
```
From an addon repo: `py -3 tests/run.py`, `py -3 core/tools/check_api.py`,
`py -3 core/tools/build.py [--install|--zip]`, `py -3 core/tools/import_xp.py`.

## Rules
- Core files bind `local NS = TrainerCore_Target` at load. Each addon's `Namespace.lua` sets it first;
  its `Main.lua` clears it last. Do not add `...`-based tricks: ESO passes nothing to addon files.
- `logic/*` must stay free of game calls in the functions the unit tests use: they load into bare Lua.
- `testing/fake_eso.lua` is a fake client that runs a whole addon; new game calls in glue code need a
  fake there. It must not name any addon: `FAKE.Boot(name)` records which addon runs.
- The tools find the addon from its manifest (the root `.txt` with `## Title:`): its name, saved
  variables and file list. Nothing in the core may hard-code an addon name.
- A change here must keep every addon repo's tests passing; bump the submodule in each.
- Commands: each addon has its own slash command; `/train` is shared: `Commands.Init` registers the
  addon in the `TrainerSlash` global and the first addon installs one dispatcher (as `/trainer` if
  another addon owns `/train`); `logic/SharedSlash.lua` picks the addon (named, only one, or station).

## Facts relied on
- XP sources, in priority order: sample measured on the account > the addon's `XpDefaults.lua`
  (built in, "built-in", firm for the planner) > estimate. `XpModel` stores samples as base XP
  (observed / bonus) and returns base x bonus; `Calibration()` (median measured/built-in) only
  reports. A craft that ends at rank 50 is not recorded (XP is cut at the cap).
- The bonus is read by `Bonus.lua`: ESO Plus, Orc (race id 3), champion skill 72 (Inspiration Boost,
  15 points a stage, 3 stages); additive (UESP).
- LibPrice must be asked for market sources only; unfiltered it falls back to the NPC sell price. It
  ignores the order sources are requested in (always MM, ATT, TTC), so `Prices.lua` asks each on its
  own: TTC, then ATT, then MM (the user finds MM often wrong for alchemy items).
- Skill points are spent through `skillData:GetPointAllocator():Purchase()/IncreaseRank()` in
  purchase-only mode (works in game). The planner keeps only passive ranks a planned craft needs and
  buys each where it is first needed (`pruneBuys`). Candidates may carry once-only `bonuses`
  ({ key, xp }): XP earned on the first craft of a candidate listing a key not yet earned (alchemy:
  traits a pair teaches), so steps need fewer crafts.
- The top rank has no XP extents of its own: `Skill.Progress` reads each rank's next-rank start.
- Crafting skill lines exist for every character from the start: a brand-new character gets a plan
  without ever using a station (user, 2026-12-08). Do not add "use the station first" guards.
- `testing/fake_eso.lua` uses UESP's real per-rank XP totals.
- `## APIVersion` in addon manifests must come from `/eso-addon-dev:check-api-version`.

## Design status
Choices that are mine, not the user's: owned items valued at market by default, plans shown before
any XP is measured (with a warning). Ask before building on these.
