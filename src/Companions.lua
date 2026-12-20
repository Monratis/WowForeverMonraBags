-- MonraBagSystem: run-time links to the companion addons Quest Tracker Pro (quest facts about items) and
-- Who Won That (item values). Each answer is cached per item, so the bag windows never call another addon per frame,
-- and every call is guarded: a missing, older or broken companion only switches its extras off.
local _, ns = ...

local IsSecret = ns.IsSecret
local Data = ns.Data

local Companions = {}
ns.Companions = Companions

local GetSlotsFn = C_Container.GetContainerNumSlots
local GetContainerItemInfoFn = C_Container and C_Container.GetContainerItemInfo
local GetLinkFn = C_Container.GetContainerItemLink
local GetQuestInfoFn = C_Container and C_Container.GetContainerItemQuestInfo
local GetItemInfoInstantFn = C_Item.GetItemInfoInstant
local QUEST_CLASS = Enum and Enum.ItemClass and Enum.ItemClass.Questitem or 12

local QTP, WWT = "QuestTrackerProAPI", "WhoWonThatAPI"
local SUGGEST_JUNK_BELOW = 50 * 100   -- copper: Junk Mark Mode suggests items worth less than 50 silver
local VALUE_KEEP = 300   -- seconds a known item value is reused
local VALUE_RETRY = 10   -- seconds before an item without a value (often still loading) is asked again
local VALUE_MAX = 2000   -- cached values before the cache starts over
local TOTAL_GAP = 2      -- the bag value is summed at most once per this many seconds
local TOP_ITEMS = 5      -- most valuable items listed in the footer tooltip
local REFRESH_DELAY = 0.5

local _questState = {}   -- [itemID] = "needed" | "starts" | false
local _obsolete = {}     -- [itemID] = boolean
-- The answers from before a burst of quest log changes, compared with fresh ones once the burst settles.
local _questBefore, _obsoleteBefore = {}, {}
local _nativeQuest = {}  -- [bag * 1000 + slot] = the game's own quest flag of a bag slot at the last settle
local _values = {}       -- [link] = { at, value, source }
local _valueCount = 0
local _bagValue = { dirty = true, at = nil, total = nil, bySource = {}, top = {} }
local _refreshQueued = false
local _initialized = false

local function Now()
    return GetTime and GetTime() or 0
end

-- The companion's API table when it offers `fn`, else nil.
local function Api(name, fn)
    local api = _G[name]
    if type(api) == "table" and type(api[fn]) == "function" then return api end
    return nil
end

-- pcall into a companion: ok, results... (ok = false when it is missing or the call failed).
local function Call(name, fn, ...)
    local api = Api(name, fn)
    if not api then return false end
    return pcall(api[fn], ...)
end

function Companions.HasQTP()
    return type(_G[QTP]) == "table"
end

function Companions.HasWWT()
    return type(_G[WWT]) == "table"
end

local function QTPReady()
    if not Api(QTP, "GetItemQuestInfo") then return false end
    if not Api(QTP, "IsReady") then return true end
    local ok, ready = Call(QTP, "IsReady")
    return ok and ready == true
end

local function RefreshWindows()
    if ns.BagWindow and ns.BagWindow.RefreshIfShown then ns.BagWindow.RefreshIfShown() end
    if ns.BankWindow and ns.BankWindow.RefreshIfShown then ns.BankWindow.RefreshIfShown() end
    if ns.OfflineView and ns.OfflineView.RefreshIfShown then ns.OfflineView.RefreshIfShown() end
end
Companions.RefreshWindows = RefreshWindows

-------------------------------------------------------------------------------
--  Quest Tracker Pro: what a quest makes of an item
-------------------------------------------------------------------------------

local function ReadQuestState(itemID)
    if not QTPReady() then return false end
    local ok, info = Call(QTP, "GetItemQuestInfo", itemID)
    if not ok or type(info) ~= "table" then return false end
    if type(info.neededBySelf) == "table" and next(info.neededBySelf) ~= nil then
        return "needed"
    end
    local starts = info.startsQuest
    if type(starts) == "table" and starts.fits == true
        and (starts.status == "available" or starts.status == "locked") then
        return "starts"
    end
    return false
end

-- "needed" (a quest in the log needs it), "starts" (it starts a quest this character can take) or nil.
function Companions.QuestState(itemID)
    if type(itemID) ~= "number" or IsSecret(itemID) or not Companions.HasQTP() then return nil end
    local state = _questState[itemID]
    if state == nil then
        state = ReadQuestState(itemID)
        _questState[itemID] = state
    end
    return state or nil
end

-- True when Quest Tracker Pro's clean-up window would offer the item as safe to delete.
-- Quest Tracker Pro offers only items of the quest class, and its answer scans the bags and the quest log, so other
-- items are never asked about. An item a quest in the log needs, or one that starts a quest, is never obsolete,
-- whatever the clean-up answer says: a wrong "obsolete" would send a real quest item to the junk.
function Companions.IsObsolete(itemID)
    if type(itemID) ~= "number" or IsSecret(itemID) or not Api(QTP, "IsObsoleteQuestItem") then return false end
    local obsolete = _obsolete[itemID]
    if obsolete == nil then
        if GetItemInfoInstantFn and select(6, GetItemInfoInstantFn(itemID)) ~= QUEST_CLASS then
            obsolete = false
        else
            local ok, answer = Call(QTP, "IsObsoleteQuestItem", itemID)
            obsolete = ok and answer == true and Companions.QuestState(itemID) == nil
        end
        _obsolete[itemID] = obsolete
    end
    return obsolete
