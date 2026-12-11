local Wow = require("wow")

-- Scenario 23: the item grids scroll by whole rows. The view starts on a section caption or a
-- slot row, and the bottom edge is clipped above the first row that would not fit whole.
local ITEMS = {
    [70001] = { itemID = 70001, name = "Linen Cloth", quality = 1, classID = 7, subClassID = 5 },
    [70002] = { itemID = 70002, name = "Healing Potion", quality = 1, classID = 0, subClassID = 1 },
    [70003] = { itemID = 70003, name = "Iron Sword", quality = 2, ilvl = 20, classID = 2, subClassID = 7,
        equipLoc = "INVTYPE_WEAPON" },
    [70004] = { itemID = 70004, name = "Cloth Robe", quality = 2, ilvl = 20, classID = 4, subClassID = 1,
        equipLoc = "INVTYPE_CHEST" },
}

local c = Wow.new({
    items = ITEMS,
    bankTabCount = 3,
    bagCap = { [0] = 36, [1] = 36, [2] = 36, [3] = 0, [4] = 0, [5] = 0 },
})
c.load(".")
local ns = c.ns
local ScrollSnap = ns.ScrollSnap

local function Near(a, b) return math.abs(a - b) < 0.01 end

-------------------------------------------------------------------------------
-- 1. The helper on its own: stops, wheel steps, the last stop, bottom clip, combat.
-------------------------------------------------------------------------------
local snap = ScrollSnap.Create(c.env.UIParent, 100)
local sc = snap.scroll
-- Caption at 0, three 40 px rows from 16, caption at 140, five rows from 156; content 360 high.
snap:Begin()
snap:Mark(0)
snap:MarkRows(-16, 3, 40)
snap:Mark(-140)
snap:MarkRows(-156, 5, 40)
snap:Finish(360, 150)
assert(sc:GetVerticalScroll() == 0, "Starts at the top")
assert(Near(sc:GetHeight(), 140), "Bottom clipped to the second caption, got " .. tostring(sc:GetHeight()))

local wheel = sc:GetScript("OnMouseWheel")
wheel(sc, -1)
assert(sc:GetVerticalScroll() == 16, "One notch down moves to the first row")
assert(Near(sc:GetHeight(), 140), "Rows 16..156 fit, the row at 156 would be cut")
wheel(sc, -1)
assert(sc:GetVerticalScroll() == 56, "Next notch moves one row")
for _ = 1, 20 do wheel(sc, -1) end
-- 360 - 150 = 210 must be scrolled; the first stop past it is the row at 236.
assert(sc:GetVerticalScroll() == 236, "The last position is a stop, got " .. tostring(sc:GetVerticalScroll()))
assert(Near(sc:GetHeight(), 124), "At the end the view ends with the content")
wheel(sc, 1)
assert(sc:GetVerticalScroll() == 196, "One notch up moves back one row")

-- An off-stop position (older layout) snaps back to the row above it.
sc:SetVerticalScroll(100)
snap:Apply()
assert(sc:GetVerticalScroll() == 96, "Off-stop positions snap to the stop above")

-- Collapsing content below the view: the position is clamped to the new last stop.
sc:SetVerticalScroll(236)
snap:Begin()
snap:Mark(0)
snap:MarkRows(-16, 3, 40)
snap:Mark(-140)
snap:Finish(156, 150)
assert(sc:GetVerticalScroll() == 16, "Clamp after collapse lands on a stop, got " .. tostring(sc:GetVerticalScroll()))
assert(Near(sc:GetHeight(), 140), "Content end is the bottom stop")

-- Content that fits: no scrolling at all.
for _ = 1, 5 do wheel(sc, -1) end
snap:Begin()
snap:MarkRows(0, 2, 40)
snap:Finish(80, 150)
wheel(sc, -1)
assert(sc:GetVerticalScroll() == 0, "Nothing to scroll when the content fits")
assert(Near(sc:GetHeight(), 80), "View as high as the content")

-- In combat a scroll frame the game protects keeps its size; scrolling still works.
snap:Begin()
snap:Mark(0)
snap:MarkRows(-16, 3, 40)
snap:Mark(-140)
snap:MarkRows(-156, 5, 40)
snap:Finish(360, 150)
c.inCombat = true
sc.IsProtected = function() return true end
local hBefore = sc:GetHeight()
wheel(sc, -1)
wheel(sc, -1)
assert(sc:GetVerticalScroll() == 56, "Wheel works in combat")
assert(sc:GetHeight() == hBefore, "A protected scroll frame is not resized in combat")
c.inCombat = false
sc.IsProtected = nil

-------------------------------------------------------------------------------
-- 2. Real windows: no shown caption or tile may straddle the top or bottom edge.
-------------------------------------------------------------------------------
local function ScrollOf(win)
    for _, f in ipairs(c.frames) do
        if f._kind == "ScrollFrame" and f:GetParent() == win then return f end
    end
end

