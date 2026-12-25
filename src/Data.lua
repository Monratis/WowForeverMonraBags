local _, ns = ...

local L = ns.L
local DEFAULTS = ns.DEFAULTS
local IsSecret = ns.IsSecret
local SpecialBags = ns.SpecialBags
local FifthSlotFamily = ns.FifthSlotFamily
local ItemStringFromLink = ns.ItemStringFromLink
local ItemIDFromString = ns.ItemIDFromString
local Categories = ns.CategoryManager

local Data = {}
ns.Data = Data

-------------------------------------------------------------------------------
--  Layout constants
-------------------------------------------------------------------------------

Data.SIDEBAR_W_EXPANDED  = 172
Data.SIDEBAR_W_COLLAPSED = 40
Data.SIDEBAR_PAD         = 6
Data.SIDEBAR_BTN_H       = 22
Data.SIDEBAR_ICON_SIZE   = 16
-- The icon-only rail uses larger rows, like a column of bag icons.
Data.SIDEBAR_BTN_H_COLLAPSED   = 28
Data.SIDEBAR_ICON_SIZE_COLLAPSED = 22
Data.SIDEBAR_INDENT      = 10
-- Header: a title row across the whole window, then one row with the search box and the buttons.
-- The sidebar starts under the title row and runs down to the window's bottom edge.
Data.TITLE_ROW_H         = 34
Data.HEADER_H            = 65
Data.FOOTER_H            = 34
-- Item grid sections: caption height, the step from a caption to its first row, and the extra
-- gap after a section's last row (on top of the slot spacing).
Data.SECTION_HDR_H       = 14
Data.SECTION_STEP        = 16
Data.SECTION_GAP         = 4
-- Gap between the search box and the first grid row.
Data.GRID_TOP_GAP        = 6

-- The Canvas look has the taller header and headings of Monra UI's windows. The first window built decides for all
-- of them until the next reload: a header already built keeps its height.
local measured = false
function Data.Metrics(canvas)
    if measured then return end
    measured = true
    Data.TITLE_ROW_H, Data.HEADER_H = canvas and 62 or 34, canvas and 93 or 65
    Data.SECTION_HDR_H, Data.SECTION_STEP = canvas and 22 or 14, canvas and 26 or 16
    Data.SECTION_GAP = canvas and 6 or 4
end

-- How far below the sidebar's top edge the item grid starts (under the search box).
function Data.GridTopInset()
    return Data.HEADER_H - Data.TITLE_ROW_H + Data.GRID_TOP_GAP
end

Data.VIEW_ALL           = "all"
Data.VIEW_ONEBAG        = "onebag"
Data.VIEW_MULTIBAG      = "multibag"
Data.VIEW_BANK_SNAPSHOT = "bank"

-- Item slot size and the gap between slots, in pixels.
Data.SLOT_SIZE = 38
Data.SLOT_SPACING = 3

-------------------------------------------------------------------------------
--  DB access helper (returns active SavedVariables or DEFAULTS pre-init)
-------------------------------------------------------------------------------

local function DB()
    return ns.db or DEFAULTS
end

local function GetSetting(key)
    local d = ns.db
    if d and d[key] ~= nil then return d[key] end
    return DEFAULTS[key]
end
Data.GetSetting = GetSetting

-------------------------------------------------------------------------------
--  Safe WoW API wrappers (Midnight / Forever 16001 compatibility)
-------------------------------------------------------------------------------

local GetSlotsFn      = C_Container.GetContainerNumSlots
local GetFreeSlotsFn  = C_Container.GetContainerNumFreeSlots
local GetContainerItemInfoFn = C_Container and C_Container.GetContainerItemInfo
local GetLinkFn       = C_Container.GetContainerItemLink
local GetBagNameFn    = C_Container.GetBagName

local GetItemInfoCompat = C_Item.GetItemInfo
local GetItemInfoInstantCompat = C_Item.GetItemInfoInstant
local GetDetailedItemLevelInfoCompat = C_Item.GetDetailedItemLevelInfo

-------------------------------------------------------------------------------
--  Hold (defer layout shifts while interacting inside open window)
-------------------------------------------------------------------------------

local Hold = {
    active = false,
    events = { bags = false, bank = false },
    _callbacks = {},
}
ns.Hold = Hold
Data.Hold = Hold

function Hold.Set(source)
    Hold.active = true
    if source then Hold.events[source] = true end
end

