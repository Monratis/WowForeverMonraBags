-- Companion-addon features: quest badges, the Quest Items category, bank glow and clean-up (Quest Tracker Pro),
-- the bag value and suggested junk (Who Won That) and MonraBagSystemAPI v2. Each one with the companion, without it, and with a companion whose API raises errors.
local Wow = require("wow")

local ITEMS = {
    [5001] = { itemID = 5001, name = "Wolf Pelt", quality = 1, classID = 7, sellPrice = 50 },          -- quest needs it
    [5002] = { itemID = 5002, name = "Torn Letter", quality = 1, classID = 15, sellPrice = 0 },         -- starts a quest
    [5003] = { itemID = 5003, name = "Other Faction Letter", quality = 1, classID = 15, sellPrice = 0 },-- does not fit
    [5004] = { itemID = 5004, name = "Linen Cloth", quality = 1, classID = 7, sellPrice = 10 },         -- cheap
    [5005] = { itemID = 5005, name = "Old Quest Token", quality = 1, classID = 12, sellPrice = 0 },     -- obsolete
    [5006] = { itemID = 5006, name = "Shiny Sword", quality = 3, classID = 2, sellPrice = 90000 },      -- valuable
    [5007] = { itemID = 5007, name = "Marked Pebble", quality = 1, classID = 15, sellPrice = 1 },       -- marked junk
}

local function IDOf(link)
    return tonumber(tostring(link):match("item:(%d+)"))
end

-- Quest Tracker Pro stand-in; `calls` counts lookups so the caches can be checked.
local function QTPStub(calls)
    local qtp = { needs = { [5001] = true }, accent = { 0.10, 0.20, 0.30, 1 } }
    qtp.api = {
        IsReady = function() return true end,
        GetItemQuestInfo = function(itemID)
            calls.info = (calls.info or 0) + 1
            if qtp.needs[itemID] then
                return { neededBySelf = { { questID = 1, name = "Pelts" } } }
            elseif itemID == 5002 then
                return { startsQuest = { id = 2, name = "The Letter", status = "available", fits = true } }
            elseif itemID == 5003 then
                return { startsQuest = { id = 3, name = "Not For You", status = "locked", fits = false } }
            end
            return nil
        end,
        IsObsoleteQuestItem = function(itemID)
            calls.obsolete = (calls.obsolete or 0) + 1
            return itemID == 5005
        end,
        OpenCleanup = function() calls.cleanup = (calls.cleanup or 0) + 1 end,
        OnQuestLogChanged = function(fn) qtp.onLog = fn end,
        GetTheme = function()
            if qtp.followMBS then
                return { id = "mbs", accent = qtp.env.MonraBagSystemAPI.GetTheme().accent }
            end
            return { id = "dark", accent = qtp.accent }
        end,
        OnThemeChanged = function(fn) qtp.onTheme = fn end,
    }
    return qtp
end

local function WWTStub(calls)
    local wwt = { accent = { 0.90, 0.50, 0.10, 1 } }
    wwt.api = {
        GetItemValue = function(link)
            calls.value = (calls.value or 0) + 1
            local id = IDOf(link)
            if id == 5001 then return 500, "auction" end
            if id == 5004 then return 20, "vendor" end
            if id == 5006 then return 250000, "disenchant" end
            if id == 5007 then return 5, "vendor" end
            return nil
        end,
        FormatMoney = function(copper) return tostring(copper) .. "c" end,
        GetTheme = function()
            if wwt.followMBS then
                local t = wwt.env.MonraBagSystemAPI.GetTheme()
                return { kind = "standalone", accent = t.accent }
            end
            return { kind = "standalone", accent = wwt.accent }
        end,
        OnThemeChanged = function(fn) wwt.onTheme = fn end,
    }
    return wwt
end

