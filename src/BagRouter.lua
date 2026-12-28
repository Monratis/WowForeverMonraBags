-- MonraUIBags: moves items out of the general bags into the bag made for them
-- (herbs to herb bags, ammo to quivers, shards to soul bags, crafting reagents to the
-- reagent bag), one item at a time, only when the game allows it.
local _, ns = ...

local Data = ns.Data
local SpecialBags = ns.SpecialBags
local FifthSlotFamily = ns.FifthSlotFamily
local HasBitOverlap = ns.HasBitOverlap

local BagRouter = {}
ns.BagRouter = BagRouter

local GetSlotsFn = C_Container.GetContainerNumSlots
local GetFreeSlotsFn = C_Container.GetContainerNumFreeSlots
local GetContainerItemInfoFn = C_Container and C_Container.GetContainerItemInfo
local PickupItemFn = C_Container.PickupContainerItem
local ItemBagFamily = ns.ItemBagFamily
local GetItemInfoFn = C_Item.GetItemInfo

local REAGENT_BAG = 5
local STEP_DELAY = 0.15

-- What a special bag would not take this session ("bag:itemID"), left alone and without a
-- message: the reagent bag turns down class spell reagents, and the server can refuse a drop
-- after the client has let go of the item, which then returns to its old slot.
local _refused = {}
local REPEAT_LIMIT = 3  -- the same move this often in a row is not working
local REPEAT_WINDOW = 5 -- seconds; later than this it is a new find, not a bounce
local _tries = {} -- [move] = { count, at }; several refused items take turns, so each is counted
local _queued = false
local _explicitRun = nil

local function CanMoveNow()
    if InCombatLockdown and InCombatLockdown() then return false end
    if CursorHasItem and CursorHasItem() then return false end
    if Data.IsAnyItemPanelOpen() then return false end
    -- A bag being swapped is emptied first: filling it again would stop the swap.
    if ns.BagSwap.IsSwapping() then return false end
    if ns.BagWindow and ns.BagWindow.IsSorting and ns.BagWindow.IsSorting() then return false end
    local conflicts = ns.Conflicts
    if conflicts and conflicts.Yields("bags.window") then return false end
    return PickupItemFn ~= nil and GetContainerItemInfoFn ~= nil
end

