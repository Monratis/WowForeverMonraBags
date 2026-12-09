local Wow = require("wow")

-- Scenario 24: a short basic category list by default. Turned-off categories leave the
-- sidebar, their items fold into the broader category, Settings > Categories turns them
-- back on, and the one-time switch leaves deliberate category choices alone.
local ITEMS = {
    [13446]  = { itemID = 13446,  name = "Major Healing Potion",   quality = 1, classID = 0, subClassID = 1 },
    [8952]   = { itemID = 8952,   name = "Roasted Quail",          quality = 1, classID = 0, subClassID = 5 },
    [13452]  = { itemID = 13452,  name = "Elixir of the Mongoose", quality = 1, classID = 0, subClassID = 2 },
    [14530]  = { itemID = 14530,  name = "Heavy Runecloth Bandage", quality = 1, classID = 0, subClassID = 7 },
    [22395]  = { itemID = 22395,  name = "Totem of Rage",          quality = 3, ilvl = 57, equipLoc = "INVTYPE_RELIC", classID = 4, subClassID = 9 },
    [5175]   = { itemID = 5175,   name = "Earth Totem",            quality = 1, classID = 15, subClassID = 0 },
    [7909]   = { itemID = 7909,   name = "Aquamarine",             quality = 2, classID = 3, subClassID = 0 },
    [18251]  = { itemID = 18251,  name = "Core Armor Kit",         quality = 2, classID = 8, subClassID = 0 },
    [16217]  = { itemID = 16217,  name = "Formula: Enchant Shield", quality = 2, classID = 9, subClassID = 8 },
    [279956] = { itemID = 279956, name = "Mana Well",              quality = 2, classID = 15, subClassID = 0 },
    [11815]  = { itemID = 11815,  name = "Hand of Justice",        quality = 3, ilvl = 58, equipLoc = "INVTYPE_TRINKET", classID = 4, subClassID = 0 },
    [2589]   = { itemID = 2589,   name = "Linen Cloth",            quality = 1, classID = 7, subClassID = 5 },
    [6948]   = { itemID = 6948,   name = "Hearthstone",            quality = 1, classID = 15, subClassID = 0 },
}

local DEFAULT_OFF = {
    "Totems", "Food & Drink", "Potions", "Elixirs & Flasks", "Gear Enhancements",
    "Camp Items", "Class Reagents", "Professions", "Recent Items",
}

local function CatNameFor(ns, itemID)
    local idx = ns.CategoryManager:ClassifyItem("item:" .. itemID, itemID, 0, 1, ITEMS[itemID].quality, false, true)
    local cat = ns.CategoryManager:GetCategories()[idx]
    return cat and cat._defaultName
end

local function SidebarKeys(c, ns)
    local cats = ns.CategoryManager:GetCategories()
    local keys = {}
    for _, f in ipairs(c.frames) do
        if f._rows and f._activeView then
            for _, r in ipairs(f._rows) do
                if r:IsShown() and r._catIndex and cats[r._catIndex] then
                    keys[cats[r._catIndex]._defaultName] = true
                end
            end
        end
    end
    return keys
end

local function OffCount(db)
    local n = 0
    for _ in pairs(db.disabledCategories or {}) do n = n + 1 end
    return n
end

