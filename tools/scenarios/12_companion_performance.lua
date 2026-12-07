-- Companion-addon costs: how often Quest Tracker Pro and Who Won That are asked, how often the windows are redrawn
-- because of them, and that nothing is scheduled or asked while they are missing.
local Wow = require("wow")

local ITEMS = {
    [5001] = { itemID = 5001, name = "Wolf Pelt", quality = 1, classID = 7, sellPrice = 50 },
    [5002] = { itemID = 5002, name = "Torn Letter", quality = 1, classID = 15, sellPrice = 0 },
    [5004] = { itemID = 5004, name = "Linen Cloth", quality = 1, classID = 7, sellPrice = 10 },
    [5005] = { itemID = 5005, name = "Old Quest Token", quality = 1, classID = 12, sellPrice = 0 },
    [5008] = { itemID = 5008, name = "Kept Quest Token", quality = 1, classID = 12, sellPrice = 0 },
    [5006] = { itemID = 5006, name = "Shiny Sword", quality = 3, classID = 2, sellPrice = 90000 },
}

local function NewClient(opts)
    local calls = { info = 0, obsolete = 0, obsoleteIDs = {}, value = 0 }
    local c = Wow.new({ items = ITEMS, money = 50000 })
    local qtp, wwt
    if opts.qtp then
        qtp = { needs = { [5001] = true }, obsolete = { [5005] = true }, accent = { 0.1, 0.2, 0.3, 1 } }
        c.env.QuestTrackerProAPI = {
            IsReady = function() return true end,
            GetItemQuestInfo = function(itemID)
                calls.info = calls.info + 1
                if qtp.needs[itemID] then return { neededBySelf = { { questID = 1 } } } end
                return nil
            end,
            IsObsoleteQuestItem = function(itemID)
                calls.obsolete = calls.obsolete + 1
                calls.obsoleteIDs[itemID] = true
                return qtp.obsolete[itemID] == true
            end,
            OpenCleanup = function() end,
            OnQuestLogChanged = function(fn) qtp.onLog = fn end,
            GetTheme = function() return { id = "dark", accent = qtp.accent } end,
            OnThemeChanged = function(fn) qtp.onTheme = fn end,
        }
    end
    if opts.wwt then
        wwt = {}
        c.env.WhoWonThatAPI = {
            GetItemValue = function()
                calls.value = calls.value + 1
                return 100, "vendor"
            end,
            FormatMoney = function(copper) return tostring(copper) .. "c" end,
            GetTheme = function() return { accent = { 0.9, 0.5, 0.1, 1 } } end,
            OnThemeChanged = function(fn) wwt.onTheme = fn end,
        }
    end
    c.load(".")
    c.setItem(0, 1, 5001, { stackCount = 4 })
    c.setItem(0, 2, 5002)
    c.setItem(0, 3, 5004, { stackCount = 10 })
    c.setItem(0, 4, 5005)
    c.setItem(0, 5, 5008)
    c.setItem(1, 1, 5006)
    c.fire("BAG_UPDATE_DELAYED")
    c.advance(5)
    -- Count full bag window redraws.
    local ns = c.ns
    local refresh = ns.BagWindow.Refresh
    calls.refresh = 0
    ns.BagWindow.Refresh = function(...)
        calls.refresh = calls.refresh + 1
        return refresh(...)
    end
    return c, ns, qtp, wwt, calls
end

-- Timers queued by the companion module (the bag window has its own, e.g. the sort on open).
local function CompanionTimers(c)
    local n = 0
    for _, t in ipairs(c.timers) do
        if debug.getinfo(t.fn, "S").short_src:find("Companions.lua", 1, true) then n = n + 1 end
    end
    return n
end

-------------------------------------------------------------------------------
-- Alone: nothing scheduled, nothing registered with a companion, nothing asked
-------------------------------------------------------------------------------
do
    local c, ns, _, _, calls = NewClient({})
    -- Count lookups of the companion globals from here on.
    local lookups = 0
    setmetatable(c.env, { __index = function(_, key)
        if key == "QuestTrackerProAPI" or key == "WhoWonThatAPI" then lookups = lookups + 1 end
        return _G[key]
    end })
    ns.BagWindow.Show()
    local afterShow = lookups
    assert(CompanionTimers(c) == 0, "no timers queued without companions")
    c.fire("BAG_UPDATE_DELAYED")
    ns.Theme.Restyle()
    assert(CompanionTimers(c) == 0, "bag updates and restyles queue nothing without companions")
    assert(ns.Companions.BagValue() == nil, "no bag value without Who Won That")
    -- Hidden windows never touch the companion globals.
    ns.BagWindow.Hide()
    local before = lookups
    c.fire("BAG_UPDATE_DELAYED")
    c.advance(60)
    assert(lookups - before <= 2, "a bag update with closed bags barely looks: " .. (lookups - before))
    assert(afterShow > 0 and calls.refresh >= 1, "the window was drawn")
end

-------------------------------------------------------------------------------
-- Quest Tracker Pro: the clean-up question only for quest-class items
-------------------------------------------------------------------------------
do
    local _, ns, _, _, calls = NewClient({ qtp = true })
    ns.BagWindow.Show()
    assert(calls.obsoleteIDs[5005] and calls.obsoleteIDs[5008], "quest-class items are asked about")
    assert(not calls.obsoleteIDs[5001] and not calls.obsoleteIDs[5004] and not calls.obsoleteIDs[5006],
        "other items are never sent to the costly clean-up check")
    local obsolete, info = calls.obsolete, calls.info
    ns.BagWindow.Refresh(); ns.BagWindow.Refresh()
    assert(calls.obsolete == obsolete and calls.info == info, "redraws reuse the cached answers")
