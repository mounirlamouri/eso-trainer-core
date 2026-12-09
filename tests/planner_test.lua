local NS = TrainerCoreTest
local Planner = NS.Planner

-- A skill line where every rank needs 100 XP, one passive with ranks unlocking at 1, 10, 20.
local function baseInput()
    return {
        currentRank = 1, currentXP = 0, maxRank = 30,
        rankStartXP = linearRanks(30, 100),
        passives = { { key = "solvent", name = "Solvent Proficiency", purchased = 1, level = 1,
            ranks = { [1] = { lineRank = 1 }, [2] = { lineRank = 10 }, [3] = { lineRank = 20 } } } },
        pointsAvailable = 5,
        candidates = {
            { key = "t1", label = "Tier 1", xp = 10, xpSource = "measured",
              ingredients = { { id = 1, qty = 1 } }, requires = { solvent = 1 } },
            { key = "t2", label = "Tier 2", xp = 25, xpSource = "measured",
              ingredients = { { id = 2, qty = 1 } }, requires = { solvent = 2 } },
            { key = "t3", label = "Tier 3", xp = 50, xpSource = "estimate",
              ingredients = { { id = 3, qty = 1 } }, requires = { solvent = 3 } },
        },
        prices = { [1] = 10, [2] = 20, [3] = 30 },
        owned = {},
        ownedValue = 1,
    }
end