-- Content offsets of everything shown in the grid: [top, bottom] pairs.
local function GridRects(content)
    local rects = {}
    for _, f in ipairs(c.frames) do
        local p = f._points[1]
        if f:IsShown() and p and p[1] == "TOPLEFT" and type(p[5]) == "number" and f._h
            and (p[2] == content or (type(p[2]) == "table" and p[2]._allpoints == content)) then
            rects[#rects + 1] = { -p[5], -p[5] + f._h }
        end
    end
    return rects
end

local function CheckEdges(scroll, label)
    local s, h = scroll:GetVerticalScroll(), scroll:GetHeight()
    local rects = GridRects(scroll._scrollChild)
    assert(#rects > 0, label .. ": grid must show something")
    local onStop = (s == 0)
    for _, r in ipairs(rects) do
        if Near(r[1], s) then onStop = true end
        assert(not (r[1] < s - 0.5 and r[2] > s + 0.5),
            string.format("%s: a row is cut at the top (s=%s row %s..%s)", label, s, r[1], r[2]))
        assert(not (r[1] < s + h - 0.5 and r[2] > s + h + 0.5),
            string.format("%s: a row is cut at the bottom (s=%s h=%s row %s..%s)", label, s, h, r[1], r[2]))
    end
    assert(onStop, label .. ": the view must start on a caption or row, s=" .. tostring(s))
end

-- Scrolls down to the end and back, checking every step. Returns the number of steps down.
local function SweepWheel(scroll, label)
    local w = scroll:GetScript("OnMouseWheel")
    for _ = 1, 200 do w(scroll, 1) end
    CheckEdges(scroll, label .. " top")
    local steps, last = 0, scroll:GetVerticalScroll()
    while steps < 200 do
        w(scroll, -1)
        local now = scroll:GetVerticalScroll()
        if now == last then break end
        assert(now > last, label .. ": wheel down must move down")
        steps, last = steps + 1, now
        CheckEdges(scroll, label .. " down " .. steps)
    end
    for i = 1, steps do
        w(scroll, 1)
        CheckEdges(scroll, label .. " up " .. i)
    end
    assert(scroll:GetVerticalScroll() == 0, label .. ": wheel up returns to the top")
    return steps
end

for slot = 1, 30 do c.setItem(0, slot, 70001, { stackCount = slot }) end
for slot = 1, 26 do c.setItem(1, slot, 70002, { stackCount = slot }) end
for slot = 1, 14 do c.setItem(2, slot, 70003) end
for slot = 15, 33 do c.setItem(2, slot, 70004) end
c.fire("BAG_UPDATE_DELAYED")

ns.db.autoSize = false
ns.db.bagHeight = 360
ns.BagWindow.Show()
local bf = ns.BagWindow.GetFrame()
local bagScroll = ScrollOf(bf)
assert(bagScroll, "Bag window must have a scroll frame")
assert(SweepWheel(bagScroll, "bag all items") > 3, "A short bag window must scroll several rows")

-- Collapse a section while scrolled to the end: the clamp lands on a stop again.
for _ = 1, 50 do bagScroll:GetScript("OnMouseWheel")(bagScroll, -1) end
local before = bagScroll:GetVerticalScroll()
for _, f in ipairs(c.frames) do
    if f:IsShown() and f._chevron and f._label and f:GetParent() == bagScroll._scrollChild
        and f._label:GetText():find("(", 1, true) then
        f:GetScript("OnClick")(f, "LeftButton")
        break
    end
end
assert(bagScroll:GetVerticalScroll() < before, "Collapsing a section pulls the view up")
CheckEdges(bagScroll, "bag after collapse")

-- Other window heights and views.
for _, h in ipairs({ 300, 430, 610 }) do
    ns.db.bagHeight = h
    ns.BagWindow.Refresh()
    SweepWheel(bagScroll, "bag height " .. h)
end
ns.db.bagHeight = 360
for _, f in ipairs(c.frames) do
    if f.SetActiveView and f:GetParent() == bf then f:SetActiveView(ns.Data.VIEW_MULTIBAG) end
end
ns.BagWindow.Refresh()
SweepWheel(bagScroll, "bag multibag")
ns.BagWindow.Hide()

-- Bank window (tabs view) and the offline bank snapshot.
for slot = 1, 28 do c.setItem(101, slot, 70001, { stackCount = slot }) end
for slot = 1, 20 do c.setItem(102, slot, 70003) end
ns.db.bankHeight = 300
c.atBank = true
c.fire("BANKFRAME_OPENED")
local bankFrame
for _, f in ipairs(c.frames) do
    if f._kind == "ScrollFrame" and f:GetParent() ~= bf and f:GetParent() ~= c.env.UIParent
        and f:GetParent() and f:GetParent():IsShown() then
        bankFrame = f
    end
end
assert(bankFrame, "Bank window must have a scroll frame")
assert(SweepWheel(bankFrame, "bank") > 0, "A short bank window must scroll")
c.atBank = false
c.fire("BANKFRAME_CLOSED")

-- One section per bank tab with every slot shown, so the snapshot is taller than its window.
ns.db.bankGroupByCategory = false
c.slash("bank")
assert(ns.OfflineView.IsShown(), "Bank snapshot opens")
local offScroll
for _, f in ipairs(c.frames) do
    if f._kind == "ScrollFrame" and f:GetParent() and f:GetParent():IsShown() and f ~= bagScroll then
        offScroll = f
    end
end
assert(offScroll, "Bank snapshot must have a scroll frame")
assert(SweepWheel(offScroll, "offline") > 0, "A short snapshot window must scroll")

print("23 ok")
