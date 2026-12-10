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

## Repos and places (this PC)
- GitHub, all public, GPL-3.0: `mounirlamouri/eso-trainer-core` (this), `eso-alchemy-trainer`,
  `eso-provisioning-trainer`; clones in `C:/src/<name>`. The addon repos use the relative submodule
  URL `../eso-trainer-core`.
- Game folders: `~/Documents/Elder Scrolls Online/live/AddOns` (build `--install` copies
  there) and `.../live/SavedVariables` (`<Addon>.lua` saved data, `LibDebugLogger.lua` log).
- `C:/src/esoui`: clone of github.com/esoui/esoui, used by `check_api.py` and for API lookups. Its
  `pts` branch can lag: ESOUI's upload form and other addons' manifests show the real next version.
- Python is `py -3` (not `python3`); tests need `lupa`.

## Working with the user
- In-game checks: the user runs commands, then `/reloadui` so the game writes saved data. Everything
  the addons print or show in a window is also logged to LibDebugLogger (`Core.Log`), so read
  `SavedVariables/LibDebugLogger.lua` (table `LibDebugLoggerLog`; each entry's field [4] is the level,
  [5] the tag (the addon name), [6] the message, a table of parts for multi-line window text) and `SavedVariables/<Addon>.lua` instead of asking the
  user to copy text. Errors show in the same log.
- The user prefers few commands and small, plain features; commands were trimmed to plan, buy,
  start, info, price, set (+ provisioning's own). Removed on purpose, do not bring back: cost, check,
  dry, target (a rank on plan/buy/start does it), xp/dump/discover (all in info), stop (leaving the
  station stops), measure (built-in XP tables), spend (start spends), the debug setting, `/tr`.
- Commits: short messages that say what changed, no design rationale while the design is unsettled;
  end with the Co-Authored-By line. Commit when asked or after an agreed change; push only when the
  user says so (the repos are public).
- Prices: TTC first, then ATT, then MM by default (the user finds MM unreliable); the `priceOrder`
  setting "mm" gives LibPrice's own order, MM, ATT, TTC (the user's choice, 2026-12-10).
  A `## APIVersion` lists only versions the addon was tried on.

## Rules
- Core files bind `local NS = TrainerCore_Target` at load. Each addon's `Namespace.lua` sets it first;
  its `Main.lua` clears it last. Do not add `...`-based tricks: ESO passes nothing to addon files.
- `logic/*` must stay free of game calls in the functions the unit tests use: they load into bare Lua.
- `testing/fake_eso.lua` is a fake client that runs a whole addon; new game calls in glue code need a
  fake there. It must not name any addon: `FAKE.Boot(name)` records which addon runs.
- The tools find the addon from its manifest (the root `.txt` with `## Title:`): its name, saved
  variables and file list. Nothing in the core may hard-code an addon name.
- A change here must keep every addon repo's tests passing; bump the submodule in each.
- Settings panel (`Panel.lua`, LibAddonMenu-2.0, optional): one panel per addon, built from
  `Panel.Controls()`; an addon adds its own group through `NS.panelExtras`, placed before
  "Advanced". Price overrides: listed with market price, removed via dropdown + button or all at
  once; LibAddonMenu cannot hide controls, so they grey out when there are none.
- Commands: each addon has its own slash command; `/train` is shared: `Commands.Init` registers the
  addon in the `TrainerSlash` global and the first addon installs one dispatcher (as `/trainer` if
  another addon owns `/train`); `logic/SharedSlash.lua` picks the addon (named, only one, or station).

## Facts relied on
- XP sources, in priority order: sample measured on the account > the addon's `XpDefaults.lua`
  (built in, "built-in", firm for the planner) > estimate. `XpModel` stores samples as base XP
  (observed / bonus) and returns base x bonus; `Calibration()` (median measured/built-in) only
  reports. A craft that ends at rank 50 is not recorded (XP is cut at the cap).
- The bonus is read by `Bonus.lua`: ESO Plus, Orc (race id 3), champion skill 72 (Inspiration Boost,
  15 points a stage, 3 stages); additive (UESP). All three verified in game on 2026-12-10 (an Orc: +20%;
  a character with Inspiration Boost maxed: "3 of 3 stages", +40% with ESO Plus).
- LibPrice must be asked for market sources only; unfiltered it falls back to the NPC sell price. It
  ignores the order sources are requested in (always MM, ATT, TTC), so `Prices.lua` asks each on its
  own, in the `priceOrder` setting's order (`Prices.ORDERS`).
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
