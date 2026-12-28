-- MonraUIBags: right-clicking a bag in the bag window while all four bag slots are taken puts it on in
-- place of the smallest equipped bag of the same kind. The old bag is emptied into free slots first, and takes
-- the place the new one leaves behind. With an empty bag slot the game's own right-click already equips it.
local _, ns = ...

local L = ns.L
local Print = ns.Print
local IsSecret = ns.IsSecret
local Data = ns.Data

local BagSwap = {}
ns.BagSwap = BagSwap

local GetSlotsFn = C_Container.GetContainerNumSlots
local GetFreeSlotsFn = C_Container.GetContainerNumFreeSlots
local GetItemInfoFn = C_Container.GetContainerItemInfo
local PickupFn = C_Container.PickupContainerItem

local CLASS_CONTAINER = (Enum and Enum.ItemClass and Enum.ItemClass.Container) or 1
local CLASS_QUIVER = (Enum and Enum.ItemClass and Enum.ItemClass.Quiver) or 11
-- How often and how long to wait for the server to finish moving the old bag's items.
local STEP_SECONDS, MAX_STEPS = 0.2, 25

local _held      -- the bag being right-clicked, between PreClick and PostClick
local _swapping  -- a swap is under way

local function FamilyOf(bag)
    local _, family = GetFreeSlotsFn(bag)
    if IsSecret(family) then return nil end
    return family or 0
end

-- "%d Slot %s" (in some languages with numbered arguments) as a pattern that captures the number.
local function SlotLinePattern()
    local format = _G.CONTAINER_SLOTS
    if not format then return nil end
    local pattern = format:gsub("%%%d?%$?d", "\1"):gsub("%%%d?%$?s", "\2")
    pattern = pattern:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
    return (pattern:gsub("\1", "(%%d+)"):gsub("\2", ".-"))
end

-- The size of a bag that is still an item in a slot: only its tooltip says it.
local function BagItemSize(bag, slot)
    local pattern = SlotLinePattern()
    if not pattern then return nil end
    local size
    Data.ScanBagSlotLines(bag, slot, function(_, text)
        size = text and tonumber(text:match(pattern))
        return size ~= nil
    end)
    return size
end

-- The equipped bag the new one should replace: the smallest of its kind, when the new one is bigger.
local function TargetBag(itemID, newSize)
    local newFamily = C_Item.GetItemFamily(itemID) or 0
    local target, targetSize
    for bag = 1, 4 do
        local size = GetSlotsFn(bag) or 0
        -- A free bag slot: the game equips there by itself.
        if size <= 0 then return nil end
        if FamilyOf(bag) == newFamily and (not targetSize or size < targetSize) then
            target, targetSize = bag, size
        end
    end
    if target and newSize > targetSize then return target end
end

-- True where a right-click means something else: selling, depositing, mailing, trading, picking a target.
local function RightClickIsTaken()
    if ns.Select and ns.Select.GetMode() ~= "none" then return true end
    if ns.BankWindow and ns.BankWindow.IsAtBank() then return true end
    if ns.GuildBankWindow and ns.GuildBankWindow.IsLive() then return true end
    if SpellIsTargeting and SpellIsTargeting() then return true end
    for _, name in ipairs({ "MerchantFrame", "MailFrame", "TradeFrame", "AuctionFrame", "AuctionHouseFrame" }) do
        local frame = _G[name]
        if frame and frame:IsShown() then return true end
    end
    return false
end

-- The items now in `target` and a free general slot elsewhere for each; nil and the shortfall when short.
local function PlanMoves(target)
    local free = {}
    for bag = 0, 4 do
        if bag ~= target and (GetSlotsFn(bag) or 0) > 0 and (bag == 0 or FamilyOf(bag) == 0) then
            for slot = 1, GetSlotsFn(bag) do
                if not GetItemInfoFn(bag, slot) then free[#free + 1] = { bag, slot } end
            end
        end
    end
    local moves = {}
    for slot = 1, GetSlotsFn(target) do
        local info = GetItemInfoFn(target, slot)
        if info then moves[#moves + 1] = { from = slot, locked = info.isLocked } end
    end
    if #moves > #free then return nil, #moves - #free end
    for i, move in ipairs(moves) do
        move.bag, move.slot = free[i][1], free[i][2]
    end
    return moves
end

local function IsEmpty(bag)
    for slot = 1, GetSlotsFn(bag) or 0 do
        if GetItemInfoFn(bag, slot) then return false end
    end
    return true
end

local function Stop(message)
    _swapping = false
    if message then Print(message) end
end

-- Once the old bag is empty, drops the new one on its bag slot; the old one lands where the new one was.
local function EquipWhenEmpty(job, steps)
    if InCombatLockdown() or CursorHasItem() then return Stop(L("bs_failed")) end
    local info = GetItemInfoFn(job.bag, job.slot)
    if not info or info.isLocked or info.itemID ~= job.itemID or not IsEmpty(job.target) then
        if steps >= MAX_STEPS then return Stop(L("bs_failed")) end
        C_Timer.After(STEP_SECONDS, function() EquipWhenEmpty(job, steps + 1) end)
        return
    end
    PickupFn(job.bag, job.slot)
    PutItemInBag(C_Container.ContainerIDToInventoryID(job.target))
    -- A refused swap leaves the new bag on the cursor: put it back.
    if CursorHasItem() then ClearCursor() end
    Stop()
end

local function Start(job)
    if InCombatLockdown() or CursorHasItem() then return Stop() end
    local moves, short = PlanMoves(job.target)
    if not moves then return Stop(L("bs_no_room", short)) end
    for _, move in ipairs(moves) do
        if move.locked then return Stop(L("bs_failed")) end
    end
    for _, move in ipairs(moves) do
        -- The new bag may itself be inside the bag it replaces: it is followed to where it goes.
        if job.bag == job.target and job.slot == move.from then
            job.bag, job.slot = move.bag, move.slot
        end
        PickupFn(job.target, move.from)
        PickupFn(move.bag, move.slot)
    end
    EquipWhenEmpty(job, 0)
end

function BagSwap.IsSwapping()
    return _swapping == true
end

-- Runs before the game's own right-click. Holding the bag on the cursor locks its slot, so the game does
-- not equip or use it on top of the swap.
function BagSwap.PreClick(bag, slot, mouseButton)
    _held = nil
    if mouseButton ~= "RightButton" or _swapping or IsModifierKeyDown() then return end
    if InCombatLockdown() or CursorHasItem() or RightClickIsTaken() then return end
    local info = GetItemInfoFn(bag, slot)
    if not info or info.isLocked or not info.itemID then return end
    local _, _, _, _, _, classID = C_Item.GetItemInfoInstant(info.itemID)
    if classID ~= CLASS_CONTAINER and classID ~= CLASS_QUIVER then return end
    local size = BagItemSize(bag, slot)
    local target = size and TargetBag(info.itemID, size)
    if not target then return end
    PickupFn(bag, slot)
    if CursorHasItem() then
        _held = { bag = bag, slot = slot, itemID = info.itemID, target = target }
    end
end

function BagSwap.PostClick()
    local job = _held
    if not job then return end
    _held = nil
    ClearCursor()
    _swapping = true
    C_Timer.After(0, function() Start(job) end)
end
