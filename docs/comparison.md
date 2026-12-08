# Comparison with the earlier attempts

> Written when both addons lived in one repo (first named FrugalAlchemy / FrugalProvisioning). Since
> 2026-12-07 each addon has its own repo with this core as a submodule, so paths here are older.

The plan and implementation here were written without reading the earlier sessions' work
(`C:/src/eso-alchemy-ascent` — AlchemyAscent, `C:/src/eso-provisioneer` — Provisioneer). After that
work was finished, both repos and AlchemyAscent's saved variables were read to judge it. This is
the result.

## Where this work is stronger

| Topic | Earlier | Here |
|---|---|---|
| One addon or two, names | Two unrelated addons, names follow no pattern (AlchemyAscent, Provisioneer) | Two addons with a shared `core/` (planner, pricing, skills, station loop, commands, window), named on one pattern: AlchemyTrainer `/alchtrain`, ProvisioningTrainer `/provtrain` |
| **Recipe Improvement cap** | Provisioneer hard-codes rank → level cap `{19, 29, 39, 49, ?, ?}` from UESP | Treats the cap as the passive rank. **Your own characters' data agrees with this, not with the table.** CraftStore's saved variables record `GetNonCombatBonus(NON_COMBAT_BONUS_PROVISIONING_LEVEL) = 6` for rank-50 provisioners and `1` at ranks 2 and 8. They also record alchemy level 3 at line rank 20. With Provisioneer's table, a rank-1 character would be modelled at cap 19 against requirements that run 1–6. |
| Recipe catalogue | Provisioneer sweeps item ids to build a scroll index | LibCharacterKnowledge's list of recipe ids plus the engine's item-link functions, which also work for recipes not yet learned |
| Testing | Pure-logic unit tests, plus loading every file against stubs | The same, plus a **fake client that runs both addons end to end from rank 1 to 50** (`tests/fake_eso.lua`, `tests/sim_*.lua`): spending points, buying and learning recipes, restocking. It caught real bugs, e.g. a newly unlocked solvent never being chosen (below). |
| Unknown recipes | Provisioneer adds at most three per segment, chosen by trying each | Recipe price amortised over the XP the recipe covers, re-planned until stable. A recipe that pays off across several segments is bought once. |
| Merchants | Both buy recipes at a vendor | Also remembers each merchant's stock account-wide, and groups the shopping list to visit as few places as possible (greedy set cover) |

## Where the earlier work was ahead, and what was adopted from it

- **Trait-discovery bonus (AlchemyAscent).** `GetAlchemyResultInspiration` quotes a pair that would
  teach a trait with a once-only bonus. This work recorded such quotes as the normal rate.
  **Adopted:** predictions are now recorded only when the result is already known.
- **Solvent Proficiency lookup fallback (AlchemyAscent).** It finds the passive as "the alchemy passive
  with the most ranks". **Adopted** as a fallback behind `GetTradeskillLevelPassiveAbilityId`.
- **Dry run (`/ascent run dry`).** **Adopted** as `/alchtrain dry` and `/provtrain dry`.
- **The real tier → rank mapping.** AlchemyAscent's saved variables show the client reporting Solvent
  Proficiency ranks 1,1,2,3,4,(5),6,7,8 for the nine tiers: rank 1 opens two tiers. This work already
  read that from the client at runtime. The simulation now uses the real mapping, which exposed
  the next item.
- **Guesses that hide better options.** AlchemyAscent's lesson was that an unscaled guess quoted a
  real user 20,000 crafts. Here the related failure showed up in simulation: a newly unlocked tier
  guessed below an already-measured tier is never bought, so it is never measured. **Fixed** in both
  addons: guesses are anchored to measured lower tiers and levels. A regression check was added and
  confirmed to fail without the fix.
- **Localisation (Provisioneer).** Not done here; all strings are inline English, as in AlchemyAscent.

## Where the two differ in judgement (left as is, worth your call)

- **Owned items.** Provisioneer treats owned ingredients as free. Here they are valued at market price
  by default (`set ownedValue 0` makes them free), so rare reagents are not burned. Either reading of
  "cheapest" is defensible.
- **Plans before any measurement.** AlchemyAscent refuses to plan until one tier is measured. Here
  the plan is always shown. When nothing is measured, it opens with a warning that counts and cost
  are a rough guess.
- **Provisioning XP model.** Provisioneer assumes XP depends on recipe level alone (a ruling you gave
  that session). Here XP is keyed by level and result quality. That is safe if quality turns out not
  to matter, since both measurements would then agree.

## Not verified anywhere yet

Nothing in any of the three addons has crafted in the real client. The first in-game session should
use `dry` before `start`, on a character with a spare point. These are open: XP formulas, whether
skill points can be spent while a station is open, whether `GetAlchemyResultInspiration` answers
away from a station (AlchemyAscent's first run got nothing), and LibCharacterKnowledge's load timing.
