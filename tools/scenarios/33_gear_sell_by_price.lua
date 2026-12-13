local Wow = require("wow")

-- Scenario 33: green and blue gear sold at a merchant by Who Won That prices. On by default; only
-- plain gear whose auction house gain (after the 5% cut) is below the margin goes, and only while the last
-- Auctionator scan is younger than the chosen age. Upgrades, better disenchants, items without an auction price,
-- soulbound pieces (unless allowed), pins, hand-assigned items and non-gear stay.
local NOW = 2000000000
local c = Wow.new({
    now = NOW,
    money = 0,
    bagCap = { [0] = 28, [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0 },
    items = {
        [50001] = { itemID = 50001, name = "Cheap Green Sword", quality = 2, classID = 2, subClassID = 7, equipLoc = "INVTYPE_WEAPON", sellPrice = 500 },
        [50002] = { itemID = 50002, name = "Pricey Green Robe", quality = 2, classID = 4, subClassID = 1, equipLoc = "INVTYPE_CHEST", sellPrice = 500 },
        [50003] = { itemID = 50003, name = "Upgrade Green Boots", quality = 2, classID = 4, subClassID = 2, equipLoc = "INVTYPE_FEET", sellPrice = 500 },
        [50004] = { itemID = 50004, name = "Disenchant Green Gloves", quality = 2, classID = 4, subClassID = 2, equipLoc = "INVTYPE_HAND", sellPrice = 500 },
        [50005] = { itemID = 50005, name = "Unpriced Green Belt", quality = 2, classID = 4, subClassID = 2, equipLoc = "INVTYPE_WAIST", sellPrice = 500 },
        [50006] = { itemID = 50006, name = "Worn Green Helm", quality = 2, classID = 4, subClassID = 3, equipLoc = "INVTYPE_HEAD", sellPrice = 400 },
        [50007] = { itemID = 50007, name = "Cheap Blue Mace", quality = 3, classID = 2, subClassID = 4, equipLoc = "INVTYPE_WEAPON", sellPrice = 800 },
        [50008] = { itemID = 50008, name = "Pinned Green Dagger", quality = 2, classID = 2, subClassID = 15, equipLoc = "INVTYPE_WEAPON", sellPrice = 500 },
        [50009] = { itemID = 50009, name = "Green Cloth", quality = 2, classID = 7, subClassID = 5, sellPrice = 500 },
        [50010] = { itemID = 50010, name = "Assigned Green Shield", quality = 2, classID = 4, subClassID = 6, equipLoc = "INVTYPE_SHIELD", sellPrice = 500 },
    },
})

-- Who Won That's answer: best value, source, auction price, bound on pickup.
local AUCTION = { [50001] = 800, [50002] = 5000, [50003] = 600, [50004] = 600, [50006] = 450, [50007] = 900,
    [50008] = 600, [50009] = 600, [50010] = 600 }
c.env.WhoWonThatAPI = {
    GetItemValue = function(link)
        local id = tonumber(link:match("item:(%d+)"))
        if id == 50004 then return 2000, "disenchant", AUCTION[id], false end
        local auction = AUCTION[id]
        local vendor = c.itemCatalog[id].sellPrice
        if not auction then return vendor, "vendor", nil, false end
        return math.max(auction, vendor), auction > vendor and "auction" or "vendor", auction, false
    end,
}
local scanState = { TimeOfLastBrowseScan = NOW - 11 * 3600 }
local priceDays = {}
local auctionatorAPI = { v1 = { GetAuctionAgeByItemLink = function(_, link)
    return priceDays[tonumber(link:match("item:(%d+)"))] or 0
end } }
c.env.Auctionator = { SavedState = scanState, API = auctionatorAPI }
c.env.PawnIsInitialized = true
c.env.PawnCommon = { ShowBagUpgradeAdvisor = true }
c.env.PawnShouldItemLinkHaveUpgradeArrow = function(link) return link:find("item:50003:", 1, true) ~= nil end

-- The slots sold, in order (wrapped before the addon keeps its own reference to the game call).
local sales, useItem = {}, c.env.C_Container.UseContainerItem
c.env.C_Container.UseContainerItem = function(bag, slot)
    sales[#sales + 1] = slot
    return useItem(bag, slot)
end

c.load(".")
local ns = c.ns
local Data = ns.Data

for i, id in ipairs({ 50001, 50002, 50003, 50004, 50005, 50006, 50007, 50008, 50009, 50010 }) do
    c.setItem(0, i, id, id == 50006 and { isBound = true } or nil)
end
Data.TogglePin(c.env.C_Container.GetContainerItemLink(0, 8), 50008)
ns.CategoryManager:AssignItem(50010, "Armor")

local function Visit()
    c.atMerchant = true
    c.fire("MERCHANT_SHOW")
    c.advance(2)
    ns.SellReview.Sell() -- gear is only offered: confirm the whole list
    c.atMerchant = false
    c.fire("MERCHANT_CLOSED")
end
local function Has(slot) return c.env.C_Container.GetContainerItemInfo(0, slot) ~= nil end

-- 1. On by default with a 30 s margin; switched off, nothing is sold.
ns.db.autoSellJunk = true
assert(Data.GetSetting("sellGreenGear") == true and Data.GetSetting("sellBlueGear") == true, "gear selling is on by default")
assert(Data.GetSetting("greenSellMargin") == 30 and Data.GetSetting("blueSellMargin") == 30, "30 s by default")
ns.db.sellGreenGear, ns.db.sellBlueGear = false, false
ns.db.greenSellMargin = 10
Visit()
assert(c.money == 0, "nothing sold while the options are off")

-- 2. On, but the last scan is eleven hours old: prices are too old to sell by.
ns.db.sellGreenGear = true
Visit()
assert(c.money == 0, "an 11 h old scan sells nothing")
c.env.Auctionator = nil
assert(ns.GearSell.PriceDataAge() == nil, "no Auctionator, no scan age")
c.env.Auctionator = { SavedState = scanState, API = auctionatorAPI }

-- 3. A fresh scan: only the cheap green sword goes (760 after the cut - 500 vendor < 10 s).
scanState.TimeOfLastBrowseScan = NOW - 3600
Visit()
assert(c.money == 500, "the cheap green sword is sold, got " .. tostring(c.money))
assert(not Has(1), "cheap green sword sold")
for slot = 2, 10 do assert(Has(slot), "slot " .. slot .. " is kept") end
local named = false
for _, line in ipairs(c.chatLog) do
    if line:find("Cheap Green Sword", 1, true) then named = true end
end
assert(named, "the sold piece is named in chat")

-- 4. A bigger margin sells the robe too; soulbound and blue follow their own switches.
ns.db.blueSellMargin = 10
ns.db.sellBlueGear = true
ns.db.sellBoundGear = true
Visit()
assert(not Has(7), "cheap blue mace sold (855 - 800 < 10 s)")
assert(not Has(6), "soulbound green helm sold for its vendor price")
assert(c.money == 500 + 800 + 400, "money after the blue and bound sales, got " .. tostring(c.money))
for _, slot in ipairs({ 2, 3, 4, 5, 8, 9, 10 }) do assert(Has(slot), "slot " .. slot .. " is still kept") end

ns.db.greenSellMargin = 50
Visit()
assert(not Has(2), "with a 50 s margin the robe (4750 - 500 = 42.5 s gain) goes")
for _, slot in ipairs({ 3, 4, 5, 8, 9, 10 }) do assert(Has(slot), "slot " .. slot .. " is never sold") end

-- An item not seen on the auction house for days keeps: its old price says nothing about today.
ns.db.greenSellMargin = 50
c.setItem(0, 2, 50002)
priceDays[50002] = 5
Visit()
assert(Has(2), "a five day old price sells nothing")
priceDays[50002] = 1

-- Junk is sold before gear, so the gear is still within the vendor's buyback list.
c.itemCatalog[50011] = { itemID = 50011, name = "Grey Rock", quality = 0, classID = 15, subClassID = 0, sellPrice = 3 }
c.setItem(0, 20, 50011)
for i = #sales, 1, -1 do sales[i] = nil end
Visit()
assert(sales[1] == 20 and sales[2] == 2 and #sales == 2, "the junk goes first, the gear last: " .. table.concat(sales, ","))

-- 5. The /mbs gearcheck report names every green and blue piece left in the bags with a verdict and a reason.
ns.db.greenSellMargin = 10
c.setItem(0, 2, 50002)
local report = ns.GearSell.BuildReport()
assert(report:find("Pricey Green Robe", 1, true) and report:find("auction gain is at or above the margin", 1, true),
    "the report explains the kept robe")
assert(report:find("disenchanting is worth more", 1, true), "the report explains the disenchant piece")
assert(report:find("no auction house price", 1, true), "the report explains the unpriced belt")
assert(report:find("not plain weapon or armor", 1, true), "the report explains non-gear")
ns.Slash.HandleCommand("gearcheck")
assert(c.env.MonraBagSystemGearReport and c.env.MonraBagSystemGearReport:IsShown(), "/mbs gearcheck opens the window")
