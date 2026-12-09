local Wow = require("wow")

-- Scenario 18: pinned items and trade offers live in a fixed strip above the scrolling grid,
-- trade offers first, with tiles a little larger than the grid.
local ITEMS = {
    [8079]   = { itemID = 8079,   name = "Conjured Crystal Water", quality = 1, classID = 0, subClassID = 5 },
    [211001] = { itemID = 211001, name = "Heroic Blade", quality = 4, ilvl = 619, classID = 2, subClassID = 7, equipLoc = "INVTYPE_WEAPON", sellPrice = 8000 },
    [6948]   = { itemID = 6948,   name = "Hearthstone", quality = 1, classID = 15, subClassID = 0, sellPrice = 0 },
}

local function ButtonFor(c, ns, itemID)
    for _, f in ipairs(c.frames) do
        if f._name and f._name:find("MonraBagItemBtn", 1, true) and f:IsShown() then
            local m = ns.Slots.Meta(f)
            if m and m.data and m.data.info and m.data.info.itemID == itemID then
                return f
            end
        end
    end
end

-- A secure button fills a wrapper frame; the window places the wrapper.
local function Placed(ns, btn)
    return ns.Slots.Meta(btn).wrapper or btn
end

local function Anchor(ns, btn)
    local _, rel, _, x, y = Placed(ns, btn):GetPoint(1)
    return rel, x, y
end

local c = Wow.new({ class = "MAGE", inInstance = true, instanceType = "party", items = ITEMS })
c.load(".")
local ns = c.ns

c.setItem(0, 1, 211001)
c.setItem(0, 2, 6948)
c.setItem(0, 3, 8079, { stackCount = 20 })
ns.Data.TogglePin(c.env.C_Container.GetContainerItemLink(0, 1), 211001)
ns.BagWindow.Show()

local slotSize = ns.Data.SLOT_SIZE

-- Pinned item sits in the fixed strip, not in the scrolling grid.
local pinRel = Anchor(ns, ButtonFor(c, ns, 211001))
local hearthRel = Anchor(ns, ButtonFor(c, ns, 6948))
assert(pinRel ~= hearthRel, "Pinned item must be in the fixed strip, apart from the scrolling grid")
assert(Placed(ns, ButtonFor(c, ns, 211001)):GetWidth() > slotSize, "Fixed strip tiles must be larger than grid tiles")
assert(Placed(ns, ButtonFor(c, ns, 6948)):GetWidth() == slotSize, "Grid tiles keep the configured slot size")

-- Trading in a dungeon: conjured water moves to the top of the fixed strip, above pinned items.
c.fire("TRADE_SHOW"); c.advance(0)
local waterRel, _, waterY = Anchor(ns, ButtonFor(c, ns, 8079))
local pinRel2, _, pinY = Anchor(ns, ButtonFor(c, ns, 211001))
assert(waterRel == pinRel2, "Trade offer must be in the fixed strip")
assert(waterY > pinY, "Trade offer must be above pinned items")

-- After trade the water goes back to its category in the scrolling grid.
c.fire("TRADE_CLOSED"); c.advance(0)
local waterRel2 = Anchor(ns, ButtonFor(c, ns, 8079))
assert(waterRel2 ~= pinRel2, "Water must return to the scrolling grid after trade")

print("18 ok")