local function NewClient(opts)
    opts = opts or {}
    local calls = {}
    local c = Wow.new({ items = ITEMS, money = 50000,
        bagFamily = { [0] = 0, [1] = 0, [2] = 32, [3] = 0, [4] = 0, [5] = 2048 } })
    local qtp, wwt
    if opts.qtp then
        qtp = QTPStub(calls)
        qtp.env = c.env
        c.env.QuestTrackerProAPI = qtp.api
    end
    if opts.wwt then
        wwt = WWTStub(calls)
        wwt.env = c.env
        c.env.WhoWonThatAPI = wwt.api
    end
    c.env.Settings.RegisterCanvasLayoutSubcategory = function(parent, frame, name)
        c.integrationsPage = { parent = parent, frame = frame, name = name }
    end
    c.load(".")
    c.setItem(0, 1, 5001, { stackCount = 4 })
    c.setItem(0, 2, 5002)
    c.setItem(0, 3, 5003)
    c.setItem(0, 4, 5004, { stackCount = 10 })
    c.setItem(0, 5, 5005)
    c.setItem(1, 1, 5006)
    c.setItem(1, 2, 5007)
    c.ns.CategoryManager:ToggleJunk(5007)
    c.fire("BAG_UPDATE_DELAYED")
    return c, c.ns, qtp, wwt, calls
end

local function SlotFor(c, itemID, opts)
    local ns = c.ns
    local scan = ns.Data.ScanBags()
    for _, d in ipairs(scan.allItems) do
        if d.info.itemID == itemID then
            local parent = c.env.CreateFrame("Frame", nil, c.env.UIParent)
            local btn
            if opts and opts.isReadOnly then
                btn = ns.Slots.AcquireDisplayButton(parent, 34)
            else
                btn = ns.Slots.AcquireItemButton(parent, d.bag, d.slot, 34)
            end
            ns.Slots.UpdateItemSlot(btn, d, opts or {})
            return btn, ns.Slots.Meta(btn).overlay, d
        end
    end
    error("item " .. itemID .. " not in bags")
end

local function QuestCatIndex(ns)
    for i, cat in ipairs(ns.CategoryManager:GetCategories()) do
        if cat._defaultName == "Quest Items" then return i end
    end
end

local function CategoryOf(ns, itemID)
    for _, d in ipairs(ns.Data.ScanBags().allItems) do
        if d.info.itemID == itemID then return d.categoryIndex end
    end
end

local function CleanupButtonsShown(c)
    local n = 0
    for _, f in ipairs(c.frames) do
        if f._cleanBtn and f:IsShown() and f._cleanBtn:IsShown() then n = n + 1 end
    end
    return n
end

local function BagFooter(c)
    for _, f in ipairs(c.frames) do
        if f._valueBtn then return f end
    end
end

local function TextOf(c, parent)
    for _, f in ipairs(c.frames) do
        if f._parent == parent and f._isFontString then return f:GetText() end
    end
end

