local Wow = require("wow")

local c = Wow.new({
    items = {
        [19019] = { itemID = 19019, name = "Thunderfury", quality = 5, ilvl = 80, classID = 2, subClassID = 7, equipLoc = "INVTYPE_WEAPON", sellPrice = 12000 },
        [212276] = { itemID = 212276, name = "Algari Mana Potion", quality = 1, classID = 0, subClassID = 1, sellPrice = 50 },
        [210796] = { itemID = 210796, name = "Mycobloom", quality = 2, classID = 7, subClassID = 9, sellPrice = 200 },
        [279956] = { itemID = 279956, name = "Camp Stew", quality = 1, classID = 0, subClassID = 0, sellPrice = 1 },
        [44444] = { itemID = 44444, name = "Mysterious Key", quality = 1, classID = 12, subClassID = 0, sellPrice = 0 },
    },
})

c.load(".")

c.setItem(0, 1, 19019)
c.setItem(0, 2, 212276, { stackCount = 5 })
c.setItem(0, 3, 212276, { stackCount = 7 })
c.setItem(1, 1, 44444)
c.setItem(5, 1, 210796, { stackCount = 20 }) -- Fifth / Reagent bag
c.setItem(0, 4, 279956) -- Forever Camp Item

local ns = c.ns
local Data = ns.Data
local Categories = ns.CategoryManager
local BagWindow = ns.BagWindow

-- Scan & verify classification
local scan = Data.ScanBags({ onlyReagent = false })
assert(scan.totalItems == 6, "Expected 6 items in bags, got " .. tostring(scan.totalItems))
assert(scan.mainTotal == 52, "Expected 52 main bag slots, got " .. tostring(scan.mainTotal))
assert(scan.reagTotal == 12, "Expected 12 reagent slots, got " .. tostring(scan.reagTotal))

-- Check Custom Category creation, assignment, rename, grouping, ungrouping, deletion
local customIdx = Categories:AddCustomCategory("Raid Gear", 135349)
assert(customIdx ~= nil)
local cats = Categories:GetCategories()
assert(cats[customIdx].name == "Raid Gear" and cats[customIdx].isUserCreated)

Categories:AssignItem(19019, cats[customIdx]._defaultName)
local scan2 = Data.ScanBags()
assert(#(scan2.byCategory[customIdx] or {}) == 1, "Expected Thunderfury assigned to Raid Gear")

Categories:RenameCategory(customIdx, "Boss Weapons")
assert(Categories:GetCategories()[customIdx].name == "Boss Weapons")

local customIdx2 = Categories:AddCustomCategory("Vault Loot", 135349)
local gName = Categories:GroupCategories({ customIdx, customIdx2 }, "Endgame")
assert(gName == "Endgame")
assert(#Categories:GetGroupMembers("Endgame") == 2)
Categories:DisbandGroup("Endgame")
assert(Categories:GetCategories()[customIdx].groupName == nil)
Categories:RemoveCustomCategory(customIdx2)
Categories:RemoveCustomCategory(customIdx)

-- Test BagWindow open & view switching (All Items, OneBag, MultiBag)
BagWindow.Toggle()
assert(BagWindow.IsShown(), "BagWindow should open on Toggle()")

c.fire("BAG_UPDATE_DELAYED")
BagWindow.Refresh()

-- Test Duplicate Merging vs Unmerged while Mail panel open
local scanMerge = Data.ScanBags({ onlyReagent = false })
local potEntries = {}
for _, d in ipairs(scanMerge.allItems) do
    if d.info and d.info.itemID == 212276 then potEntries[#potEntries + 1] = d end
end
local merged = Data.MergeDuplicates(potEntries)
assert(#merged == 1 and merged[1]._mergedCount == 12, "Potions should merge to 12")

Data.SetItemPanelOpen("mail", true)
local unmergedAtMail = Data.MergeDuplicates(potEntries)
assert(#unmergedAtMail == 2, "Potions must unmerge when Mail is open")
Data.SetItemPanelOpen("mail", false)

BagWindow.Hide()
assert(not BagWindow.IsShown())
