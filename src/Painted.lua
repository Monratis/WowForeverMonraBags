local _, ns = ...

-- The painted pieces of the Canvas look: a torn canvas behind a window, rounded outlines, brush strokes. Each is
-- shown only while that theme is on, and gives the plain look back when it is not. The art shared with Monra UI is
-- read from its folder (a dependency of this addon).
local Theme = ns.Theme
local Painted = {}
ns.Painted = Painted

local SHARED = "Interface\\AddOns\\MonraUI\\media\\"
local OWN = "Interface\\AddOns\\MonraUIBags\\media\\"
Painted.SHARED, Painted.OWN = SHARED, OWN
Painted.CREAM = { 1, 0.93, 0.73 }
Painted.GOLD = { 0.91, 0.76, 0.38 }
Painted.TINT = { 0.90, 0.65, 0.24 }
Painted.INK = { 0.043, 0.043, 0.055 }
-- How far the torn canvas reaches past the window on each side.
Painted.BLEED = 8

-- The painted layout is decided when the first window is built (Data.Metrics) and holds until a reload, so a
-- window never shows half of each look.
function Painted.On()
    return ns.Data ~= nil and ns.Data.PAINTED == true
end

local function Slice(parent, file, layer, sub)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(SHARED .. file)
    if t.SetTextureSliceMargins then t:SetTextureSliceMargins(6, 6, 6, 6) end
    return t
end

-- A rounded dark box with a thin warm rim, filling the frame. Returns the fill and the rim.
function Painted.Rounded(frame, layer, sub)
    local fill = Slice(frame, "box4.tga", layer or "BACKGROUND", sub or -5)
    fill:SetAllPoints(frame)
    fill:SetVertexColor(0.035, 0.030, 0.027, 0.75)
    local rim = Slice(frame, "box4line.tga", "BORDER", 0)
    rim:SetAllPoints(frame)
    rim:SetVertexColor(1, 0.93, 0.78, 0.30)
    return fill, rim
end

-- Only the rim, for a frame that brings its own plate (item slots).
function Painted.Rim(frame, sub)
    local rim = Slice(frame, "box4line.tga", "OVERLAY", sub or 6)
    rim:SetAllPoints(frame)
    return rim
end

-- Turns a square 1px border (ns.CreateInsetBorder) into a rounded one; its colours keep working.
function Painted.RimBorder(frame)
    if not frame or not frame._brdT or frame._rim then return end
    local r, g, b, a = frame._brdR_, frame._brdG_, frame._brdB_, frame._brdA_
    frame._brdT:Hide()
    frame._brdB:Hide()
    frame._brdL:Hide()
    frame._brdR:Hide()
    local rim = Painted.Rim(frame)
    rim:SetVertexColor(r or 1, g or 1, b or 1, a or 1)
    frame._rim = rim
end

-- A header button as a small rounded box; the accent rim on hover and while active stays the button's own.
function Painted.Button(btn)
    Painted.Rounded(btn)
    btn._bg:SetAlpha(0)
    Painted.RimBorder(btn._border)
end

function Painted.Stroke(parent, file, layer, sub, r, g, b, a)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub)
    t:SetTexture(file)
    t:SetVertexColor(r, g, b, a)
    return t
end

-- A thin gold line that runs out to the right.
function Painted.Rule(parent, alpha)
    local t = parent:CreateTexture(nil, "BORDER")
    t:SetHeight(1)
    t:SetTexture("Interface\\Buttons\\WHITE8X8")
    if t.SetGradient and CreateColor then
        t:SetGradient("HORIZONTAL", CreateColor(0.91, 0.76, 0.38, alpha or 0.7), CreateColor(0.91, 0.76, 0.38, 0))
    end
    return t
end

-- The torn canvas in place of a window's flat background, seam and shadow. Called again on every restyle.
function Painted.Window(frame)
    local on = Painted.On()
    local torn = frame._torn
    if on and not torn then
        torn = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
        torn:SetTexture(SHARED .. "canvas.tga")
        torn:SetPoint("TOPLEFT", -Painted.BLEED, Painted.BLEED)
        torn:SetPoint("BOTTOMRIGHT", Painted.BLEED, -Painted.BLEED)
        frame._torn = torn
    end
    if torn then torn:SetShown(on) end
    return on
end