end

function Companions.CanOpenCleanup()
    return Api(QTP, "OpenCleanup") ~= nil
end

function Companions.OpenCleanup()
    return (Call(QTP, "OpenCleanup"))
end

function Companions.ForgetQuests()
    wipe(_questState)
    wipe(_obsolete)
end

-- True when the game's own quest flag of a bag slot (the badge without Quest Tracker Pro) changed since the last call.
local function NativeQuestFlagsChanged()
    if not GetQuestInfoFn then return false end
    local changed = false
    for bag = 0, 5 do
        for slot = 1, (GetSlotsFn and GetSlotsFn(bag) or 0) do
            local q = GetQuestInfoFn(bag, slot)
            local flag = false
            if q then
                if IsSecret(q.isQuestItem) or IsSecret(q.questID) or IsSecret(q.isActive) then return true end
                flag = (q.isQuestItem or (q.questID ~= nil and not q.isActive)) and true or false
            end
            local key = bag * 1000 + slot
            if (_nativeQuest[key] or false) ~= flag then
                _nativeQuest[key] = flag
                changed = true
            end
        end
    end
    return changed
end

-- Asks again about every item answered before the burst; true when any answer changed.
local function QuestAnswersChanged()
    local changed = false
    for itemID, before in pairs(_questBefore) do
        if (Companions.QuestState(itemID) or false) ~= before then changed = true end
    end
    for itemID, before in pairs(_obsoleteBefore) do
        if Companions.IsObsolete(itemID) ~= before then changed = true end
    end
    return changed
end

-- Quest Tracker Pro sends a change for every quest log update, most of which change nothing an item shows. Once a
-- burst settles the windows are redrawn only when an answer about a shown item, or the game's own quest flag of a
-- bag slot, changed. The live bank is always redrawn.
local function SettleQuestChange()
    _refreshQueued = false
    local bankOpen = ns.BankWindow and ns.BankWindow.IsOpen and ns.BankWindow.IsOpen()
    local shown = bankOpen or (ns.BagWindow and ns.BagWindow.IsShown and ns.BagWindow.IsShown())
        or (ns.OfflineView and ns.OfflineView.IsShown and ns.OfflineView.IsShown())
    local changed = not shown or bankOpen
    if shown then
        if QuestAnswersChanged() then changed = true end
        if NativeQuestFlagsChanged() then changed = true end
    end
    wipe(_questBefore)
    wipe(_obsoleteBefore)
    if changed then RefreshWindows() end
end

local function OnQuestLogChanged()
    if not (C_Timer and C_Timer.After) then
        Companions.ForgetQuests()
        RefreshWindows()
        return
    end
    if _refreshQueued then
        Companions.ForgetQuests()
        return
    end
    -- The answers so far become the "before" set; the live caches start empty, so every later lookup is fresh.
    _refreshQueued = true
    _questBefore, _questState = _questState, _questBefore
    _obsoleteBefore, _obsolete = _obsolete, _obsoleteBefore
    C_Timer.After(REFRESH_DELAY, SettleQuestChange)
end

-------------------------------------------------------------------------------
--  Who Won That: item values and the bag total
-------------------------------------------------------------------------------

function Companions.HasValues()
    return Api(WWT, "GetItemValue") ~= nil
end

-- The auction prices Monra - Libraries ships, for when Who Won That is not there to value items.
local function ShippedPrices()
    local data = _G.MonraAHData
    if type(data) == "table" and type(data.Price) == "function" and type(data.Prices) == "function" then return data end
    return nil
end

-- A shipped auction price, or the vendor's when that is more. A soulbound-on-pickup piece cannot be auctioned.
local function ShippedValue(link)
    local data = ShippedPrices()
    if not data then return nil end
    local ok, auction = pcall(data.Price, link)
    if not ok or type(auction) ~= "number" or IsSecret(auction) then return nil end
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not getInfo then return nil end
    local name, _, _, _, _, _, _, _, _, _, vendor, _, _, bind = getInfo(link)
    if not name or bind == 1 then return nil end
    if type(vendor) == "number" and vendor > auction then return vendor, "vendor" end
    return auction, "auction"
end

-- Value of one item (copper, per piece) and its source ("auction", "vendor", "disenchant"...), or nil.
function Companions.ItemValue(link)
    if type(link) ~= "string" or IsSecret(link) then return nil end
    if not Companions.HasValues() then return ShippedValue(link) end
    local now = Now()
    local entry = _values[link]
    if entry and now - entry.at < (entry.value and VALUE_KEEP or VALUE_RETRY) then
        return entry.value, entry.source
    end
    local ok, value, source = Call(WWT, "GetItemValue", link)
    if not ok or type(value) ~= "number" or IsSecret(value) or value <= 0 then
        value, source = nil, nil
    end
    if not entry then
        if _valueCount >= VALUE_MAX then
            wipe(_values)
            _valueCount = 0
        end
        _valueCount = _valueCount + 1
        entry = {}
        _values[link] = entry
    end
    entry.at = now
    entry.value = value
    entry.source = (type(source) == "string" and not IsSecret(source)) and source or nil
    return entry.value, entry.source
