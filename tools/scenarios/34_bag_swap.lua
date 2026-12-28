-- Right-clicking a bigger bag with all bag slots taken empties the smallest bag and puts the new one there.
local Wow = require("wow")

local NEW, OLD = 5001, 5002

local function NewClient(newBagAt)
    local c = Wow.new({ items = {}, accountDB = { setupRev = 3 } })
    c.load(".")
    local env = c.env
    env.CONTAINER_SLOTS = "%d Slot %s"
    env.IsModifierKeyDown = function() return false end
    for bag, size in pairs({ [0] = 16, [1] = 10, [2] = 6, [3] = 10, [4] = 10 }) do c.bagCap[bag] = size end
    c.itemCatalog[NEW] = { itemID = NEW, name = "Big Bag", classID = 1, quality = 1 }
    c.itemCatalog[OLD] = { itemID = OLD, name = "Small Bag", classID = 1, quality = 1 }
    local tooltip = env.C_TooltipInfo.GetBagItem
    env.C_TooltipInfo.GetBagItem = function(bag, slot)
        local data = tooltip(bag, slot)
        local item = env.C_Container.GetContainerItemInfo(bag, slot)
        if item and item.itemID == NEW then data.lines[#data.lines + 1] = { leftText = "14 Slot Bag" } end
        return data
    end
    -- Equipping on an occupied bag slot hands the old bag back to the slot the new one came from.
    env.PutItemInBag = function(invSlot)
        local cur = c.cursor
        c.equippedInto = invSlot - 30
        c.bagCap[c.equippedInto] = 14
        c.setItem(cur.fromBag, cur.fromSlot, OLD)
        c.cursor = nil
    end
    c.setItem(newBagAt[1], newBagAt[2], NEW)
    return c
end

local function RightClick(c, bag, slot)
    c.ns.BagSwap.PreClick(bag, slot, "RightButton")
    c.ns.BagSwap.PostClick()
    c.advance(1)
end

local function ItemAt(c, bag, slot)
    local info = c.env.C_Container.GetContainerItemInfo(bag, slot)
    return info and info.itemID
end

-- The smallest bag is emptied and replaced; the old one takes the new bag's place.
local c = NewClient({ 0, 1 })
c.setItem(2, 1, 1001)
c.setItem(2, 4, 1002)
RightClick(c, 0, 1)
assert(c.equippedInto == 2, "the 6 slot bag is the one replaced")
assert(ItemAt(c, 0, 1) == OLD, "the old bag lands where the new one was")
assert(not ItemAt(c, 2, 1) and not ItemAt(c, 2, 4), "its items left the old bag")

-- The new bag may sit inside the bag it replaces.
c = NewClient({ 2, 3 })
RightClick(c, 2, 3)
assert(c.equippedInto == 2 and c.cursor == nil, "a new bag inside the small one is moved out and equipped")

-- No room for the old bag's items: nothing moves and the player is told.
c = NewClient({ 0, 1 })
for bag = 0, 4 do
    for slot = 1, c.bagCap[bag] do
        if not (bag == 0 and slot == 1) then c.setItem(bag, slot, 1001) end
    end
end
local chat = #c.chatLog
RightClick(c, 0, 1)
assert(not c.equippedInto and ItemAt(c, 0, 1) == NEW, "nothing is swapped without room")
assert(#c.chatLog > chat, "the player is told why")

-- At a merchant and with an empty bag slot the game's own right-click is left alone.
c = NewClient({ 0, 1 })
c.env.MerchantFrame = { IsShown = function() return true end }
RightClick(c, 0, 1)
assert(not c.equippedInto, "no swap while selling")
c = NewClient({ 0, 1 })
c.bagCap[4] = 0
RightClick(c, 0, 1)
assert(not c.equippedInto, "an empty bag slot is left to the game")
-- A bigger quiver replaces the small one, and the arrows are not routed back while it empties.
c = NewClient({ 0, 1 })
c.itemCatalog[NEW].classID, c.itemCatalog[NEW].family = 11, 1
c.itemCatalog[6001] = { itemID = 6001, name = "Rough Arrow", classID = 6, quality = 1, family = 1 }
c.bagFamily[2] = 1
c.setItem(2, 1, 6001, { stackCount = 20 })
c.ns.BagSwap.PreClick(0, 1, "RightButton")
c.ns.BagSwap.PostClick()
for _ = 1, 20 do
    c.fire("BAG_UPDATE_DELAYED")
    c.advance(0.15)
end
assert(c.equippedInto == 2, "the quiver is swapped")
print("34 ok")
