local Wow = require("wow")

-- Scenario 16: Shaman Totems category + runic border & Consumables category split.
local ITEMS = {
    -- Classic / WoW Forever Shaman bag totems
    [5175]  = { itemID = 5175,  name = "Earth Totem",              quality = 1, classID = 15, subClassID = 0 },
    [5176]  = { itemID = 5176,  name = "Fire Totem",               quality = 1, classID = 15, subClassID = 0 },
    [5177]  = { itemID = 5177,  name = "Water Totem",              quality = 1, classID = 15, subClassID = 0 },
    [5178]  = { itemID = 5178,  name = "Air Totem",                quality = 1, classID = 15, subClassID = 0 },
    -- Relic Totem vs Libram / Idol
    [22395] = { itemID = 22395, name = "Totem of Rage",            quality = 3, ilvl = 57, equipLoc = "INVTYPE_RELIC", classID = 4, subClassID = 9 },
    [22401] = { itemID = 22401, name = "Libram of Hope",           quality = 3, ilvl = 60, equipLoc = "INVTYPE_RELIC", classID = 4, subClassID = 7 },
    -- Consumables subclasses + Camp Item
    [8952]  = { itemID = 8952,  name = "Roasted Quail",            quality = 1, classID = 0, subClassID = 5 },
    [13446] = { itemID = 13446, name = "Major Healing Potion",     quality = 1, classID = 0, subClassID = 1 },
    [13452] = { itemID = 13452, name = "Elixir of the Mongoose",   quality = 1, classID = 0, subClassID = 2 },
    [13510] = { itemID = 13510, name = "Flask of the Titans",      quality = 1, classID = 0, subClassID = 3 },
    [14530] = { itemID = 14530, name = "Heavy Runecloth Bandage",  quality = 1, classID = 0, subClassID = 7 },
    [5512]  = { itemID = 5512,  name = "Minor Healthstone",        quality = 1, classID = 0, subClassID = 8 },
    [279956]= { itemID = 279956,name = "Mana Well",                quality = 2, classID = 15, subClassID = 0 },
}

local function CatNameFor(ns, itemID, link)
    local idx = ns.CategoryManager:ClassifyItem(link, itemID, 0, 1, 1, false, true)
    local cats = ns.CategoryManager:GetCategories()
    return cats[idx] and cats[idx]._defaultName or nil
end

local function ButtonFor(c, ns, itemID)
    for _, f in ipairs(c.frames) do
        if f._name and f._name:find("MonraBagItemBtn", 1, true) and f:IsShown() then
            local m = ns.Slots.Meta(f)
            if m and m.data and m.data.info and m.data.info.itemID == itemID then
                return f, m
            end
        end
    end
    return nil
end

