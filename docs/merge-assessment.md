# One addon or two? — merge assessment

> Written when both addons lived in one repo (first named FrugalAlchemy / FrugalProvisioning). Since
> 2026-12-07 each addon has its own repo with this core as a submodule, so paths here are older.

Written by a separate agent after reading `analysis-alchemy.md` and `analysis-provisioning.md` (condensed).

## Shared vs specific
Shared (~1,300–1,400 lines): skill line / rank / XP reading; breakpoint table from passive ranks (generic over a
list of passive ability ids — alchemy 1, provisioning 2); skill-point spending through the allocator; LibPrice
adapter and price policy; station craft loop / state machine; segment arithmetic; XP calibration store;
pre-flight report, plan window, slash commands, settings.

Alchemy only (~500–650): solvent ids, reagent trait table, pair search, `GetAlchemyResultInspiration` predictor,
UNCRAFTABLE block / n=1 on unknown results, potion vs poison.

Provisioning only (~1,200–1,500): recipe catalogue via LibCharacterKnowledge, second passive (Recipe Quality),
XP model with calibration crafts (nothing predicts provisioning XP), vendor stock learning and `BuyStoreItem`,
recipe learning via `CallSecureProtected("UseItem")`, greedy fill with recipe-purchase amortisation.

Alchemy is ~70% shared code; provisioning ~50%, roughly twice as big and much less verified.

## Options
- **(a) One addon** — simplest to maintain, but forces LibCharacterKnowledge on alchemy-only users and couples a
  nearly-ready alchemy half to a riskier provisioning half. A combined plan window gains little: each plan only
  matters at its own station.
- **(b) Two addons, duplicated code** — ~1,300 lines maintained twice; fixes drift. No.
- **(c) Two addons + shared library** — ESOUI convention, but a third download and lockstep releases for a
  library nobody else will use. Too heavy.
- **(d) Two addons, shared `core/` copied into each at build time under each addon's namespace** — users see two
  independent addons (like the DailyAlchemy / DailyProvisioning pair); each has exactly its dependencies, settings
  and slash command, and ships on its own. Single source of truth, core tests run once. Cost: a small build step.

## Recommendation: (d)
Deciding factors: different dependencies and very different maturity. If one addon is wanted later, the core is
already separate, so merging is cheap.

## Names
**Update 2026-12-02:** renamed to AlchemyTrainer / ProvisioningTrainer (`/alchtrain`, `/provtrain`, and a
shared `/train`), the user's choice. The original reasoning follows.

Checked against installed addons, SavedVariables and every registered slash command (taken: `/ascent`, `/cs`,
`/qm`, `/fl`, `/fv`, `/pa*`). ESOUI itself could not be checked offline.
1. **FrugalAlchemy / FrugalProvisioning** — `/falch`, `/fprov`. States the "as cheaply as possible" goal. **Picked.**
2. ThriftyAlchemist / ThriftyChef — two different shapes; "Chef" omits drinks.
3. AlchemyDrill / ProvisioningDrill — too close to "AlchemyAscent".
4. Journeyman (single addon) — `/jman alch|prov`.
Rejected: "Daily…"/"Lazy…" (existing families), "Penny" (collides with `/pa*`).