-------------------------------------------------------------------------------
-- 1. Quest badges, two looks; 3. bank glow; 4. obsolete quest items as junk with the RP badge; caching
-------------------------------------------------------------------------------
do
    local c, ns, qtp, _, calls = NewClient({ qtp = true })
    local _, ov = SlotFor(c, 5001)
    assert(ov.questTag:IsShown(), "needed item gets the quest badge")
    assert(ov.questTag._desat == true and ov.questTag._vcolor[3] == 1 and ov.questTag._vcolor[1] < 0.5,
        "needed look is the blue badge")
    _, ov = SlotFor(c, 5002)
    assert(ov.questTag:IsShown() and ov.questTag._desat == false, "quest starter gets the gold badge")
    _, ov = SlotFor(c, 5003)
    assert(not ov.questTag:IsShown(), "a quest that does not fit gets no badge")
    _, ov = SlotFor(c, 5004)
    assert(not ov.questTag:IsShown(), "plain item gets no badge")

    -- bank glow: live bank and snapshot views, not the bags
    _, ov = SlotFor(c, 5001, { isBank = true })
    assert(ov.useGlow:IsShown(), "needed item glows in the live bank")
    _, ov = SlotFor(c, 5001, { isBank = true, isReadOnly = true })
    assert(ov.useGlow:IsShown(), "needed item glows in the bank snapshot")
    assert(ov.questTag:IsShown(), "the snapshot shows the badge too")
    _, ov = SlotFor(c, 5001, {})
    assert(not ov.useGlow:IsShown(), "no bank glow in the bags")
    _, ov = SlotFor(c, 5002, { isBank = true })
    assert(not ov.useGlow:IsShown(), "a quest starter does not glow in the bank")

    -- obsolete quest items count as junk and carry the RP badge instead of the quest badge
    _, ov = SlotFor(c, 5005)
    assert(ov.obsoleteTag:IsShown() and ov.obsoleteTag:GetText() == "RP", "obsolete quest item gets the RP badge")
    assert(not ov.questTag:IsShown(), "RP badge replaces the quest badge")
    assert(ns.CategoryManager:IsJunk(5005, 1), "obsolete quest item counts as junk")
    assert(ns.CategoryManager:GetCategories()[CategoryOf(ns, 5005)].isJunk, "obsolete quest item sits in Junk")
    _, ov = SlotFor(c, 5004)
    assert(not ov.obsoleteTag:IsShown(), "other items get no RP badge")
    assert(not ns.CategoryManager:IsJunk(5004, 1), "other items are not junk")

    -- the answers are cached: a second pass does not ask Quest Tracker Pro again
    local before, obsBefore = calls.info, calls.obsolete
    SlotFor(c, 5001); SlotFor(c, 5005)
    assert(calls.info == before and calls.obsolete == obsBefore, "quest lookups are cached")

    -- an item a quest in the log needs is never trash, even when the clean-up answer calls it obsolete
    qtp.needs[5005] = true
    ns.Companions.ForgetQuests()
    _, ov = SlotFor(c, 5005)
    assert(not ov.obsoleteTag:IsShown(), "needed quest item gets no RP badge")
    assert(not ns.CategoryManager:IsJunk(5005, 1), "needed quest item is not junk")
    assert(not ns.CategoryManager:GetCategories()[CategoryOf(ns, 5005)].isJunk, "needed quest item stays out of Junk")
    qtp.needs[5005] = nil
    ns.Companions.ForgetQuests()

    -- 2. Quest Items category for needed items, and back when the quest no longer needs them
    local questIdx = QuestCatIndex(ns)
    assert(CategoryOf(ns, 5001) == questIdx, "needed trade good sits in Quest Items")
    assert(CategoryOf(ns, 5004) ~= questIdx, "plain trade good stays out of Quest Items")
    qtp.needs[5001] = nil
    assert(type(qtp.onLog) == "function", "listens to quest log changes")
    qtp.onLog()
    assert(CategoryOf(ns, 5001) ~= questIdx, "item returns to its own category after the quest")
    _, ov = SlotFor(c, 5001)
    assert(not ov.questTag:IsShown(), "badge is gone after the quest")
    qtp.onLog(); qtp.onLog()
    c.advance(1) -- one queued window refresh for a burst of changes

    -- 4. clean-up button in the Quest Items header
    ns.BagWindow.Show()
    assert(CleanupButtonsShown(c) == 1, "one clean-up button, on Junk where the obsolete quest item sits")
    for _, f in ipairs(c.frames) do
        if f._cleanBtn and f._cleanBtn:IsShown() then f._cleanBtn:GetScript("OnClick")(f._cleanBtn) end
    end
    assert(calls.cleanup == 1, "the button opens the QTP clean-up window")
end

-- Without Quest Tracker Pro nothing changes.
do
    local c, ns = NewClient({})
    local _, ov = SlotFor(c, 5001)
    assert(not ov.questTag:IsShown(), "no badges without QTP")
    _, ov = SlotFor(c, 5001, { isBank = true })
    assert(not ov.useGlow:IsShown(), "no bank glow without QTP")
    assert(CategoryOf(ns, 5001) ~= QuestCatIndex(ns), "categories unchanged without QTP")
    assert(not select(2, SlotFor(c, 5005)).obsoleteTag:IsShown(), "no RP badge without QTP")
    assert(not ns.CategoryManager:IsJunk(5005, 1), "no junk quest items without QTP")
    ns.BagWindow.Show()
    assert(CleanupButtonsShown(c) == 0, "no clean-up button without QTP")
    assert(BagFooter(c)._valueBtn:IsShown() == false, "no bag value without WWT")
end

-- An older Quest Tracker Pro (no OpenCleanup / IsObsoleteQuestItem / OnQuestLogChanged) still gives badges.
do
    local c, ns, qtp = NewClient({ qtp = true })
    qtp.api.OpenCleanup, qtp.api.IsObsoleteQuestItem = nil, nil
    ns.Companions.ForgetQuests()
    ns.BagWindow.Show()
    assert(CleanupButtonsShown(c) == 0, "no clean-up button with an older QTP")
    assert(not select(2, SlotFor(c, 5005)).obsoleteTag:IsShown(), "no RP badge with an older QTP")
    local _, ov = SlotFor(c, 5001)
    assert(ov.questTag:IsShown(), "badges still work with an older QTP")
end

