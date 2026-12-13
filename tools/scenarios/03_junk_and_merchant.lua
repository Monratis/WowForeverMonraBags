local Wow = require("wow")

local c = Wow.new({
    money = 50000,         -- 5g
    guildMoney = 150000,   -- 15g guild repair budget
    canGuildRepair = true,
    inGuild = true,
    canMerchantRepair = true,
    repairCost = 25000,    -- 2g 50s repair bill
    bagCap = { [0] = 20, [1] = 16, [2] = 16, [3] = 0, [4] = 0, [5] = 12 },
    bagFamily = { [0] = 0, [1] = 0, [2] = 8, [3] = 0, [4] = 0, [5] = 2048 }, -- bag 2 is Herb SpecialBag!
    equipSets = {
        [1] = { name = "Raid", icon = 132633, items = { 30001 } },
    },
    items = {
        [10001] = { itemID = 10001, name = "Ruined Pelt", quality = 0, classID = 15, subClassID = 0, sellPrice = 1500 },
        [10002] = { itemID = 10002, name = "Marked Potion", quality = 1, classID = 0, subClassID = 0, sellPrice = 400 },
        [10003] = { itemID = 10003, name = "Quest Grey Note", quality = 0, classID = 12, subClassID = 0, sellPrice = 10 },
        [10004] = { itemID = 10004, name = "Pinned Grey Charm", quality = 0, classID = 15, subClassID = 0, sellPrice = 500 },
        [30001] = { itemID = 30001, name = "Set Helm", quality = 4, classID = 4, subClassID = 4, equipLoc = "INVTYPE_HEAD", sellPrice = 9000 },
        [10005] = { itemID = 10005, name = "Refundable Boots", quality = 4, classID = 4, subClassID = 4, sellPrice = 3000 },
        [10006] = { itemID = 10006, name = "Worthless Scrap", quality = 0, classID = 15, subClassID = 0, sellPrice = 0 },
        [10007] = { itemID = 10007, name = "SpecialBag Weed", quality = 0, classID = 7, subClassID = 9, sellPrice = 700 },
    },
})

c.load(".")
local ns = c.ns
local Categories = ns.CategoryManager
local Data = ns.Data

c.setItem(0, 1, 10001, { stackCount = 2 }) -- Grey sellable -> SHOULD SELL (3000c)
c.setItem(0, 2, 10002, { stackCount = 3 }) -- Marked junk manually -> SHOULD SELL (1200c)
c.setItem(0, 3, 10003) -- Quest grey -> NEVER SELL
c.setItem(0, 4, 10004) -- Pinned grey -> NEVER SELL
c.setItem(0, 5, 30001) -- Set gear even if manually toggled -> NEVER SELL
c.setItem(0, 6, 10005, { isRefundable = true }) -- Refundable -> NEVER SELL
c.setItem(0, 7, 10006, { hasNoValue = true }) -- hasNoValue -> NEVER SELL
c.setItem(2, 1, 10007) -- Inside SpecialBag (Herb bag) -> NEVER SELL

-- Pin grey charm
Data.TogglePin(c.env.C_Container.GetContainerItemLink(0, 4), 10004)

-- Test ToggleJunk + junkPrev restore roundtrip
Categories:AssignItem(10002, "Trade Goods")
Categories:ToggleJunk(10002)
assert(Categories:IsJunk(10002, 1) == true, "Marked Potion should be junk")
Categories:ToggleJunk(10002)
assert(Categories:IsJunk(10002, 1) == false, "Unmarked should restore previous category")
assert(ns.accountDB.itemAssignments[10002] == "Trade Goods", "junkPrev should restore 'Trade Goods'")
Categories:ToggleJunk(10002) -- mark as junk again before merchant

-- Force marked quest/set/refundable just to prove SellJunk refuses them anyway
Categories:ToggleJunk(10005)
Categories:ToggleJunk(30001)

-- Enable auto-sell & auto-repair w/ guild funds
ns.db.autoSellJunk = true
ns.db.autoRepair = true
ns.db.autoRepairGuild = true

c.atMerchant = true
c.fire("MERCHANT_SHOW")
c.advance(0.5)

-- Verify repair paid from guild bank (player money unchanged before sale, only grew from junk sale!)
assert(c.repairCost == 0, "Repair cost should be 0 after guild repair")
assert(c.guildMoney == 125000, "Guild bank should pay 25000c, remaining=" .. tostring(c.guildMoney))

-- Verify only 10001 and 10002 were sold (50000 + 3000 + 1200 = 54200)
assert(c.money == 54200, "Expected 54200c after junk sale, got " .. tostring(c.money))
assert(c.env.C_Container.GetContainerItemInfo(0, 1) == nil, "Grey pelt sold")
assert(c.env.C_Container.GetContainerItemInfo(0, 2) == nil, "Junk-marked potion sold")
assert(c.env.C_Container.GetContainerItemInfo(0, 3) ~= nil, "Quest grey protected")
assert(c.env.C_Container.GetContainerItemInfo(0, 4) ~= nil, "Pinned grey protected")
assert(c.env.C_Container.GetContainerItemInfo(0, 5) ~= nil, "Set gear protected")
assert(c.env.C_Container.GetContainerItemInfo(0, 6) ~= nil, "Refundable gear protected")
assert(c.env.C_Container.GetContainerItemInfo(0, 7) ~= nil, "hasNoValue protected")
assert(c.env.C_Container.GetContainerItemInfo(2, 1) ~= nil, "SpecialBag protected")

-- A sale asked for by hand answers even when there is nothing left to sell
local said = {}
local chat = c.env.DEFAULT_CHAT_FRAME
local addMessage = chat.AddMessage
chat.AddMessage = function(_, msg) said[#said + 1] = msg end
for _, slot in ipairs({ 3, 4, 5, 6, 7 }) do c.env.C_Container.UseContainerItem(0, slot) end
ns.Merchant.SellJunk(false)
assert(#said == 0, "Auto-sell stays quiet when there is nothing to sell")
ns.Merchant.SellJunk(false, true)
assert(#said == 1 and said[1]:find(ns.L("sell_nothing"), 1, true), "Manual sale says there is nothing to sell")
chat.AddMessage = addMessage

c.atMerchant = false
c.fire("MERCHANT_CLOSED")
assert(not ns.Merchant.IsMerchantOpen())
