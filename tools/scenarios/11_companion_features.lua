-- Companion-addon features: quest badges, the Quest Items category, bank glow and clean-up (Quest Tracker Pro),
-- the bag value and suggested junk (Who Won That), the shared accent, MonraBagSystemAPI v2 and the Integrations
-- page. Each one with the companion, without it, and with a companion whose API raises errors.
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
    assert(not ov.questTag:IsShown() and not ov.junkCoin:IsShown(), "RP badge replaces the quest badge and coin")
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

    -- settings switch each look off
    ns.db.qtpQuestBadges = false
    _, ov = SlotFor(c, 5001)
    assert(not ov.questTag:IsShown(), "badges follow their setting")
    ns.db.qtpQuestBadges = true
    ns.db.qtpBankGlow = false
    _, ov = SlotFor(c, 5001, { isBank = true })
    assert(not ov.useGlow:IsShown(), "bank glow follows its setting")
    ns.db.qtpBankGlow = true
    ns.db.qtpCleanup = false
    _, ov = SlotFor(c, 5005)
    assert(not ov.obsoleteTag:IsShown(), "RP badge follows the clean-up setting")
    assert(not ns.CategoryManager:IsJunk(5005, 1), "junk status follows the clean-up setting")
    ns.db.qtpCleanup = true

    -- 2. Quest Items category for needed items, and back when the quest no longer needs them
    local questIdx = QuestCatIndex(ns)
    assert(CategoryOf(ns, 5001) == questIdx, "needed trade good sits in Quest Items")
    assert(CategoryOf(ns, 5004) ~= questIdx, "plain trade good stays out of Quest Items")
    ns.db.qtpQuestCategory = false
    assert(CategoryOf(ns, 5001) ~= questIdx, "the category option can be turned off")
    ns.db.qtpQuestCategory = true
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
    ns.db.qtpCleanup = false
    ns.BagWindow.Refresh()
    assert(CleanupButtonsShown(c) == 0, "the clean-up button follows its setting")
    ns.db.qtpCleanup = true

    -- settings exist only with the companion
    assert(c.settingsList.MONRABAG_qtpQuestBadges, "QTP options are listed with QTP")
    assert(c.settingsList.MONRABAG_wwtBagValue == nil, "WWT options are hidden without WWT")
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
    assert(c.settingsList.MONRABAG_qtpQuestBadges == nil, "no QTP options without QTP")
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
    ns.db.accent = "qtp"
    ns.Theme.Restyle()
    local r, g, b = ns.Theme.Accent()
    assert(r == ns.COLORS.emerald[1] and g == ns.COLORS.emerald[2] and b == ns.COLORS.emerald[3],
        "erroring GetTheme falls back to the default accent")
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
    ns.db.wwtJunkThreshold = 0
    _, ov = SlotFor(c, 5004)
    assert(not ov.suggest:IsShown(), "the threshold is honoured")
    ns.db.wwtJunkThreshold = 50
    ns.db.wwtSuggestJunk = false
    _, ov = SlotFor(c, 5004)
    assert(not ov.suggest:IsShown(), "suggestions follow their setting")
    ns.db.wwtSuggestJunk = true
    ns.Select.ExitMode()
    _, ov = SlotFor(c, 5004)
    assert(not ov.suggest:IsShown(), "suggestion gone after leaving Junk Mark Mode")

    ns.db.wwtBagValue = false
    ns.BagWindow.Refresh()
    assert(not footer._valueBtn:IsShown(), "bag value follows its setting")
    assert(c.settingsList.MONRABAG_wwtJunkThreshold, "WWT options are listed with WWT")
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
    ns2.db.accent = "wwt"
    ns2.Theme.Restyle()
    assert(ns2.Theme.Accent() == ns2.COLORS.emerald[1], "erroring WWT theme falls back to the default accent")
end