end

-------------------------------------------------------------------------------
-- Quest Tracker Pro: quest log bursts redraw only when something shown changed
-------------------------------------------------------------------------------
do
    local c, ns, qtp, _, calls = NewClient({ qtp = true })
    ns.BagWindow.Show()
    c.advance(1)
    local function Burst()
        local before = calls.refresh
        qtp.onLog(); qtp.onLog(); qtp.onLog()
        c.advance(1)
        return calls.refresh - before
    end
    Burst() -- settles the game's own quest flags
    assert(Burst() == 0, "a burst that changes nothing shown does not redraw")
    assert(CompanionTimers(c) == 0, "and leaves no timer behind")

    qtp.needs[5001] = nil
    assert(Burst() == 1, "a changed quest answer redraws once per burst")
    qtp.obsolete[5008] = true
    assert(Burst() == 1, "a changed clean-up answer redraws")
    c.containers[0][2].isQuestItem = true
    assert(Burst() == 1, "a changed quest flag of the game redraws")
    assert(Burst() == 0, "and then settles")

    -- Lookups between the change and the settle are fresh, as before.
    qtp.needs[5001] = true
    qtp.onLog()
    assert(ns.Companions.QuestState(5001) == "needed", "answers are fresh right after a change")
    c.advance(1)

    -- Closed windows: the answers are just forgotten, nothing is asked again.
    ns.BagWindow.Hide()
    local info = calls.info
    qtp.needs[5001] = nil
    qtp.onLog()
    c.advance(1)
    assert(calls.info == info, "closed windows ask Quest Tracker Pro nothing")
    ns.BagWindow.Show()
    assert(ns.Companions.QuestState(5001) == nil, "and show the new answer when opened")
end

-------------------------------------------------------------------------------
-- Shared accent: a companion theme notice redraws only when its accent changed
-------------------------------------------------------------------------------
do
    local c, ns, qtp, wwt, calls = NewClient({ qtp = true, wwt = true })
    ns.db.accent = "qtp"
    ns.Theme.Restyle()
    ns.BagWindow.Show()
    assert(ns.Theme.Accent() == 0.1, "follows Quest Tracker Pro")
    local before = calls.refresh
    qtp.onTheme()
    assert(calls.refresh == before, "a notice without a new accent does not redraw")
    qtp.accent = { 0.4, 0.5, 0.6, 1 }
    qtp.onTheme()
    assert(calls.refresh == before + 1 and ns.Theme.Accent() == 0.4, "a new accent redraws once")
    wwt.onTheme()
    assert(calls.refresh == before + 1, "a notice from an addon we do not follow is ignored")
    c.advance(1)
end

-------------------------------------------------------------------------------
-- Who Won That: values asked once per item, the sum throttled
-------------------------------------------------------------------------------
do
    local c, ns, _, _, calls = NewClient({ wwt = true })
    ns.BagWindow.Show()
    local asked = calls.value
    assert(asked > 0 and asked <= 6, "one value question per item: " .. asked)
    for _ = 1, 5 do
        c.fire("BAG_UPDATE_DELAYED")
        ns.BagWindow.Refresh()
    end
    c.advance(3)
    ns.BagWindow.Refresh()
    assert(calls.value == asked, "bag updates and redraws reuse the values")
end

-------------------------------------------------------------------------------
-- MonraBagSystemAPI.GetItemCounts: one bag scan until the bags change
-------------------------------------------------------------------------------
do
    local c, ns = NewClient({})
    local api = c.env.MonraBagSystemAPI
    assert(api.GetItemCounts(5004) == 10, "bag count")
    local bags = api.GetItemCounts(5001)
    assert(bags == 4 and api.GetItemCounts(5006) == 1 and api.GetItemCounts(9999) == 0, "every count from one scan")
    c.setItem(0, 6, 5004, { stackCount = 3 })
    -- A cached count (no rescan) until the bags settle: that is what keeps repeated questions cheap.
    assert(api.GetItemCounts(5004) == 10, "kept until the bags settle")
    c.fire("BAG_UPDATE_DELAYED")
    assert(api.GetItemCounts(5004) == 13, "a bag update brings the new count")
    ns.db.bankSnapshot = { itemCounts = { [5004] = 7 } }
    assert(select(2, api.GetItemCounts(5004)) == 7, "the bank count is read live from the snapshot")
end

-------------------------------------------------------------------------------
-- MonraBagSystemAPI.ShowsBankCountTooltip: true only while our "In Bank" tooltip line is on
-------------------------------------------------------------------------------
do
    local c, ns = NewClient({})
    local api = c.env.MonraBagSystemAPI
    ns.Offline.InitTooltipHook()
    assert(api.ShowsBankCountTooltip() == true, "on by default once the hook is installed")
    ns.db.bankTooltipCount = false
    assert(api.ShowsBankCountTooltip() == false, "the tooltip option turned off")
    ns.db.bankTooltipCount = nil
    ns.db.bankSnapshotEnabled = false
    assert(api.ShowsBankCountTooltip() == false, "no bank snapshot, no line")
    ns.db.bankSnapshotEnabled = nil
    assert(api.ShowsBankCountTooltip() == true, "back on")
end
