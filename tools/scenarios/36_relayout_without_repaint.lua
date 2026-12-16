local Wow = require("wow")

-- Scenario 36: typing in the search box and dragging the guild bank's resize grip only move and
-- dim the tiles. Painting every item again on each keystroke or column made them stutter.

local ITEMS = {}
for i = 1, 6 do
    ITEMS[9200 + i] = { itemID = 9200 + i, name = "Ware " .. i, quality = 3, classID = 2, sellPrice = 10, ilvl = 200 + i, equipLoc = "INVTYPE_WEAPON" }
end

local c = Wow.new({
    items = ITEMS,
    accountDB = { setupRev = 2 },
    bagCap = { [0] = 16, [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0 },
})
c.load(".")
local ns = c.ns

for slot = 1, 6 do c.setItem(0, slot, 9200 + slot) end

local repaints, IsItemUnusable = 0, ns.Data.IsItemUnusable
ns.Data.IsItemUnusable = function(...)
    repaints = repaints + 1
    return IsItemUnusable(...)
end

-- Runs `action` and returns how many tiles were painted while it ran.
local function Repaints(action)
    local before = repaints
    action()
    return repaints - before
end

local function Type(window, text)
    for _, box in ipairs(c.frames) do
        if box._scripts and box._scripts.OnTextChanged then
            local parent = box:GetParent()
            while parent and parent ~= window do parent = parent:GetParent() end
            if parent then
                box:SetText(text)
                box._scripts.OnTextChanged(box, true)
                return
            end
        end
    end
    error("the window must have a search box")
end

-- Bag window: matches stay bright, the rest dims, nothing is painted again.
ns.BagWindow.Show()
c.advance(1)
assert(Repaints(function() Type(ns.BagWindow.GetFrame(), "Ware 3") end) == 0, "Typing a search must not repaint bag tiles")

local bright, dimmed = 0, 0
for i = 1, 400 do
    local btn = c.env["MonraBagItemBtn" .. i]
    if not btn then break end
    local m = ns.Slots.Meta(btn)
    if m.wrapper:IsShown() and not m.inPool then
        if btn:GetAlpha() < 1 then dimmed = dimmed + 1 else bright = bright + 1 end
    end
end
assert(bright == 1 and dimmed == 5, ("one match must stay bright, got %d bright, %d dimmed"):format(bright, dimmed))
assert(Repaints(function() Type(ns.BagWindow.GetFrame(), "") end) == 0, "Clearing the search must not repaint either")

-- Guild bank snapshot: the grip and the search box keep the painted tiles, each on its own slot.
local tab = { name = "Gear", isViewable = true, items = {} }
for slot = 1, 3 do
    tab.items[slot] = { itemID = 9200 + slot, itemLink = select(2, c.env.C_Item.GetItemInfo(9200 + slot)), iconFileID = 700 + slot, quality = 3, stackCount = 1 }
end
ns.db.guildSnapshot = { timestamp = 1, tabs = { tab } }
ns.db.guildGroupByCategory = false
ns.GuildBankWindow.ShowSnapshot()

local function ShownTiles()
    local tiles = {}
    for _, btn in ipairs(c.frames) do
        local m = btn._icon and ns.Slots.Meta(btn)
        if m and m.data and m.data.guildTab and not m.inPool then
            assert(btn._icon._texture == m.data.info.iconFileID, "A tile must show the icon of its own slot")
            tiles[#tiles + 1] = btn
        end
    end
    return #tiles
end

assert(ShownTiles() == 3, "The snapshot must show its 3 items, got " .. ShownTiles())
assert(Repaints(function() ns.db.guildColumns = 10; ns.GuildBankWindow.GetFrame()._resizing = true; ns.GuildBankWindow.Refresh() end) == 0,
    "A grip drag must not repaint guild bank tiles")
ns.GuildBankWindow.GetFrame()._resizing = nil
assert(ShownTiles() == 3)
assert(Repaints(function() Type(ns.GuildBankWindow.GetFrame(), "Ware 2") end) == 0, "Searching the guild bank must not repaint")
assert(ShownTiles() == 3)

-- A full refresh paints again, so a changed slot is never shown with the old picture.
tab.items[1].iconFileID = 999
assert(Repaints(function() ns.GuildBankWindow.Refresh() end) == 3, "A full refresh must repaint every tile")
assert(ShownTiles() == 3)
