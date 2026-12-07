local Wow = require("wow")

-- Scenario 06: Polish locale, OneBag/MultiBag rendering, Keyring, Unusable tint, BoE tag, and Top-Up Repair from junk proceeds
local c = Wow.new({
    locale = "plPL",
    money = 500,           -- Only 5s in wallet
    canMerchantRepair = true,
    repairCost = 2000,     -- Repair costs 20s (cannot afford before selling junk!)
    bagCap = { [0] = 16, [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0, [-2] = 8 }, -- Includes Keyring (-2)
    items = {
        [60001] = { itemID = 60001, name = "Heavy Plate", quality = 3, ilvl = 590, classID = 4, subClassID = 4, equipLoc = "INVTYPE_CHEST", sellPrice = 3000, bindText = "Binds when equipped", unusable = true },
        [60002] = { itemID = 60002, name = "Broken Twig", quality = 0, classID = 15, subClassID = 0, sellPrice = 2500 },
        [60003] = { itemID = 60003, name = "Vault Key", quality = 1, classID = 12, subClassID = 0, sellPrice = 0 },
        [60004] = { itemID = 60004, name = "Traveler's Pack", quality = 1, classID = 1, subClassID = 0, equipLoc = "INVTYPE_BAG", sellPrice = 100, redNote = "Server note in red" },
    },
})

c.load(".")
local ns = c.ns
local Data = ns.Data

c.setItem(0, 1, 60001)
c.setItem(0, 2, 60002)
c.setItem(-2, 1, 60003)
c.setItem(0, 3, 60004)

assert(ns.L("inventory") == "Plecak", "Expected Polish UI title")
assert(Data.IsItemUnusable(0, 1, c.env.C_Container.GetContainerItemLink(0, 1)) == true, "Plate should be marked unusable")
assert(Data.IsItemUnusable(0, 3, c.env.C_Container.GetContainerItemLink(0, 3)) == false, "A red line that is not a requirement must not mark an item unusable")
assert(Data.GetBindTypeText(0, 1, c.env.C_Container.GetContainerItemLink(0, 1), false) == "BoE", "Plate should detect BoE badge")

-- Open BagWindow in OneBag & MultiBag defaults & toggle Keyring
ns.db.defaultBagView = "onebag"
ns.BagWindow.Show()
assert(ns.BagWindow.IsShown())
ns.Keyring.Toggle()

-- Test Auto-Repair Top-Up: initially 500c < 2000c, auto-sells 2500c grey item -> 3000c, then pays 2000c repair -> 1000c left!
ns.db.autoRepair = true
ns.db.autoSellJunk = true
c.atMerchant = true
c.fire("MERCHANT_SHOW")
c.advance(0.5)

assert(c.repairCost == 0, "Top-up repair should complete after junk sale")
assert(c.money == 1000, "Expected 500 + 2500 - 2000 = 1000c, got " .. tostring(c.money))