-------------------------------------------------------------------------------
-- 9. Shared accent, live updates, recursion guard; MonraBagSystemAPI v2 theme
-------------------------------------------------------------------------------
do
    local c, ns, qtp, wwt = NewClient({ qtp = true, wwt = true })
    local accentChoices = {}
    for _, o in ipairs(c.settingsList.MONRABAG_accent._opts()) do accentChoices[o.value] = true end
    assert(accentChoices.qtp and accentChoices.wwt, "both match choices are listed with both addons")

    local api = c.env.MonraBagSystemAPI
    local heard = 0
    api.OnThemeChanged(function() heard = heard + 1 end)
    api.OnThemeChanged(function() error("listener boom") end)

    ns.db.accent = "qtp"
    ns.Theme.Restyle()
    local r, g, b = ns.Theme.Accent()
    assert(r == 0.10 and g == 0.20 and b == 0.30, "accent follows Quest Tracker Pro")
    assert(heard == 1, "our listeners hear the accent change (a broken one is skipped)")
    ns.Theme.Restyle()
    assert(heard == 1, "no notice when nothing changed")
    local t = api.GetTheme()
    assert(t.accent[1] == 0.10 and t.accent[4] == 1, "GetTheme reports the resolved accent")

    -- live: QTP changes its theme and tells us
    qtp.accent = { 0.40, 0.50, 0.60, 1 }
    qtp.onTheme()
    r = ns.Theme.Accent()
    assert(r == 0.40, "a QTP theme change is followed live")
    assert(heard == 2, "and passed on to our listeners")

    -- not followed while another accent is chosen
    ns.db.accent = "wwt"
    ns.Theme.Restyle()
    r, g, b = ns.Theme.Accent()
    assert(r == 0.90 and g == 0.50 and b == 0.10, "accent follows Who Won That")
    qtp.accent = { 0.70, 0.70, 0.70, 1 }
    qtp.onTheme()
    assert(ns.Theme.Accent() == 0.90, "a QTP change is ignored while following WWT")

    -- recursion: WWT follows us while we follow WWT -> both settle on the default accent
    wwt.followMBS = true
    wwt.onTheme()
    r, g, b = ns.Theme.Accent()
    assert(r == ns.COLORS.emerald[1] and g == ns.COLORS.emerald[2] and b == ns.COLORS.emerald[3],
        "a follow loop falls back to the default accent")
    qtp.followMBS = true
    ns.db.accent = "qtp"
    ns.Theme.Restyle()
    assert(ns.Theme.Accent() == ns.COLORS.emerald[1], "the same guard works for QTP")

    -- the choices are listed only with their addon
    local c2 = NewClient({})
    local choices = {}
    for _, o in ipairs(c2.settingsList.MONRABAG_accent._opts()) do choices[o.value] = true end
    assert(not choices.qtp and not choices.wwt, "no match choices without the addons")
    c2.ns.db.accent = "qtp"
    c2.ns.Theme.Restyle()
    assert(c2.ns.Theme.Accent() == c2.ns.COLORS.emerald[1], "a saved match choice without its addon uses the default")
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

-------------------------------------------------------------------------------
-- 10. Integrations settings page
-------------------------------------------------------------------------------
do
    local c, ns = NewClient({ qtp = true })
    local page = c.integrationsPage
    assert(page and page.frame and page.name == "Integrations", "the page is registered as a subcategory")
    page.frame:Show()
    local Integrations = ns.Integrations
    local byName = {}
    for _, group in ipairs(Integrations.GROUPS) do
        for _, entry in ipairs(group.entries) do byName[entry.name] = entry end
    end
    for _, name in ipairs({ "Quest Tracker Pro", "Who Won That", "Pawn", "EllesmereUI", "TradeSkillMaster", "Auctionator" }) do
        assert(byName[name], name .. " is listed")
    end
    assert(byName["Quest Tracker Pro"].url:find("addons/qtp", 1, true), "CurseForge slug for QTP")
    assert(byName["Who Won That"].url:find("who-won-that", 1, true), "CurseForge slug for WWT")
    assert(Integrations.Status(byName["Quest Tracker Pro"]) == "active", "QTP active")
    assert(Integrations.Status(byName["Who Won That"]) == "missing", "WWT missing")
    c.env.C_AddOns.GetAddOnInfo = function(folder)
        if folder == "WhoWonThat" then return folder, "Who Won That", "", false, "DISABLED" end
        return nil, nil, nil, false, "MISSING"
    end
    assert(Integrations.Status(byName["Who Won That"]) == "off", "installed but turned off")
    page.frame:Hide(); page.frame:Show() -- statuses are re-read on every show

    -- a link opens a copy box with the address
    local shown
    c.env.StaticPopupDialogs = {}
    c.env.StaticPopup_Show = function(which, text, _, data)
        local box = { SetText = function(self, v) self.text = v end, HighlightText = function() end,
            SetFocus = function() end }
        shown = { which = which, text = text, data = data, editBox = box }
        return shown
    end
    for _, f in ipairs(c.frames) do
        if f._template == "UIPanelButtonTemplate" and f:GetText() == "CurseForge" and not shown then
            f:GetScript("OnClick")(f)
        end
    end
    assert(shown and shown.which == "MONRABAG_LINK" and shown.editBox.text:find("curseforge.com", 1, true),
        "the link box holds the address")
end
