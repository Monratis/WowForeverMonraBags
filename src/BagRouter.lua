-- MonraBagSystem: moves items out of the general bags into the bag made for them
-- (herbs to herb bags, ammo to quivers, shards to soul bags, crafting reagents to the
-- reagent bag), one item at a time, only when the game allows it.
local _, ns = ...

local Data = ns.Data
local SpecialBags = ns.SpecialBags
local FifthSlotFamily = ns.FifthSlotFamily

local BagRouter = {}
ns.BagRouter = BagRouter

local GetSlotsFn = C_Container and C_Container.GetContainerNumSlots or _G.GetContainerNumSlots
local GetFreeSlotsFn = C_Container and C_Container.GetContainerNumFreeSlots or _G.GetContainerNumFreeSlots
local GetContainerItemInfoFn = C_Container and C_Container.GetContainerItemInfo
local GetLinkFn = C_Container and C_Container.GetContainerItemLink or _G.GetContainerItemLink
local PickupItemFn = C_Container and C_Container.PickupContainerItem or _G.PickupContainerItem
local GetItemFamilyFn = C_Item and C_Item.GetItemFamily or _G.GetItemFamily
local GetItemInfoFn = C_Item and C_Item.GetItemInfo or _G.GetItemInfo

local REAGENT_BAG = 5
local STEP_DELAY = 0.15

-- Items the reagent bag refused this session. The game takes only crafting reagents
-- there (never class spell reagents), so refusals are rare and stay silent.
local _refused = {}
local _queued = false
local _explicitRun = nil

local function HasBitOverlap(a, b)
    if type(a) ~= "number" or type(b) ~= "number" or a <= 0 or b <= 0 then return false end
    local bitlib = _G.bit or _G.bit32
    if bitlib and bitlib.band then return bitlib.band(a, b) ~= 0 end
    while a > 0 and b > 0 do
        if (a % 2) >= 1 and (b % 2) >= 1 then return true end
        a = math.floor(a / 2)
        b = math.floor(b / 2)
    end
    return false
end

local function CanMoveNow()
    if Data.GetSetting("routeToSpecialBags") == false then return false end
    if InCombatLockdown and InCombatLockdown() then return false end
    if CursorHasItem and CursorHasItem() then return false end
    if Data.IsAnyItemPanelOpen() then return false end
    if ns.BagWindow and ns.BagWindow.IsSorting and ns.BagWindow.IsSorting() then return false end
    local conflicts = ns.Conflicts
    if conflicts and conflicts.Yields("bags.window") then return false end
    return PickupItemFn ~= nil and GetContainerItemInfoFn ~= nil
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

local function Accepts(target, itemID, link)
    local family = GetItemFamilyFn and GetItemFamilyFn(link or itemID)
    if HasBitOverlap(family, target.family) then return true end
    if not target.isReagentBag then return false end
    if _refused[itemID] then return false end
    local isReagent = GetItemInfoFn and select(17, GetItemInfoFn(link or itemID))
    return isReagent == true
end

-- A partial stack of the same item first, otherwise the first empty slot.
local function FindSlot(target, itemID)
    local num = GetSlotsFn and GetSlotsFn(target.bag) or 0
    local maxStack = GetItemInfoFn and select(8, GetItemInfoFn(itemID)) or 1
    local empty
    for slot = 1, num do
        local info = GetContainerItemInfoFn(target.bag, slot)
        if not info or not info.itemID then
            empty = empty or slot
        elseif info.itemID == itemID and not info.isLocked and (info.stackCount or 1) < (maxStack or 1) then
            return slot, true
        end
    end
    return empty, false
end

local function NextMove()
    local targets = TargetBags()
    if #targets == 0 then return nil end
    local special = SpecialBags() or {}
    for bag = 0, 4 do
        if not special[bag] then
            for slot = 1, (GetSlotsFn and GetSlotsFn(bag) or 0) do
                local info = GetContainerItemInfoFn(bag, slot)
                if info and info.itemID and not info.isLocked then
                    local link = info.hyperlink or (GetLinkFn and GetLinkFn(bag, slot))
                    for _, target in ipairs(targets) do
                        if Accepts(target, info.itemID, link) then
                            local dstSlot, isStack = FindSlot(target, info.itemID)
                            if dstSlot then
                                return bag, slot, target, dstSlot, isStack, info.itemID
                            end
                        end
                    end
                end
            end
        end
    end
    return nil
end

local function MoveOne()
    if not CanMoveNow() then return false end
    local bag, slot, target, dstSlot, isStack, itemID = NextMove()
    if not bag then return false end
    PickupItemFn(bag, slot)
    if not (CursorHasItem and CursorHasItem()) then return false end
    PickupItemFn(target.bag, dstSlot)
    if CursorHasItem and CursorHasItem() then
        -- A refused drop or the rest of a topped-up stack: put it back where it was.
        if ClearCursor then ClearCursor() end
        if not isStack and target.isReagentBag then
            _refused[itemID] = true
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
