local Wow = require("wow")

-- Scenario 27: Crafting material bronze border & corner brackets.
local ITEMS = {
    [2589]  = { itemID = 2589,  name = "Linen Cloth",       quality = 1, classID = 7, subClassID = 5 },
    [17020] = { itemID = 17020, name = "Arcane Powder",     quality = 1, classID = 5, subClassID = 0 },
    [3577]  = { itemID = 3577,  name = "Gold Bar",          quality = 2, classID = 7, subClassID = 7 },
    [8952]  = { itemID = 8952,  name = "Roasted Quail",     quality = 1, classID = 0, subClassID = 5 },
}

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

local c = Wow.new({ class = "MAGE", items = ITEMS })
c.load(".")
local ns = c.ns

c.setItem(0, 1, 2589)
c.setItem(0, 2, 17020)
c.setItem(0, 3, 3577)
c.setItem(0, 4, 8952)
ns.BagWindow.Show()

local _, mCloth = ButtonFor(c, ns, 2589)
local _, mReag = ButtonFor(c, ns, 17020)
local _, mGold = ButtonFor(c, ns, 3577)
local _, mFood = ButtonFor(c, ns, 8952)

assert(mCloth and mCloth.overlay.matCorners:IsShown(), "Common Trade Goods should show material corners")
assert(math.abs(mCloth.overlay.border._brdR_ - 0.68) < 0.02, "Material border should use warm bronze")
assert(mReag and mReag.overlay.matCorners:IsShown(), "Common Reagent should show material corners")
assert(mGold and not mGold.overlay.matCorners:IsShown(), "Uncommon material keeps quality border without matCorners")
assert(mFood and not mFood.overlay.matCorners:IsShown(), "Consumable should not show material corners")

-- Even with qualityBorderMin = "1", Common materials keep the distinct bronze border.
ns.db.qualityBorderMin = "1"
ns.BagWindow.Refresh()
_, mCloth = ButtonFor(c, ns, 2589)
assert(mCloth and mCloth.overlay.matCorners:IsShown(), "Common material keeps bronze border over white quality")

-- Marking a material as junk disables the material border.
ns.CategoryManager:ToggleJunk(2589)
ns.BagWindow.Refresh()
_, mCloth = ButtonFor(c, ns, 2589)
assert(mCloth and not mCloth.overlay.matCorners:IsShown(), "Junk material should not show material corners")
ns.CategoryManager:ToggleJunk(2589)

-- Turning off the setting falls back to plain/quality border.
ns.db.materialBorder = false
ns.BagWindow.Refresh()
_, mCloth = ButtonFor(c, ns, 2589)
assert(mCloth and not mCloth.overlay.matCorners:IsShown(), "Disabling materialBorder hides material corners")
