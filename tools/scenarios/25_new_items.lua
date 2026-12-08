local Wow = require("wow")

-- Scenario 25: items that arrived since the bags were last closed are marked new (glow +
-- star), stay marked while the window is open, clear on hover or on close, and survive a
-- reload. Items that only moved or were sorted are never new.
local ITEMS = {
    [2589]  = { itemID = 2589,  name = "Linen Cloth",          quality = 1, classID = 7, subClassID = 5 },
    [13446] = { itemID = 13446, name = "Major Healing Potion", quality = 1, classID = 0, subClassID = 1 },
    [6948]  = { itemID = 6948,  name = "Hearthstone",          quality = 1, classID = 15, subClassID = 0 },
    [4306]  = { itemID = 4306,  name = "Silk Cloth",           quality = 1, classID = 7, subClassID = 5 },
}

local function Bags(c)
    c.fire("BAG_UPDATE_DELAYED")
end

local function MetaFor(c, ns, itemID)
    for _, f in ipairs(c.frames) do
        if f._name and f._name:find("MonraBagItemBtn", 1, true) and f:IsShown() then
            local m = ns.Slots.Meta(f)
            if m and m.data and m.data.info and m.data.info.itemID == itemID then return f, m end
        end
    end
end

local function GlowOn(c, ns, itemID)
    local _, m = MetaFor(c, ns, itemID)
    assert(m, "tile for item " .. itemID .. " must be shown")
    return m.overlay.newGlow:IsShown(), m.overlay.newGlow
end

local c = Wow.new({ items = ITEMS })
c.setItem(0, 1, 2589, { stackCount = 5 })
c.setItem(0, 2, 6948)
c.load(".")
local ns = c.ns
Bags(c)

-- First run: what the bags hold is already known, nothing is new.
assert(type(ns.db.newItemsSeen) == "table" and ns.db.newItemsSeen[2589] == 5, "first scan records the bag counts")
ns.BagWindow.Show()
assert(not GlowOn(c, ns, 2589) and not GlowOn(c, ns, 6948), "nothing is new on the first opening")
ns.BagWindow.Hide()

-- Gained while closed: a new item and a grown stack are marked on open, with a one-time pulse.
c.setItem(0, 3, 13446, { stackCount = 2 })
c.setItem(0, 1, 2589, { stackCount = 8 })
Bags(c)
assert(ns.Data.NewItemGain(2589) == 3, "stack grew by 3")
ns.BagWindow.Show()
local on, glow = GlowOn(c, ns, 13446)
assert(on and glow._star:IsShown(), "new potion glows with a star")
assert(glow._pulse:IsPlaying(), "new tiles pulse when the window opens")
assert(GlowOn(c, ns, 2589), "grown stack is new")
assert(not GlowOn(c, ns, 6948), "untouched hearthstone is not new")

-- A refresh while open keeps the mark but does not restart the pulse.
glow._pulse:Stop()
ns.BagWindow.Refresh()
on, glow = GlowOn(c, ns, 13446)
assert(on and not glow._pulse:IsPlaying(), "refresh keeps the mark without another pulse")

-- Search keyword for new items follows the same marks.
assert(ns.Data.IsNewItem(13446) and not ns.Data.IsNewItem(6948), "IsNewItem matches the marks")

-- Hover clears that item only.
local btn = MetaFor(c, ns, 13446)
btn._scripts.OnEnter(btn)
assert(not GlowOn(c, ns, 13446), "hover hides the mark")
assert(not ns.Data.IsNewItem(13446), "hovered item is seen")
assert(GlowOn(c, ns, 2589), "other new items stay marked")

-- Gained while open counts too.
c.setItem(0, 4, 4306, { stackCount = 1 })
Bags(c)
ns.BagWindow.Refresh()
assert(GlowOn(c, ns, 4306), "item gained while open is new")

-- Close clears everything.
ns.BagWindow.Hide()
assert(not ns.Data.IsNewItem(2589) and not ns.Data.IsNewItem(4306), "closing marks everything seen")

-- Moved and sorted items are not new.
c.setItem(0, 1, nil)
c.setItem(1, 5, 2589, { stackCount = 8 })
c.setItem(0, 3, nil)
c.setItem(0, 6, 13446, { stackCount = 1 })
c.setItem(0, 7, 13446, { stackCount = 1 })
Bags(c)
ns.BagWindow.Show()
assert(not GlowOn(c, ns, 2589) and not GlowOn(c, ns, 13446), "moved / split stacks are not new")

-- Using some and getting them back marks the item again.
ns.BagWindow.Hide()
c.setItem(0, 7, nil)
Bags(c)
c.setItem(0, 7, 13446, { stackCount = 1 })
Bags(c)
assert(ns.Data.IsNewItem(13446), "an item used up and looted again is new")

-- Setting off: no marks drawn.
ns.db.showNewItemGlow = false
ns.BagWindow.Show()
assert(not GlowOn(c, ns, 13446), "setting off hides the marks")
ns.db.showNewItemGlow = true
ns.BagWindow.Refresh()
assert(GlowOn(c, ns, 13446), "setting on shows them again")

-- Bank tiles never show the mark.
local bankData = { bag = 6, slot = 1, itemLink = "item:13446", info = { itemID = 13446, quality = 1, stackCount = 1 } }
local bankBtn = ns.Slots.AcquireDisplayButton(ns.BagWindow.GetFrame(), 36)
ns.Slots.UpdateItemSlot(bankBtn, bankData, { isBank = true })
assert(not ns.Slots.Meta(bankBtn).overlay.newGlow:IsShown(), "bank tiles are never marked new")

-- Marks survive a reload (closing without the window, e.g. /reload with it shut).
ns.BagWindow.Hide()
c.setItem(0, 8, 4306, { stackCount = 4 })
Bags(c)
assert(ns.Data.IsNewItem(4306), "silk gained while closed")
local saved = c.env.MonraBagSystemCharDB
local r = Wow.new({ items = ITEMS, charDB = saved })
for bag, slots in pairs(c.containers) do
    for slot, it in pairs(slots) do r.setItem(bag, slot, it.itemID, { stackCount = it.stackCount }) end
end
r.load(".")
Bags(r)
assert(r.ns.Data.IsNewItem(4306), "new mark survives a reload")
assert(not r.ns.Data.IsNewItem(6948), "seen items stay seen after a reload")

-- The seen counts are per character only, never copied to other characters.
assert(c.env.MonraBagSystemDB.charTemplate == nil or c.env.MonraBagSystemDB.charTemplate.newItemsSeen == nil,
    "seen counts are not part of the character template")

print("25 ok")
