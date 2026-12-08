local _, ns = ...

local Data = ns.Data

-- Wheel scrolling for the item grids that never shows a cut row. The layout records "stops":
-- the content offsets where a section caption or a slot row starts. The view always starts on
-- a stop, and the scroll frame (which clips its children) ends at the last stop that still fits,
-- so a row that would only half fit is hidden and a small empty gap is left above the footer.
-- The caller anchors `viewport` where the grid may draw; the scroll frame hangs from its top.
local ScrollSnap = {}
ns.ScrollSnap = ScrollSnap

-- Offsets closer than this are the same stop (slot sizes and spacing may be fractional).
local EPS = 0.5

local Snap = {}
Snap.__index = Snap

-- The scroll frame and its child may hold secure item buttons. The game may count them as
-- protected in combat, and resizing them then would be blocked, so they keep their size until
-- the next layout. Scrolling itself stays allowed.
local function CanResize(frame)
    if not (InCombatLockdown and InCombatLockdown()) then return true end
    return not (frame.IsProtected and frame:IsProtected())
end

-- Height of the grid area of a window with the shared header and footer, below an optional
-- fixed strip, for the time before the game has measured the viewport.
function ScrollSnap.GridViewHeight(winH, stripH)
    return winH - Data.TITLE_ROW_H - Data.GridTopInset() - (stripH or 0) - Data.FOOTER_H - 8
end

function ScrollSnap.Create(parent, contentW)
    local viewport = CreateFrame("Frame", nil, parent)
    local scroll = CreateFrame("ScrollFrame", nil, parent)
    scroll:SetPoint("TOPLEFT", viewport, "TOPLEFT", 0, 0)
    scroll:SetPoint("TOPRIGHT", viewport, "TOPRIGHT", 0, 0)
    scroll:SetHeight(1)
    scroll:EnableMouseWheel(true)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(contentW, 1)
    scroll:SetScrollChild(content)

    local snap = setmetatable({
        viewport = viewport,
        scroll = scroll,
        content = content,
        stops = { 0 },
        contentH = 0,
    }, Snap)
    scroll:SetScript("OnMouseWheel", function(_, delta) snap:Wheel(delta) end)
    -- Once the game has laid the viewport out its own height is the truth; a window resize
    -- (grip drag, height setting) then also changes how many rows fit.
    viewport:SetScript("OnSizeChanged", function()
        snap.measured = true
        snap:Apply()
    end)
    return snap
end

-- Starts a new layout: only the top of the content is a stop.
function Snap:Begin()
    local stops = self.stops
    for i = #stops, 1, -1 do stops[i] = nil end
    stops[1] = 0
end

-- `y` is the layout offset from the content's top edge (0 or negative), as given to SetPoint.
function Snap:Mark(y)
    self.stops[#self.stops + 1] = -y
end

function Snap:MarkRows(y, rows, rowStep)
    for r = 0, rows - 1 do
        self:Mark(y - r * rowStep)
    end
end

-- Ends the layout: the content end is the last stop, then the view is clamped and clipped.
function Snap:Finish(contentH, fallbackH)
    self.contentH = math.max(0, contentH or 0)
    self.fallbackH = fallbackH
    local stops = self.stops
    stops[#stops + 1] = self.contentH
    table.sort(stops)
    local kept = 0
    for i = 1, #stops do
        local s = stops[i]
        if s <= self.contentH + EPS and (kept == 0 or s > stops[kept] + EPS) then
            kept = kept + 1
            stops[kept] = s
        end
    end
    for i = #stops, kept + 1, -1 do stops[i] = nil end
    self:Apply()
end

-- The window's own estimate is used until the viewport has been measured.
function Snap:ViewHeight()
    if self.measured then
        local h = self.viewport:GetHeight()
        if type(h) == "number" and h > 1 then return h end
    end
    return self.fallbackH
end

-- The last stop at or before content offset `v`.
function Snap:StopAtOrBefore(v)
    local best = 0
    for _, s in ipairs(self.stops) do
        if s > v + EPS then break end
        best = s
    end
    return best
end

-- The first stop from which the rest of the content fits in the view.
function Snap:MaxScroll(viewH)
    local need = self.contentH - viewH
    if need <= EPS then return 0 end
    for _, s in ipairs(self.stops) do
        if s >= need - EPS then return s end
    end
    return self.contentH
end

-- Scrolls to `target` (default: where the view is now), snapped to a stop and kept in range,
-- and clips the bottom edge to the last row that fits whole.
function Snap:Apply(target)
    local viewH = self:ViewHeight()
    if not viewH or viewH <= 1 then return end
    local top = self:StopAtOrBefore(target or self.scroll:GetVerticalScroll())
    top = math.min(top, self:MaxScroll(viewH))
    local h = self:StopAtOrBefore(top + viewH) - top
    -- A single row taller than the whole view: better cut than not shown at all.
    if h < 1 then h = viewH end
    if CanResize(self.content) then
        self.content:SetHeight(math.max(1, self.contentH, top + h))
    end
    if CanResize(self.scroll) then
        self.scroll:SetHeight(h)
    end
    self.scroll:SetVerticalScroll(top)
end

-- One wheel notch moves the view by exactly one stop.
function Snap:Wheel(delta)
    local cur = self:StopAtOrBefore(self.scroll:GetVerticalScroll())
    local target = cur
    if delta < 0 then
        for _, s in ipairs(self.stops) do
            if s > cur + EPS then
                target = s
                break
            end
        end
    else
        target = 0
        for _, s in ipairs(self.stops) do
            if s >= cur - EPS then break end
            target = s
        end
    end
    self:Apply(target)
end