-------------------------------------------------------------------------------
-- 1. Profile with every category on: classification & elemental/shamanic runic borders
-------------------------------------------------------------------------------
do
    local c = Wow.new({ class = "SHAMAN", items = ITEMS, accountDB = { basicCategoriesMigrated = true } })
    c.load(".")
    local ns = c.ns

    -- Classification checks
    assert(CatNameFor(ns, 5175,  "item:5175")  == "Totems", "Earth Totem -> Totems")
    assert(CatNameFor(ns, 5176,  "item:5176")  == "Totems", "Fire Totem -> Totems")
    assert(CatNameFor(ns, 5177,  "item:5177")  == "Totems", "Water Totem -> Totems")
    assert(CatNameFor(ns, 5178,  "item:5178")  == "Totems", "Air Totem -> Totems")
    assert(CatNameFor(ns, 22395, "item:22395") == "Totems", "Relic Totem -> Totems")
    assert(CatNameFor(ns, 22401, "item:22401") == "Armor",  "Libram Relic -> Armor (not Totems)")

    assert(CatNameFor(ns, 8952,  "item:8952")  == "Food & Drink",     "Food -> Food & Drink")
    assert(CatNameFor(ns, 13446, "item:13446") == "Potions",          "Potion -> Potions")
    assert(CatNameFor(ns, 13452, "item:13452") == "Elixirs & Flasks", "Elixir -> Elixirs & Flasks")
    assert(CatNameFor(ns, 13510, "item:13510") == "Elixirs & Flasks", "Flask -> Elixirs & Flasks")
    assert(CatNameFor(ns, 14530, "item:14530") == "Consumables",      "Bandage -> Consumables")
    assert(CatNameFor(ns, 5512,  "item:5512")  == "Consumables",      "Healthstone -> Consumables")
    assert(CatNameFor(ns, 279956,"item:279956")== "Camp Items",       "Camp item stays in Camp Items")

    -- Adventure Prep grouping + standalone Totems
    local catByKey = {}
    for _, cat in ipairs(ns.CategoryManager:GetCategories()) do
        catByKey[cat._defaultName] = cat
    end
    assert(catByKey["Totems"] and not catByKey["Totems"].groupName, "Totems should start as a standalone tab")
    assert(catByKey["Food & Drink"].groupName == "Adventure Prep", "Food & Drink belongs to Adventure Prep")
    assert(catByKey["Potions"].groupName == "Adventure Prep", "Potions belongs to Adventure Prep")
    assert(catByKey["Elixirs & Flasks"].groupName == "Adventure Prep", "Elixirs & Flasks belongs to Adventure Prep")

    -- Render slots and verify runic border colors + toggle + junk handling
    c.setItem(0, 1, 5175)
    c.setItem(0, 2, 5176)
    c.setItem(0, 3, 5177)
    c.setItem(0, 4, 5178)
    c.setItem(0, 5, 22395)
    c.setItem(0, 6, 22401)
    c.setItem(0, 7, 13446)

    ns.BagWindow.Show()

    local _, mEarth = ButtonFor(c, ns, 5175)
    local _, mFire  = ButtonFor(c, ns, 5176)
    local _, mWater = ButtonFor(c, ns, 5177)
    local _, mAir   = ButtonFor(c, ns, 5178)
    local _, mRelic = ButtonFor(c, ns, 22395)
    local _, mLibr  = ButtonFor(c, ns, 22401)
    local _, mPot   = ButtonFor(c, ns, 13446)

    assert(mEarth and mEarth.overlay.totemBorder:IsShown(), "Earth Totem shows runic border")
    assert(mFire  and mFire.overlay.totemBorder:IsShown(),  "Fire Totem shows runic border")
    assert(mWater and mWater.overlay.totemBorder:IsShown(), "Water Totem shows runic border")
    assert(mAir   and mAir.overlay.totemBorder:IsShown(),   "Air Totem shows runic border")
    assert(mRelic and mRelic.overlay.totemBorder:IsShown(), "Relic Totem shows runic border")
    assert(mLibr  and not mLibr.overlay.totemBorder:IsShown(), "Non-totem Relic must not show totem border")
    assert(mPot   and not mPot.overlay.totemBorder:IsShown(),  "Potion must not show totem border")

    -- Elemental / Shamanic colors differ appropriately
    local ec = mEarth.overlay.totemBorder._vcolor
    local fc = mFire.overlay.totemBorder._vcolor
    local wc = mWater.overlay.totemBorder._vcolor
    local ac = mAir.overlay.totemBorder._vcolor
    local rc = mRelic.overlay.totemBorder._vcolor
    assert(fc[1] > fc[3], "Fire Totem border must be warm red/orange")
    assert(ec[1] > ec[3] and ec[2] > fc[2], "Earth Totem border must be earthen amber")
    assert(wc[3] > wc[1], "Water Totem border must be sapphire blue")
    assert(ac[2] > 0.85 and ac[3] > 0.85, "Air Totem border must be bright cyan")
    assert(rc[3] > rc[1], "Relic Totem border must be Shamanic blue")

    -- Toggle off disables totem borders cleanly
    ns.db.totemRuneBorder = false
    ns.BagWindow.Refresh()
    local _, mEarthOff = ButtonFor(c, ns, 5175)
    assert(mEarthOff and not mEarthOff.overlay.totemBorder:IsShown(), "Disabling totemRuneBorder hides border")
    ns.db.totemRuneBorder = true
    ns.BagWindow.Refresh()

    -- Marking a totem as Junk hides its runic border and classifies to Junk
    ns.CategoryManager:AssignItem(5175, "Junk")
    ns.BagWindow.Refresh()
    local _, mJunkTotem = ButtonFor(c, ns, 5175)
    assert(mJunkTotem and not mJunkTotem.overlay.totemBorder:IsShown(), "Junked totem hides runic border")
    assert(CatNameFor(ns, 5175, "item:5175") == "Junk", "Junked totem routes to Junk")
end

-------------------------------------------------------------------------------
-- 2. Existing saved categoryOrder migrates Totems + split Consumables cleanly
-------------------------------------------------------------------------------
do
    local c = Wow.new({ class = "SHAMAN", items = ITEMS })
    c.env.MonraBagSystemDB = {
        questOrderMigrated = true,
        categoryOrder = {
            "Pinned Items", "Recent Items", "Reagent Bag", "Item Set Gear",
            "Weapons / Trinkets", "Armor", "Consumables", "Gear Enhancements",
            "Camp Items", "Trade Goods", "Professions", "Miscellaneous", "Quest Items",
        },
        categoryState = {
            Consumables = { groupName = "Adventure Prep" },
        },
    }
    c.load(".")
    local ns = c.ns

    assert(c.env.MonraBagSystemDB.totemConsumablesMigrated == true, "Migration flag should be persisted")
    local idxOf = {}
    for i, cat in ipairs(ns.CategoryManager:GetCategories()) do
        idxOf[cat._defaultName] = i
    end
    assert(idxOf["Totems"] == idxOf["Armor"] + 1, "Totems should be inserted right after Armor")
    assert(idxOf["Food & Drink"] < idxOf["Consumables"], "Food & Drink should appear before Consumables")
    assert(idxOf["Potions"] < idxOf["Consumables"], "Potions should appear before Consumables")
    assert(idxOf["Elixirs & Flasks"] < idxOf["Consumables"], "Elixirs & Flasks should appear before Consumables")
end
