local Wow = require("wow")

-- Scenario 32: White (Common) items classified as junk and auto-sold following the safety rules,
-- keeping consumables, trade goods, recipes, containers, professions, quest items, battle pets,
-- shirts/tabards/totems/fishing poles, sets, pins, zero-value keepers, and special/reagent bags safe.
local c = Wow.new({
    money = 10000,
    bagCap = { [0] = 28, [1] = 16, [2] = 16, [3] = 0, [4] = 0, [5] = 12 },
    bagFamily = { [0] = 0, [1] = 0, [2] = 8, [3] = 0, [4] = 0, [5] = 2048 }, -- bag 2 = special, bag 5 = reagent
    equipSets = {
        [1] = { name = "RP Set", icon = 132633, items = { 40105 } },
    },
    items = {
        -- Should be treated as white junk & auto-sold:
        [40001] = { itemID = 40001, name = "Worn Shortbow", quality = 1, classID = 2, subClassID = 2, equipLoc = "INVTYPE_RANGED", sellPrice = 250 },
        [40002] = { itemID = 40002, name = "Rough Linen Robe", quality = 1, classID = 4, subClassID = 1, equipLoc = "INVTYPE_CHEST", sellPrice = 180 },
        [40003] = { itemID = 40003, name = "Cracked Fang", quality = 1, classID = 15, subClassID = 0, sellPrice = 50 }, -- Misc > Junk

        -- Must NOT be junk / must NOT be sold:
        [40101] = { itemID = 40101, name = "Refreshing Spring Water", quality = 1, classID = 0, subClassID = 5, sellPrice = 5 },
        [40102] = { itemID = 40102, name = "Linen Cloth", quality = 1, classID = 7, subClassID = 5, sellPrice = 13 },
        [40103] = { itemID = 40103, name = "Pattern: Red Linen Shirt", quality = 1, classID = 9, subClassID = 0, sellPrice = 100 },
        [40104] = { itemID = 40104, name = "Brown Leather Pouch", quality = 1, classID = 1, subClassID = 0, sellPrice = 250 },
        [40105] = { itemID = 40105, name = "Set White Bracers", quality = 1, classID = 4, subClassID = 1, equipLoc = "INVTYPE_WRIST", sellPrice = 90 },
        [40106] = { itemID = 40106, name = "Pinned White Sword", quality = 1, classID = 2, subClassID = 7, equipLoc = "INVTYPE_WEAPON", sellPrice = 300 },
        [40107] = { itemID = 40107, name = "Assigned White Shield", quality = 1, classID = 4, subClassID = 6, equipLoc = "INVTYPE_SHIELD", sellPrice = 220 },
        [40108] = { itemID = 40108, name = "Guild Tabard", quality = 1, classID = 4, subClassID = 0, equipLoc = "INVTYPE_TABARD", sellPrice = 100 },
        [40109] = { itemID = 40109, name = "White Tuxedo Shirt", quality = 1, classID = 4, subClassID = 0, equipLoc = "INVTYPE_BODY", sellPrice = 50 },
        [40110] = { itemID = 40110, name = "Fishing Pole", quality = 1, classID = 2, subClassID = 20, equipLoc = "INVTYPE_2HWEAPON", sellPrice = 75 },
        [40111] = { itemID = 40111, name = "Mining Pick", quality = 1, classID = 2, subClassID = 14, equipLoc = "INVTYPE_WEAPON", sellPrice = 16 },
        [40112] = { itemID = 40112, name = "Skinning Knife", quality = 1, classID = 19, subClassID = 0, sellPrice = 40 },
        [40113] = { itemID = 40113, name = "Hearthstone", quality = 1, classID = 15, subClassID = 4, sellPrice = 0 },
        [40114] = { itemID = 40114, name = "Enchanting Rod", quality = 1, classID = 15, subClassID = 4, sellPrice = 120 }, -- Misc > Other
        [40115] = { itemID = 40115, name = "Tagged Quest Sword", quality = 1, classID = 2, subClassID = 7, equipLoc = "INVTYPE_WEAPON", sellPrice = 200 },
        [40116] = { itemID = 40116, name = "Refundable White Mace", quality = 1, classID = 2, subClassID = 4, equipLoc = "INVTYPE_WEAPON", sellPrice = 300 },
        [40117] = { itemID = 40117, name = "Earth Totem", quality = 1, classID = 4, subClassID = 9, sellPrice = 10 },
        [40118] = { itemID = 40118, name = "Caged Pet", quality = 1, classID = 17, subClassID = 0, sellPrice = 100 },
        [40119] = { itemID = 40119, name = "Reagent Bag Sword", quality = 1, classID = 2, subClassID = 7, equipLoc = "INVTYPE_WEAPON", sellPrice = 500 },
        [40120] = { itemID = 40120, name = "Special Bag Armor", quality = 1, classID = 4, subClassID = 1, equipLoc = "INVTYPE_CHEST", sellPrice = 500 },
        [40121] = { itemID = 40121, name = "NoValue White Dagger", quality = 1, classID = 2, subClassID = 15, equipLoc = "INVTYPE_WEAPON", sellPrice = 100 },
        [40122] = { itemID = 40122, name = "Clam With Loot", quality = 1, classID = 15, subClassID = 0, sellPrice = 25 },
        [40123] = { itemID = 40123, name = "Simple Reagent", quality = 1, classID = 5, subClassID = 0, sellPrice = 15 },
        [7005] = { itemID = 7005, name = "Skinning Knife", quality = 1, classID = 2, subClassID = 15, equipLoc = "INVTYPE_WEAPON", sellPrice = 16 },
        [40124] = { itemID = 40124, name = "Heavy Throwing Dagger", quality = 1, classID = 2, subClassID = 16, equipLoc = "INVTYPE_THROWN", sellPrice = 7 },
    },
})

