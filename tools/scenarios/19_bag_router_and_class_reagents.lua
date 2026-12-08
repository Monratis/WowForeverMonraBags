local Wow = require("wow")

-- Scenario 19: items move into the bag made for them (herb bag, reagent bag for crafting
-- reagents); class spell reagents get their own category and stay in the general bags.
local ITEMS = {
    [17020] = { itemID = 17020, name = "Arcane Powder", quality = 1, classID = 5, subClassID = 0 },
    [17028] = { itemID = 17028, name = "Holy Candle",   quality = 1, classID = 5, subClassID = 0 },
    [2447]  = { itemID = 2447,  name = "Peacebloom",    quality = 1, classID = 7, subClassID = 9, family = 32 },
    [2589]  = { itemID = 2589,  name = "Linen Cloth",   quality = 1, classID = 7, subClassID = 5, isReagent = true },
    [6948]  = { itemID = 6948,  name = "Hearthstone",   quality = 1, classID = 15, subClassID = 0 },
}

local function Run(c, steps)
    for _ = 1, steps or 20 do
        c.advance(1)
        c.fire("BAG_UPDATE_DELAYED")
    end
end

local function ItemAt(c, bag, slot)
    local it = c.containers[bag] and c.containers[bag][slot]
    return it and it.itemID
end

local function BagHolds(c, bag, itemID)
    for _, it in pairs(c.containers[bag] or {}) do
        if it.itemID == itemID then return true end
    end
    return false
end

-------------------------------------------------------------------------------
-- 1. Mage with a herb bag and a reagent bag
-------------------------------------------------------------------------------
do
    local c = Wow.new({
        class = "MAGE",
        items = ITEMS,
        bagCap = { [0] = 16, [1] = 12, [2] = 0, [3] = 0, [4] = 0, [5] = 12 },
        bagFamily = { [0] = 0, [1] = 32, [2] = 0, [3] = 0, [4] = 0, [5] = 2048 },
    })
    c.load(".")
    local ns = c.ns

    c.setItem(0, 1, 17020, { stackCount = 20 }) -- own class reagent
    c.setItem(0, 2, 17028, { stackCount = 5 })  -- Priest reagent: not ours
    c.setItem(0, 3, 2447, { stackCount = 10 })  -- herb
    c.setItem(0, 4, 2589, { stackCount = 10 })  -- crafting reagent
    c.setItem(0, 5, 6948)

    assert(ns.CategoryManager:IsClassReagent(17020), "Arcane Powder is a Mage reagent")
    assert(not ns.CategoryManager:IsClassReagent(17028), "Holy Candle is not a Mage reagent")

    Run(c)
    assert(ItemAt(c, 0, 1) == 17020, "Class spell reagent stays in the general bags")
    assert(BagHolds(c, 1, 2447), "Herb must move into the herb bag")
    assert(BagHolds(c, 5, 2589), "Crafting reagent must move into the reagent bag")
    assert(ItemAt(c, 0, 2) == 17028, "Another class's reagent stays put")
    assert(ItemAt(c, 0, 5) == 6948, "Ordinary items stay put")
    assert(not c.env.CursorHasItem(), "Cursor must be empty after routing")

    -- Class Reagents is off by default: the reagents sit with Consumables.
    local function CategoryOf(itemID)
        local cats = ns.CategoryManager:GetCategories()
        for _, d in ipairs(ns.Data.ScanBags().allItems) do
            if d.info.itemID == itemID then return cats[d.categoryIndex] end
        end
    end
    local found = CategoryOf(17020)
    assert(found and found._defaultName == "Consumables", "Arcane Powder folds into Consumables while Class Reagents is off")

    -- Turned on, class reagents get their own category.
    ns.CategoryManager:SetCategoryEnabled("Class Reagents", true)
    found = CategoryOf(17020)
    assert(found and found._defaultName == "Class Reagents", "Arcane Powder must be in Class Reagents")

    -- Setting off: nothing moves.
    ns.db.routeToSpecialBags = false
    c.setItem(0, 6, 2447, { stackCount = 3 })
    Run(c)
    assert(ItemAt(c, 0, 6) == 2447, "Routing disabled must leave items in place")
    ns.db.routeToSpecialBags = true

    -- Never in combat.
    c.inCombat = true
    Run(c)
    assert(ItemAt(c, 0, 6) == 2447, "No moves in combat")
    c.inCombat = false
    Run(c)
    assert(ItemAt(c, 0, 6) == nil, "Herb moves once combat ends")
end

-------------------------------------------------------------------------------
-- 3. Sort button with the mouse over the bags: routes first, then sorts
-------------------------------------------------------------------------------
do
    local c = Wow.new({
        class = "MAGE",
        items = ITEMS,
        bagCap = { [0] = 16, [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 12 },
        bagFamily = { [0] = 0, [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 2048 },
    })
    c.load(".")
    local ns = c.ns
    ns.BagWindow.Show()
    ns.Data.Hold.Set("bags") -- pointer over the window while clicking Sort
    c.setItem(0, 1, 2589, { stackCount = 10 })
    c.setItem(0, 2, 17020, { stackCount = 20 })
    ns.BagWindow.Sort()
    for _ = 1, 10 do c.advance(0.2) end
    assert(BagHolds(c, 5, 2589), "Sort must move crafting reagents even while the mouse is over the bags")
    assert(ItemAt(c, 0, 2) == 17020, "Sort leaves class spell reagents in the general bags")
    assert(not c.env.CursorHasItem(), "Cursor must be empty after Sort")
end

-------------------------------------------------------------------------------
-- 2. No reagent bag: crafting reagents stay in the general bags
-------------------------------------------------------------------------------
do
    local c = Wow.new({
        class = "MAGE",
        items = ITEMS,
        bagCap = { [0] = 16, [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0 },
        bagFamily = { [0] = 0, [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0 },
    })
    c.load(".")
    c.setItem(0, 1, 17020, { stackCount = 20 })
    Run(c)
    assert(ItemAt(c, 0, 1) == 17020, "Without a reagent bag the class reagent stays in the backpack")
end

print("19 ok")
