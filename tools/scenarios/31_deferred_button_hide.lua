local Wow = require("wow")

-- Scenario 31: a bag refresh keeps the item buttons it takes back on screen while it lays out,
-- and hides every button the new layout did not use, with its badges and glows.

local ITEMS = {}
for i = 1, 20 do
    ITEMS[9100 + i] = { itemID = 9100 + i, name = "Ware " .. i, quality = 3, classID = 2, sellPrice = 10, ilvl = 200 + i, equipLoc = "INVTYPE_WEAPON" }
end

local c = Wow.new({
    items = ITEMS,
    accountDB = { setupDone = true },
    bagCap = { [0] = 24, [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0 },
})
c.load(".")
local ns = c.ns

for slot = 1, 20 do c.setItem(0, slot, 9100 + slot) end

-- Item buttons on screen: shown wrapper, assigned to a bag slot (not pooled).
local function VisibleItemButtons()
    local shown, pooledButShown = 0, 0
    for i = 1, 400 do
        local btn = c.env["MonraBagItemBtn" .. i]
        if not btn then break end
        local m = ns.Slots.Meta(btn)
        if m.wrapper:IsShown() then
            if m.inPool then pooledButShown = pooledButShown + 1 else shown = shown + 1 end
        end
    end
    return shown, pooledButShown
end

ns.BagWindow.Show()
c.advance(1)
local shown, leaked = VisibleItemButtons()
assert(shown == 20 and leaked == 0, ("20 items must show 20 buttons, got %d (+%d pooled)"):format(shown, leaked))

-- Half the items leave: their buttons must be hidden after the refresh, badges included.
for slot = 11, 20 do c.setItem(0, slot, nil) end
c.fire("BAG_UPDATE_DELAYED")
c.advance(1)
shown, leaked = VisibleItemButtons()
assert(shown == 10 and leaked == 0, ("10 items must show 10 buttons, got %d (+%d pooled)"):format(shown, leaked))
for i = 1, 400 do
    local btn = c.env["MonraBagItemBtn" .. i]
    if not btn then break end
    local m = ns.Slots.Meta(btn)
    if m.inPool and m.overlay then
        assert(not m.overlay.ilvl:IsShown(), "A pooled button must not keep its item level shown")
    end
end

-- A plain refresh with the same items takes every button back and leaves none stale.
ns.BagWindow.Refresh()
shown, leaked = VisibleItemButtons()
assert(shown == 10 and leaked == 0, "A same-items refresh must keep exactly the 10 buttons shown")

-- Closing the window releases into the stash as before (nothing left marked stale).
ns.BagWindow.Hide()
c.advance(1)
print("31 ok")