-- Item family and the crafting-reagent flag never change for an item ID, and every bag change
-- asks again for each item in the bags: the answers are kept for the session (only once the
-- game has the item's data, so an item still loading is asked again later).
local _familyOf = {}   -- [itemID] = bag family bits
local _isReagent = {}  -- [itemID] = true / false
local _maxStackOf = {} -- [itemID] = stack size

local function ItemFamily(itemID)
    local family = _familyOf[itemID]
    if family ~= nil then return family end
    family = ItemBagFamily(itemID)
    -- "No family" is only trusted once the item has loaded; a herb still loading may answer 0.
    if family ~= nil and (family ~= 0 or (GetItemInfoFn and GetItemInfoFn(itemID) ~= nil)) then
        _familyOf[itemID] = family
    end
    return family
end

local function IsCraftingReagent(itemID)
    local known = _isReagent[itemID]
    if known ~= nil then return known end
    if not GetItemInfoFn then return false end
    local name, _, _, _, _, _, _, maxStack, _, _, _, _, _, _, _, _, isReagent = GetItemInfoFn(itemID)
    if not name then return false end
    _isReagent[itemID] = isReagent == true
    _maxStackOf[itemID] = maxStack or 1
    return isReagent == true
end

local function MaxStack(itemID)
    local size = _maxStackOf[itemID]
    if size then return size end
    size = GetItemInfoFn and select(8, GetItemInfoFn(itemID))
    if size then _maxStackOf[itemID] = size end
    return size or 1
end

-- One read of a target bag: its first empty slot and, per item ID, a stack that still has room.
-- Every item in the general bags is then matched against this instead of reading the bag again.
local function ReadTargetSlots(target)
    local partial = {}
    for slot = 1, (GetSlotsFn and GetSlotsFn(target.bag) or 0) do
        local info = GetContainerItemInfoFn(target.bag, slot)
        local id = info and info.itemID
        if not id then
            target.empty = target.empty or slot
        elseif not partial[id] and not info.isLocked and (info.stackCount or 1) < MaxStack(id) then
            partial[id] = slot
        end
    end
    target.partial = partial
end

-- Bags that take only some items: profession/soul/ammo bags and an equipped reagent bag.
local function TargetBags()
    local targets = {}
    local special = SpecialBags() or {}
    for bag = 1, 4 do
        if special[bag] and GetFreeSlotsFn then
            local free, family = GetFreeSlotsFn(bag)
            if (family or 0) ~= 0 then
                targets[#targets + 1] = { bag = bag, family = family, free = free or 0 }
            end
        end
    end
    local fifthFam = FifthSlotFamily() or 0
    if fifthFam ~= 0 and GetSlotsFn and (GetSlotsFn(REAGENT_BAG) or 0) > 0 then
        local free = GetFreeSlotsFn and GetFreeSlotsFn(REAGENT_BAG) or 0
        targets[#targets + 1] = { bag = REAGENT_BAG, family = fifthFam, free = free or 0, isReagentBag = true }
    end
    return targets
end

local function RefusalKey(target, itemID)
    return target.bag .. ":" .. itemID
end

local function Accepts(target, itemID)
    if _refused[RefusalKey(target, itemID)] then return false end
    if HasBitOverlap(ItemFamily(itemID), target.family) then return true end
    if not target.isReagentBag then return false end
    return IsCraftingReagent(itemID)
end

-- A partial stack of the same item first, otherwise the first empty slot.
local function FindSlot(target, itemID)
    if not target.partial then ReadTargetSlots(target) end
    local stackSlot = target.partial[itemID]
    if stackSlot then return stackSlot, true end
    return target.empty, false
end

local function NextMove()
    local targets = TargetBags()
    if #targets == 0 then return nil end
    local special = SpecialBags() or {}
    local checked = {} -- item IDs already found to have no place, so their other stacks are skipped
    for bag = 0, 4 do
        if not special[bag] then
            for slot = 1, (GetSlotsFn and GetSlotsFn(bag) or 0) do
                local info = GetContainerItemInfoFn(bag, slot)
                local itemID = info and info.itemID
                if itemID and not info.isLocked and not checked[itemID] then
                    for _, target in ipairs(targets) do
                        if Accepts(target, itemID) then
                            local dstSlot, isStack = FindSlot(target, itemID)
                            if dstSlot then
                                return bag, slot, target, dstSlot, isStack, itemID
                            end
                        end
                    end
                    checked[itemID] = true
                end
            end
        end
    end
    return nil
end

-- True when this exact move keeps coming back: neither stack changed since the last try.
local function IsBouncing(bag, slot, target, dstSlot, itemID)
    local from = GetContainerItemInfoFn(bag, slot)
    local into = GetContainerItemInfoFn(target.bag, dstSlot)
    local move = table.concat({ bag, slot, itemID, from and from.stackCount or 1,
        target.bag, dstSlot, into and into.stackCount or 0 }, ":")
    local now = GetTime()
    local last = _tries[move]
    local count = (last and now - last.at < REPEAT_WINDOW) and last.count + 1 or 1
    _tries[move] = { count = count, at = now }
    return count > REPEAT_LIMIT
end

local function MoveOne()
    if not CanMoveNow() then return false end
    local bag, slot, target, dstSlot, isStack, itemID = NextMove()
    if not bag then return false end
    if IsBouncing(bag, slot, target, dstSlot, itemID) then
        _refused[RefusalKey(target, itemID)] = true
        return true
    end
    PickupItemFn(bag, slot)
    if not (CursorHasItem and CursorHasItem()) then return false end
    PickupItemFn(target.bag, dstSlot)
    if CursorHasItem and CursorHasItem() then
        -- A refused drop or the rest of a topped-up stack: put it back where it was.
        if ClearCursor then ClearCursor() end
        if not isStack and target.isReagentBag then
            _refused[RefusalKey(target, itemID)] = true
            return true
        end
        return false
    end
    return true
end

-- The player asked for it (Sort button): ignore the hover hold, move everything that fits, then call onDone(movedCount). With nothing to move,
-- onDone runs right away.
function BagRouter.RunNow(onDone)
    if _explicitRun or not (C_Timer and C_Timer.After) then
        if onDone then onDone(0) end
        return
    end
    _explicitRun = { onDone = onDone, steps = 0 }
    local function Step()
        local run = _explicitRun
        if run.steps < 80 and MoveOne() then
            run.steps = run.steps + 1
            C_Timer.After(STEP_DELAY, Step)
            return
        end
        _explicitRun = nil
        if run.onDone then run.onDone(run.steps) end
    end
    Step()
end

-- Runs a step shortly after bag changes settle; each successful move causes another
-- BAG_UPDATE_DELAYED, which queues the next step until nothing is left to move.
function BagRouter.Queue()
    if _queued or _explicitRun or not (C_Timer and C_Timer.After) then return end
    _queued = true
    C_Timer.After(STEP_DELAY, function()
        _queued = false
        -- Never shift tiles under the mouse: wait until the pointer leaves the bags.
        if Data.Hold.active then
            C_Timer.After(1, BagRouter.Queue)
            return
        end
        if MoveOne() then BagRouter.Queue() end
    end)
end
