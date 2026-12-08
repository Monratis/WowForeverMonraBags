-- MonraBagSystem: client-side bag & bank sorter supporting sort-locked slots,
-- stack consolidation, specialty bags, and bottom-packing layout.
local _, ns = ...

local Data = ns.Data
local HasBitOverlap = ns.HasBitOverlap

local BagSorter = {}
ns.BagSorter = BagSorter

local GetSlotsFn = C_Container.GetContainerNumSlots
local GetFreeSlotsFn = C_Container.GetContainerNumFreeSlots
local GetContainerItemInfoFn = C_Container.GetContainerItemInfo
local GetLinkFn = C_Container.GetContainerItemLink
local PickupItemFn = C_Container.PickupContainerItem
local GetItemFamilyFn = C_Item.GetItemFamily
local GetItemInfoFn = C_Item.GetItemInfo

local REAGENT_BAG = 5
local STEP_DELAY = 0.06
local LOCK_RETRY_DELAY = 0.12
local MAX_STEPS = 250
local MAX_LOCK_RETRIES = 15

local _active = nil

local function CanSortNow(isBank)
    if InCombatLockdown and InCombatLockdown() then return false end
    if CursorHasItem and CursorHasItem() then return false end
    -- Never move items while a trade is open: offers and slots must stay where the player put them.
    if Data.IsItemPanelOpen("trade") then return false end
    if not isBank and ns.Conflicts and ns.Conflicts.Yields("bags.window") then return false end
    if isBank and ns.BankWindow and ns.BankWindow.IsAtBank and not ns.BankWindow.IsAtBank() then
        return false
    end
    return true
end

local function BuildBagDefs(isBank)
    local defs = {}
    if isBank then
        local tabs = ns.Offline and ns.Offline.GetActiveBankTabs and ns.Offline.GetActiveBankTabs() or {}
        for _, t in ipairs(tabs) do
            local family = GetFreeSlotsFn and select(2, GetFreeSlotsFn(t.bagID)) or 0
            defs[#defs + 1] = {
                bag = t.bagID,
                family = family or 0,
                isReagentBag = false,
            }
        end
        return defs
    end

    for bag = 0, 4 do
        local num = GetSlotsFn and GetSlotsFn(bag) or 0
        if num > 0 then
            local family = 0
            if bag > 0 and GetFreeSlotsFn then
                family = select(2, GetFreeSlotsFn(bag)) or 0
            end
            defs[#defs + 1] = {
                bag = bag,
                family = family,
                isReagentBag = false,
            }
        end
    end

    if GetSlotsFn and (GetSlotsFn(REAGENT_BAG) or 0) > 0 then
        local fifthFam = ns.FifthSlotFamily and ns.FifthSlotFamily() or 0
        if fifthFam == 0 and GetFreeSlotsFn then
            fifthFam = select(2, GetFreeSlotsFn(REAGENT_BAG)) or 0
        end
        defs[#defs + 1] = {
            bag = REAGENT_BAG,
            family = fifthFam,
            isReagentBag = true,
        }
    end
    return defs
end

local function PairKey(a, b)
    return tostring(a.bag) .. ":" .. tostring(a.slot) .. ">" .. tostring(b.bag) .. ":" .. tostring(b.slot)
end

local function Accepts(item, family, isReagentBag)
    if (family or 0) == 0 then return true end
    if HasBitOverlap and HasBitOverlap(item._itemFamily, family) then return true end
    if isReagentBag and item._isReagent then return true end
    return false
end

