local _, ns = ...

local L = ns.L
local DEFAULTS = ns.DEFAULTS
local SpecialBags = ns.SpecialBags
local FifthSlotFamily = ns.FifthSlotFamily
local ItemStringFromLink = ns.ItemStringFromLink
local Categories = ns.CategoryManager

local Data = {}
ns.Data = Data

-------------------------------------------------------------------------------
--  Layout constants
-------------------------------------------------------------------------------

Data.SIDEBAR_W_EXPANDED  = 172
Data.SIDEBAR_W_COLLAPSED = 36
Data.SIDEBAR_PAD         = 6
Data.SIDEBAR_BTN_H       = 22
Data.SIDEBAR_ICON_SIZE   = 16
Data.SIDEBAR_INDENT      = 10
Data.HEADER_H            = 38
Data.FOOTER_H            = 30

Data.VIEW_ALL           = "all"
Data.VIEW_ONEBAG        = "onebag"
Data.VIEW_MULTIBAG      = "multibag"
Data.VIEW_BANK_SNAPSHOT = "bank"

-------------------------------------------------------------------------------
--  DB access helper (returns active SavedVariables or DEFAULTS pre-init)
-------------------------------------------------------------------------------

local function DB()
    return ns.db or DEFAULTS
end

local function AccountDB()
    return ns.accountDB or {}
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

local GetSlotsFn      = C_Container and C_Container.GetContainerNumSlots or _G.GetContainerNumSlots
local GetFreeSlotsFn  = C_Container and C_Container.GetContainerNumFreeSlots or _G.GetContainerNumFreeSlots
local GetContainerItemInfoFn = C_Container and C_Container.GetContainerItemInfo
local GetLinkFn       = C_Container and C_Container.GetContainerItemLink or _G.GetContainerItemLink
local GetBagNameFn    = C_Container and C_Container.GetBagName or _G.GetBagName

local GetItemInfoCompat = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetItemInfoInstantCompat = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local GetDetailedItemLevelInfoCompat = (C_Item and C_Item.GetDetailedItemLevelInfo) or GetDetailedItemLevelInfo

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
        cb(dirtyBags, dirtyBank)
    end
end

-------------------------------------------------------------------------------
--  Open external panel tracking (unmerges stacks safely on AH/Mail/Trade/Merchant)
-------------------------------------------------------------------------------

local _openItemPanels = {}
local _anyItemPanelOpen = false
local _unmergedLinks = {}
local _paintedPanelOpen = false
local _paintedUnmerged = false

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

function Data.HasPanelStateChangedSincePaint()
    local curUnmerged = next(_unmergedLinks) ~= nil
    return (_paintedPanelOpen ~= _anyItemPanelOpen) or (_paintedUnmerged ~= curUnmerged)
end

function Data.GetItemMergeKey(link)
    if not link or not link:find(":Player-", 1, true) then return link end
    return (link:gsub("(|Hitem:[^|]-):Player%-%d+%-%x+([:|])", "%1:%2", 1))
end

function Data.MarkLinkUnmerged(link)
    local key = Data.GetItemMergeKey(link)
    if key then _unmergedLinks[key] = true end
end

function Data.ClearUnmergedLinks()
    for k in pairs(_unmergedLinks) do _unmergedLinks[k] = nil end
end

-------------------------------------------------------------------------------
--  Item pinning (bonus-ID / upgrade-track aware)
-------------------------------------------------------------------------------

local _pinKeyCache = {}

local function NormalizePinKey(itemLink, itemID)
    if itemLink then
        local cached = _pinKeyCache[itemLink]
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
                _pinKeyCache[itemLink] = key
                return key
            end
        end
    end
    if itemID then
        return "p" .. tostring(itemID)
    end
    return nil
end

local function PinnedItems(create)
    local perChar = GetSetting("pinsPerCharacter")
    local adb = AccountDB()
    local db = DB()
    if not perChar then
        if create and not adb.pinnedItems then adb.pinnedItems = {} end
        return adb.pinnedItems or {}
    end
    if db.pinnedItems then
        return db.pinnedItems
    end
    if not create then
        return adb.pinnedItems or {}
    end
    db.pinnedItems = {}
    if adb.pinnedItems then
        for k, v in pairs(adb.pinnedItems) do
            if v then db.pinnedItems[k] = true end
        end
    end
    return db.pinnedItems
end

local function IsItemPinned(itemLink, itemID)
    local pins = PinnedItems(false)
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
    local pins = PinnedItems(true)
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
    local pins = PinnedItems(false)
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

function Data.TakeRecentBaseline()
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
    _prevCounts = counts
    _recentBaselineTaken = true
end

function Data.UpdateRecentFromCurrentBags()
    if not _recentBaselineTaken then
        Data.TakeRecentBaseline()
        return
    end
    local now = GetTime and GetTime() or 0
    local cur = {}
    for bag = 0, 5 do
        local num = GetSlotsFn and GetSlotsFn(bag) or 0
        for slot = 1, num do
            local info = GetContainerItemInfoFn and GetContainerItemInfoFn(bag, slot)
            local id = info and info.itemID
            if id then
                cur[id] = (cur[id] or 0) + (info.stackCount or 1)
            end
        end
    end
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
--  Tooltip scanner (unusable red-text check + bind type detection)
-------------------------------------------------------------------------------