c.load(".")
local ns = c.ns
local Categories = ns.CategoryManager
local Data = ns.Data

c.setItem(0, 1, 40001)
c.setItem(0, 2, 40002)
c.setItem(0, 3, 40003, { stackCount = 3 }) -- 150c
c.setItem(0, 4, 40101, { stackCount = 5 })
c.setItem(0, 5, 40102, { stackCount = 10 })
c.setItem(0, 6, 40103)
c.setItem(0, 7, 40104)
c.setItem(0, 8, 40105)
c.setItem(0, 9, 40106)
c.setItem(0, 10, 40107)
c.setItem(0, 11, 40108)
c.setItem(0, 12, 40109)
c.setItem(0, 13, 40110)
c.setItem(0, 14, 40111)
c.setItem(0, 15, 40112)
c.setItem(0, 16, 40113, { isBound = true, hasNoValue = true })
c.setItem(0, 17, 40114)
c.setItem(0, 18, 40115, { isQuestItem = true })
c.setItem(0, 19, 40116, { isRefundable = true })
c.setItem(0, 20, 40117)
c.setItem(0, 21, 40118)
c.setItem(5, 1, 40119)
c.setItem(2, 1, 40120)
c.setItem(0, 22, 40121, { hasNoValue = true })
c.setItem(0, 23, 40122)
c.containers[0][23].hasLoot = true
c.setItem(0, 24, 40123)
c.setItem(0, 25, 7005)
c.setItem(0, 26, 40124, { stackCount = 100 })

-- Pin 40106, assign 40107 to Armor
Data.TogglePin(c.env.C_Container.GetContainerItemLink(0, 9), 40106)
Categories:AssignItem(40107, "Armor")

-- Scan & verify Junk category membership matches IsJunk
local scan = Data.ScanBags({ onlyReagent = false })
local cats = Categories:GetCategories()
local junkIdx
for i, cat in ipairs(cats) do
    if cat.isJunk then junkIdx = i; break end
end
assert(junkIdx ~= nil, "Junk category must exist")

local inJunk = {}
for _, d in ipairs(scan.byCategory[junkIdx] or {}) do
    inJunk[d.info.itemID] = true
end
assert(inJunk[40001], "White weapon must be in Junk category")
assert(inJunk[40002], "White armor must be in Junk category")
assert(inJunk[40003], "White Misc>Junk must be in Junk category")

assert(not inJunk[7005], "A Skinning Knife that is a dagger must NOT be junk")
for id = 40101, 40124 do
    assert(not inJunk[id], "Item " .. tostring(id) .. " must NOT be in Junk category")
end

-- Fail closed checks: uncached item & higher itemQuality from GetItemInfo
assert(Categories:IsJunk(999999, 1, 0, 28) == false, "Uncached white item must fail closed")
c.itemCatalog[40200] = { itemID = 40200, name = "Green Sword", quality = 2, classID = 2, subClassID = 7, sellPrice = 500 }
assert(Categories:IsJunk(40200, 1) == false, "Higher GetItemInfo quality must override slot quality")
assert(Categories:IsJunk(82800, 1, nil, nil, "|Hbattlepet:1:1:1:1:1:1|h[Pet]|h") == false, "Battle pet link must not be junk")

-- Merchant auto-sell test: should sell 40001 (250) + 40002 (180) + 40003*3 (150) = 580c
ns.db.autoSellJunk = true
c.atMerchant = true
c.fire("MERCHANT_SHOW")
c.advance(0.5)

-- White junk waits for the player's word
assert(c.money == 10000 and ns.SellReview.IsShown(), "white junk is listed, not sold")
ns.SellReview.Sell()

assert(c.money == 10580, "Expected 10580c after selling white junk, got " .. tostring(c.money))
assert(c.env.C_Container.GetContainerItemInfo(0, 1) == nil, "White weapon should be sold")
assert(c.env.C_Container.GetContainerItemInfo(0, 2) == nil, "White armor should be sold")
assert(c.env.C_Container.GetContainerItemInfo(0, 3) == nil, "White Misc>Junk should be sold")

-- Every protected white item must still be present
for slot = 4, 26 do
    assert(c.env.C_Container.GetContainerItemInfo(0, slot) ~= nil, "Protected white item in bag 0 slot " .. slot .. " was wrongly sold")
end
assert(c.env.C_Container.GetContainerItemInfo(5, 1) ~= nil, "Reagent bag item must not be sold")
assert(c.env.C_Container.GetContainerItemInfo(2, 1) ~= nil, "Special bag item must not be sold")

c.atMerchant = false
c.fire("MERCHANT_CLOSED")