-- 1. Segments split at the breakpoints and use the newly unlocked tier.
do
    local plan = Planner.Run(baseInput())
    check(plan.complete, "plan complete")
    eq(#plan.segments, 3, "three segments")
    eq(plan.segments[1].fromRank, 1, "seg1 from")
    eq(plan.segments[1].toRank, 10, "seg1 to")
    eq(plan.segments[1].steps[1].candidate.key, "t1", "seg1 uses tier 1")
    eq(plan.segments[1].steps[1].crafts, 90, "900 XP / 10")
    eq(plan.segments[2].buys[1].rank, 2, "buys rank 2 at 10")
    eq(plan.segments[2].steps[1].candidate.key, "t2", "seg2 uses tier 2 (0.8g/XP < 1g/XP)")
    eq(plan.segments[2].steps[1].crafts, 40, "1000 XP / 25")
    eq(plan.segments[3].steps[1].candidate.key, "t3", "seg3 uses tier 3")
    eq(plan.segments[3].steps[1].crafts, 20, "1000 XP / 50")
    eq(plan.points.needed, 2, "two points")
    eq(plan.points.short, 0, "none short")
    eq(plan.totals.gold, 90 * 10 + 40 * 20 + 20 * 30, "total gold")
    eq(plan.estimated, 1, "one estimated segment")
    eq(#plan.shoppingList, 3, "three items to buy")
    local next = Planner.NextAction(plan)
    eq(next.step.candidate.key, "t1", "next action crafts tier 1")
    eq(#next.buys, 0, "nothing to spend yet")
end

-- 2. Overshoot carries into the next segment.
do
    local input = baseInput()
    input.candidates[1].xp = 7 -- 900/7 = 128.6 -> 129 crafts = 903 XP, 3 over
    local plan = Planner.Run(input)
    eq(plan.segments[1].steps[1].crafts, 129, "ceil crafts")
    eq(plan.segments[2].steps[1].crafts, 40, "segment 2 still needs 997 -> 40 crafts")
end

-- 3. An expensive new tier is not used when the old one is cheaper per XP.
do
    local input = baseInput()
    input.prices[2] = 100 -- 4g/XP vs 1g/XP
    local plan = Planner.Run(input)
    eq(plan.segments[2].steps[1].candidate.key, "t1", "keeps tier 1 when tier 2 is dear")
    -- Rank 2 is still needed (rank 3 comes after it) but nothing uses it before rank 20: it is
    -- bought there, with rank 3, not at 10.
    eq(#plan.segments[2].buys, 0, "no point spent at 10 for a tier that is not used")
    eq(#plan.segments[3].buys, 2, "ranks 2 and 3 bought together at 20")
    eq(plan.segments[3].buys[1].rank, 2, "in order: rank 2 first")
    eq(plan.points.needed, 2, "still two points")
end

-- 4. Missing skill points: the plan keeps going on the tiers it can reach.
do
    local input = baseInput()
    input.pointsAvailable = 1
    local plan = Planner.Run(input)
    eq(plan.points.needed, 2, "still needs two")
    eq(plan.points.short, 1, "one short")
    eq(plan.segments[3].buys[1].bought, false, "rank 3 not bought")
    eq(plan.segments[3].steps[1].candidate.key, "t2", "falls back to tier 2")
    check(#plan.warnings >= 1, "warns about points")
end

-- 5. Owned stock: valued at market by default, free when ownedValue = 0.
do
    local input = baseInput()
    input.owned = { [1] = 50 }
    local plan = Planner.Run(input)
    eq(plan.segments[1].steps[1].crafts, 90, "one step")
    eq(plan.segments[1].steps[1].gold, 40 * 10, "buys only the missing 40")
    eq(plan.segments[1].steps[1].value, 50 * 10, "owned valued at market")

    input.ownedValue = 0
    input.owned = { [1] = 30 }
    input.prices[1] = 50 -- tier 1 now dearer per XP than tier 2, but 30 are free
    input.currentRank = 10
    input.currentXP = 900
    input.passives[1].purchased = 2
    input.passives[1].level = 2
    plan = Planner.Run(input)
    local steps = plan.segments[1].steps
    eq(steps[1].candidate.key, "t1", "free stock first")
    eq(steps[1].crafts, 30, "uses all 30 owned")
    eq(steps[1].gold, 0, "free")
    eq(steps[2].candidate.key, "t2", "then the cheaper bought tier")
    eq(steps[2].crafts, 28, "(1000 - 300) / 25")
end

-- 6. One-off purchases (recipes) are bought only when they pay for themselves.
do
    local input = baseInput()
    input.passives = {}
    input.candidates = {
        { key = "known", label = "Known", xp = 10, ingredients = { { id = 1, qty = 1 } } },
        { key = "buy", label = "Buyable", xp = 10, ingredients = { { id = 2, qty = 1 } },
          oneOff = { id = 99, cost = 500, label = "Recipe" } },
    }
    input.prices = { [1] = 10, [2] = 5 } -- saves 5g per craft; 290 crafts to rank 30 -> saves 1450 > 500
    local plan = Planner.Run(input)
    eq(plan.segments[1].steps[1].candidate.key, "buy", "recipe pays off")
    eq(#plan.oneOffs, 1, "one recipe bought")
    eq(plan.totals.gold, 500 + 290 * 5, "total includes recipe once")

    input.prices[2] = 9 -- saves 290g < 500g
    plan = Planner.Run(input)
    eq(plan.segments[1].steps[1].candidate.key, "known", "recipe does not pay off")
    eq(#plan.oneOffs, 0, "nothing bought")

    input.alreadyAcquired = { 99 }
    plan = Planner.Run(input)
    eq(plan.segments[1].steps[1].candidate.key, "buy", "already acquired costs nothing more")
    eq(#plan.oneOffs, 0, "not bought twice")
end

-- 7. Unpriced items: usable from stock only.
do
    local input = baseInput()
    input.prices[1] = nil
    local plan = Planner.Run(input)
    check(not plan.complete, "segment 1 has no priced option")
    check(#plan.warnings >= 1, "warning given")

    input.owned = { [1] = 1000 }
    plan = Planner.Run(input)
    check(plan.complete, "owned stock covers it")
    check(plan.segments[1].unpricedOwned, "flags the unpriced owned item")
end

-- 8. Already at the cap.
do
    local input = baseInput()
    input.currentRank = 30
    input.currentXP = 2900
    local plan = Planner.Run(input)
    check(plan.complete, "complete")
    eq(#plan.segments, 0, "nothing to do")
end

-- 9. Passive ranks that unlocked before now but were never bought are bought first.
do
    local input = baseInput()
    input.currentRank = 15
    input.currentXP = 1400
    local plan = Planner.Run(input)
    eq(plan.segments[1].buys[1].rank, 2, "catch-up purchase")
    eq(plan.segments[1].steps[1].candidate.key, "t2", "uses it immediately")
    local next = Planner.NextAction(plan)
    eq(#next.buys, 1, "point due now")
end

-- 10. Report renders without errors.
do
    local plan = Planner.Run(baseInput())
    local lines = NS.Report.Full(plan, { currentRank = 1, maxRank = 30 }, { title = "Test" })
    check(#lines > 8, "report has lines")
end

-- Once-only bonus XP (alchemy: each reagent trait a pair teaches on its first craft): it lowers the
-- crafts of the step that earns it; a key already earned by an earlier step earns nothing again.
do
    local input = baseInput()
    input.candidates[1].bonuses = { { key = "A:x", xp = 50 }, { key = "B:x", xp = 45 } }
    input.candidates[2].bonuses = { { key = "A:x", xp = 50 }, { key = "C:y", xp = 100 } }
    local plan = Planner.Run(input)
    local s1, s2 = plan.segments[1].steps[1], plan.segments[2].steps[1]
    eq(s1.candidate.key, "t1", "tier 1 first")
    eq(s1.bonusXp, 95, "both keys earned on the first step")
    eq(s1.crafts, 81, "900 XP - 95 bonus = 805 -> 81 crafts instead of 90")
    eq(s2.bonusXp, 100, "tier 2 earns only its new key (A:x was earned already)")
    eq(s2.crafts, 36, "1000 XP - 100 bonus = 900 -> 36 crafts instead of 40")
    local text = NS.Report.Full(plan, { currentRank = 1, maxRank = 30 })
    local shown = false
    for _, l in ipairs(text) do if l:find("+ 95 XP from traits learned", 1, true) then shown = true end end
    check(shown, "the report shows the bonus")
end