local _scanTooltip
local _unusableCache = {}
local _unusableCacheLevel = 0
local _bindCache = {}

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
                if callback(i, line.leftText, line.leftColor, line.rightText, line.rightColor) then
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
        local lc, rc
        if left and left.GetTextColor then
            local r, g, b = left:GetTextColor()
            lc = { r = r, g = g, b = b }
        end
        if right and right.GetTextColor then
            local r, g, b = right:GetTextColor()
            rc = { r = r, g = g, b = b }
        end
        if callback(i, lText, lc, rText, rc) then
            return true
        end
    end
    return false
end

local function ScanLinkLines(itemLink, callback)
    if not itemLink then return false end
    if C_TooltipInfo and C_TooltipInfo.GetHyperlink then
        local data = C_TooltipInfo.GetHyperlink(itemLink)
        if data and data.lines then
            for i, line in ipairs(data.lines) do
                if callback(i, line.leftText, line.leftColor, line.rightText, line.rightColor) then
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
        local lc, rc
        if left and left.GetTextColor then
            local r, g, b = left:GetTextColor()
            lc = { r = r, g = g, b = b }
        end
        if right and right.GetTextColor then
            local r, g, b = right:GetTextColor()
            rc = { r = r, g = g, b = b }
        end
        if callback(i, lText, lc, rText, rc) then
            return true
        end
    end
    return false
end

local function IsRedColor(c)
    return c and c.r and c.r > 0.85 and (c.g or 0) < 0.28 and (c.b or 0) < 0.28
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
        if lText and lText ~= "" and IsRedColor(lc) then
            unusable = true
            return true
        end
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

function Data.ClearUnusableCache()
    _unusableCache = {}
end

local BIND_BOE  = _G.ITEM_BIND_ON_EQUIP
local BIND_BOP  = _G.ITEM_BIND_ON_PICKUP
local BIND_BOU  = _G.ITEM_BIND_ON_USE
local BIND_WUE  = _G.ITEM_ACCOUNTBOUND_UNTIL_EQUIP
local BIND_WBA  = _G.ITEM_BIND_TO_BNETACCOUNT or _G.ITEM_BNETACCOUNTBOUND or _G.ITEM_ACCOUNTBOUND

function Data.GetBindTypeText(bag, slot, itemLink, isBound)
    if not itemLink then return nil end
    local cacheKey = itemLink .. (isBound and ":1" or ":0")
    local cached = _bindCache[cacheKey]
    if cached ~= nil then return cached ~= false and cached or nil end

    local result = false
    local function checkLine(i, lText)
        if i <= 1 or i > 6 or not lText then return false end
        if BIND_WUE and lText == BIND_WUE then
            result = L("bind_wue")
            return true
        elseif BIND_WBA and (lText == BIND_WBA or lText == _G.ITEM_ACCOUNTBOUND or lText == _G.ITEM_BNETACCOUNTBOUND) then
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
    _bindCache[cacheKey] = result
    return result ~= false and result or nil
end

-------------------------------------------------------------------------------
--  Pooled slot tables
-------------------------------------------------------------------------------

local _slotPool = {}
local _slotPoolN = 0
local _activeSlotTables = {}
local _activeSlotN = 0

local function AcquireSlotTable()
    local t
    if _slotPoolN > 0 then
        t = _slotPool[_slotPoolN]
        _slotPool[_slotPoolN] = nil
        _slotPoolN = _slotPoolN - 1
        for k in pairs(t) do t[k] = nil end
    else
        t = {}
    end
    _activeSlotN = _activeSlotN + 1
    _activeSlotTables[_activeSlotN] = t
    return t
end

local function ReleaseAllSlotTables()
    for i = 1, _activeSlotN do
        _slotPoolN = _slotPoolN + 1
        _slotPool[_slotPoolN] = _activeSlotTables[i]
        _activeSlotTables[i] = nil
    end
    _activeSlotN = 0
end

Data.AcquireSlotTable     = AcquireSlotTable
Data.ReleaseAllSlotTables = ReleaseAllSlotTables

-------------------------------------------------------------------------------
--  Sort helpers & comparison
-------------------------------------------------------------------------------

function Data.PreCacheSortFields(items)
    for _, d in ipairs(items) do
        local info = d.info
        local link = d.itemLink or (info and info.hyperlink)
        if not d._sortName and link and GetItemInfoCompat then
            local name, _, quality, ilvl, _, _, _, _, equipLoc, _, _, classID, subClassID = GetItemInfoCompat(link)
            local effILvl = link and GetDetailedItemLevelInfoCompat and GetDetailedItemLevelInfoCompat(link)
            d._sortName = name or ""
            d._sortQuality = (info and info.quality) or quality or 0
            d._sortILvl = effILvl or ilvl or 0
            d._sortClassID = classID or 99
            d._sortSubClassID = subClassID or 99
            d._equipLoc = equipLoc or ""
            d._isGear = (classID == 2 or classID == 4)
        elseif not d._sortName and info and info.itemID and GetItemInfoInstantCompat then
            local _, _, _, equipLoc, _, classID, subClassID = GetItemInfoInstantCompat(info.itemID)
            d._sortName = ""
            d._sortQuality = info.quality or 0
            d._sortILvl = 0
            d._sortClassID = classID or 99
            d._sortSubClassID = subClassID or 99
            d._equipLoc = equipLoc or ""
            d._isGear = (classID == 2 or classID == 4)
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