-------------------------------------------------------------------------------
-- 1. Fresh profile: the basic set, folding, sidebar, Settings toggle, reset
-------------------------------------------------------------------------------
do
    local c = Wow.new({ class = "SHAMAN", items = ITEMS })
    c.load(".")
    local ns = c.ns
    local CM = ns.CategoryManager
    local adb = c.env.MonraBagSystemDB

    assert(adb.basicCategoriesMigrated == true, "The basic set switch must be recorded")
    for _, key in ipairs(DEFAULT_OFF) do
        assert(adb.disabledCategories[key] == true, key .. " must be off on a new profile")
    end
    assert(OffCount(adb) == #DEFAULT_OFF, "Only the extra categories start off")
    for _, key in ipairs({ "Weapons / Trinkets", "Armor", "Consumables", "Trade Goods", "Quest Items", "Junk", "Item Set Gear" }) do
        assert(CM:IsCategoryEnabled(key), key .. " must stay on by default")
    end

    -- Items of turned-off categories join the broader category, not Miscellaneous.
    assert(CatNameFor(ns, 13446) == "Consumables", "Potion folds into Consumables")
    assert(CatNameFor(ns, 8952) == "Consumables", "Food folds into Consumables")
    assert(CatNameFor(ns, 13452) == "Consumables", "Elixir folds into Consumables")
    assert(CatNameFor(ns, 14530) == "Consumables", "Bandage stays in Consumables")
    assert(CatNameFor(ns, 22395) == "Armor", "Relic totem folds into Armor")
    assert(CatNameFor(ns, 5175) == "Armor", "Bag totem folds into Armor")
    assert(CatNameFor(ns, 7909) == "Trade Goods", "Gem folds into Trade Goods")
    assert(CatNameFor(ns, 18251) == "Consumables", "Armor kit folds into Consumables")
    assert(CatNameFor(ns, 16217) == "Trade Goods", "Recipe folds into Trade Goods")
    assert(CatNameFor(ns, 279956) == "Consumables", "Camp item folds into Consumables")
    assert(CatNameFor(ns, 11815) == "Weapons / Trinkets", "Trinket stays in Weapons / Trinkets")
    assert(CatNameFor(ns, 2589) == "Trade Goods", "Cloth stays in Trade Goods")
    assert(CatNameFor(ns, 6948) == "Miscellaneous", "Hearthstone stays in Miscellaneous")

    -- An assignment to a turned-off category waits until it is back on.
    CM:AssignItem(14530, "Potions")
    assert(CatNameFor(ns, 14530) == "Consumables", "Assignment to an off category is skipped")

    -- The sidebar lists no turned-off category, even with empty categories shown.
    ns.db.sidebarCollapsed = false
    ns.db.hideEmptyCategories = false
    c.setItem(0, 1, 13446)
    c.setItem(0, 2, 22395)
    c.setItem(0, 3, 7909)
    ns.BagWindow.Show()
    local keys = SidebarKeys(c, ns)
    assert(keys["Consumables"] and keys["Armor"] and keys["Trade Goods"], "Basic categories are listed")
    for _, key in ipairs(DEFAULT_OFF) do
        assert(not keys[key], key .. " must not be listed while off")
    end

    -- Settings > Categories: a subpage with one checkbox per category that can be turned off.
    local catsPage
    for _, sub in ipairs(c.settingsSubCats) do
        if sub._name == ns.L("cats_page_title") then catsPage = sub end
    end
    assert(catsPage and catsPage._parent == c.settingsCats[1], "Categories subpage registered")
    local potions = c.settingsList["MONRABAG_cat_Potions"]
    assert(potions and potions._ui == "checkbox" and potions.def == false and potions.get() == false, "Potions checkbox, off")
    assert(c.settingsList["MONRABAG_cat_Consumables"].def == true, "Consumables checkbox defaults to on")
    assert(c.settingsList["MONRABAG_cat_Miscellaneous"] == nil, "The catch-all cannot be turned off")
    assert(c.settingsList["MONRABAG_cat_PinnedItems"] == nil, "Pinned Items is not on the page")
    potions.set(true)
    assert(potions.get() == true, "Potions turned on")
    assert(CatNameFor(ns, 13446) == "Potions", "Potion back in Potions")
    assert(CatNameFor(ns, 14530) == "Potions", "The waiting assignment applies again")
    assert(SidebarKeys(c, ns)["Potions"], "Potions listed again")

    -- The sidebar context menu turns a category off; it leaves the list.
    local potIdx
    for i, cat in ipairs(CM:GetCategories()) do
        if cat._defaultName == "Potions" then potIdx = i end
    end
    assert(CM:DisableDefaultCategory(potIdx, true), "Context menu path turns Potions off")
    ns.BagWindow.Refresh()
    assert(not SidebarKeys(c, ns)["Potions"], "Potions left the sidebar")
    assert(CatNameFor(ns, 13446) == "Consumables", "Potion folds again")

    -- Junk off: grey items go to their own type category.
    c.settingsList["MONRABAG_cat_Junk"].set(false)
    ITEMS[2589].quality = 0
    assert(CatNameFor(ns, 2589) == "Trade Goods", "Grey cloth folds into Trade Goods while Junk is off")
    ITEMS[2589].quality = 1

    -- Reset restores the basic set.
    c.settingsList["MONRABAG_cat_Totems"].set(true)
    CM:ResetCategories()
    for _, key in ipairs(DEFAULT_OFF) do
        assert(adb.disabledCategories[key] == true, key .. " off again after reset")
    end
    assert(OffCount(adb) == #DEFAULT_OFF and CM:IsCategoryEnabled("Junk"), "Reset brings back exactly the basic set")
    ns.BagWindow.Hide()
end

-------------------------------------------------------------------------------
-- 2. Bank snapshot view follows the same rules
-------------------------------------------------------------------------------
do
    local c = Wow.new({ items = ITEMS })
    c.load(".")
    local ns = c.ns
    local entries = {
        { bag = 101, slot = 1, itemLink = "item:13446", info = { itemID = 13446, quality = 1 } },
        { bag = 101, slot = 2, itemLink = "item:7909", info = { itemID = 7909, quality = 2 } },
    }
    local counts = ns.CategoryManager:ClassifyAll(entries, false, true)
    local cats = ns.CategoryManager:GetCategories()
    assert(cats[entries[1].categoryIndex]._defaultName == "Consumables", "Snapshot potion in Consumables")
    assert(cats[entries[2].categoryIndex]._defaultName == "Trade Goods", "Snapshot gem in Trade Goods")
    for i, cat in ipairs(cats) do
        if ns.CategoryManager:IsCategoryOff(cat, c.env.MonraBagSystemDB.disabledCategories) then
            assert((counts[i] or 0) == 0, cat._defaultName .. " must hold no items while off")
        end
    end
end

-------------------------------------------------------------------------------
-- 3. The one-time switch on existing profiles is conservative
-------------------------------------------------------------------------------
local OLD_ORDER = {
    "Pinned Items", "Recent Items", "Reagent Bag", "Item Set Gear", "Weapons / Trinkets", "Armor", "Totems",
    "Food & Drink", "Potions", "Elixirs & Flasks", "Consumables", "Gear Enhancements", "Class Reagents",
    "Trade Goods", "Professions", "Camp Items", "Miscellaneous", "Quest Items", "Special Bags", "Junk",
}

local function LoadWith(accountDB)
    local c = Wow.new({ items = ITEMS, accountDB = accountDB })
    c.load(".")
    return c.env.MonraBagSystemDB
end

do
    -- Untouched profile (Camp Items drifted above Miscellaneous by an older version): switched.
    local adb = LoadWith({ categoryOrder = OLD_ORDER, categoryState = { Potions = { groupName = "Adventure Prep" } } })
    assert(OffCount(adb) == #DEFAULT_OFF and adb.disabledCategories.Potions, "Untouched profile gets the basic set")

    -- Categories the player already turned off: nothing else changes.
    adb = LoadWith({ categoryOrder = OLD_ORDER, disabledCategories = { ["Quest Items"] = true } })
    assert(OffCount(adb) == 1 and adb.disabledCategories["Quest Items"], "Own choice of turned-off categories kept")

    -- A renamed, regrouped or assigned category stays on; the rest switch.
    adb = LoadWith({
        categoryOrder = OLD_ORDER,
        categoryState = { Potions = { rename = "Pots", groupName = "Adventure Prep" }, Totems = { groupName = "The Armory" } },
        itemAssignments = { [16217] = "Professions" },
    })
    assert(not adb.disabledCategories.Potions, "Renamed Potions stays on")
    assert(not adb.disabledCategories.Totems, "Regrouped Totems stays on")
    assert(not adb.disabledCategories.Professions, "Professions with assigned items stays on")
    assert(adb.disabledCategories["Food & Drink"] and adb.disabledCategories["Camp Items"], "Untouched ones switch")

    -- Reordered sections: the player arranged the list, nothing is turned off.
    local reordered = {}
    for i, key in ipairs(OLD_ORDER) do reordered[i] = key end
    reordered[9], reordered[11] = reordered[11], reordered[9]
    adb = LoadWith({ categoryOrder = reordered })
    assert(OffCount(adb) == 0, "Reordered profile keeps every category")

    -- The switch runs once: categories turned back on stay on.
    adb = LoadWith({ basicCategoriesMigrated = true, categoryOrder = OLD_ORDER })
    assert(OffCount(adb) == 0, "Migration does not run twice")
end

print("24 ok")