-- A Quest Tracker Pro whose API raises errors never breaks the bags.
do
    local c, ns, qtp = NewClient({ qtp = true })
    for _, name in ipairs({ "GetItemQuestInfo", "IsObsoleteQuestItem", "OpenCleanup", "GetTheme" }) do
        qtp.api[name] = function() error("boom") end
    end
    ns.Companions.ForgetQuests()
    local _, ov = SlotFor(c, 5001, { isBank = true })
    assert(not ov.questTag:IsShown() and not ov.useGlow:IsShown(), "erroring QTP: no badge, no glow")
    assert(CategoryOf(ns, 5001) ~= QuestCatIndex(ns), "erroring QTP: normal category")
    assert(not select(2, SlotFor(c, 5005)).obsoleteTag:IsShown(), "erroring QTP: no RP badge")
    ns.BagWindow.Show()
    assert(ns.Companions.OpenCleanup() == false, "erroring OpenCleanup is caught")
end

-------------------------------------------------------------------------------
-- 7. Bag value in the footer, suggested junk
-------------------------------------------------------------------------------
do
    local c, ns, _, _, calls = NewClient({ wwt = true })
    ns.BagWindow.Show()
    local footer = BagFooter(c)
    assert(footer._valueBtn:IsShown(), "bag value shown with WWT")
    local total = ns.Companions.BagValue()
    assert(total == 4 * 500 + 10 * 20 + 250000 + 5, "total is value x stack over the bags")
    assert(TextOf(c, footer._valueBtn):find("Value", 1, true), "footer shows the value label")

    -- tooltip breakdown
    local lines = {}
    c.env.GameTooltip.AddDoubleLine = function(_, l, r) lines[#lines + 1] = tostring(l) .. "=" .. tostring(r) end
    c.env.GameTooltip.Show = function() end
    footer._valueBtn:GetScript("OnEnter")(footer._valueBtn)
    local text = table.concat(lines, "\n")
    assert(text:find("Total", 1, true) and text:find("Disenchant", 1, true) and text:find("Auction", 1, true),
        "tooltip breaks the value down by source")
    assert(text:find("Shiny Sword", 1, true), "tooltip lists the most valuable items")

    -- throttled and cached: refreshes inside the gap do not sum again; known item values are reused
    local valueCalls = calls.value
    c.setItem(1, 3, 5004, { stackCount = 5 })
    c.fire("BAG_UPDATE_DELAYED")
    assert(ns.Companions.BagValue() == total, "the sum waits for the throttle gap")
    c.advance(2.5)
    assert(ns.Companions.BagValue() == total + 5 * 20, "the sum catches up after the gap")
    ns.BagWindow.Refresh(); ns.BagWindow.Refresh()
    assert(calls.value == valueCalls, "refreshes and new stacks of known items never call WWT again")

    -- each window counts only its own items: bank stacks never reach the bag value, and the other way round
    c.setItem(101, 1, 5004, { stackCount = 3 })
    c.atBank = true
    c.fire("BANKFRAME_OPENED")
    c.advance(2.5)
    assert(ns.Companions.ContainerValue("bank") == 3 * 20, "bank value sums only the bank tabs")
    assert(ns.Companions.BagValue() == total + 5 * 20, "bag value ignores the bank")
    c.atBank = false
    c.fire("BANKFRAME_CLOSED")

    -- suggested junk only in Junk Mark Mode, only cheap items that are not junk yet
    local _, ov = SlotFor(c, 5004)
    assert(not ov.suggest:IsShown(), "no suggestion outside Junk Mark Mode")
    ns.Select.EnterJunkMarkMode()
    _, ov = SlotFor(c, 5004)
    assert(ov.suggest:IsShown(), "cheap item is suggested as junk")
    _, ov = SlotFor(c, 5006)
    assert(not ov.suggest:IsShown(), "valuable item is not suggested")
    _, ov = SlotFor(c, 5007)
    assert(not ov.suggest:IsShown(), "item already marked as junk is not suggested")
    _, ov = SlotFor(c, 5004, { isBank = true, isReadOnly = true })
    assert(not ov.suggest:IsShown(), "the read-only snapshot gets no suggestions")
    ns.Select.ExitMode()
    _, ov = SlotFor(c, 5004)
    assert(not ov.suggest:IsShown(), "suggestion gone after leaving Junk Mark Mode")

end

-- Without Who Won That / with an erroring one: no value, no suggestions, no errors.
do
    local c, ns = NewClient({})
    ns.Select.EnterJunkMarkMode()
    local _, ov = SlotFor(c, 5004)
    assert(not ov.suggest:IsShown(), "no suggestions without WWT")
    assert(ns.Companions.BagValue() == nil, "no bag value without WWT")

    local c2, ns2, _, wwt = NewClient({ wwt = true })
    wwt.api.GetItemValue = function() error("boom") end
    wwt.api.GetTheme = function() error("boom") end
    ns2.Companions.OnBagsChanged()
    c2.advance(5)
    ns2.BagWindow.Show()
    assert(ns2.Companions.BagValue() == nil, "erroring WWT prices nothing")
    assert(not BagFooter(c2)._valueBtn:IsShown(), "erroring WWT: no bag value in the footer")
    ns2.Select.EnterJunkMarkMode()
    _, ov = SlotFor(c2, 5004)
    assert(not ov.suggest:IsShown(), "erroring WWT: no suggestions")
end

-- Without Who Won That but with Monra - Libraries: the shipped auction price, or the vendor's when that is more.
do
    local c, ns = NewClient({})
    c.env.MonraAHData = {
        Prices = function() return {}, 0 end,
        Price = function(link)
            local id = IDOf(link)
            if id == 5001 then return 500, 0 end
            if id == 5006 then return 100, 0 end
            return nil
        end,
    }
    local function Link(id) return "|cffffffff|Hitem:" .. id .. "|h[x]|h|r" end
    local value, source = ns.Companions.ItemValue(Link(5001))
    assert(value == 500 and source == "auction", "the shipped price")
    value, source = ns.Companions.ItemValue(Link(5006))
    assert(value == 90000 and source == "vendor", "the vendor pays more")
    assert(ns.Companions.ItemValue(Link(5004)) == nil, "unknown in the shipped data")
    assert(not ns.GearSell.PricesAreFresh(), "gear is still only sold with Monra - Who Won That")
end

-------------------------------------------------------------------------------
-- 9. MonraBagSystemAPI v2 theme: the accent always follows our theme
-------------------------------------------------------------------------------
do
    local c, ns = NewClient({ qtp = true, wwt = true })
    local api = c.env.MonraBagSystemAPI
    local heard = 0
    api.OnThemeChanged(function() heard = heard + 1 end)
    api.OnThemeChanged(function() error("listener boom") end)

    local rustic = ns.THEMES.rustic.accent
    local r, g, b = ns.Theme.Accent()
    assert(r == rustic[1] and g == rustic[2] and b == rustic[3], "the accent is the theme accent, whatever other addons say")
    ns.Theme.SetTheme("dark")
    local dark = ns.THEMES.dark.accent
    r, g, b = ns.Theme.Accent()
    assert(r == dark[1] and g == dark[2] and b == dark[3], "a new theme brings its own accent")
    assert(heard == 1, "our listeners hear the accent change (a broken one is skipped)")
    ns.Theme.Restyle()
    assert(heard == 1, "no notice when nothing changed")
    local t = api.GetTheme()
    assert(t.accent[1] == dark[1] and t.accent[4] == 1, "GetTheme reports the accent")
end

-------------------------------------------------------------------------------
-- MonraBagSystemAPI v2: free general slots and item counts
-------------------------------------------------------------------------------
do
    local c, ns = NewClient({})
    local api = c.env.MonraBagSystemAPI
    assert(api.version == 2, "API version 2")
    -- backpack 20 (5 used) + bag 1 16 (2 used); bag 2 is a herb bag, bag 5 the reagent bag: both left out
    c.setItem(2, 1, 5004)
    c.setItem(5, 1, 5004)
    local free, total = api.GetFreeSlots()
    assert(free == 29 and total == 36, "free general slots: " .. tostring(free) .. "/" .. tostring(total))
    local bags, bank = api.GetItemCounts(5004)
    assert(bags == 12 and bank == nil, "bag count is live, no bank without a snapshot")
    ns.db.bankSnapshot = { itemCounts = { [5004] = 7 } }
    bags, bank = api.GetItemCounts(c.env.C_Container.GetContainerItemLink(0, 4))
    assert(bags == 12 and bank == 7, "counts by link, bank from the snapshot")
    bags, bank = api.GetItemCounts(5006)
    assert(bags == 1 and bank == 0, "an item not in the bank counts 0 there")
    assert(api.GetItemCounts("garbage") == nil, "bad input is harmless")
    ns.db.bankSnapshotEnabled = false
    assert(select(2, api.GetItemCounts(5004)) == nil, "no bank count while the snapshot is off")
end

