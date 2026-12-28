local Wow = require("wow")

-- Scenario 73: moving ammo into the quiver must leave spare quivers alone, and must give up
-- on a move the server keeps sending back instead of repeating it for ever.

local ITEMS = {
    [71001] = { itemID = 71001, name = "Rough Arrow", quality = 1, classID = 6, subClassID = 2, sellPrice = 1, family = 1 },
    -- A quiver reports the family it holds, exactly like the arrows themselves.
    [71002] = { itemID = 71002, name = "Spare Quiver", quality = 1, classID = 11, subClassID = 2, sellPrice = 1, family = 1 },
}

-- rejectBag: the server turns down every drop there after the cursor has let go.
local function SetupClient(rejectBag)
    local c = Wow.new({
        bagCap = { [0] = 16, [1] = 0, [2] = 0, [3] = 0, [4] = 10 },
        bagFamily = { [0] = 0, [4] = 1 },
        items = ITEMS,
    })
    local pickups = {}
    local orig = c.env.C_Container.PickupContainerItem
    c.env.C_Container.PickupContainerItem = function(bag, slot)
        if not c.cursor then
            pickups[#pickups + 1] = bag .. ":" .. slot
        elseif bag == rejectBag then
            c.cursor = nil
            return
        end
        return orig(bag, slot)
    end
    c.load(".")
    return c, pickups
end

local function Churn(c, times)
    for _ = 1, times do
        c.fire("BAG_UPDATE_DELAYED")
        c.advance(0.3)
    end
end

-- 1. Arrows go into the quiver, the spare quiver is never touched
do
    local c, pickups = SetupClient()
    c.setItem(0, 1, 71002)
    c.setItem(0, 2, 71001, { stackCount = 20 })
    Churn(c, 10)
    assert(c.containers[4][1] and c.containers[4][1].itemID == 71001, "arrows must reach the quiver")
    assert(c.containers[0][1] and c.containers[0][1].itemID == 71002, "spare quiver must stay in the backpack")
    assert(#pickups == 1, "only the arrows may be picked up, got " .. table.concat(pickups, " "))
end

-- 2. A drop the server rejects after the cursor is cleared is not repeated for ever
do
    local c, pickups = SetupClient(4)
    c.setItem(0, 1, 71001, { stackCount = 20 })
    Churn(c, 20)
    assert(#pickups == 3, "a bouncing move must stop after 3 tries, got " .. #pickups)
end

-- 3. Every kind of special bag: its items go in, a spare bag of the same kind stays out
local KINDS = {
    { name = "Quiver", family = 1, classID = 11 }, { name = "Ammo Pouch", family = 2, classID = 11 },
    { name = "Soul Bag", family = 4, classID = 1 }, { name = "Leatherworking Bag", family = 8, classID = 1 },
    { name = "Inscription Bag", family = 16, classID = 1 }, { name = "Herb Bag", family = 32, classID = 1 },
    { name = "Enchanting Bag", family = 64, classID = 1 }, { name = "Engineering Bag", family = 128, classID = 1 },
    { name = "Gem Bag", family = 512, classID = 1 }, { name = "Mining Bag", family = 1024, classID = 1 },
}

for i, kind in ipairs(KINDS) do
    local goods, spare = 72000 + i, 73000 + i
    ITEMS[goods] = { itemID = goods, name = kind.name .. " goods", quality = 1, classID = 7, sellPrice = 1, family = kind.family }
    ITEMS[spare] = { itemID = spare, name = "Spare " .. kind.name, quality = 1, classID = kind.classID, sellPrice = 1, family = kind.family }
    local c, pickups = SetupClient()
    c.bagFamily[4] = kind.family
    c.setItem(0, 1, spare)
    c.setItem(0, 2, goods, { stackCount = 5 })
    Churn(c, 6)
    assert(c.containers[4][1] and c.containers[4][1].itemID == goods, kind.name .. ": goods must go in")
    assert(c.containers[0][1] and c.containers[0][1].itemID == spare, kind.name .. ": spare bag must stay")
    assert(#pickups == 1, kind.name .. ": one move only, got " .. table.concat(pickups, " "))
end

-- 4. Two refused items taking turns, each locked while the server decides, both stop
do
    local c, pickups = SetupClient(4)
    ITEMS[71003] = { itemID = 71003, name = "Sharp Arrow", quality = 1, classID = 6, sellPrice = 1, family = 1 }
    c.setItem(0, 1, 71001, { stackCount = 20 })
    c.setItem(0, 2, 71003, { stackCount = 20 })
    for i = 1, 40 do
        c.containers[0][1].isLocked = i % 2 == 0
        c.containers[0][2].isLocked = i % 2 == 1
        Churn(c, 1)
    end
    assert(#pickups == 6, "three tries each, got " .. #pickups)
end

-- 5. While the auction house is open (a price scan included) nothing is moved or sorted
do
    local c, pickups = SetupClient()
    local sorts = 0
    c.env.C_Container.SortBags = function() sorts = sorts + 1 end
    c.fire("AUCTION_HOUSE_SHOW")
    c.setItem(0, 2, 71001, { stackCount = 20 })
    c.ns.BagWindow.Show()
    Churn(c, 10)
    assert(#pickups == 0, "nothing may move at the auction house, got " .. table.concat(pickups, " "))
    assert(sorts == 0, "no automatic sort at the auction house")
    c.fire("AUCTION_HOUSE_CLOSED")
    Churn(c, 3)
    assert(#pickups == 1, "arrows move once the auction house is closed, got " .. #pickups)
end
