local Wow = require("wow")

-- Scenario 37: regression coverage for Bank window and Auto-Sell audit fixes.
local NOW = 2000000000
local c = Wow.new({
    now = NOW,
    bankTabCount = 2,
    money = 20000,         -- 2g
    guildMoney = 50000,    -- withdraw cap 5g (actual guild bank total mocked lower below)
    canGuildRepair = true,
    inGuild = true,
    canMerchantRepair = true,
    repairCost = 40000,    -- 4g
    bagCap = { [0] = 20, [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0 },
    items = {
        [70001] = { itemID = 70001, name = "Bank Pinned Gem", quality = 3, classID = 7, subClassID = 7, sellPrice = 100 },
        [70002] = { itemID = 70002, name = "Bank Extra Ore", quality = 1, classID = 7, subClassID = 7, sellPrice = 50 },
        [70003] = { itemID = 70003, name = "Marked Set Boots", quality = 2, classID = 4, subClassID = 2, equipLoc = "INVTYPE_FEET", sellPrice = 500 },
        [70004] = { itemID = 70004, name = "Marked Quest Starter", quality = 1, classID = 15, subClassID = 0, sellPrice = 100 },
        [70005] = { itemID = 70005, name = "White Refundable Sword", quality = 1, classID = 2, subClassID = 7, equipLoc = "INVTYPE_WEAPON", sellPrice = 300 },
        [70006] = { itemID = 70006, name = "Green Loot Box", quality = 2, classID = 4, subClassID = 2, equipLoc = "INVTYPE_HAND", sellPrice = 400 },
        [70007] = { itemID = 70007, name = "DE Green Bracers", quality = 2, classID = 4, subClassID = 2, equipLoc = "INVTYPE_WRIST", sellPrice = 200 },
        [70008] = { itemID = 70008, name = "White Quest Trinket", quality = 1, classID = 4, subClassID = 0, equipLoc = "INVTYPE_TRINKET", sellPrice = 500 },
        [70009] = { itemID = 70009, name = "Blue Quest Trinket", quality = 3, classID = 4, subClassID = 0, equipLoc = "INVTYPE_TRINKET", sellPrice = 1500 },
        [70010] = { itemID = 70010, name = "Green On-Use Ring", quality = 2, classID = 4, subClassID = 0, equipLoc = "INVTYPE_FINGER", sellPrice = 600, useSpell = "Dash" },
        [70011] = { itemID = 70011, name = "Unique Quest Offhand", quality = 2, classID = 4, subClassID = 0, equipLoc = "INVTYPE_HOLDABLE", sellPrice = 700 },
        [70012] = { itemID = 70012, name = "Unique", quality = 2, classID = 2, subClassID = 7, equipLoc = "INVTYPE_WEAPON", sellPrice = 300 },
        [70013] = { itemID = 70013, name = "Unique-Equipped Quest Ring", quality = 2, classID = 4, subClassID = 0, equipLoc = "INVTYPE_FINGER", sellPrice = 650 },
    },
})

c.env.BankFrame:ClearAllPoints()
c.env.BankFrame:SetPoint("TOPLEFT", c.env.UIParent, "TOPLEFT", 15, -104)

-- Mock guild bank total lower than withdraw cap (1g < 5g cap, 2g + 1g < 4g repair).
c.env.GetGuildBankMoney = function() return 10000 end

-- Who Won That + Auctionator for GearSell checks
c.env.WhoWonThatAPI = {
    GetItemValue = function(link)
        local id = tonumber(link:match("item:(%d+)"))
        if id == 70007 then return 2500, "disenchant", 500, false end
        return 400, "vendor", 500, false
    end,
}
c.env.Auctionator = {
    SavedState = { TimeOfLastBrowseScan = NOW - 600 },
    API = { v1 = { GetAuctionAgeByItemLink = function() return 0 end } },
}

-- Intercept GetContainerItemEquipmentSetInfo for item 70003 and quest starter for 70004
local origSetInfo = c.env.C_Container.GetContainerItemEquipmentSetInfo
c.env.C_Container.GetContainerItemEquipmentSetInfo = function(bag, slot)
    if bag == 0 and slot == 1 then return true, "TestSet" end
    if bag == 0 and slot == 5 then return "SECRET_SET" end
    if origSetInfo then return origSetInfo(bag, slot) end
    return false
end

local origQuestInfo = c.env.C_Container.GetContainerItemQuestInfo
c.env.C_Container.GetContainerItemQuestInfo = function(bag, slot)
    if bag == 0 and slot == 2 then return { isQuestItem = true, questID = 99999, isActive = false } end
    return origQuestInfo(bag, slot)
end

local origPurchaseInfo = c.env.C_Container.GetContainerItemPurchaseInfo
c.env.C_Container.GetContainerItemPurchaseInfo = function(bag, slot, isEquipped)
    assert(type(isEquipped) == "boolean", "isEquipped boolean required")
    if bag == 0 and slot == 3 then return { refundSeconds = "SECRET_REFUND" } end
    return origPurchaseInfo(bag, slot, isEquipped)
end

local origBagTip = c.env.C_TooltipInfo.GetBagItem
c.env.C_TooltipInfo.GetBagItem = function(bag, slot)
    if bag == 0 and slot == 10 then
        return { lines = { { leftText = "Unique Quest Offhand" }, { leftText = "Binds when picked up" }, { leftText = "Unique" } } }
    end
    if bag == 0 and slot == 11 then
        return { lines = { { leftText = "Unique" }, { leftText = "Binds when equipped" } } }
    end
    if bag == 0 and slot == 12 then
        return { lines = { { leftText = "Unique-Equipped Quest Ring" }, { leftText = "Binds when picked up" }, { leftText = "Unikatowy w wyposazeniu" } } }
    end
    return origBagTip(bag, slot)
end

c.load(".")
local ns = c.ns

-- 1. Bank Pinned Items section populates and decrements source category count
c.setItem(101, 1, 70001)
c.setItem(101, 2, 70002)
local bankLink = c.env.C_Container.GetContainerItemLink(101, 1)
ns.Data.TogglePin(bankLink, 70001)
c.atBank = true
c.fire("BANKFRAME_OPENED")

local foundPinnedHeader, foundTradeHeader1 = false, false
for _, f in ipairs(c.frames) do
    if f._label and f._label._text and f._shown then
        if f._label._text:find("Pinned Items %(1%)") then foundPinnedHeader = true end
        if f._label._text:find("Trade Goods %(1%)") then foundTradeHeader1 = true end
    end
end
assert(foundPinnedHeader, "BankWindow must display Pinned Items (1) instead of skipping nil showPinned")
assert(foundTradeHeader1, "BankWindow must move pinned item out of Trade Goods so count is 1")

-- 2. Bank search relayout must not repaint tiles
local repaints, IsItemUnusable = 0, ns.Data.IsItemUnusable
ns.Data.IsItemUnusable = function(...)
    repaints = repaints + 1
    return IsItemUnusable(...)
end
ns.BankWindow.Refresh(true)
assert(repaints == 0, "BankWindow.Refresh(true) must reuse painted tiles without repainting, got " .. repaints)
ns.Data.IsItemUnusable = IsItemUnusable

-- 3. Bank close restores BankFrame parent AND original anchor point
c.atBank = false
c.fire("BANKFRAME_CLOSED")
assert(c.env.BankFrame:GetParent() == c.env.UIParent, "BankFrame parent restored")
local pt, _, relPt, x, y = c.env.BankFrame:GetPoint(1)
assert(pt == "TOPLEFT" and relPt == "TOPLEFT" and x == 15 and y == -104,
    "BankFrame original anchor restored on close")

-- 4. Bank snapshot still captured when YieldsWindow() is true
ns.Offline.ClearSnapshot()
local origYields = ns.BagWindow.YieldsWindow
ns.BagWindow.YieldsWindow = function() return true end
c.atBank = true
c.fire("BANKFRAME_OPENED")
assert(ns.Offline.GetBankItemCount(70001) == 1, "Bank snapshot must still be captured when yielding window")
c.atBank = false
c.fire("BANKFRAME_CLOSED")
ns.BagWindow.YieldsWindow = origYields

-- 5. Merchant protects equipment-set items and quest starters even if manually marked as Junk,
--    and does NOT falsely report repaired when guildBankTotal + myMoney < repairCost.
c.setItem(0, 1, 70003)
c.setItem(0, 2, 70004)
c.setItem(0, 3, 70005)
c.setItem(0, 4, 70006)
c.containers[0][4].hasLoot = true
c.setItem(0, 5, 70005)
c.setItem(0, 6, 70007)
ns.CategoryManager:AssignItem(70003, "Junk")
ns.CategoryManager:AssignItem(70004, "Junk")

c.env.issecretvalue = function(v) return v == "SECRET_REFUND" or v == "SECRET_SET" end
assert(ns.CategoryManager:IsJunk(70005, 1, 0, 3, c.env.C_Container.GetContainerItemLink(0, 3)) == false,
    "Secret refundSeconds must fail closed and keep white sword out of Junk")
assert(ns.CategoryManager:IsJunk(70005, 1, 0, 5, c.env.C_Container.GetContainerItemLink(0, 5)) == false,
    "Secret equipment set flag must fail closed and keep item out of Junk")

ns.db.autoSellJunk = true
ns.db.autoRepair = true
local beforeChat = #c.chatLog
c.atMerchant = true
c.fire("MERCHANT_SHOW")
c.advance(0.6)
c.atMerchant = false
c.fire("MERCHANT_CLOSED")
c.env.issecretvalue = nil
c.env.C_Container.GetContainerItemPurchaseInfo = origPurchaseInfo
c.env.C_Container.GetContainerItemEquipmentSetInfo = origSetInfo

assert(c.env.C_Container.GetContainerItemInfo(0, 1) ~= nil, "Manually marked equipment set item must stay")
assert(c.env.C_Container.GetContainerItemInfo(0, 2) ~= nil, "Manually marked quest starter must stay")
assert(c.repairCost == 40000, "Must not repair when guild total (1g) + player gold (2g) < cost (4g)")
for i = beforeChat + 1, #c.chatLog do
    assert(not c.chatLog[i]:find("Repaired all items", 1, true),
        "Must not falsely report repaired when guild total cannot cover repair")
end

-- 6. GearSell.Explain rejects hasLoot and BuildReport includes disenchant price
local okLoot, whyLoot = ns.GearSell.Explain(c.env.C_Container.GetContainerItemInfo(0, 4),
    c.env.C_Container.GetContainerItemLink(0, 4), 0, 4)
assert(okLoot == false and whyLoot == "contains loot", "GearSell.Explain must reject hasLoot containers")
ns.db.sellGreenGear, ns.db.sellBlueGear = true, true
local report = ns.GearSell.BuildReport()
assert(report:find("disenchant ", 1, true), "GearSell report must show disenchant value when higher")

-- 7. Trinkets, on-use items, and Unique / Unique-Equipped items are NEVER auto-junked or auto-sold
c.setItem(0, 7, 70008)
c.setItem(0, 8, 70009, { isBound = true })
c.setItem(0, 9, 70010, { isBound = true })
c.setItem(0, 10, 70011, { isBound = true })
c.setItem(0, 11, 70012, { isBound = true })
c.setItem(0, 12, 70013, { isBound = true })
c.env.ITEM_UNIQUE_EQUIPPABLE = "Unikatowy w wyposazeniu"
ns.db.sellBoundGear = true
ns.db.sellGreenGear = true
ns.db.sellBlueGear = true

assert(ns.CategoryManager:IsJunk(70008, 1, 0, 7, c.env.C_Container.GetContainerItemLink(0, 7)) == false,
    "White trinket must never be auto-junked")
assert(ns.CategoryManager:IsJunk(70010, 2, 0, 9, c.env.C_Container.GetContainerItemLink(0, 9)) == false,
    "On-use item must never be auto-junked")
assert(ns.CategoryManager:IsJunk(70011, 2, 0, 10, c.env.C_Container.GetContainerItemLink(0, 10)) == false,
    "Unique item must never be auto-junked")

local okTr, whyTr = ns.GearSell.Explain(c.env.C_Container.GetContainerItemInfo(0, 8),
    c.env.C_Container.GetContainerItemLink(0, 8), 0, 8)
assert(okTr == false and whyTr == "trinket (never auto-sold)", "Blue soulbound trinket must never be sold")
local okUse, whyUse = ns.GearSell.Explain(c.env.C_Container.GetContainerItemInfo(0, 9),
    c.env.C_Container.GetContainerItemLink(0, 9), 0, 9)
assert(okUse == false and whyUse == "unique or has an on-use effect", "On-use item must never be sold")
local okUniq, whyUniq = ns.GearSell.Explain(c.env.C_Container.GetContainerItemInfo(0, 10),
    c.env.C_Container.GetContainerItemLink(0, 10), 0, 10)
assert(okUniq == false and whyUniq == "unique or has an on-use effect", "Unique item must never be sold")
local okName = ns.GearSell.Explain(c.env.C_Container.GetContainerItemInfo(0, 11),
    c.env.C_Container.GetContainerItemLink(0, 11), 0, 11)
assert(okName == true, "Line 1 name 'Unique' without Unique tag must not falsely match Unique check")
local okLoc, whyLoc = ns.GearSell.Explain(c.env.C_Container.GetContainerItemInfo(0, 12),
    c.env.C_Container.GetContainerItemLink(0, 12), 0, 12)
assert(okLoc == false and whyLoc == "unique or has an on-use effect", "Localized ITEM_UNIQUE_EQUIPPABLE must be protected")

c.atMerchant = true
c.fire("MERCHANT_SHOW")
c.advance(0.6)
c.atMerchant = false
c.fire("MERCHANT_CLOSED")
c.env.ITEM_UNIQUE_EQUIPPABLE = nil

for _, slot in ipairs({ 7, 8, 9, 10, 12 }) do
    assert(c.env.C_Container.GetContainerItemInfo(0, slot) ~= nil, "Protected slot " .. slot .. " must never be auto-sold")
end
assert(c.env.C_Container.GetContainerItemInfo(0, 11) == nil, "Plain soulbound sword named 'Unique' should still follow sellBoundGear")

print("37 ok")