local function CollectSnapshot(bagDefs)
    Data.ReleaseAllSlotTables("sorter")
    local slots = {}
    local items = {}
    local anyLocked = false

    for bIndex, bdef in ipairs(bagDefs) do
        local num = GetSlotsFn and GetSlotsFn(bdef.bag) or 0
        for slot = 1, num do
            if not (Data.IsSlotLocked and Data.IsSlotLocked(bdef.bag, slot)) then
                local info = GetContainerItemInfoFn and GetContainerItemInfoFn(bdef.bag, slot)
                if info and info.isLocked then
                    anyLocked = true
                end
                local entry = nil
                if info and info.itemID then
                    local link = info.hyperlink or (GetLinkFn and GetLinkFn(bdef.bag, slot))
                    entry = Data.AcquireSlotTable("sorter")
                    entry.bag = bdef.bag
                    entry.slot = slot
                    entry.info = info
                    entry.itemLink = link
                    entry._bagOrder = bIndex
                    entry._itemFamily = GetItemFamilyFn and (GetItemFamilyFn(link or info.itemID) or 0) or 0
                    entry._isReagent = GetItemInfoFn and (select(17, GetItemInfoFn(link or info.itemID)) == true) or false
                    entry._maxStack = GetItemInfoFn and (select(8, GetItemInfoFn(link or info.itemID)) or 1) or 1
                    items[#items + 1] = entry
                end
                slots[#slots + 1] = {
                    bag = bdef.bag,
                    slot = slot,
                    bagOrder = bIndex,
                    family = bdef.family or 0,
                    isReagentBag = bdef.isReagentBag == true,
                    actual = entry,
                    want = nil,
                }
            end
        end
    end

    Data.PreCacheSortFields(items)
    return slots, items, anyLocked
end

local function CompareSortEntries(a, b)
    if Data.VisualSortCompare(a, b) then return true end
    if Data.VisualSortCompare(b, a) then return false end
    local sa = a._stackCount or (a.info and a.info.stackCount) or 1
    local sb = b._stackCount or (b.info and b.info.stackCount) or 1
    if sa ~= sb then return sa > sb end
    if a._bagOrder ~= b._bagOrder then
        return (a._bagOrder or 0) < (b._bagOrder or 0)
    end
    return (a.slot or 0) < (b.slot or 0)
end

local function CanStackPair(srcItem, dstItem)
    if not srcItem or not dstItem then return false end
    if srcItem.info.itemID ~= dstItem.info.itemID then return false end
    if (srcItem.info.isBound == true) ~= (dstItem.info.isBound == true) then return false end
    local maxStack = dstItem._maxStack or 1
    if maxStack <= 1 then return false end
    if (dstItem.info.stackCount or 1) >= maxStack then return false end
    return (srcItem.info.stackCount or 1) < maxStack
end

local function FindStackMerge(slots, blockedPairs, sortToBottom)
    -- Consolidate specialty-bag items first, then general slots.
    for pass = 1, 2 do
        local wantSpec = (pass == 1)
        local dStart = sortToBottom and #slots or 1
        local dEnd   = sortToBottom and 1 or #slots
        local dStep  = sortToBottom and -1 or 1
        for di = dStart, dEnd, dStep do
            local dst = slots[di]
            local dstIsSpec = (dst.family ~= 0)
            if dstIsSpec == wantSpec and dst.actual then
                local sStart = sortToBottom and 1 or #slots
                local sEnd   = sortToBottom and #slots or 1
                local sStep  = sortToBottom and 1 or -1
                for si = sStart, sEnd, sStep do
                    if si ~= di then
                        local src = slots[si]
                        if src.actual and CanStackPair(src.actual, dst.actual)
                            and Accepts(src.actual, dst.family, dst.isReagentBag)
                            and not blockedPairs[PairKey(src, dst)] then
                            return src, dst
                        end
                    end
                end
            end
        end
    end
    return nil, nil
end

local function AssignBagGroup(specSlots, items, assigned, sortToBottom, matchFn)
    if #specSlots == 0 then return end
    local matched = {}
    for _, item in ipairs(items) do
        if not assigned[item] and matchFn(item, specSlots[1]) then
            matched[#matched + 1] = item
            if #matched >= #specSlots then break end
        end
    end
    local count = #matched
    if count == 0 then return end
    local offset = sortToBottom and (#specSlots - count) or 0
    for i = 1, count do
        specSlots[offset + i].want = matched[i]
        assigned[matched[i]] = true
    end
end

local function AssignTargetLayout(slots, items, sortToBottom)
    table.sort(items, CompareSortEntries)
    local assigned = {}

    -- Group specialty bags so items fill each compatible specialty bag before general bags.
    local byBag = {}
    local bagOrder = {}
    local genSlots = {}
    for _, s in ipairs(slots) do
        if s.family ~= 0 then
            if not byBag[s.bag] then
                byBag[s.bag] = {}
                bagOrder[#bagOrder + 1] = s.bag
            end
            byBag[s.bag][#byBag[s.bag] + 1] = s
        else
            genSlots[#genSlots + 1] = s
        end
    end

    -- Assign non-reagent specialty bags first so dedicated herb/soul/ammo items stay in their bags.
    for _, bagID in ipairs(bagOrder) do
        local group = byBag[bagID]
        if not group[1].isReagentBag then
            AssignBagGroup(group, items, assigned, sortToBottom, function(item, slot0)
                return Accepts(item, slot0.family, false)
            end)
        end
    end
    for _, bagID in ipairs(bagOrder) do
        local group = byBag[bagID]
        if group[1].isReagentBag then
            AssignBagGroup(group, items, assigned, sortToBottom, function(item, slot0)
                return Accepts(item, slot0.family, true)
            end)
        end
    end

    -- General bag slots take all remaining items.
    local rem = {}
    for _, item in ipairs(items) do
        if not assigned[item] then
            rem[#rem + 1] = item
        end
    end
    local count = math.min(#rem, #genSlots)
    local offset = sortToBottom and (#genSlots - count) or 0
    for i = 1, count do
        genSlots[offset + i].want = rem[i]
    end
end

local function SameSlotItem(a, b)
    if not a and not b then return true end
    if not a or not b then return false end
    if a.info.itemID ~= b.info.itemID then return false end
    if (a.info.stackCount or 1) ~= (b.info.stackCount or 1) then return false end
    if (a.info.isBound == true) ~= (b.info.isBound == true) then return false end
    return a.itemLink == b.itemLink
end

local function FindCompatibleEmpty(slots, item, blockedPairs, srcSlot)
    for _, s in ipairs(slots) do
        if not s.actual and Accepts(item, s.family, s.isReagentBag)
            and not blockedPairs[PairKey(srcSlot, s)] then
            return s
        end
    end
    return nil
end

local function FindSwapMove(slots, blockedPairs)
    for _, dst in ipairs(slots) do
        if dst.want and not SameSlotItem(dst.actual, dst.want) then
            local src = nil
            for _, cand in ipairs(slots) do
                if cand ~= dst and cand.actual
                    and SameSlotItem(cand.actual, dst.want)
                    and not SameSlotItem(cand.actual, cand.want)
                    and not blockedPairs[PairKey(cand, dst)] then
                    src = cand
                    break
                end
            end
            if not src then
                for _, cand in ipairs(slots) do
                    if cand ~= dst and cand.actual
                        and SameSlotItem(cand.actual, dst.want)
                        and not blockedPairs[PairKey(cand, dst)] then
                        src = cand
                        break
                    end
                end
            end
            if src then
                if not dst.actual or Accepts(dst.actual, src.family, src.isReagentBag) then
                    return src, dst
                end
                local emptySlot = FindCompatibleEmpty(slots, dst.actual, blockedPairs, dst)
                if emptySlot then
                    return dst, emptySlot
                end
            end
        end
    end
    return nil, nil
end

local function FinishRun(moved)
    local run = _active
    _active = nil
    Data.ReleaseAllSlotTables("sorter")
    if run and run.onDone then
        run.onDone(moved or run.moved or 0)
    end
end

local function StepSort()
    local run = _active
    if not run then return end

    if run.steps >= MAX_STEPS or not CanSortNow(run.isBank) then
        FinishRun(run.moved)
        return
    end

    local bagDefs = BuildBagDefs(run.isBank)
    if #bagDefs == 0 then
        FinishRun(run.moved)
        return
    end

    local slots, items, anyLocked = CollectSnapshot(bagDefs)
    if anyLocked then
        if run.lockRetries < MAX_LOCK_RETRIES and C_Timer and C_Timer.After then
            run.lockRetries = run.lockRetries + 1
            C_Timer.After(LOCK_RETRY_DELAY, StepSort)
        else
            FinishRun(run.moved)
        end
        return
    end
    run.lockRetries = 0

    local sortToBottom = Data.GetSetting("sortToBottom") == true
    local src, dst = FindStackMerge(slots, run.blocked, sortToBottom)
    if not src then
        AssignTargetLayout(slots, items, sortToBottom)
        src, dst = FindSwapMove(slots, run.blocked)
    end

    if not src or not dst then
        FinishRun(run.moved)
        return
    end

    PickupItemFn(src.bag, src.slot)
    if not (CursorHasItem and CursorHasItem()) then
        if run.lockRetries < MAX_LOCK_RETRIES and C_Timer and C_Timer.After then
            run.lockRetries = run.lockRetries + 1
            C_Timer.After(LOCK_RETRY_DELAY, StepSort)
        else
            FinishRun(run.moved)
        end
        return
    end

    PickupItemFn(dst.bag, dst.slot)
    if CursorHasItem and CursorHasItem() then
        if ClearCursor then ClearCursor() end
        run.blocked[PairKey(src, dst)] = true
    else
        run.moved = run.moved + 1
    end

    run.steps = run.steps + 1
    if C_Timer and C_Timer.After then
        C_Timer.After(STEP_DELAY, StepSort)
    else
        FinishRun(run.moved)
    end
end

local function StartSort(isBank, onDone)
    if _active then
        if onDone then onDone(0) end
        return false
    end
    if not CanSortNow(isBank) or not (C_Timer and C_Timer.After) then
        if onDone then onDone(0) end
        return false
    end
    _active = {
        isBank = isBank == true,
        onDone = onDone,
        steps = 0,
        moved = 0,
        lockRetries = 0,
        blocked = {},
    }
    StepSort()
    return true
end

function BagSorter.SortBags(onDone)
    return StartSort(false, onDone)
end

function BagSorter.SortBank(onDone)
    return StartSort(true, onDone)
end

function BagSorter.IsSorting()
    return _active ~= nil
end

function BagSorter.Stop()
    if not _active then return end
    local moved = _active.moved or 0
    FinishRun(moved)
end

function BagSorter.ShowSortMenu(anchor, onChanged)
    local Sidebar = ns.Sidebar
    local Select = ns.Select
    local L = ns.L
    if not (Sidebar and Sidebar.ShowContextMenu and Select and L) then return end
    Sidebar.ShowContextMenu(anchor, {
        {
            text = L("sort_lock_slots"),
            checked = Select.GetMode() == "sortlock",
            onClick = function() Select.EnterSortLockMode() end,
        },
        {
            text = L("sort_clear_locks"),
            dim = not (Data.HasLockedSlots and Data.HasLockedSlots()),
            onClick = function()
                if Data.ClearLockedSlots then
                    Data.ClearLockedSlots()
                    if onChanged then onChanged() end
                end
            end,
        },
        { separator = true },
        {
            text = L("sort_to_bottom"),
            checked = Data.GetSetting("sortToBottom") == true,
            onClick = function()
                if ns.db then ns.db.sortToBottom = Data.GetSetting("sortToBottom") ~= true end
                if onChanged then onChanged() end
            end,
        },
        {
            text = L("sort_use_client"),
            checked = Data.GetSetting("useClientSorter") == true,
            onClick = function()
                if ns.db then ns.db.useClientSorter = Data.GetSetting("useClientSorter") ~= true end
            end,
        },
    })
end
