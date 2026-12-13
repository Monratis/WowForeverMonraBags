local Wow = require("wow")

-- Scenario 35: only gray and hand-marked items are sold without asking. Everything else waits in the review list,
-- which sells at most 12 a click, and doubts about price or loot keep an item.
local items = {
    [60001] = { itemID = 60001, name = "Grey Fang", quality = 0, classID = 15, subClassID = 0, sellPrice = 10 },
    [60002] = { itemID = 60002, name = "Marked Cloth", quality = 1, classID = 7, subClassID = 5, sellPrice = 20 },
    [60003] = { itemID = 60003, name = "White Sword", quality = 1, classID = 2, subClassID = 7, equipLoc = "INVTYPE_WEAPON", sellPrice = 100 },
    [60004] = { itemID = 60004, name = "Grey Lockbox", quality = 0, classID = 15, subClassID = 0, sellPrice = 30 },
    [60005] = { itemID = 60005, name = "Grey Boots", quality = 0, classID = 4, subClassID = 2, equipLoc = "INVTYPE_FEET", sellPrice = 40 },
}
local c = Wow.new({ money = 0, bagCap = { [0] = 28, [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0 }, items = items })

local pawn = "no" -- "no" | "yes" | "error"
c.env.PawnIsInitialized = true
c.env.PawnCommon = { ShowBagUpgradeAdvisor = false } -- arrows off: selling still asks Pawn
c.env.PawnShouldItemLinkHaveUpgradeArrow = function(link)
    if not link:find("item:60005:", 1, true) then return false end
    if pawn == "error" then error("Pawn broke") end
    return pawn == "yes"
end

c.load(".")
local ns = c.ns
local function Has(slot) return c.env.C_Container.GetContainerItemInfo(0, slot) ~= nil end
local function Visit()
    c.atMerchant = true
    c.fire("MERCHANT_SHOW")
    c.advance(2)
end
local function Leave()
    c.atMerchant = false
    c.fire("MERCHANT_CLOSED")
    assert(not ns.SellReview.IsShown(), "the list closes with the merchant")
end

ns.db.autoSellJunk = true
ns.CategoryManager:AssignItem(60002, "Junk")

-- Gray boots stay only when Pawn says they are an upgrade, even with its arrows switched off; no answer is not a yes.
for _, verdict in ipairs({ "yes", "error" }) do
    pawn = verdict
    ns.Upgrades.Forget()
    c.setItem(0, 5, 60005)
    Visit()
    assert(Has(5) == (verdict == "yes"), "boots and Pawn saying " .. verdict)
    Leave()
end

c.setItem(0, 1, 60001)
c.setItem(0, 2, 60002)
c.setItem(0, 4, 60004)
c.containers[0][4].hasLoot = true
for slot = 6, 19 do c.setItem(0, slot, 60003) end -- 14 white swords
c.money = 0
Visit()
assert(not Has(1) and not Has(2), "gray and hand-marked go at once")
assert(Has(4), "a gray container with loot inside stays")
assert(c.money == 30, "only those two were sold, got " .. c.money)
assert(ns.SellReview.IsShown(), "white swords are listed")

-- A closed list stays closed for the visit; the button brings it back.
ns.SellReview.Hide()
ns.Merchant.SellJunk(true)
assert(not ns.SellReview.IsShown(), "a closed list is not forced back")
ns.Merchant.SellJunk(false, true)
assert(ns.SellReview.IsShown(), "asking again lists it again")

-- One click sells at most the 12 the vendor can give back, and skips an unticked row.
local window = c.env.MonraBagSellReview
window.rows[1]:GetScript("OnClick")(window.rows[1])
ns.SellReview.Sell()
assert(c.money == 30 + 11 * 100, "eleven ticked swords sold, got " .. c.money)
assert(Has(6), "the unticked sword stays")
assert(Has(18) and Has(19), "swords past the twelfth wait for the next click")
assert(ns.SellReview.IsShown(), "the rest is still listed")

-- A row whose slot changed since it was drawn sells nothing else.
c.setItem(0, 18, 60005)
pawn = "yes"
ns.Upgrades.Forget()
ns.SellReview.Sell()
assert(Has(18), "the item that moved into a listed slot is not sold")
assert(not Has(19) and Has(6), "the other listed sword goes, the unticked one still stays")
Leave()
print("35 ok")
