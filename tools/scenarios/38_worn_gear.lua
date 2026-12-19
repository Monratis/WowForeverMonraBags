local Wow = require("wow")

-- Scenario 38: gear worn lately (a second set for another role) is never junked or sold automatically.
local function Sword(n)
    return { itemID = n, name = "Sword " .. n, quality = 1, classID = 2, subClassID = 7,
        equipLoc = "INVTYPE_WEAPON", sellPrice = 300 }
end
local items = {}
for n = 80001, 80005 do items[n] = Sword(n) end
local c = Wow.new({ bagCap = { [0] = 20, [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0 }, items = items })

local mainHand = 80001
c.env.GetInventoryItemID = function(_, slot)
    if slot == 16 then return mainHand end
end
c.load(".")
local ns = c.ns

local function Wear(id)
    mainHand = id
    c.fire("PLAYER_EQUIPMENT_CHANGED", 16)
end
local function Junk(id)
    c.setItem(0, 1, id)
    return ns.CategoryManager:IsJunk(id, 1, 0, 1, c.env.C_Container.GetContainerItemLink(0, 1))
end

assert(Junk(80004), "a never worn white sword is junk")
Wear(80002)
Wear(80001)
Wear(80002)
assert(not Junk(80001), "the other set stays out of Junk after swapping back and forth")
Wear(80003)
assert(not Junk(80001) and not Junk(80002), "a third set keeps the first two")
Wear(80005)
assert(Junk(80001), "gear pushed out by three newer pieces is junk again")
assert(ns.CategoryManager:IsProtectedFromSale(80002, nil, nil, nil), "worn gear is protected from price selling")

ns.CategoryManager:AssignItem(80002, "Junk")
assert(Junk(80002), "marking worn gear as junk by hand wins")

c.fire("PLAYER_LOGOUT")
assert(c.env.MonraBagSystemDB.charTemplate.wornGear == nil, "worn gear must not pass to other characters")

print("38 ok")
