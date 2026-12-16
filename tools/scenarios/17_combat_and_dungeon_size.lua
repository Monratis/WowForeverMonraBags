local Wow = require("wow")

-- Scenario 17: Combat lockdown (dungeons) & bag window sizing invariants.
local ITEMS = {
    [6948]  = { itemID = 6948,  name = "Hearthstone",          quality = 1, classID = 15, subClassID = 0 },
    [13446] = { itemID = 13446, name = "Major Healing Potion", quality = 1, classID = 0,  subClassID = 1 },
    [8079]  = { itemID = 8079,  name = "Conjured Crystal Water", quality = 1, classID = 0, subClassID = 5 },
    [2589]  = { itemID = 2589,  name = "Linen Cloth",          quality = 1, classID = 7,  subClassID = 5 },
    [22446] = { itemID = 22446, name = "Dungeon Quest Item",   quality = 1, classID = 12, subClassID = 0 },
}

-- Secure item buttons that show an item, read-only preview tiles and category headers.
-- A secure button is shown through its wrapper frame, which the window shows and hides.
local function VisibleButtons(c, ns)
    local secureBtns, previewBtns, headers = {}, {}, {}
    for _, f in ipairs(c.frames) do
        if f._name and f._name:find("MonraBagItemBtn", 1, true) then
            local m = ns.Slots.Meta(f)
            if m.wrapper and m.wrapper._shown and m.data then
                secureBtns[#secureBtns + 1] = f
            end
        elseif f._shown then
            if f._kind == "Button" and f._icon and not f._name and ns.Slots.Meta(f).data then
                previewBtns[#previewBtns + 1] = f
            elseif f._chevron and f._label then
                headers[#headers + 1] = f
            end
        end
    end
    return secureBtns, previewBtns, headers
end

local c = Wow.new({
    class = "MAGE",
    inInstance = true,
    instanceType = "party",
    items = ITEMS,
})
c.load(".")
local ns = c.ns
-- This scenario measures the window starting from the expanded sidebar (the default is collapsed).
ns.db.sidebarCollapsed = false

c.setItem(0, 1, 6948)
c.setItem(0, 2, 13446, { stackCount = 5 })
c.setItem(0, 3, 2589, { stackCount = 10 })

local bf = ns.BagWindow.GetFrame()

-- 1. Opening bags while already in combat shows the normal category layout on ready buttons,
-- never preview tiles: the buttons were made before the fight.
c.inCombat = true
ns.BagWindow.Show()
assert(bf:IsShown(), "BagWindow must open in combat")
local sec1, prev1, hdr1 = VisibleButtons(c, ns)
assert(#prev1 == 0, "Combat must use ready secure buttons, not preview tiles, got " .. #prev1)
assert(#sec1 == 3, "Combat layout must show the 3 items, got " .. #sec1)
assert(#hdr1 > 0, "Combat keeps the category sections")

-- Looting a new quest item in combat adds it without changing the window height or making a secure button.
assert(bf:GetHeight() == 520, "Default BagWindow height must be 520, got " .. bf:GetHeight())
local function SecureCount()
    local n = 0
    for _, f in ipairs(c.frames) do
        if f._name and f._name:find("MonraBagItemBtn", 1, true) then n = n + 1 end
    end
    return n
end
local createdBefore = SecureCount()
c.setItem(0, 4, 22446)
c.fire("BAG_UPDATE_DELAYED")
local sec2d = VisibleButtons(c, ns)
assert(#sec2d == 4, "Combat layout must include the newly looted item, got " .. #sec2d)
assert(SecureCount() == createdBefore, "Combat must never create a secure button")
assert(bf:GetHeight() == 520, "Looting items must not auto-stretch window height, got " .. bf:GetHeight())

-- Closing and reopening in combat keeps the layout.
ns.BagWindow.Hide()
c.setItem(0, 5, 8079, { stackCount = 20 })
ns.BagWindow.Show()
local sec3d, prev3d = VisibleButtons(c, ns)
assert(#sec3d == 5 and #prev3d == 0, "Reopening in combat must show all 5 items")

-- Leaving combat keeps the same layout.
c.inCombat = false
c.fire("PLAYER_REGEN_ENABLED")
local sec2, prev4 = VisibleButtons(c, ns)
assert(#sec2 == 5, "After combat the grid must show 5 secure buttons, got " .. #sec2)
assert(#prev4 == 0, "No preview buttons after combat, got " .. #prev4)

-- A few small sections: the window narrows to its 8-column floor instead of the full 12-column grid.
local expectedExpandedW = ns.Data.SIDEBAR_W_EXPANDED + (8 * ns.Data.SLOT_SIZE + 7 * ns.Data.SLOT_SPACING) + 24
assert(bf:GetWidth() == expectedExpandedW, "BagWindow width mismatch after combat: " .. bf:GetWidth())

-- 2. Entering combat with buttons already active: close + reopen + sidebar toggle + consumed item.
c.inCombat = true
ns.BagWindow.Hide()
ns.BagWindow.Show()
local sec3 = VisibleButtons(c, ns)
assert(#sec3 == 5, "The layout must stay intact when closed and reopened in combat")

-- Collapsing sidebar in combat must resize BagWindow width cleanly.
ns.db.sidebarCollapsed = true
ns.BagWindow.Refresh()
local expectedCollapsedW = ns.Data.SIDEBAR_W_COLLAPSED + (8 * ns.Data.SLOT_SIZE + 7 * ns.Data.SLOT_SPACING) + 24
assert(bf:GetWidth() == expectedCollapsedW,
    "Collapsing sidebar in combat must update BagWindow width to " .. expectedCollapsedW .. ", got " .. bf:GetWidth())

-- Consuming a potion in combat takes its tile out of the layout.
c.setItem(0, 2, nil)
c.fire("BAG_UPDATE_DELAYED")
local secUsed, prevUsed = VisibleButtons(c, ns)
assert(#secUsed == 4 and #prevUsed == 0, "A consumed item must leave the combat layout, got " .. #secUsed)

-- Closing in combat and then leaving combat releases the buttons cleanly.
ns.BagWindow.Hide()
c.inCombat = false
c.fire("PLAYER_REGEN_ENABLED")
local secAfter = VisibleButtons(c, ns)
assert(#secAfter == 0, "Hidden BagWindow must release its buttons on PLAYER_REGEN_ENABLED")

-- 3. Default size (520) and user-chosen size (via resize grip or bagHeight) persist across views/categories.
ns.db.sidebarCollapsed = false
c.setItem(0, 2, 13446, { stackCount = 5 })
ns.BagWindow.Show()
assert(bf:GetHeight() == 520, "Window height must stay at default 520")

local sb
for _, f in ipairs(c.frames) do
    if f._rows and f._activeView then sb = f; break end
end
assert(sb, "Sidebar must exist")
sb:SetActiveView(ns.Data.VIEW_ALL)
sb._selectedCat = 1
ns.BagWindow.Refresh()
assert(bf:GetHeight() == 520, "Filtering a category must keep configured height")
sb:SetActiveView(ns.Data.VIEW_ONEBAG)
ns.BagWindow.Refresh()
assert(bf:GetHeight() == 520, "OneBag must keep configured height")

-- OneBag fills every column with bag slots; the fitted width is checked in All Items.
sb:SetActiveView(ns.Data.VIEW_ALL)
sb._selectedCat = nil
ns.BagWindow.Refresh()
assert(bf:GetWidth() > expectedExpandedW, "The fitted width only grows while the window stays open")
ns.BagWindow.Hide()
ns.BagWindow.Show()
assert(bf:GetWidth() == expectedExpandedW, "All Items with few items must fit 8 columns, got " .. bf:GetWidth())

-- The grip snaps to whole columns while dragging and saves both bagColumns and bagHeight.
local grip
for _, f in ipairs(c.frames) do
    if f._scripts and f._scripts.OnMouseDown and f._scripts.OnMouseUp and f._w == 16 and f._h == 16 then
        grip = f
        break
    end
end
assert(grip, "Footer resize grip must exist")
local pitch = ns.Data.SLOT_SIZE + 4
c.cursorX, c.cursorY, c.mouseDown = 500, 500, true
grip._scripts.OnMouseDown(grip, "LeftButton")
assert(bf._resizing == true, "Grip drag must mark the window as resizing")
c.cursorX, c.cursorY = 500 - pitch - 5, 500 - 60
-- Gaining or losing a column only moves the tiles; repainting them made the drag stutter.
local repaints, IsItemUnusable = 0, ns.Data.IsItemUnusable
ns.Data.IsItemUnusable = function(...)
    repaints = repaints + 1
    return IsItemUnusable(...)
end
grip._scripts.OnUpdate(grip)
ns.Data.IsItemUnusable = IsItemUnusable
assert(repaints == 0, "A column change during a grip drag must not repaint tiles, got " .. repaints)
assert(#VisibleButtons(c, ns) > 0, "The tiles must stay on screen during a grip drag")
-- The drag starts from the 8 columns on screen, not the 12 saved ones.
assert(ns.db.bagColumns == 7, "Dragging one column left must give 7 columns, got " .. tostring(ns.db.bagColumns))
assert(bf:GetWidth() == expectedExpandedW - pitch - 5, "The edge must follow the cursor smoothly, got " .. bf:GetWidth())
c.cursorX = 500 + 40 * pitch
grip._scripts.OnUpdate(grip)
assert(ns.db.bagColumns == 18, "Columns must stop at 18, got " .. tostring(ns.db.bagColumns))
c.cursorX = 500
grip._scripts.OnUpdate(grip)
c.mouseDown = false
grip._scripts.OnMouseUp(grip)
assert(bf._resizing == nil, "Releasing the grip must end the resize")
assert(ns.db.bagColumns == 8, "Back at the start the grid must be the 8 visible columns, got " .. tostring(ns.db.bagColumns))
assert(ns.db.bagHeight == 580, "User-resized bagHeight must be saved, got " .. tostring(ns.db.bagHeight))
assert(bf:GetHeight() == 580, "BagWindow must keep user-chosen height 580, got " .. bf:GetHeight())
assert(bf:GetWidth() == expectedExpandedW, "After release the window snaps to whole columns, got " .. bf:GetWidth())

-- An oversized saved column count (the old grip allowed 20) is clamped to the slider's 18.
ns.db.bagColumns = 20
for slot = 1, 16 do c.setItem(1, slot, 2589, { stackCount = slot }) end
ns.BagWindow.Hide()
ns.BagWindow.Show()
assert(bf:GetWidth() <= ns.Data.SIDEBAR_W_EXPANDED + (18 * pitch - 4) + 24, "Saved 20 columns must clamp to 18")
for slot = 1, 16 do c.setItem(1, slot, nil) end
ns.db.bagColumns = 12
ns.BagWindow.Refresh()

-- /mbs reset restores default columns and height.
c.slash("reset")
ns.BagWindow.Hide()
ns.BagWindow.Show()
assert(ns.db.bagHeight == 520 and bf:GetHeight() == 520, "Reset must restore default bagHeight 520")
assert(ns.db.bagColumns == 12 and bf:GetWidth() == expectedExpandedW, "Reset must restore default bagColumns 12")

-- 4. Interrupted resize must clear _resizing on Hide so Refresh resizes normally again.
c.mouseDown = true
grip._scripts.OnMouseDown(grip, "LeftButton")
ns.BagWindow.Hide()
assert(bf._resizing == nil, "OnHide must clear _resizing")
c.mouseDown = false
ns.BagWindow.Show()
assert(bf:GetWidth() == expectedExpandedW, "Window must resize normally after interrupted resize")
