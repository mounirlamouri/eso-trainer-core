-- A small fake of the ESO client, enough to load a whole Trainer addon and run it from rank 1 to
-- the cap: skill line XP, passives with ZOS-style point allocators, bags, prices (LibPrice), the
-- alchemy and provisioning crafting calls, events and zo_callLater. Rank XP totals and XP per
-- craft follow the published values; prices, recipes and unlock details are invented. The point is
-- to exercise the addon's own code paths.

FAKE = {
    station = 0, points = 0, xp = 0, maxRank = 50, starts = {},
    inventory = {}, prices = {}, lastInspiration = 0, handlers = {}, timers = {}, now = 0,
    passives = {}, bonus = {}, crafts = 0, printed = {},
}

-- Rank r starts at this cumulative XP: the game's crafting table (UESP, Online:Crafting#Inspiration),
-- the same for every crafting line to within a few points.
FAKE.starts = { 0, 640, 4635, 11555, 20455, 31015, 44055, 60415, 78375, 100255, 124655, 151555,
    180955, 211155, 242155, 274755, 308955, 344755, 384365, 427785, 473535, 521615, 572115, 625035,
    680595, 738795, 800075, 864435, 932095, 1003055, 1077755, 1156195, 1238595, 1324955, 1415935,
    1511535, 1611975, 1717255, 1833535, 1962135, 2097335, 2239135, 2388415, 2545175, 2709822,
    2882895, 3064735, 3255815, 3456575, 3667895 }

-- Constants --------------------------------------------------------------------------------
CRAFTING_TYPE_ALCHEMY = 4
CRAFTING_TYPE_PROVISIONING = 5
SKILL_TYPE_TRADESKILL = 8
NON_COMBAT_BONUS_ALCHEMY_LEVEL = 20
NON_COMBAT_BONUS_PROVISIONING_LEVEL = 21
NON_COMBAT_BONUS_PROVISIONING_RARITY_LEVEL = 22
NON_COMBAT_BONUS_ALCHEMY_THIRD_SLOT = 23
PROGRESS_REASON_TRADESKILL, PROGRESS_REASON_TRADESKILL_TRAIT = 31, 37
BAG_BACKPACK, BAG_BANK, BAG_SUBSCRIBER_BANK, BAG_VIRTUAL = 1, 2, 6, 5
INVENTORY_COUNT_BAG_OPTION_BACKPACK_AND_BANK_AND_CRAFT_BAG = 3
LINK_STYLE_DEFAULT, LINK_STYLE_BRACKETS = 0, 1
PROSPECTIVE_ALCHEMY_RESULT_KNOWN, PROSPECTIVE_ALCHEMY_RESULT_UNCRAFTABLE, PROSPECTIVE_ALCHEMY_RESULT_UNKNOWN = 1, 2, 3
ITEMTYPE_RECIPE, ITEMTYPE_DRINK, ITEMTYPE_FOOD = 29, 12, 4
PROVISIONER_SPECIAL_INGREDIENT_TYPE_NONE, PROVISIONER_SPECIAL_INGREDIENT_TYPE_FURNISHING = 0, 4
CURT_NONE, CURT_MONEY, CURRENCY_LOCATION_CHARACTER = 0, 1, 0
SKILL_POINT_ALLOCATION_MODE_PURCHASE_ONLY = 1
RESPEC_RESULT_SUCCESS = 0
SI_DIALOG_CONFIRM, SI_DIALOG_CANCEL = 1, 2
CT_LABEL = 1
for i, name in ipairs({ "EVENT_ADD_ON_LOADED", "EVENT_CRAFTING_STATION_INTERACT", "EVENT_END_CRAFTING_STATION_INTERACT",
    "EVENT_CRAFT_COMPLETED", "EVENT_CRAFT_FAILED", "EVENT_NON_COMBAT_BONUS_CHANGED", "EVENT_SKILL_POINTS_CHANGED",
    "EVENT_SKILL_RESPEC_RESULT", "EVENT_OPEN_STORE", "EVENT_CLOSE_STORE", "EVENT_BUY_RECEIPT", "EVENT_SKILL_XP_UPDATE", "EVENT_PLAYER_ACTIVATED" }) do
    _G[name] = 1000 + i