end

-- Who Won That's full answer for one item, asked fresh (used once per item at a merchant, so not cached):
-- best value, its source, the auction house price on its own and whether the item binds on pickup. nil without
-- Who Won That or when it knows nothing about the item.
function Companions.ItemPriceDetails(link)
    if type(link) ~= "string" or IsSecret(link) or not Companions.HasValues() then return nil end
    local ok, value, source, auction, bound = Call(WWT, "GetItemValue", link)
    if not ok or type(value) ~= "number" or IsSecret(value) then return nil end
    if IsSecret(source) or IsSecret(auction) or IsSecret(bound) then return nil end
    return value, type(source) == "string" and source or nil, type(auction) == "number" and auction or nil, bound == true
end

local function ByAmount(a, b) return a.amount > b.amount end

local function BagContainers()
    return { 0, 1, 2, 3, 4, 5 }
end

local function BankContainers()
    local ids = {}
    local offline = ns.Offline
    if offline and offline.GetActiveBankTabs then
        for _, tab in ipairs(offline.GetActiveBankTabs()) do ids[#ids + 1] = tab.bagID end
    end
    return ids
end

-- One value record per window: the bag window sums only the bags, the bank window only the bank tabs.
local _containerValues = {
    bags = { record = _bagValue, containers = BagContainers, window = "BagWindow" },
    bank = { record = { dirty = true, at = nil, total = nil, bySource = {}, top = {} },
             containers = BankContainers, window = "BankWindow" },
}

local function SumContainers(record, containers)
    local total, priced, bySource, byLink, top = 0, false, {}, {}, {}
    for _, bag in ipairs(containers) do
        for slot = 1, (GetSlotsFn and GetSlotsFn(bag) or 0) do
            local info = GetContainerItemInfoFn and GetContainerItemInfoFn(bag, slot)
            if info and info.itemID and not info.hasNoValue then
                local link = info.hyperlink or (GetLinkFn and GetLinkFn(bag, slot))
                local value, source = Companions.ItemValue(link)
                if value then
                    priced = true
                    local amount = value * (tonumber(info.stackCount) or 1)
                    total = total + amount
                    source = source or "other"
                    bySource[source] = (bySource[source] or 0) + amount
                    local row = byLink[link]
                    if not row then
                        row = { link = link, amount = 0 }
                        byLink[link] = row
                        top[#top + 1] = row
                    end
                    row.amount = row.amount + amount
                end
            end
        end
    end
    table.sort(top, ByAmount)
    for i = #top, TOP_ITEMS + 1, -1 do top[i] = nil end
    record.total = priced and total or nil
    record.bySource = bySource
    record.top = top
end

-- Total value (copper) of one window's containers ("bags" or "bank") and the details { bySource, top }, or nil
-- without Who Won That (or when it priced nothing). The sum is redone only after the containers changed, and
-- at most once per TOTAL_GAP seconds; a later sum updates that window's footer.
function Companions.ContainerValue(kind)
    local entry = _containerValues[kind]
    if not entry or not (Companions.HasValues() or ShippedPrices()) then return nil end
    local record = entry.record
    if record.dirty then
        local now = Now()
        local since = record.at and (now - record.at) or TOTAL_GAP
        if since >= TOTAL_GAP then
            record.dirty = false
            record.at = now
            SumContainers(record, entry.containers())
        elseif not record.queued and C_Timer and C_Timer.After then
            record.queued = true
            C_Timer.After(TOTAL_GAP - since, function()
                record.queued = false
                local win = ns[entry.window]
                if win and win.UpdateValue then win.UpdateValue() end
            end)
        end
    end
    return record.total, record
end

function Companions.BagValue()
    return Companions.ContainerValue("bags")
end

-- BAG_UPDATE_DELAYED. A Quest Tracker Pro too old to report quest log changes is asked again after each one.
function Companions.OnBagsChanged()
    _bagValue.dirty = true
    _containerValues.bank.record.dirty = true
    if Companions.HasQTP() and not Api(QTP, "OnQuestLogChanged") then
        Companions.ForgetQuests()
    end
end

-- In Junk Mark Mode: a cheap item that is not junk yet, worth less than the threshold (silver) per piece.
function Companions.IsSuggestedJunk(link)
    local value = Companions.ItemValue(link)
    return value ~= nil and value < SUGGEST_JUNK_BELOW
end

-- PLAYER_LOGIN: every addon is loaded by now, whatever the load order.
function Companions.Init()
    if _initialized then return end
    _initialized = true
    if Api(QTP, "OnQuestLogChanged") then
        Call(QTP, "OnQuestLogChanged", OnQuestLogChanged)
    end
end
