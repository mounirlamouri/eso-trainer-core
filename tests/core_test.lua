local NS = TrainerCoreTest
local Core = NS.Core

eq(Core.FormatGold(0), "0g", "zero")
eq(Core.FormatGold(1234567), "1,234,567g", "thousands")
eq(Core.FormatGold(999), "999g", "no separator")
eq(Core.FormatGold(-1500), "-1,500g", "negative")
eq(Core.FormatGold(nil), "?", "nil")
eq(Core.FormatNumber(12345.4), "12,345", "number")

local t = Core.ApplyDefaults({ a = 1, sub = { x = 1 } }, { a = 2, b = 3, sub = { x = 2, y = 4 }, new = { z = 5 } })
eq(t.a, 1, "keeps existing")
eq(t.b, 3, "adds missing")
eq(t.sub.x, 1, "keeps nested")
eq(t.sub.y, 4, "adds nested")
eq(t.new.z, 5, "copies table")

local words = Core.SplitWords("  set  ownedValue 0.5 ")
eq(#words, 3, "split count")
eq(words[2], "ownedValue", "split word")

-- XpModel
local store = {}
local model = NS.XpModel.New(store)
eq(model:Get("a"), nil, "no sample")
model:Record("a", 100)
eq(model:Get("a"), 100, "first sample")
model:Record("a", 200)
eq(model:Get("a"), 150, "average of two")
model:Record("b", 0)
eq(model:Get("b"), nil, "zero ignored")
eq(#model:Keys(), 1, "one key")
model:Forget("a")
eq(model:Get("a"), nil, "forgotten")

-- Built-in values sit behind measurements.
local withDefaults = NS.XpModel.New({}, { k = 50 })
local xp, info = withDefaults:Get("k")
eq(xp, 50, "built-in value")
eq(NS.XpModel.SourceOf(info), "built-in", "labelled built-in")
eq(withDefaults:GetMeasured("k"), nil, "not measured")
withDefaults:Record("k", 80)
xp, info = withDefaults:Get("k")
eq(xp, 80, "measurement wins")
eq(NS.XpModel.SourceOf(info), "measured", "labelled measured")
eq(#withDefaults:Keys(), 1, "key listed once")

-- Samples are stored as base XP (the character's bonus divided out) and returned with the current
-- character's bonus, so characters with different bonuses share them.
local bonus = 1.3
local boosted = NS.XpModel.New({}, { a = 100, b = 200, c = 300, d = 1000 }, function() return bonus end)
eq(boosted:Get("d"), 1300, "built-in value scaled by the bonus")
eq(boosted:Calibration(), nil, "nothing to compare yet")
boosted:Record("a", 130)
boosted:Record("b", 260)
boosted:Record("c", 600) -- an outlier (a wrong table entry) does not move the median much
check(math.abs(boosted.store.samples.a.xp - 100) < 1e-9, "stored without the bonus")
eq(boosted:Get("a"), 130, "returned with it")
local ratio, n = boosted:Calibration()
eq(n, 3, "three keys with both")
check(math.abs(ratio - 1) < 1e-9, "median measured / built-in")
xp, info = boosted:Get("d")
eq(info.base, 1000, "base kept")
check(info.builtIn, "still labelled built-in")
bonus = 1
eq(boosted:Get("a"), 100, "another character without the bonus sees base XP")
local noBonus = NS.XpModel.New({}, nil)
eq(noBonus:Boost(), 1, "no bonus function: x1")
-- The batch that reaches the top rank is cut short by the cap: not recorded, and dropped if stored.
local capped = NS.XpModel.New({ version = 2, samples = { old = { xp = 17984, n = 1, rank = 50 }, ok = { xp = 5, n = 1, rank = 49 } } })
eq(capped.store.samples.old, nil, "a stored sample from rank 50 is dropped")
check(capped.store.samples.ok ~= nil, "others kept")
capped:Record("new", 900, { rank = 50 })
eq(capped.store.samples.new, nil, "not recorded at rank 50")
-- Version 1 stores held XP with bonuses mixed in: dropped on upgrade.
local old = { samples = { k = { xp = 5, n = 1 } } }
NS.XpModel.New(old, nil)
eq(next(old.samples), nil, "old samples dropped")
eq(old.version, 2, "store upgraded")

-- The shared /train command: which addon a line goes to.
do
    local Pick = NS.SharedSlash.Pick
    local alch = { name = "A", words = { "alch", "alchemy" }, craftingType = 4 }
    local prov = { name = "P", words = { "prov", "provisioning" }, craftingType = 5 }
    local both = { alch, prov }
    local e, rest = Pick(both, "alch plan 30", 0)
    check(e == alch and rest == "plan 30", "named craft, word removed")
    e, rest = Pick(both, "PROVISIONING buy", 0)
    check(e == prov and rest == "buy", "long name, any case")
    e, rest = Pick(both, "start 30", 5)
    check(e == prov and rest == "start 30", "at a cooking fire: provisioning")
    e = Pick(both, "plan", 0)
    eq(e, nil, "two addons, no station, no name: ask")
    e = Pick(both, "", 0)
    eq(e, nil, "nothing typed: ask")
    e, rest = Pick({ alch }, "plan", 0)
    check(e == alch and rest == "plan", "one addon: always it")
    e, rest = Pick({ alch }, "alch", 0)
    check(e == alch and rest == "", "the craft word alone")
end