end

-- Events and timers --------------------------------------------------------------------------
EVENT_MANAGER = {}
function EVENT_MANAGER:RegisterForEvent(ns, event, fn)
    FAKE.handlers[event] = FAKE.handlers[event] or {}
    FAKE.handlers[event][ns] = fn
end
function EVENT_MANAGER:UnregisterForEvent(ns, event)
    if FAKE.handlers[event] then FAKE.handlers[event][ns] = nil end
end
function FAKE.Fire(event, ...)
    local list = {}
    for ns, fn in pairs(FAKE.handlers[event] or {}) do list[#list + 1] = fn end
    for _, fn in ipairs(list) do fn(event, ...) end
end
function zo_callLater(fn, ms)
    FAKE.timers[#FAKE.timers + 1] = { at = FAKE.now + (ms or 0), fn = fn }
end
-- Runs timers in time order until none are left (or a step limit).
function FAKE.Drain(limit)
    local steps = 0
    while #FAKE.timers > 0 and steps < (limit or 100000) do
        table.sort(FAKE.timers, function(a, b) return a.at < b.at end)
        local t = table.remove(FAKE.timers, 1)
        FAKE.now = math.max(FAKE.now, t.at)
        t.fn()
        steps = steps + 1
    end
    return steps
end

-- Misc client functions ----------------------------------------------------------------------
SLASH_COMMANDS = {}
CHAT_ROUTER = { AddSystemMessage = function(_, msg) FAKE.printed[#FAKE.printed + 1] = msg end }
function GetTimeStamp() return math.floor(FAKE.now / 1000) end
function zo_strformat(fmt, a) return tostring(a) end
function ZO_CreateStringId() end
function GetString() return "" end
function IsUnitInCombat() return false end
function GetUnitName() return "Merchant" end
function GetUnitZone() return "Zone" end
function GetPlayerActiveZoneName() return "Zone" end
ZO_SavedVars = { NewAccountWide = function(_, name, version, ns, defaults)
    _G[name] = _G[name] or {}
    return _G[name]
end }
function ZO_Dialogs_RegisterCustomDialog() end
function ZO_Dialogs_ShowDialog() FAKE.dialogShown = true end
function ZO_CraftingUtils_IsPerformingCraftProcess() return false end
function IsAwaitingCraftingProcessResponse() return false end
function GetCraftingInteractionType() return FAKE.station end

local function idOf(link) return tonumber(tostring(link):match("item:(%d+)")) or 0 end
FAKE.idOf = idOf
function GetItemLinkItemId(link) return idOf(link) end
function GetItemLinkName(link) return "Item" .. idOf(link) end
function GetItemLinkInventoryCount(link) return FAKE.inventory[idOf(link)] or 0 end
function GetCurrencyAmount() return FAKE.gold or 1000000 end
function GetNumBagFreeSlots() return 100 end
function HasCraftBagAccess() return true end
function GetBagSize() return 0 end
function GetItemId() return 0 end
function IsItemPlayerLocked() return false end
-- Everything lives in the craft bag (BAG_VIRTUAL, slot = item id).
function GetSlotStackSize(bag, slot)
    if bag == BAG_VIRTUAL then return FAKE.inventory[slot] or 0 end
    return 0
end
function FAKE.Use(id, n)
    assert((FAKE.inventory[id] or 0) >= n, "used more of item " .. id .. " than owned")
    FAKE.inventory[id] = FAKE.inventory[id] - n
end

-- Like the real LibPrice on PC: sources are tried in its own fixed order (MM, ATT, TTC), whatever
-- order they are requested in. FAKE.prices answer as MM unless FAKE.sourcePrices[source] is set.
local LIBPRICE_ORDER = { "mm", "att", "ttc" }
LibPrice = {
    ItemLinkToPriceGold = function(link, ...)
        local requested = {}
        for _, s in ipairs({ ... }) do requested[s] = true end
        local any = next(requested) ~= nil
        for _, s in ipairs(LIBPRICE_ORDER) do
            if not any or requested[s] then
                local p
                if FAKE.sourcePrices then
                    p = FAKE.sourcePrices[s] and FAKE.sourcePrices[s][idOf(link)]
                elseif s == "mm" then
                    p = FAKE.prices[idOf(link)]
                end
                if p then return p, s end
            end
        end
        return nil
    end,
    NPCPrice = function(link) return FAKE.npcPrices and FAKE.npcPrices[idOf(link)] and { npcPurchase = FAKE.npcPrices[idOf(link)] } or nil end,
}

-- Skills -----------------------------------------------------------------------------------------
local function rankOf(xp)
    local r = 1
    for i = 1, FAKE.maxRank do if xp >= FAKE.starts[i] then r = i end end
    return r
end
function FAKE.Rank() return rankOf(FAKE.xp) end

function GetSkillLineXPInfo() local r = rankOf(FAKE.xp) return FAKE.starts[r], FAKE.starts[r + 1] or FAKE.starts[r], FAKE.xp end
-- Like the real client: the top rank has no extents (there is no next rank), so it answers nil.
function GetSkillLineRankXPExtents(_, _, r)
    if not FAKE.starts[r + 1] then return nil end
    return FAKE.starts[r], FAKE.starts[r + 1]
end
function GetAvailableSkillPoints() return FAKE.points end
-- The addon manager: one entry, the booted addon, with the author its manifest declares
-- (FAKE.author, set by the test runner's caller or left nil).
function GetAddOnManager()
    return {
        GetNumAddOns = function() return 1 end,
        GetAddOnInfo = function() return FAKE.addon, FAKE.addon, FAKE.author or "test author" end,
    }
end

-- A LibAddonMenu-2.0 stand-in that keeps the registered panel: FAKE.lam = { name, panel, controls }.
-- Dropdowns with a reference become globals with UpdateChoices, like the real controls.
TEXT_TYPE_NUMERIC_UNSIGNED_INT = 3
CALLBACK_MANAGER = { callbacks = {} }
function CALLBACK_MANAGER:RegisterCallback(name, fn) self.callbacks[name] = self.callbacks[name] or {} table.insert(self.callbacks[name], fn) end
function CALLBACK_MANAGER:FireCallbacks(name, ...) for _, fn in ipairs(self.callbacks[name] or {}) do fn(...) end end
FAKE.lam = {}
LibAddonMenu2 = {
    RegisterAddonPanel = function(_, name, data)
        FAKE.lam.name, FAKE.lam.panel = name, { data = data }
        return FAKE.lam.panel
    end,
    RegisterOptionControls = function(_, name, controls)
        FAKE.lam.controls = controls
        local function walk(list)
            for _, c in ipairs(list) do
                if c.reference then
                    _G[c.reference] = { UpdateChoices = function(self, names, values) self.choices, self.values = names, values end }
                end
                if c.controls then walk(c.controls) end
            end
        end
        walk(controls)
    end,
}

-- A LibDebugLogger stand-in that keeps what is logged: FAKE.logged = { { tag, text } }.
-- Like the real one, it treats a first argument with a "%" token as a format.
FAKE.logged = {}
LibDebugLogger = { Create = function(_, tag)
    return { Info = function(_, fmt, ...)
        FAKE.logged[#FAKE.logged + 1] = { tag = tag, text = select("#", ...) > 0 and string.format(fmt, ...) or fmt }
    end }
end }
function GetCVar(name) return name == "language.2" and "en" or "" end

-- Inspiration bonuses: ESO Plus, race (3 = Orc), champion points per skill id, and an event bonus
-- the game does not expose. FAKE.Multiplier() is what a craft really gives over base XP.
FAKE.esoPlus, FAKE.race, FAKE.champion, FAKE.eventPercent = false, 1, {}, 0
function IsESOPlusSubscriber() return FAKE.esoPlus end
function GetUnitRaceId(unit) return unit == "player" and FAKE.race or 0 end
function GetNumPointsSpentOnChampionSkill(id) return FAKE.champion[id] or 0 end
function FAKE.Multiplier()
    local pct = (FAKE.esoPlus and 10 or 0) + (FAKE.race == 3 and 10 or 0)
        + 10 * math.min(3, math.floor((FAKE.champion[72] or 0) / 15)) + FAKE.eventPercent
    return 1 + pct / 100
end
function FAKE.SetBonus(esoPlus, race, championPoints, eventPercent)
    FAKE.esoPlus, FAKE.race, FAKE.champion[72], FAKE.eventPercent = esoPlus, race, championPoints, eventPercent or 0
    local ns = FAKE.addon and _G[FAKE.addon]
    if ns and ns.Bonus then ns.Bonus.Reset() end
end
function GetNonCombatBonus(t) return FAKE.bonus[t] or 0 end
function GetLastCraftingResultTotalInspiration() return FAKE.lastInspiration end

-- A passive: unlocks[k] = line rank needed for rank k; raises bonusType to its rank.
function FAKE.Passive(abilityBase, name, unlocks, bonusType)
    local sd = { purchased = false, rank = 1, unlocks = unlocks, bonusType = bonusType, abilityBase = abilityBase }
    function sd:IsPurchased() return self.purchased end
    function sd:GetCurrentRank() return self.rank end
    function sd:GetNumRanks() return #self.unlocks end
    function sd:IsPassive() return true end
    function sd:GetSkillPointCostMultiplier() return 1 end
    function sd:GetRankData(r)
        return {
            GetLineRankNeededToUnlock = function() return unlocks[r] end,
            GetAbilityId = function() return abilityBase + r end,
            GetFormattedName = function() return name end,
        }
    end
    local function apply(newRank)
        sd.purchased, sd.rank = true, newRank
        FAKE.points = FAKE.points - 1
        FAKE.spent = (FAKE.spent or 0) + 1
        -- The server confirms on a later frame.
        zo_callLater(function()
            local old = FAKE.bonus[bonusType] or 0
            FAKE.bonus[bonusType] = newRank
            FAKE.Fire(EVENT_NON_COMBAT_BONUS_CHANGED, bonusType, old, newRank)
        end, 100)
    end
    local allocator = {}
    function allocator:CanPurchase() return not sd.purchased and unlocks[1] <= FAKE.Rank() and FAKE.points >= 1 end
    function allocator:Purchase() apply(1) end
    function allocator:CanIncreaseRank()
        return sd.purchased and sd.rank < #unlocks and unlocks[sd.rank + 1] <= FAKE.Rank() and FAKE.points >= 1
    end
    function allocator:IncreaseRank() apply(sd.rank + 1) end
    function sd:GetPointAllocator() return allocator end
    FAKE.passives[abilityBase + 1] = sd
    for r = 1, #unlocks do FAKE.passives[abilityBase + r] = sd end
    return sd
end

local lineData = {}
function lineData:GetIndices() return SKILL_TYPE_TRADESKILL, 1 end
function lineData:GetCurrentRank() return FAKE.Rank() end
function lineData:GetName() return "Fake line" end
function lineData:GetNumSkills() return #(FAKE.lineSkills or {}) end
function lineData:GetSkillDataByIndex(i) return FAKE.lineSkills[i] end

SKILLS_DATA_MANAGER = {
    IsDataReady = function() return true end,
    GetCraftingSkillLineData = function() return lineData end,
    GetProgressionDataByAbilityId = function(_, id)
        local sd = FAKE.passives[id]
        return sd and { GetSkillData = function() return sd end } or nil
    end,
}
SKILLS_AND_ACTION_BAR_MANAGER = {
    GetSkillPointAllocationMode = function() return SKILL_POINT_ALLOCATION_MODE_PURCHASE_ONLY end,
    HasAnyPendingChanges = function() return false end,
}
function GetTradeskillLevelPassiveAbilityId(craftType) return FAKE.levelPassiveId[craftType] + 1 end -- rank 1 ability id

-- Gains XP for a craft and reports it like the client.
-- Like the real client, XP stops at the top rank: the batch that reaches it gives less.
function FAKE.GainXp(perCraft, n)
    local gained = math.max(0, math.min(perCraft * n, FAKE.starts[#FAKE.starts] - FAKE.xp))
    FAKE.lastInspiration = gained
    FAKE.xp = FAKE.xp + gained
    FAKE.crafts = FAKE.crafts + n
    local station = FAKE.station -- the craft's type, even if the player leaves before it completes
    zo_callLater(function() FAKE.Fire(EVENT_CRAFT_COMPLETED, station) end, 200)
end

-- Loads every Lua file of an addon in manifest order (run.py passes the list), then fires
-- EVENT_ADD_ON_LOADED for it.
function FAKE.Boot(addonName)
    FAKE.addon = addonName
    FAKE.Fire(EVENT_ADD_ON_LOADED, addonName)
end

-- UI: controls accept any method call and do nothing (GetNamedChild returns another control).
local function fakeControl()
    local c = {}
    return setmetatable(c, { __index = function(_, k)
        if k == "GetNamedChild" then return function() return fakeControl() end end
        return function() end
    end })
end
WINDOW_MANAGER = {
    CreateTopLevelWindow = function() return fakeControl() end,
    CreateControl = function() return fakeControl() end,
    CreateControlFromVirtual = function() return fakeControl() end,
}
GuiRoot = fakeControl()
CENTER, TOPLEFT, TOPRIGHT, BOTTOMRIGHT = 128, 3, 9, 12
function ZO_Scroll_ResetToTop() end

-- Hooks, as ZOS defines them (libraries/utility/zo_hook.lua).
function ZO_PreHook(objectTable, name, hook)
    if type(objectTable) == "string" then hook, name, objectTable = name, objectTable, _G end
    local original = objectTable[name]
    objectTable[name] = function(...)
        if not hook(...) then return original(...) end
    end
end

-- Scenes and the keybind strip: FAKE.ShowScene(name) / FAKE.HideScene(name) fire a scene's state
-- callbacks; FAKE.strip holds the button groups shown, FAKE.PressKey(keybind) runs a shown button.
SCENE_SHOWING, SCENE_SHOWN, SCENE_HIDING, SCENE_HIDDEN = "showing", "shown", "hiding", "hidden"
KEYBIND_STRIP_ALIGN_LEFT, KEYBIND_STRIP_ALIGN_CENTER, KEYBIND_STRIP_ALIGN_RIGHT = 1, 2, 3
FAKE.scenes, FAKE.strip = {}, {}
local function fakeScene(name)
    local scene = FAKE.scenes[name]
    if not scene then
        scene = { callbacks = {} }
        function scene:RegisterCallback(event, fn)
            if event == "StateChange" then self.callbacks[#self.callbacks + 1] = fn end
        end
        FAKE.scenes[name] = scene
    end
    return scene
end
SCENE_MANAGER = { GetScene = function(_, name) return fakeScene(name) end }
function FAKE.ShowScene(name)
    for _, fn in ipairs(fakeScene(name).callbacks) do fn(SCENE_HIDDEN, SCENE_SHOWING) end
end
function FAKE.HideScene(name)
    for _, fn in ipairs(fakeScene(name).callbacks) do fn(SCENE_SHOWN, SCENE_HIDDEN) end
end
KEYBIND_STRIP = {
    AddKeybindButtonGroup = function(_, group) FAKE.strip[group] = true end,
    RemoveKeybindButtonGroup = function(_, group) FAKE.strip[group] = nil end,
    UpdateKeybindButtonGroup = function() end,
}
local function value(v) if type(v) == "function" then return v() end return v end
-- The shown button on this key: { name = text, enabled = bool, Press = function() }, or nil. Like the
-- real strip, pressing a disabled button does nothing.
function FAKE.Button(keybind)
    for group in pairs(FAKE.strip) do
        for _, button in ipairs(group) do
            if button.keybind == keybind and value(button.visible) ~= false then
                local enabled = value(button.enabled) ~= false
                return { name = value(button.name), enabled = enabled,
                         Press = function() if enabled then button.callback() end end }
            end
        end
    end
end
