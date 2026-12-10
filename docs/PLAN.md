# Plan — AlchemyTrainer and ProvisioningTrainer

> Written when both addons lived in one repo (first named FrugalAlchemy / FrugalProvisioning). Since
> 2026-12-07 each addon has its own repo with this core as a submodule, so paths here are older.

Two ESO PC addons that level the Alchemy and Provisioning skill lines to 50 as cheaply as possible, from one
repo with a shared `core/`. See `analysis-alchemy.md`, `analysis-provisioning.md` and `merge-assessment.md` for
the research behind each decision; API claims there carry file:line citations into `C:/src/esoui`.

## Decisions

| Topic | Decision | Why |
|---|---|---|
| One or two addons | Two, sharing `core/` copied in at build time | Different dependencies and maturity; see merge-assessment.md |
| Names | AlchemyTrainer (`/alchtrain`), ProvisioningTrainer (`/provtrain`) | Pattern "<Skill line>Trainer", plus a shared `/train` (renamed from Frugal… on 2026-12-02) |
| Core namespace | Each addon's `Namespace.lua` sets `TrainerCore_Target` to its own table; core files bind `local NS = TrainerCore_Target` at load | ESO passes no `...` to files; copied core files stay byte-identical (drift is a diff) |
| Manifest | `.txt`, `## APIVersion: 101051` (live; the mirror's PTS branch is older than live) | Keyboard UI only, so PC-only |
| Prices | LibPrice `ItemLinkToPriceGold(link, "mm", "att", "ttc")`; nil = unpriced | Unfiltered LibPrice falls back to the NPC vendor price and makes items look free |
| Owned items | Valued at market price by default (opportunity cost), owned stock used before buying; setting `ownedValue` 0..1 (0 = owned items are free) | Market pricing keeps rare reagents from being burned; the setting is the "adapt to what I have" knob |
| XP per craft | Measured > saved samples (account-wide) > estimate; every plan line says which | No API predicts provisioning XP; alchemy's predictor needs owned stacks |
| Breakpoints | Read from the passives' rank data (`GetRankData(r):GetLineRankNeededToUnlock()`), never hard-coded | Survives patches |
| XP thresholds | `GetSkillLineRankXPExtents` for every rank up to 50 | Future ranks are readable in advance |
| Skill points | Spent through ZOS's own allocator in purchase-only mode; setting `spendPoints` = auto (default, per the request) / confirm / never | Nothing on that path is protected; the allocator keeps ZOS state in sync |
| Crafting | Own small loop, not LibLazyCrafting | Must stop at each breakpoint, spend a point and re-plan; LLC's queue is static and shared with writ addons |
| Alchemy traits | Embedded table generated from LibAlchemy's data (38 reagents); pair validity = "shares any trait"; the game's own preview (`GetAlchemyResultingItemLink`) is the final check before each craft | Never craft an UNCRAFTABLE (inert) result |
| Recipe catalogue | LibCharacterKnowledge `GetItemIdsForCategory(ITEM_CATEGORY_RECIPE)` + engine item-link functions | Only source of unknown-recipe ids |
| Recipe buying | Learn vendor stock when a store opens; at a store selling needed recipes, offer "buy all needed" (confirm dialog); learn bought recipes automatically | No offline vendor data exists; this works wherever the player shops |

## Shared planner (pure Lua, `core/logic/Planner.lua`)

Input: current cumulative XP, XP thresholds per rank, the breakpoints (passive ranks with the line rank that
unlocks each, plus point cost), points available, candidate crafts (ingredients, XP per craft, eligibility
predicate on passive ranks, one-off cost such as an unknown recipe's price), item prices and owned stock.

1. Split the remaining XP into **segments** at each line rank where a planned passive rank unlocks, ending at 50.
2. At the start of each segment, buy every passive rank that unlocks there (if points allow; otherwise note the
   shortfall and keep planning with what is bought).
3. In each segment pick the eligible candidate with the lowest cost per XP for the whole segment:
   `crafts = ceil(xpNeeded / xpPerCraft)`, cost = owned units × ownedValue × price + bought units × price +
   one-off cost (amortised, see 5). Owned stock is consumed segment by segment.
4. Overshoot carries into the next segment.
5. One-off costs (recipes) are amortised over the XP the candidate covers in the plan; re-run the plan until
   the chosen set stops changing (≤ 4 passes).

Output: segments (rank range, passive ranks bought, candidate, crafts, XP, gold), shopping list (to buy vs owned),
totals (gold to spend, market value of owned items consumed), points needed vs available, warnings, and how many
segments rest on estimated XP.

## Alchemy specifics
- Candidates: each usable solvent (potion and poison) × each reagent pair sharing a trait. Only the cheapest
  valid pair per solvent matters because XP depends on the solvent (to be confirmed by measurement).
- Solvent eligibility: required Solvent Proficiency rank read from the solvent's item link at runtime.
- At the station: probe `GetAlchemyResultInspiration` for every owned solvent to replace estimates.
- Before each craft: preview must be KNOWN (or UNKNOWN → 1 iteration only); UNCRAFTABLE pauses the run.

## Provisioning specifics
- Two passives (Recipe Improvement for levels, Recipe Quality for green/blue/purple/gold).
- Candidates: every food/drink recipe (known or buyable with a price) at the cooking fire.
- XP: samples keyed by (level requirement, quality); estimates scale with both and are labelled; the first
  craft of an unmeasured class runs 1 iteration to calibrate.
- Store: learn stock on `EVENT_OPEN_STORE`; `/provtrain buy` (or the dialog) buys the needed recipes there and learns them.
- Pre-flight lists recipes still to buy, grouped by known vendor.

## Station loop (`core/Runner.lua`)
State machine driven by `EVENT_CRAFT_COMPLETED` / `EVENT_CRAFT_FAILED` / station end / non-combat bonus change:
pre-flight → (spend point if one is due) → craft a batch sized to the next breakpoint (clamped by the engine's
max iterations, a user batch cap and free bag slots) → re-plan → repeat; pause on anything unexpected.
Started with `/alchtrain start` / `/provtrain start` or the station's Start levelling button; optional auto-start when the station opens.

## Commands (both addons)
`plan` (full plan and total cost, works anywhere), `cost` (totals), `buy` (shopping list), `check` (pre-flight),
`start` / `stop` (at the station), `xp` (measured XP table), `dump` (breakpoints and data the API reports),
`set <option> <value>`. Provisioning adds `shop` (recipes to buy, grouped by vendor) and `vendors`.
`plan` also opens a scrollable text window.

## Testing
`py -3 tests/run.py`: loads the pure modules into Lua 5.1 (lupa) with no game API, runs unit tests for the
planner, pair search, provisioning candidates and XP model, and compiles every addon file to catch syntax
errors. `py -3 tools/build.py` assembles `build/AlchemyTrainer` and `build/ProvisioningTrainer` and checks every
manifest entry exists; `--install` copies them into the live AddOns folder.

## Not verifiable offline (needs the game)
XP formulas; whether skill-point spending works while the station is open; whether `GetAlchemyResultInspiration`
works away from a station; LibCharacterKnowledge timing; NPC recipe stock; everything the UI draws.
