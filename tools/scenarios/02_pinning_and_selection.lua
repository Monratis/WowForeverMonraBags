local Wow = require("wow")

local c = Wow.new({
    items = {
        [211001] = { itemID = 211001, name = "Heroic Blade", quality = 4, ilvl = 619, classID = 2, subClassID = 7, equipLoc = "INVTYPE_WEAPON", sellPrice = 8000 },
        [6948]   = { itemID = 6948,   name = "Hearthstone", quality = 1, classID = 15, subClassID = 0, sellPrice = 0 },
    },
})

c.load(".")

-- Same itemID with DIFFERENT bonus IDs (Hero track vs Veteran track)
c.setItem(0, 1, 211001, { bonuses = { 1500, 1020 } })
c.setItem(0, 2, 211001, { bonuses = { 1490, 999 } })
c.setItem(0, 3, 6948)

local ns = c.ns
local Data = ns.Data
local Select = ns.Select

local linkHero = c.env.C_Container.GetContainerItemLink(0, 1)
local linkVet  = c.env.C_Container.GetContainerItemLink(0, 2)

-- A profile without a pin list can still pin
ns.db.pinnedItems = nil
assert(Data.TogglePin(linkHero, 211001) == true and Data.IsItemPinned(linkHero, 211001), "pinning must make the list")
Data.ClearAllPins()

-- Pin Heroic version ONLY
local pinned = Data.TogglePin(linkHero, 211001)
assert(pinned == true)
assert(Data.IsItemPinned(linkHero, 211001) == true, "Heroic Blade should be pinned")
assert(Data.IsItemPinned(linkVet, 211001) == false, "Veteran Blade with different bonuses should NOT match Heroic pin")

-- Test hidePinnedInCategories option
ns.db.hidePinnedInCategories = true
local scan = Data.ScanBags()
assert(#scan.pinnedItems == 1, "Pinned Items section should have 1 item")
local heroInBase = false
for _, d in ipairs(scan.byCategory[scan.allItems[1].categoryIndex] or {}) do
    if d.itemLink == linkHero then heroInBase = true end
end
assert(not heroInBase, "Pinned item should be hidden from base category when hidePinnedInCategories=true")

-- Test Pin Selection Mode & Junk Mark Mode activation/exit
assert(Select.IsActive() == false)
Select.EnterPinSelectMode()
assert(Select.GetMode() == "pin")
Select.EnterPinSelectMode() -- clicking again toggles off cleanly
assert(Select.IsActive() == false)

-- Pin Selection Mode: a left click on the slot under the cursor toggles its pin
ns.BagWindow.Show()
local pinnedBefore = #Data.ScanBags().pinnedItems
c.env.GetCursorPosition = function() return 110, 590 end
Select.EnterPinSelectMode()
local overlay
for _, f in ipairs(c.frames) do
    if f._name == "MonraBagSelectOverlay" then overlay = f end
end
assert(overlay, "pin mode should create the select overlay")
-- The fake client creates child frames hidden (WoW shows them), so show the slot chain by hand.
for _, f in ipairs(c.frames) do
    if f._name and f._name:find("MonraBagItemBtn") and f._shown then
        local p = f._parent
        while p do p._shown = true; p = p._parent end
    end
end
overlay._scripts.OnClick(overlay, "LeftButton")
assert(#Data.ScanBags().pinnedItems ~= pinnedBefore, "left click on a slot in pin mode should toggle its pin")
Select.ExitMode()
c.env.GetCursorPosition = function() return 500, 500 end

Select.EnterJunkMarkMode()
assert(Select.GetMode() == "junk")
Select.ExitMode()
assert(Select.IsActive() == false)

-- Cursor drop onto Pinned category
local cats = ns.CategoryManager:GetCategories()
local pinnedCatIdx
for i, cat in ipairs(cats) do
    if cat.isPinned then pinnedCatIdx = i; break end
end
assert(pinnedCatIdx ~= nil)
c.cursor = { infoType = "item", itemID = 6948, itemLink = c.env.C_Container.GetContainerItemLink(0, 3) }
local handled = Select.HandleCursorDropOnCategory(pinnedCatIdx)
assert(handled == true)
assert(c.cursor == nil, "Cursor should clear after drop")
assert(Data.IsItemPinned(c.env.C_Container.GetContainerItemLink(0, 3), 6948) == true)

-- A live slot unpins with the middle button and with the cross of a pinned tile. The game's click handler
-- treats any button but the left one as "use", so the middle button must never be a click of the slot.
Select.ExitMode()
Data.ClearAllPins()
ns.BagWindow.Refresh()
-- The button showing a slot now: released ones keep their ids but their wrapper is hidden.
local function LiveTile()
    for _, f in ipairs(c.frames) do
        if f._name and f._name:find("^MonraBagItemBtn%d") and f:GetID() == 3 and f:GetParent():GetID() == 0
            and f:GetParent():IsShown() then return f end
    end
end
local tile = LiveTile()
assert(tile, "the slot of the Hearthstone has a button")
for _, button in ipairs(tile._clicks) do assert(not button:find("Middle"), "the middle button is no click of a slot") end
tile.IsMouseOver = function() return true end
local used = 0
c.env.C_Container.UseContainerItem = function() used = used + 1 end
tile:GetScript("OnMouseUp")(tile, "MiddleButton")
assert(Data.IsItemPinned(nil, 6948), "the middle button pins")
-- the item moved to the pinned strip: another button shows it now
tile = LiveTile()
tile:GetScript("OnEnter")(tile)
local cross
for _, child in ipairs({ tile:GetParent():GetChildren() }) do
    if child ~= tile and child:GetScript("OnClick") then cross = child end
end
assert(cross and cross:IsShown(), "a pinned item under the mouse shows the cross")
cross:GetScript("OnClick")(cross, "LeftButton")
assert(not Data.IsItemPinned(nil, 6948) and not cross:IsShown(), "the cross unpins and goes away")
assert(used == 0, "nothing was used")