function Hold.OnRelease(cb)
    Hold._callbacks[#Hold._callbacks + 1] = cb
end

function Hold.Release()
    if not Hold.active then return end
    Hold.active = false
    local dirtyBags = Hold.events.bags
    local dirtyBank = Hold.events.bank
    Hold.events.bags = false
    Hold.events.bank = false
    for _, cb in ipairs(Hold._callbacks) do
        local ok, err = pcall(cb, dirtyBags, dirtyBank)
        if not ok then geterrorhandler()(err) end
    end
end

-------------------------------------------------------------------------------
--  Open external panel tracking (unmerges stacks safely on AH/Mail/Trade/Merchant)
-------------------------------------------------------------------------------

local _openItemPanels = {}
local _autoOpenedPanels = {}
local _anyItemPanelOpen = false
local _unmergedLinks = {}
local _paintedPanelOpen = false
local _paintedUnmerged = false

-- "Open bags automatically" levels: which panels each one covers (1 = the everyday ones, 2 adds the rest).
local AUTO_OPEN_LEVEL = { merchant = 1, mail = 1, ah = 1, guildbank = 1, socketing = 1, crafting = 2, character = 2 }
local AUTO_OPEN_MODES = { off = 0, common = 1, all = 2 }

function Data.AutoOpenEnabled(panelKey)
    local need = AUTO_OPEN_LEVEL[panelKey]
    return need ~= nil and (AUTO_OPEN_MODES[GetSetting("autoOpen")] or 0) >= need
end

function Data.SetItemPanelOpen(panelKey, isOpen)
    if isOpen then
        _openItemPanels[panelKey] = true
    else
        _openItemPanels[panelKey] = nil
    end
    _anyItemPanelOpen = next(_openItemPanels) ~= nil
end

function Data.IsAnyItemPanelOpen()
    return _anyItemPanelOpen
end

local function IsLiveTradeOpen()
    if _openItemPanels["trade"] == true then return true end
    local tf = _G.TradeFrame
    if tf and tf.IsShown and tf:IsShown() then return true end
    local pim = _G.C_PlayerInteractionManager
    local pit = Enum and Enum.PlayerInteractionType
    if pim and pim.IsInteractingWithNpcOfType and pit and pit.TradePartner then
        local ok, interacting = pcall(pim.IsInteractingWithNpcOfType, pit.TradePartner)
        if ok and not IsSecret(interacting) and interacting then
            return true
        end
    end
    return false
end

function Data.IsItemPanelOpen(panelKey)
    if panelKey == "trade" then
        return IsLiveTradeOpen()
    end
    return panelKey ~= nil and _openItemPanels[panelKey] == true
end

function Data.MarkAutoOpened(panelKey)
    if panelKey then _autoOpenedPanels[panelKey] = true end
end

function Data.ConsumeAutoOpened(panelKey)
    if not panelKey or not _autoOpenedPanels[panelKey] then return false end
    _autoOpenedPanels[panelKey] = nil
    return true
end

function Data.ClearAutoOpened()
    for k in pairs(_autoOpenedPanels) do _autoOpenedPanels[k] = nil end
end

function Data.HasAnyAutoOpened()
    return next(_autoOpenedPanels) ~= nil
end

function Data.IsOpenAllBagsAllowed()
    for panelKey in pairs(_openItemPanels) do
        -- The bank always opens the bags with it; the other panels follow the auto-open choice.
        if panelKey ~= "bank" and AUTO_OPEN_LEVEL[panelKey] and not Data.AutoOpenEnabled(panelKey) then
            return false
        end
    end
    return true
end

function Data.HasPanelStateChangedSincePaint()
    local curUnmerged = next(_unmergedLinks) ~= nil
    return (_paintedPanelOpen ~= _anyItemPanelOpen) or (_paintedUnmerged ~= curUnmerged)
end

function Data.GetItemMergeKey(link)
    if not link or not link:find(":Player-", 1, true) then return link end
    return (link:gsub("(|Hitem:[^|]-):Player%-%d+%-%x+([:|])", "%1:%2", 1))
end

function Data.ClearUnmergedLinks()
    for k in pairs(_unmergedLinks) do _unmergedLinks[k] = nil end
end

-------------------------------------------------------------------------------
--  Item pinning (bonus-ID / upgrade-track aware)
-------------------------------------------------------------------------------

local _pinKeyCache = { entries = {}, count = 0 }
local PIN_KEY_CACHE_MAX = 1000

local function NormalizePinKey(itemLink, itemID)
    if itemLink then
        local cached = _pinKeyCache.entries[itemLink]
        if cached then return cached end
        local itemStr = ItemStringFromLink(itemLink)
        if itemStr then
            -- item:itemID:enchant:gem1:gem2:gem3:gem4:suffix:unique:lvl:spec:mod:ctx:numBonus:b1:b2...
            local parts = {}
            for seg in (itemStr .. ":"):gmatch("([^:]*):") do
                parts[#parts + 1] = seg
            end
            local id = tonumber(parts[2]) or itemID
            if id then
                local numBonus = tonumber(parts[14]) or 0
                local key
                if numBonus > 0 then
                    local bonuses = {}
                    for i = 1, numBonus do
                        local b = tonumber(parts[14 + i])
                        if b then bonuses[#bonuses + 1] = b end
                    end
                    if #bonuses > 0 then
                        table.sort(bonuses)
                        key = "p" .. id .. ":" .. table.concat(bonuses, ",")
                    end
                end
                key = key or ("p" .. id)
                if _pinKeyCache.count >= PIN_KEY_CACHE_MAX then
                    wipe(_pinKeyCache.entries)
                    _pinKeyCache.count = 0
                end
                _pinKeyCache.entries[itemLink] = key
                _pinKeyCache.count = _pinKeyCache.count + 1
                return key
            end
        end
    end
    if itemID then
        return "p" .. tostring(itemID)
    end
    return nil
end

-- The character's pins. The list is made here when it is missing, so pinning never silently does nothing.
local function PinnedItems()
    local db = DB()
    if type(db.pinnedItems) ~= "table" then db.pinnedItems = {} end
    return db.pinnedItems
end

local function IsItemPinned(itemLink, itemID)
    local pins = PinnedItems()
    if not pins or next(pins) == nil then return false end
    if itemLink then
        local nk = NormalizePinKey(itemLink, itemID)
        if nk and pins[nk] then return true end
        -- Plain itemID fallback without bonuses
        local id = tonumber(tostring(nk or ""):match("^p(%d+)")) or itemID
        if id and (pins["p" .. id] or pins[id]) then return true end
    elseif itemID then
        if pins["p" .. itemID] or pins[itemID] then return true end
    end
    return false
end

local function TogglePin(itemLink, itemID)
    local nk = NormalizePinKey(itemLink, itemID)
    if not nk then return false end
    local pins = PinnedItems()
    if not pins then return false end
    local plainID = tonumber(nk:match("^p(%d+)")) or itemID
    local plainKey = plainID and ("p" .. plainID) or nil

    local currentlyPinned = pins[nk] or (plainKey and pins[plainKey]) or (plainID and pins[plainID])
    if currentlyPinned then
        pins[nk] = nil
        if plainKey then pins[plainKey] = nil end
        if plainID then pins[plainID] = nil end
        return false
    else
        pins[nk] = true
        return true
    end
end

local function ClearAllPins()
    local pins = PinnedItems()
    if not pins then return end
    for k in pairs(pins) do pins[k] = nil end
end

Data.NormalizePinKey = NormalizePinKey
Data.PinnedItems     = PinnedItems
Data.IsItemPinned    = IsItemPinned
Data.TogglePin       = TogglePin
Data.ClearAllPins    = ClearAllPins

ns.PinnedItems  = PinnedItems
ns.IsItemPinned = IsItemPinned
ns.TogglePin    = TogglePin

-------------------------------------------------------------------------------
--  Recent items tracking (session-only with gained stack sums)
-------------------------------------------------------------------------------

local _recentItems = {}   -- [itemID] = GetTime() when acquired
local _recentGained = {}  -- [itemID] = cumulative picked-up count
local _prevCounts = {}    -- [itemID] = last seen bag total
local _recentBaselineTaken = false

-- Total count of each item ID in the backpack and bags (0-5).
local function CountBagItems()
    local counts = {}
    for bag = 0, 5 do
        local num = GetSlotsFn and GetSlotsFn(bag) or 0
        for slot = 1, num do
            local info = GetContainerItemInfoFn and GetContainerItemInfoFn(bag, slot)
            local id = info and info.itemID
            if id then
                counts[id] = (counts[id] or 0) + (info.stackCount or 1)
            end
        end
    end
    return counts
end

function Data.TakeRecentBaseline()
    _prevCounts = CountBagItems()
    _recentBaselineTaken = true
end

-- `cur` is a fresh CountBagItems() result; it is kept, never changed.
local function UpdateRecent(cur)
    if not _recentBaselineTaken then
        _prevCounts = cur
        _recentBaselineTaken = true
        return
    end
    local now = GetTime and GetTime() or 0
    for id, count in pairs(cur) do
        local prev = _prevCounts[id] or 0
        if count > prev then
            _recentItems[id] = now
            _recentGained[id] = (_recentGained[id] or 0) + (count - prev)
        end
    end
    for id in pairs(_recentItems) do
        if not cur[id] then
            _recentItems[id] = nil
            _recentGained[id] = nil
        end
    end
    _prevCounts = cur
end

function Data.IsRecentItem(itemID)
    return itemID ~= nil and _recentItems[itemID] ~= nil
end

function Data.GetRecentGained(itemID)
    return itemID and _recentGained[itemID] or nil
end

function Data.ClearRecentItems()
    for k in pairs(_recentItems) do _recentItems[k] = nil end
    for k in pairs(_recentGained) do _recentGained[k] = nil end
end

-------------------------------------------------------------------------------
--  New items: what arrived in the bags since the player last closed them
-------------------------------------------------------------------------------
-- ns.db.newItemsSeen holds each item ID's bag count from the last time the bags were closed
-- (per character, so it survives /reload). Anything above that count is new. Moving or
-- sorting keeps the counts, so it never marks anything. Only IDs in the bags are kept,
-- which bounds the table by the number of bag slots.

local _bagCounts = {} -- [itemID] = current bag total
local _pulsed = {}    -- [itemID] = true once its tile pulsed in this opening of the window

local function CopyCounts(counts)
    local copy = {}
    for id, count in pairs(counts) do copy[id] = count end
    return copy
end

local function SeenCounts()
    local db = ns.db
    return db and type(db.newItemsSeen) == "table" and db.newItemsSeen or nil
end

-- `counts` is a fresh CountBagItems() result; it is kept, never changed.
local function UpdateNewItems(counts)
    _bagCounts = counts
    local db = ns.db
    if not db then return end
    local seen = SeenCounts()
    if not seen then
        -- First run: what the bags hold now is already known. Wait until they have loaded.
        if next(_bagCounts) == nil then return end
        db.newItemsSeen = CopyCounts(_bagCounts)
        return
    end
    -- Items used up lower the mark, so getting some back later counts as new again.
    for id, count in pairs(_bagCounts) do
        if seen[id] and count < seen[id] then seen[id] = count end
    end
end

function Data.UpdateNewItems()
    UpdateNewItems(CountBagItems())
end

-- After a bag change: one pass over the bags feeds both the recent and the new-item marks.
function Data.UpdateItemMarks()
    local counts = CountBagItems()
    UpdateRecent(counts)
    UpdateNewItems(counts)
end

-- How many of this item arrived since the bags were last closed (0 = not new).
function Data.NewItemGain(itemID)
    local seen = SeenCounts()
    local count = itemID and _bagCounts[itemID]
    if not (seen and count) then return 0 end
    return math.max(0, count - (seen[itemID] or 0))
end

function Data.IsNewItem(itemID)
    return Data.NewItemGain(itemID) > 0
end

-- Hovering an item marks it seen.
function Data.MarkItemSeen(itemID)
    local seen = SeenCounts()
    if seen and itemID and _bagCounts[itemID] then seen[itemID] = _bagCounts[itemID] end
end

-- Closing the bags marks everything seen.
function Data.MarkAllItemsSeen()
    if not ns.db then return end
    _bagCounts = CountBagItems()
    ns.db.newItemsSeen = CopyCounts(_bagCounts)
end

-- Called when the bag window opens; new tiles pulse once per opening.
function Data.BeginBagViewing()
    wipe(_pulsed)
    Data.UpdateNewItems()
end

-- True the first time it is asked for an item in this opening, so refreshes do not pulse again.
function Data.ClaimNewItemPulse(itemID)
    if not itemID or _pulsed[itemID] then return false end
    _pulsed[itemID] = true
    return true
end

-------------------------------------------------------------------------------
--  Tooltip scanner (unusable red-text check + bind type detection)
-------------------------------------------------------------------------------

local _scanTooltip
local _unusableCache = {}
local _unusableCacheLevel = 0
local _bindCache = { entries = {}, count = 0 }
local BIND_CACHE_MAX = 1000
local _uncollectedCache = {}
local _tooltipTextCache = { entries = {}, count = 0 }
local TOOLTIP_TEXT_CACHE_MAX = 600

local function EnsureScanTooltip()
    if _scanTooltip then return _scanTooltip end
    if type(CreateFrame) ~= "function" then return nil end
    local ok, tip = pcall(CreateFrame, "GameTooltip", "MonraBagSystemScanTooltip", nil, "GameTooltipTemplate")
    if ok and tip then
        tip:SetOwner(WorldFrame or UIParent, "ANCHOR_NONE")
        _scanTooltip = tip
    end
    return _scanTooltip
end

local function ResetTooltip(tip)
    tip:ClearLines()
    local owner = WorldFrame or UIParent
    if tip:GetOwner() ~= owner then
        tip:SetOwner(owner, "ANCHOR_NONE")
    end
end

local function ScanBagSlotLines(bag, slot, callback)
    if C_TooltipInfo and C_TooltipInfo.GetBagItem then
        local data = C_TooltipInfo.GetBagItem(bag, slot)
        if data and data.lines then
            for i, line in ipairs(data.lines) do
                local lt = not IsSecret(line.leftText) and line.leftText or nil
                local lc = not IsSecret(line.leftColor) and line.leftColor or nil
                local rt = not IsSecret(line.rightText) and line.rightText or nil
                local rc = not IsSecret(line.rightColor) and line.rightColor or nil
                if callback(i, lt, lc, rt, rc) then
                    return true
                end
            end
            return false
        end
    end
    local tip = EnsureScanTooltip()
    if not tip then return false end
    ResetTooltip(tip)
    tip:SetBagItem(bag, slot)
    local name = tip:GetName()
    local num = tip:NumLines() or 0
    for i = 1, num do
        local left = _G[name .. "TextLeft" .. i]
        local right = _G[name .. "TextRight" .. i]
        local lText = left and left:GetText()
        local rText = right and right:GetText()
        if IsSecret(lText) then lText = nil end
        if IsSecret(rText) then rText = nil end
        local lc, rc
        if left and left.GetTextColor then
            local r, g, b = left:GetTextColor()
            if not IsSecret(r) and not IsSecret(g) and not IsSecret(b) then
                lc = { r = r, g = g, b = b }
            end
        end
        if right and right.GetTextColor then
            local r, g, b = right:GetTextColor()
            if not IsSecret(r) and not IsSecret(g) and not IsSecret(b) then
                rc = { r = r, g = g, b = b }
            end
        end
        if callback(i, lText, lc, rText, rc) then
            return true
        end
    end
    return false
end
Data.ScanBagSlotLines = ScanBagSlotLines

local function ScanLinkLines(itemLink, callback)
    if not itemLink then return false end
    if C_TooltipInfo and C_TooltipInfo.GetHyperlink then
        local data = C_TooltipInfo.GetHyperlink(itemLink)
        if data and data.lines then
            for i, line in ipairs(data.lines) do
                local lt = not IsSecret(line.leftText) and line.leftText or nil
                local lc = not IsSecret(line.leftColor) and line.leftColor or nil
                local rt = not IsSecret(line.rightText) and line.rightText or nil
                local rc = not IsSecret(line.rightColor) and line.rightColor or nil
                if callback(i, lt, lc, rt, rc) then
                    return true
                end
            end
            return false
        end
    end
    local tip = EnsureScanTooltip()
    if not tip then return false end
    ResetTooltip(tip)
    tip:SetHyperlink(itemLink)
    local name = tip:GetName()
    local num = tip:NumLines() or 0
    for i = 1, num do
        local left = _G[name .. "TextLeft" .. i]
        local right = _G[name .. "TextRight" .. i]
        local lText = left and left:GetText()
        local rText = right and right:GetText()
        if IsSecret(lText) then lText = nil end
        if IsSecret(rText) then rText = nil end
        local lc, rc
        if left and left.GetTextColor then
            local r, g, b = left:GetTextColor()
            if not IsSecret(r) and not IsSecret(g) and not IsSecret(b) then
                lc = { r = r, g = g, b = b }
            end
        end
        if right and right.GetTextColor then
            local r, g, b = right:GetTextColor()
            if not IsSecret(r) and not IsSecret(g) and not IsSecret(b) then
                rc = { r = r, g = g, b = b }
            end
        end
        if callback(i, lText, lc, rText, rc) then
            return true
        end
    end
    return false
end

local function IsRedColor(c)
    return c and not IsSecret(c.r) and c.r and c.r > 0.85 and (c.g or 0) < 0.28 and (c.b or 0) < 0.28
end

-- Turns a Blizzard format string ("Requires Level %d", "%1$s") into an anchored Lua pattern.
local function FormatToPattern(fmt)
    if type(fmt) ~= "string" or fmt == "" then return nil end
    local p = fmt:gsub("%%%d*%$?[sd]", "\001")
    p = p:gsub("[%%%(%)%.%+%-%*%?%[%]%^%$]", "%%%0")
    p = p:gsub("\001", ".+")
    return "^" .. p .. "$"
end

-- Only these red left-side lines mean "you cannot use this". Other red text
-- (server notes, other addons, flavor lines) must not mark an item unusable.
local REQUIREMENT_GLOBALS = {
    "ITEM_MIN_LEVEL", "ITEM_LEVEL_RANGE", "ITEM_CLASSES_ALLOWED", "ITEM_RACES_ALLOWED",
    "ITEM_MIN_SKILL", "ITEM_REQ_SKILL", "ITEM_REQ_REPUTATION", "ITEM_REQ_SPECIALIZATION",
    "ITEM_REQ_ALLIANCE", "ITEM_REQ_HORDE", "ITEM_SPELL_KNOWN",
}
local _requirementPatterns

local function IsRequirementLine(text)
    if not _requirementPatterns then
        _requirementPatterns = {}
        for _, key in ipairs(REQUIREMENT_GLOBALS) do
            local pattern = FormatToPattern(_G[key])
            if pattern then _requirementPatterns[#_requirementPatterns + 1] = pattern end
        end
    end
    for _, pattern in ipairs(_requirementPatterns) do
        if text:find(pattern) then return true end
    end
    return false
end

function Data.IsItemUnusable(bag, slot, itemLink)
    if not itemLink then return false end
    local lvl = UnitLevel and UnitLevel("player") or 0
    if lvl ~= _unusableCacheLevel then
        _unusableCache = {}
        _unusableCacheLevel = lvl
    end
    local cached = _unusableCache[itemLink]
    if cached ~= nil then return cached end

    local unusable = false
    local linesSeen = 0
    local function checkLine(i, lText, lc, rText, rc)
        linesSeen = i
        if i <= 1 then return false end
        if lText and lText ~= "" and IsRedColor(lc) and IsRequirementLine(lText) then
            unusable = true
            return true
        end
        -- A red right-hand text is the armor/weapon type the character cannot wear.
        if rText and rText ~= "" and IsRedColor(rc) then
            unusable = true
            return true
        end
        return false
    end

    if bag and slot then
        ScanBagSlotLines(bag, slot, checkLine)
    else
        ScanLinkLines(itemLink, checkLine)
    end
    -- An empty tooltip means item data was not loaded yet; do not cache that as "usable".
    if linesSeen > 1 then
        _unusableCache[itemLink] = unusable
    end
    return unusable
end

local _sortCache = { entries = {}, count = 0 }
local ITEM_SORT_CACHE_MAX = 2000

-- A newly learned skill (weapon or armor proficiency) can make an item usable. Names, item levels and tooltip
-- text do not change with spells, so SPELLS_CHANGED, which the game sends often, keeps those caches.
function Data.ClearProficiencyCache()
    _unusableCache = {}
end

function Data.ClearUnusableCache()
    _unusableCache = {}
    _uncollectedCache = {}
    wipe(_tooltipTextCache.entries)
    _tooltipTextCache.count = 0
    wipe(_sortCache.entries)
    _sortCache.count = 0
end

function Data.ClearTransmogCache()
    _uncollectedCache = {}
    wipe(_tooltipTextCache.entries)
    _tooltipTextCache.count = 0
end

-- Returns an array of lowercased left/right tooltip text lines for search (`tt:`) and transmog checks.
function Data.GetTooltipLines(bag, slot, itemLink)
    local cache = _tooltipTextCache.entries
    local cacheKey = (not bag and itemLink) or (bag and slot and itemLink and (bag .. ":" .. slot .. ":" .. itemLink))
    if cacheKey and cache[cacheKey] then
        return cache[cacheKey]
    end
    local lines = {}
    local function collect(_, lText, _, rText)
        if lText and lText ~= "" then lines[#lines + 1] = lText end
        if rText and rText ~= "" then lines[#lines + 1] = rText end
        return false
    end
    if bag and slot then
        ScanBagSlotLines(bag, slot, collect)
    elseif itemLink then
        ScanLinkLines(itemLink, collect)
    end
    if #lines > 1 and cacheKey then
        if _tooltipTextCache.count >= TOOLTIP_TEXT_CACHE_MAX then
            wipe(cache)
            _tooltipTextCache.count = 0
        end
        cache[cacheKey] = lines
        _tooltipTextCache.count = _tooltipTextCache.count + 1
    end
    return lines
end

function Data.IsItemUncollected(bag, slot, itemLink, itemID)
    if not itemLink or not itemID then return false end
    local cached = _uncollectedCache[itemID]
    if cached ~= nil then return cached end

    local isDressable = false
    local okDress, res = pcall(C_Item.IsDressableItemByID, itemID)
    if okDress and not IsSecret(res) then isDressable = res == true end
    if not isDressable then
        _uncollectedCache[itemID] = false
        return false
    end

    local tmog = _G.C_TransmogCollection
    if tmog and tmog.PlayerHasTransmog then
        local ok, has = pcall(tmog.PlayerHasTransmog, itemID)
        if ok and not IsSecret(has) and has == true then
            _uncollectedCache[itemID] = false
            return false
        end
    end

    local unknownTag = _G.TRANSMOGRIFY_TOOLTIP_APPEARANCE_UNKNOWN
    if type(unknownTag) == "string" and unknownTag ~= "" then
        local lines = Data.GetTooltipLines(bag, slot, itemLink)
        if #lines > 1 then
            for i = #lines, 1, -1 do
                if lines[i] == unknownTag then
                    _uncollectedCache[itemID] = true
                    return true
                end
            end
            _uncollectedCache[itemID] = false
            return false
        end
    end

    -- Fallback when tooltip lines are unavailable: check appearance source directly.
    if tmog and tmog.GetItemInfo and tmog.PlayerHasTransmogByItemInfo then
        local okApp, appID = pcall(tmog.GetItemInfo, itemLink or itemID)
        if okApp and not IsSecret(appID) and appID then
            local okHas, hasInfo = pcall(tmog.PlayerHasTransmogByItemInfo, itemLink or itemID)
            if okHas and not IsSecret(hasInfo) then
                local res = hasInfo ~= true
                _uncollectedCache[itemID] = res
                return res
            end
        end
    end
    return false
end

local BIND_BOE  = _G.ITEM_BIND_ON_EQUIP
local BIND_BOP  = _G.ITEM_BIND_ON_PICKUP
local BIND_BOU  = _G.ITEM_BIND_ON_USE
local BIND_WBA  = _G.ITEM_BIND_TO_BNETACCOUNT or _G.ITEM_BNETACCOUNTBOUND or _G.ITEM_ACCOUNTBOUND

function Data.GetBindTypeText(bag, slot, itemLink, isBound)
    if not itemLink then return nil end
    local cacheKey = itemLink .. (isBound and ":1" or ":0")
    local cached = _bindCache.entries[cacheKey]
    if cached ~= nil then return cached ~= false and cached or nil end

    local result = false
    local linesSeen = 0
    local function checkLine(i, lText)
        linesSeen = i
        if i <= 1 or i > 6 or not lText then return false end
        if BIND_WBA and (lText == BIND_WBA or lText == _G.ITEM_ACCOUNTBOUND or lText == _G.ITEM_BNETACCOUNTBOUND) then
            result = L("bind_boa")
            return true
        elseif BIND_BOE and lText == BIND_BOE then
            if not isBound then
                result = L("bind_boe")
                return true
            end
        elseif BIND_BOU and lText == BIND_BOU then
            if not isBound then
                result = "BoU"
                return true
            end
        elseif BIND_BOP and lText == BIND_BOP then
            if not isBound then
                result = "BoP"
                return true
            end
        end
        return false
    end

    if bag and slot then
        ScanBagSlotLines(bag, slot, checkLine)
    else
        ScanLinkLines(itemLink, checkLine)
    end
    if linesSeen > 1 or result ~= false then
        if _bindCache.count >= BIND_CACHE_MAX then
            wipe(_bindCache.entries)
            _bindCache.count = 0
        end
        _bindCache.entries[cacheKey] = result
        _bindCache.count = _bindCache.count + 1
    end
    return result ~= false and result or nil
end

-------------------------------------------------------------------------------
--  Dungeon/raid trade highlight (Mage conjured water & food, Warlock healthstones)
-------------------------------------------------------------------------------

do
    local MAGE_CONJURED_IDS = {
        -- Classic / WoW Forever Conjured Water (Ranks 1-7)
        [5350]   = true, -- Conjured Water
        [2288]   = true, -- Conjured Fresh Water
        [2136]   = true, -- Conjured Purified Water
        [3772]   = true, -- Conjured Spring Water
        [8077]   = true, -- Conjured Mineral Water
        [8078]   = true, -- Conjured Sparkling Water
        [8079]   = true, -- Conjured Crystal Water
        -- Classic / WoW Forever Conjured Food (Ranks 1-7)
        [5349]   = true, -- Conjured Muffin
        [1113]   = true, -- Conjured Bread
        [1114]   = true, -- Conjured Rye
        [1487]   = true, -- Conjured Pumpernickel
        [8075]   = true, -- Conjured Sourdough
        [8076]   = true, -- Conjured Sweet Roll
        [22895]  = true, -- Conjured Cinnamon Roll
        -- TBC / Wrath+ Conjured Water & Food
        [22018]  = true, -- Conjured Glacier Water
        [30703]  = true, -- Conjured Mountain Spring Water
        [22019]  = true, -- Conjured Croissant
        [34062]  = true, -- Conjured Mana Biscuit
        [43518]  = true, -- Conjured Mana Pie
        [43523]  = true, -- Conjured Manna Strudel
        [65517]  = true, -- Conjured Mana Cake
        [113509] = true, -- Conjured Mana Bun
    }

    local HEALTHSTONE_IDS = {
        -- Classic / WoW Forever (0/2, 1/2, 2/2 Improved Healthstone)
        [5512]   = true, [19004] = true, [19005] = true, -- Minor Healthstone
        [5511]   = true, [19006] = true, [19007] = true, -- Lesser Healthstone
        [5509]   = true, [19008] = true, [19009] = true, -- Healthstone
        [5510]   = true, [19010] = true, [19011] = true, -- Greater Healthstone
        [9421]   = true, [19012] = true, [19013] = true, -- Major Healthstone
        -- TBC / Wrath / Retail variants
        [22103]  = true, [22104] = true, [22105] = true, -- Master Healthstone
        [36889]  = true, [36890] = true, [36891] = true, -- Fel Healthstone
        [36892]  = true, [36893] = true, [36894] = true, -- Demonic Healthstone
        [224464] = true,                                 -- Demonic Healthstone (Retail/Midnight)
    }

    -- Mana Gems are Conjured (Class Consumable) and Soulbound/untradeable; never highlight for trade.
    local MANA_GEM_IDS = {
        [5514]  = true, -- Mana Agate
        [5513]  = true, -- Mana Jade
        [8007]  = true, -- Mana Citrine
        [8008]  = true, -- Mana Ruby
        [22044] = true, -- Mana Emerald
        [33312] = true, -- Mana Sapphire
    }

    local MAGE_COLOR    = { 0.25, 0.78, 1.00 }
    local WARLOCK_COLOR = { 0.25, 0.95, 0.40 }

    local _conjuredFoodCache = { entries = {}, count = 0 }
    local CONJURED_FOOD_CACHE_MAX = 500

    local function IsInDungeonOrRaid()
        if type(IsInInstance) == "function" then
            local ok, inInst, instType = pcall(IsInInstance)
            if ok and not IsSecret(inInst) and not IsSecret(instType)
                and inInst and (instType == "party" or instType == "raid") then
                return true
            end
        end
        if type(GetInstanceInfo) == "function" then
            local ok, _, instType = pcall(GetInstanceInfo)
            if ok and not IsSecret(instType) and (instType == "party" or instType == "raid") then
                return true
            end
        end
        return false
    end

    local function PlayerTradeHighlightClass()
        if type(UnitClass) ~= "function" then return nil end
        local ok, _, classFile = pcall(UnitClass, "player")
        if not ok or IsSecret(classFile) or type(classFile) ~= "string" then return nil end
        if classFile == "MAGE" or classFile == "WARLOCK" then
            return classFile
        end
        return nil
    end

    -- Fallback for unlisted/custom conjured mage food or water (class 0, subclass 5 or 0).
    local function IsConjuredFoodOrDrinkTooltip(bag, slot, link)
        local conjuredTag = _G.ITEM_CONJURED
        if type(conjuredTag) ~= "string" or conjuredTag == "" or not link then return false end
        local cached = _conjuredFoodCache.entries[link]
        if cached ~= nil then return cached end

        local isConjured, isBOP = false, false
        local linesSeen = 0
        local bopTag = _G.ITEM_BIND_ON_PICKUP
        local soulTag = _G.ITEM_SOULBOUND
        local function checkLine(i, lText)
            linesSeen = i
            if i <= 1 or i > 6 or not lText then return false end
            if lText == conjuredTag or lText:find(conjuredTag, 1, true) then
                isConjured = true
            elseif (bopTag and lText == bopTag) or (soulTag and lText == soulTag) then
                isBOP = true
                return true
            end
            return false
        end

        if bag and slot then
            ScanBagSlotLines(bag, slot, checkLine)
        else
            ScanLinkLines(link, checkLine)
        end

        local match = isConjured and not isBOP
        if linesSeen > 1 then
            if _conjuredFoodCache.count >= CONJURED_FOOD_CACHE_MAX then
                wipe(_conjuredFoodCache.entries)
                _conjuredFoodCache.count = 0
            end
            _conjuredFoodCache.entries[link] = match
            _conjuredFoodCache.count = _conjuredFoodCache.count + 1
        end
        return match
    end

    local function IsMageConjuredFoodOrWater(bag, slot, link, itemID, data)
        if itemID and MAGE_CONJURED_IDS[itemID] then return true end
        if itemID and (HEALTHSTONE_IDS[itemID] or MANA_GEM_IDS[itemID]) then return false end
        local classID = data and data._sortClassID
        local subClassID = data and data._sortSubClassID
        if (not classID or classID == 99) and (itemID or link) and GetItemInfoInstantCompat then
            local _, _, _, _, _, cid, scid = GetItemInfoInstantCompat(itemID or link)
            classID, subClassID = cid, scid
        end
        if classID == 0 and (subClassID == 5 or subClassID == 0) then
            return IsConjuredFoodOrDrinkTooltip(bag, slot, link)
        end
        return false
    end

    -- Returns r, g, b for the pulsing trade highlight frame when active, or nil.
    function Data.GetTradeHighlightColor(data, isBank, isReadOnly)
        if not IsLiveTradeOpen() then return nil end
        if isBank == true or isReadOnly == true then return nil end
        if not data or type(data.bag) ~= "number" or data.bag < 0 or data.bag > 5 then return nil end

        local classFile = PlayerTradeHighlightClass()
        if not classFile then return nil end
        if not IsInDungeonOrRaid() then return nil end

        local info = data.info
        if info and not IsSecret(info.isBound) and info.isBound == true then return nil end

        local link = data.itemLink or (info and info.hyperlink)
        local itemID = (info and info.itemID) or (link and ItemIDFromString(link))
        if IsSecret(itemID) then itemID = nil end
        if IsSecret(link) then link = nil end

        if classFile == "MAGE" then
            if IsMageConjuredFoodOrWater(data.bag, data.slot, link, itemID, data) then
                return MAGE_COLOR[1], MAGE_COLOR[2], MAGE_COLOR[3]
            end
        elseif classFile == "WARLOCK" then
            if itemID and HEALTHSTONE_IDS[itemID] then
                return WARLOCK_COLOR[1], WARLOCK_COLOR[2], WARLOCK_COLOR[3]
            end
        end
        return nil
    end
end

-------------------------------------------------------------------------------
--  Pooled slot tables
-------------------------------------------------------------------------------

local _slotPools = {}
local _activeByScope = {}

local function AcquireSlotTable(scope)
    scope = scope or "bags"
    local pool = _slotPools[scope]
    if not pool then
        pool = {}
        _slotPools[scope] = pool
    end
    local t
    if #pool > 0 then
        t = pool[#pool]
        pool[#pool] = nil
        for k in pairs(t) do t[k] = nil end
    else
        t = {}
    end
    local active = _activeByScope[scope]
    if not active then
        active = {}
        _activeByScope[scope] = active
    end
    active[#active + 1] = t
    return t
end

local function ReleaseAllSlotTables(scope)
    scope = scope or "bags"
    local active = _activeByScope[scope]
    if not active then return end
    local pool = _slotPools[scope]
    if not pool then
        pool = {}
        _slotPools[scope] = pool
    end
    for i = #active, 1, -1 do
        pool[#pool + 1] = active[i]
        active[i] = nil
    end
end

Data.AcquireSlotTable     = AcquireSlotTable
Data.ReleaseAllSlotTables = ReleaseAllSlotTables

-------------------------------------------------------------------------------
--  Sort helpers & comparison
-------------------------------------------------------------------------------

function Data.PreCacheSortFields(items)
    local cache = _sortCache.entries
    for _, d in ipairs(items) do
        local info = d.info
        local link = d.itemLink or (info and info.hyperlink)
        local itemID = (info and info.itemID) or (link and ItemIDFromString(link))
        local cacheKey = link or itemID
        local cached = not d._sortName and cacheKey and cache[cacheKey]
        if cached then
            d._sortName = cached.name
            d._sortQuality = (info and info.quality) or cached.quality or 0
            d._sortILvl = cached.ilvl
            d._reqLevel = cached.reqLevel
            d._sortClassID = cached.classID
            d._sortSubClassID = cached.subClassID
            d._equipLoc = cached.equipLoc
            d._isGear = cached.isGear
            d._maxStack = cached.maxStack
            d._bindType = cached.bindType
            d._expacID = cached.expacID
            d._isReagent = cached.isReagent
        elseif not d._sortName then
            local query = link
            if link and link:find("|Hbattlepet:", 1, true) then
                query = itemID
            end
            if query and GetItemInfoCompat then
                local name, _, quality, ilvl, reqLevel, _, _, maxStack, equipLoc, _, _, classID, subClassID, bindType, expacID, _, isReagent = GetItemInfoCompat(query)
                if not name and itemID and itemID ~= query then
                    name, _, quality, ilvl, reqLevel, _, _, maxStack, equipLoc, _, _, classID, subClassID, bindType, expacID, _, isReagent = GetItemInfoCompat(itemID)
                end
                local effILvl = link and GetDetailedItemLevelInfoCompat and GetDetailedItemLevelInfoCompat(link)
                local hadName = (name ~= nil and name ~= "")
                if not hadName and link then
                    name = link:match("%[(.-)%]")
                end
                d._sortName = name or ""
                d._sortQuality = (info and info.quality) or quality or 0
                d._sortILvl = effILvl or ilvl or 0
                d._reqLevel = reqLevel or 0
                d._sortClassID = classID or 99
                d._sortSubClassID = subClassID or 99
                d._equipLoc = equipLoc or ""
                d._isGear = (classID == 2 or classID == 4)
                d._maxStack = maxStack or 1
                d._bindType = bindType or 0
                d._expacID = expacID or 0
                d._isReagent = (isReagent == true)
                if hadName and cacheKey then
                    if _sortCache.count >= ITEM_SORT_CACHE_MAX then
                        wipe(cache)
                        _sortCache.count = 0
                    end
                    cache[cacheKey] = {
                        name = d._sortName,
                        quality = quality or 0,
                        ilvl = d._sortILvl,
                        reqLevel = d._reqLevel,
                        classID = d._sortClassID,
                        subClassID = d._sortSubClassID,
                        equipLoc = d._equipLoc,
                        isGear = d._isGear,
                        maxStack = d._maxStack,
                        bindType = d._bindType,
                        expacID = d._expacID,
                        isReagent = d._isReagent,
                    }
                    _sortCache.count = _sortCache.count + 1
                end
            elseif itemID and GetItemInfoInstantCompat then
                local _, _, _, equipLoc, _, classID, subClassID = GetItemInfoInstantCompat(itemID)
                d._sortName = (link and link:match("%[(.-)%]")) or ""
                d._sortQuality = (info and info.quality) or 0
                d._sortILvl = 0
                d._reqLevel = 0
                d._sortClassID = classID or 99
                d._sortSubClassID = subClassID or 99
                d._equipLoc = equipLoc or ""
                d._isGear = (classID == 2 or classID == 4)
            end
        end
    end
end

function Data.VisualSortCompare(a, b)
    local qa = a._sortQuality or 0
    local qb = b._sortQuality or 0
    if qa ~= qb then return qa > qb end

    local ca = a._sortClassID or 99
    local cb = b._sortClassID or 99
    if ca ~= cb then return ca < cb end

    local sa = a._sortSubClassID or 99
    local sb = b._sortSubClassID or 99
    if sa ~= sb then return sa < sb end

    local ia = a._sortILvl or 0
    local ib = b._sortILvl or 0
    if ia ~= ib then return ia > ib end

    local na = a._sortName or ""
    local nb = b._sortName or ""
    if na ~= nb then return na < nb end

    if (a.bag or 0) ~= (b.bag or 0) then return (a.bag or 0) < (b.bag or 0) end
    return (a.slot or 0) < (b.slot or 0)
end

-------------------------------------------------------------------------------
--  Duplicate stack merging & saved manual order
-------------------------------------------------------------------------------

function Data.MergeDuplicates(items, scope)
    _paintedPanelOpen = _anyItemPanelOpen
    local curUnmerged = next(_unmergedLinks) ~= nil
    _paintedUnmerged = curUnmerged
    if _anyItemPanelOpen then
        return items
    end
    local seen = {}
    local out = {}
    for _, data in ipairs(items) do
        local info = data.info
        local link = data.itemLink or (info and info.hyperlink)
        local key = (not data._isGear) and Data.GetItemMergeKey(link)
        if key and not _unmergedLinks[key] then
            local idx = seen[key]
            if idx then
                local prev = out[idx]
                if not prev._mergedCount then
                    local proxy = AcquireSlotTable(scope)
                    for k, v in pairs(prev) do proxy[k] = v end
                    proxy._mergedCount = (prev.info and prev.info.stackCount) or 1
                    out[idx] = proxy
                    prev = proxy
                end
                prev._mergedCount = prev._mergedCount + ((info and info.stackCount) or 1)
            else
                out[#out + 1] = data
                seen[key] = #out
            end
        else
            out[#out + 1] = data
        end
    end
    return out
end

local _virtualOrder = {}

local function GetVisualOrder()
    local db = DB()
    if not db.visualOrder then db.visualOrder = {} end
    return db.visualOrder
end

local function OrderTableForKey(key)
    local cats = Categories:GetCategories()
    local cat = type(key) == "number" and cats[key]
    if cat and (cat.isPinned or cat.isRecent) then
        return _virtualOrder, cat.name
    end
    return GetVisualOrder(), key
end

function Data.SaveCategoryOrder(key, items)
    local tbl, k = OrderTableForKey(key)
    local list = {}
    for i, d in ipairs(items) do
        list[i] = (d.info and d.info.itemID) or 0
    end
    tbl[k] = list
end

function Data.ApplySavedOrder(key, items)
    local tbl, k = OrderTableForKey(key)
    local saved = tbl[k]
    if not saved or #saved == 0 then return end

    local posQueues = {}
    for i, id in ipairs(saved) do
        if not posQueues[id] then posQueues[id] = {} end
        local q = posQueues[id]
        q[#q + 1] = i
    end

    local consumed = {}
    local nextUnsaved = #saved + 1
    for _, d in ipairs(items) do
        local id = (d.info and d.info.itemID) or 0
        local q = posQueues[id]
        local ci = consumed[id] or 1
        if q and ci <= #q then
            d._savedPos = q[ci]
            consumed[id] = ci + 1
        else
            d._savedPos = nextUnsaved
            nextUnsaved = nextUnsaved + 1
        end
    end

    table.sort(items, function(a, b)
        if a._savedPos ~= b._savedPos then return a._savedPos < b._savedPos end
        if (a.bag or 0) ~= (b.bag or 0) then return (a.bag or 0) < (b.bag or 0) end
        return (a.slot or 0) < (b.slot or 0)
    end)
end

function Data.ClearGroupOrder(groupName)
    if not groupName then return end
    GetVisualOrder()[groupName] = nil
end

-------------------------------------------------------------------------------
--  Expansion buckets & Bag display naming
-------------------------------------------------------------------------------

function Data.BuildExpansionBuckets(items)
    local byExp = {}
    local expOrder = {}
    for _, d in ipairs(items) do
        local expID = d._expacID or 0
        if not d._expacID and d.itemLink and GetItemInfoCompat then
            local _, _, _, _, _, _, _, _, _, _, _, _, _, _, expacID = GetItemInfoCompat(d.itemLink)
            expID = expacID or 0
            d._expacID = expID
        end
        if not byExp[expID] then
            byExp[expID] = {}
            expOrder[#expOrder + 1] = expID
        end
        local bucket = byExp[expID]
        bucket[#bucket + 1] = d
    end
    table.sort(expOrder, function(a, b) return a > b end)
    return byExp, expOrder
end

function Data.BagDisplayName(bagID)
    if bagID == 0 then return L("backpack") end
    local fifthFamily = FifthSlotFamily() or 0
    if bagID == 5 and fifthFamily ~= 0 then
        return (GetBagNameFn and GetBagNameFn(bagID)) or L("reagent_bag")
    end
    local name = GetBagNameFn and GetBagNameFn(bagID)
    if name and name ~= "" then return name end
    return L("bag_n", bagID)
end

function Data.HasPinnedItems(items)
    for _, d in ipairs(items) do
        if d.pinned then return true end
    end
    return false
end

function Data.HasRecentItems(items)
    for _, d in ipairs(items) do
        if d.isRecent then return true end
    end
    return false
end

-------------------------------------------------------------------------------
--  Full inventory scan & classification
-------------------------------------------------------------------------------

-------------------------------------------------------------------------------
--  Locked slots (skipped by sorting), hidden bags & empty slot family tints
-------------------------------------------------------------------------------

local function SlotKey(bag, slot)
    return (tonumber(bag) or 0) * 1000 + (tonumber(slot) or 0)
end

function Data.IsSlotLocked(bag, slot)
    local locks = ns.db and ns.db.lockedSlots
    return locks ~= nil and locks[SlotKey(bag, slot)] == true
end

function Data.ToggleSlotLocked(bag, slot)
    if not ns.db or bag == nil or slot == nil then return false end
    if not ns.db.lockedSlots then ns.db.lockedSlots = {} end
    local k = SlotKey(bag, slot)
    if ns.db.lockedSlots[k] then
        ns.db.lockedSlots[k] = nil
        return false
    end
    ns.db.lockedSlots[k] = true
    return true
end

function Data.ClearLockedSlots()
    if ns.db and ns.db.lockedSlots then
        wipe(ns.db.lockedSlots)
    end
end

function Data.HasLockedSlots()
    local locks = ns.db and ns.db.lockedSlots
    return locks ~= nil and next(locks) ~= nil
end

function Data.IsBagHidden(bag)
    local hidden = ns.db and ns.db.hiddenBags
    return hidden ~= nil and hidden[bag] == true
end

function Data.ToggleBagHidden(bag)
    if not ns.db or bag == nil then return false end
    if not ns.db.hiddenBags then ns.db.hiddenBags = {} end
    if ns.db.hiddenBags[bag] then
        ns.db.hiddenBags[bag] = nil
        return false
    end
    ns.db.hiddenBags[bag] = true
    return true
end

function Data.ClearHiddenBags()
    if ns.db and ns.db.hiddenBags then
        wipe(ns.db.hiddenBags)
    end
end

-- Keyed by the bag family bitmask GetContainerNumFreeSlots returns.
local FAMILY_TINTS = {
    [0x1]     = { 1.00, 0.84, 0.52 }, -- Quiver
    [0x2]     = { 1.00, 0.84, 0.52 }, -- Ammo Pouch
    [0x4]     = { 0.72, 0.48, 1.00 }, -- Soul Bag
    [0x8]     = { 1.00, 0.62, 0.45 }, -- Leatherworking
    [0x10]    = { 0.58, 0.96, 0.80 }, -- Inscription
    [0x20]    = { 0.48, 0.95, 0.52 }, -- Herb
    [0x40]    = { 0.56, 0.80, 1.00 }, -- Enchanting
    [0x80]    = { 0.45, 0.78, 0.65 }, -- Engineering
    [0x200]   = { 0.95, 0.64, 0.96 }, -- Gem
    [0x400]   = { 0.78, 0.64, 0.40 }, -- Mining
    [0x800]   = { 0.96, 0.82, 0.45 }, -- Reagent bag
    [0x8000]  = { 0.46, 0.68, 1.00 }, -- Tackle Box
    [0x10000] = { 0.95, 0.54, 0.54 }, -- Cooking
}

function Data.GetSlotFamilyColor(family)
    if type(family) ~= "number" or family <= 0 then return nil end
    local c = FAMILY_TINTS[family]
    if c then return c[1], c[2], c[3] end
    return nil
end

local function ScanBags(opts)
    opts = opts or {}
    local scope = opts.scope or "bags"
    local onlyReagent = opts.onlyReagent
    local hasFifthReagent = (FifthSlotFamily() or 0) ~= 0
    local specialSet = SpecialBags() or {}

    ReleaseAllSlotTables(scope)
    local allItems = {}
    local byBag = {}
    local freePerBag = {}
    local capPerBag = {}
    local mainFree, mainTotal = 0, 0
    local reagFree, reagTotal = 0, 0

    for bag = 0, 5 do
        local numSlots = GetSlotsFn and GetSlotsFn(bag) or 0
        capPerBag[bag] = numSlots
        byBag[bag] = {}
        local isReag = (bag == 5 and hasFifthReagent)

        local free, family = 0, 0
        if numSlots > 0 and GetFreeSlotsFn then
            free, family = GetFreeSlotsFn(bag)
            free = free or 0
        end
        freePerBag[bag] = free

        if isReag then
            reagFree = reagFree + free
            reagTotal = reagTotal + numSlots
        elseif not ns.IsAmmoBagFamily(family) then
            mainFree = mainFree + free
            mainTotal = mainTotal + numSlots
        end

        local includeBag = true
        if onlyReagent and not isReag then includeBag = false end
        if not onlyReagent and Data.IsBagHidden(bag) then includeBag = false end

        if includeBag and numSlots > 0 then
            for slot = 1, numSlots do
                local info = GetContainerItemInfoFn and GetContainerItemInfoFn(bag, slot)
                if info and info.itemID then
                    local link = info.hyperlink or (GetLinkFn and GetLinkFn(bag, slot))
                    local entry = AcquireSlotTable(scope)
                    entry.bag = bag
                    entry.slot = slot
                    entry.info = info
                    entry.itemLink = link
                    entry.isReagentBag = isReag
                    entry.isSpecialBag = (bag >= 1 and bag <= 4 and specialSet[bag] ~= nil) or false
                    entry.pinned = IsItemPinned(link, info.itemID)
                    entry.isRecent = Data.IsRecentItem(info.itemID)
                    byBag[bag][#byBag[bag] + 1] = entry
                    allItems[#allItems + 1] = entry
                end
            end
        end
    end

    Data.PreCacheSortFields(allItems)

    local counts, total = Categories:ClassifyAll(allItems, false)
    local byCategory = {}
    local pinnedItems = {}
    local recentItems = {}

    for _, d in ipairs(allItems) do
        if d.pinned then
            pinnedItems[#pinnedItems + 1] = d
        end
        if d.isRecent then
            recentItems[#recentItems + 1] = d
        end
        local skipCat = d.pinned
        local ci = d.categoryIndex
        if ci and not skipCat then
            if not byCategory[ci] then byCategory[ci] = {} end
            byCategory[ci][#byCategory[ci] + 1] = d
        end
    end

    local cats = Categories:GetCategories()
    for ci, cat in ipairs(cats) do
        if cat.isPinned then
            byCategory[ci] = pinnedItems
        elseif cat.isRecent then
            byCategory[ci] = recentItems
        end
    end

    return {
        allItems     = allItems,
        byBag        = byBag,
        freePerBag   = freePerBag,
        capPerBag    = capPerBag,
        mainFree     = mainFree,
        mainTotal    = mainTotal,
        reagFree     = reagFree,
        reagTotal    = reagTotal,
        byCategory   = byCategory,
        counts       = counts,
        totalItems   = total,
        pinnedItems  = pinnedItems,
        recentItems  = recentItems,
        specialBags  = specialSet,
    }
end

Data.ScanBags = ScanBags

-- How many secure item buttons the bag window keeps ready. Combat forbids making new ones, so
-- there must be one per bag slot plus spare for items shown twice (pinned strip, trade offers).
function Data.ButtonPoolTarget()
    local total = 0
    for bag = 0, 5 do
        total = total + ((C_Container and C_Container.GetContainerNumSlots(bag)) or 0)
    end
    return math.max(140, total + 40)
end