function Data.MergeDuplicates(items)
    _paintedPanelOpen = _anyItemPanelOpen
    local curUnmerged = next(_unmergedLinks) ~= nil
    _paintedUnmerged = curUnmerged
    if _anyItemPanelOpen or GetSetting("mergeDuplicates") == false then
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
                    local proxy = AcquireSlotTable()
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
--  Swap detection between refreshes (updates saved order on bag swap)
-------------------------------------------------------------------------------

local _bagSnapshot = {}

function Data.TakeBagSnapshot(items)
    for k in pairs(_bagSnapshot) do _bagSnapshot[k] = nil end
    for _, d in ipairs(items) do
        if d.info and d.info.itemID then
            _bagSnapshot[(d.bag or 0) * 1000 + (d.slot or 0)] = d.info.itemID
        end
    end
end

function Data.DetectAndApplySwaps(items, applySwap)
    if next(_bagSnapshot) == nil then return false end
    local cur = {}
    for _, d in ipairs(items) do
        if d.info and d.info.itemID then
            cur[(d.bag or 0) * 1000 + (d.slot or 0)] = d.info.itemID
        end
    end

    local changes = {}
    for key, oldID in pairs(_bagSnapshot) do
        local curID = cur[key]
        if curID and curID ~= oldID then
            changes[#changes + 1] = { curID = curID, oldID = oldID }
        end
    end

    if #changes == 2 then
        local c1, c2 = changes[1], changes[2]
        if c1.curID == c2.oldID and c2.curID == c1.oldID and c1.curID ~= c2.curID then
            if applySwap then
                local id1, id2 = c1.curID, c2.curID
                for _, store in ipairs({ GetVisualOrder(), _virtualOrder }) do
                    for _, saved in pairs(store) do
                        local i1, i2
                        for i, sid in ipairs(saved) do
                            if sid == id1 and not i1 then i1 = i
                            elseif sid == id2 and not i2 then i2 = i end
                        end
                        if i1 and i2 then
                            saved[i1], saved[i2] = saved[i2], saved[i1]
                        end
                    end
                end
            end
            return true
        end
    end
    return false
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
    local fifthFamily = FifthSlotFamily()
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

local function ScanBags(opts)
    opts = opts or {}
    local onlyReagent = opts.onlyReagent
    local separateFifth = GetSetting("separateFifthSlot") ~= false and (FifthSlotFamily() ~= 0)
    local specialSet = SpecialBags() or {}

    ReleaseAllSlotTables()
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
        local isReag = (bag == 5 and FifthSlotFamily() ~= 0)

        local free = 0
        if numSlots > 0 and GetFreeSlotsFn then
            free = GetFreeSlotsFn(bag) or 0
        end
        freePerBag[bag] = free

        if isReag then
            reagFree = reagFree + free
            reagTotal = reagTotal + numSlots
        else
            mainFree = mainFree + free
            mainTotal = mainTotal + numSlots
        end

        local includeBag = true
        if onlyReagent and not isReag then includeBag = false end

        if includeBag and numSlots > 0 then
            for slot = 1, numSlots do
                local info = GetContainerItemInfoFn and GetContainerItemInfoFn(bag, slot)
                if info and info.itemID then
                    local link = info.hyperlink or (GetLinkFn and GetLinkFn(bag, slot))
                    local entry = AcquireSlotTable()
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

    local counts, total = Categories:ClassifyAll(allItems, separateFifth)
    local byCategory = {}
    local pinnedItems = {}
    local recentItems = {}
    local hidePinnedInCats = GetSetting("hidePinnedInCategories") == true
    local showPinned = GetSetting("showPinnedItems") ~= false
    local showRecent = GetSetting("showRecentItems") ~= false

    for _, d in ipairs(allItems) do
        if showPinned and d.pinned then
            pinnedItems[#pinnedItems + 1] = d
        end
        if showRecent and d.isRecent then
            recentItems[#recentItems + 1] = d
        end
        local skipCat = showPinned and d.pinned and hidePinnedInCats
        local ci = d.categoryIndex
        if ci and not skipCat then
            if not byCategory[ci] then byCategory[ci] = {} end
            byCategory[ci][#byCategory[ci] + 1] = d
        end
    end

    local cats = Categories:GetCategories()
    for ci, cat in ipairs(cats) do
        if cat.isPinned then
            byCategory[ci] = showPinned and pinnedItems or {}
        elseif cat.isRecent then
            byCategory[ci] = showRecent and recentItems or {}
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
