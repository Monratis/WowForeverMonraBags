-- The game's own windows in Monra UI's look. Only the art changes: the frames, their buttons and what they do stay
-- the game's, so combat, the controller and other addons work as without us. Nothing is moved or replaced, no script
-- is set on the game's frames and no field is written on them.
local F = MonraUI
local UI = F.UI
local STYLE = UI.STYLE
local Skin = {}
local unpack = unpack or table.unpack
UI.Skin = Skin

local done = setmetatable({}, { __mode = "k" }) -- frame, region or art -> true / owner frame
local plates = setmetatable({}, { __mode = "k" }) -- frame -> its plate object
local EVERY = 0.2 -- the game fills its windows as they are used: look again this often while one is open

-- Four surfaces, lit from above: the window (stone and a drop shadow), the sunken well, the card and the control.
-- The colours a caller hands to plate() say which: the window's ground, the field, the panel with a trim line.
local WHITE = UI.WHITE

local ours = setmetatable({}, { __mode = "k" }) -- what we drew: never swept away with the game's art
Skin.Ours = ours
local function mine(...)
    for i = 1, select("#", ...) do
        local obj = select(i, ...)
        if obj ~= nil then ours[obj] = true end
    end
end

-- light (v 1) or shadow (v 0) over a surface: no theme colour, so nothing to repaint
local function shade(frame, sub, v, low, high, orient)
    local t = frame:CreateTexture(nil, "BACKGROUND", nil, sub)
    mine(t)
    t:SetTexture(WHITE)
    t:SetGradient(orient or "VERTICAL", CreateColor(v, v, v, low), CreateColor(v, v, v, high))
    return t
end

-- everything of one plate is shown, hidden and faded together
-- The painted look (our own brush textures): strokes over a window in the character's side colour, section names on a
-- stroke, list rows on a bar fading to the right.
local MEDIA = "Interface\\AddOns\\MonraUI\\media\\"
-- the side's colour and crest: for the character page only
local SIDES = {
    Alliance = { crest = "Interface\\Timer\\Alliance-Logo", r = 0.10, g = 0.24, b = 0.52 },
    Horde = { crest = "Interface\\Timer\\Horde-Logo", r = 0.50, g = 0.07, b = 0.06 },
}
function Skin.Side()
    return SIDES[UnitFactionGroup("player") or ""]
end

function Skin.Paint(frame, sub, r, g, b, alpha, region)
    local t = frame:CreateTexture(nil, "BACKGROUND", nil, sub)
    mine(t)
    t:SetTexture(MEDIA .. "paint.tga")
    t:SetPoint("TOPLEFT", region or frame, 1, -1)
    t:SetPoint("BOTTOMRIGHT", region or frame, -1, 1)
    t:SetVertexColor(r, g, b, alpha)
    return t
end

-- the side's colour, lightened so the strokes show on a dark ground
function Skin.PaintSide(frame, sub, alpha, region)
    local side = Skin.Side()
    if side then
        return Skin.Paint(frame, sub, side.r * 1.6 + 0.12, side.g * 1.6 + 0.10, side.b * 1.6 + 0.08, alpha, region)
    end
    return Skin.Paint(frame, sub, 0.6, 0.55, 0.45, alpha, region)
end

local headings = setmetatable({}, { __mode = "k" })
local GOLD = { 0.89, 0.75, 0.47 }
-- The kit's section heading on a game window: a dry brush stroke under the words and a thin gold line that runs out.
-- text: the font string that carries the name (the stroke follows it), or nil for the whole frame
function Skin.Heading(frame, text)
    if not (frame and frame.CreateTexture) then return end
    local key = text or frame
    local h = headings[key]
    if not h then
        local stroke = frame:CreateTexture(nil, "BACKGROUND", nil, -4)
        stroke:SetTexture(MEDIA .. "brush.tga")
        stroke:SetVertexColor(0.78, 0.58, 0.28, 0.6)
        stroke:SetHeight(24)
        local line = frame:CreateTexture(nil, "BACKGROUND", nil, -3)
        line:SetTexture(UI.WHITE)
        line:SetHeight(1)
        line:SetGradient("HORIZONTAL", CreateColor(GOLD[1], GOLD[2], GOLD[3], 0.85),
            CreateColor(GOLD[1], GOLD[2], GOLD[3], 0))
        mine(stroke, line)
        h = { stroke, line }
        headings[key] = h
        if not text then
            stroke:SetPoint("LEFT", 2, 0)
            stroke:SetPoint("RIGHT", -2, 0)
            line:SetPoint("BOTTOMLEFT", 4, 0)
            line:SetPoint("BOTTOMRIGHT", -4, 0)
        end
    end
    if not text then return end
    local width = text.GetStringWidth and text:GetStringWidth()
    if UI.Secret(width) or not width then width = 120 end
    local justify = text.GetJustifyH and text:GetJustifyH() or "CENTER"
    local on = width > 0 and text:IsShown() and true or false
    -- asked on every pass: anchors that would come out the same are left alone
    if h.width == width and h.justify == justify and h.on == on then return end
    h.width, h.justify, h.on = width, justify, on
    local stroke, line = h[1], h[2]
    stroke:ClearAllPoints()
    line:ClearAllPoints()
    if justify == "LEFT" then
        stroke:SetPoint("LEFT", text, "LEFT", -12, 0)
        line:SetPoint("TOPLEFT", text, "BOTTOMLEFT", -6, -5)
    else
        stroke:SetPoint("CENTER", text, "CENTER")
        line:SetPoint("TOP", text, "BOTTOM", 0, -5)
    end
    stroke:SetWidth(width + 90)
    line:SetWidth(width + 70)
    stroke:SetShown(on)
    line:SetShown(on)
end

local bands = setmetatable({}, { __mode = "k" })
-- a row that goes without the common grey band
function Skin.NoBand(row)
    if type(bands[row]) == "table" then bands[row]:Hide() end
    bands[row] = bands[row] or true
end

function Skin.Band(row, inset)
    if not (row and row.CreateTexture) then return end
    if bands[row] then return bands[row] end
    local t = row:CreateTexture(nil, "BACKGROUND", nil, -4)
    bands[row] = t
    mine(t)
    t:SetTexture(UI.WHITE)
    inset = inset or 1
    t:SetPoint("TOPLEFT", inset, -1)
    t:SetPoint("BOTTOMRIGHT", -inset, 1)
    t:SetGradient("HORIZONTAL", CreateColor(1, 1, 1, 0.09), CreateColor(1, 1, 1, 0.01))
    return t
end

local PLATE = {}
PLATE.__index = PLATE
function PLATE:SetShown(on)
    self.bg:SetShown(on)
    for _, t in ipairs(self.shades) do t:SetShown(on) end
    for _, t in ipairs(self.edges) do t:SetShown(on) end
end
function PLATE:SetAlpha(a)
    self.bg:SetAlpha(a)
    for _, t in ipairs(self.shades) do t:SetAlpha(a) end
    for _, t in ipairs(self.edges) do t:SetAlpha(a) end
end

local WINDOW_SHADE_EDGES = {
    { "BOTTOMLEFT", "TOPLEFT", "BOTTOMRIGHT", "TOPRIGHT", "VERTICAL", 0.5, 0 },
    { "TOPLEFT", "BOTTOMLEFT", "TOPRIGHT", "BOTTOMRIGHT", "VERTICAL", 0, 0.5 },
    { "TOPRIGHT", "TOPLEFT", "BOTTOMRIGHT", "BOTTOMLEFT", "HORIZONTAL", 0, 0.5 },
    { "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT", "HORIZONTAL", 0.5, 0 },
}

-- the window canvas, neutral: the side's colour and crest are the character page's only
local function windowShades(frame, made)
    local paint = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
    mine(paint)
    paint:SetAllPoints(made.bg)
    paint:SetTexture(MEDIA .. "paint.tga")
    paint:SetVertexColor(0.30, 0.30, 0.31, 0.22)
    local glow = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
    mine(glow)
    glow:SetAllPoints(made.bg)
    glow:SetTexture(MEDIA .. "glow.tga")
    glow:SetVertexColor(0.30, 0.31, 0.34, 0.22)
    local light = shade(frame, -6, 1, 0, 0.035)
    light:SetPoint("TOPLEFT", made.bg)
    light:SetPoint("TOPRIGHT", made.bg)
    light:SetHeight(120)
    local dark = shade(frame, -6, 0, 0.45, 0)
    dark:SetPoint("TOPLEFT", made.bg, "LEFT")
    dark:SetPoint("BOTTOMRIGHT", made.bg)
    made.paint = paint
    made.shades = { light, dark, paint, glow }
    for _, e in ipairs(WINDOW_SHADE_EDGES) do
        local t = shade(frame, -8, 0, e[6], e[7], e[5])
        t:SetPoint(e[1], made.bg, e[2])
        t:SetPoint(e[3], made.bg, e[4])
        if e[5] == "VERTICAL" then t:SetHeight(8) else t:SetWidth(8) end
        made.shades[#made.shades + 1] = t
    end
end

local function plate(frame, color, alpha, inset, line, lineAlpha)
    local made = plates[frame]
    if made and made.bg then return made end
    made = setmetatable(made or {}, PLATE)
    plates[frame] = made
    inset = inset or 0
    local window = color == STYLE.bg
    local well = color == STYLE.field
    local control = color == STYLE.panel and line == STYLE.trim
    made.bg = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    made.bg:SetPoint("TOPLEFT", inset, -inset)
    made.bg:SetPoint("BOTTOMRIGHT", -inset, inset)
    made.shades = {}
    if window then
        UI.Paint(made.bg, color, alpha or 1)
        -- a tooltip is see-through a little and stays plain
        if (alpha or 1) >= 1 then windowShades(frame, made) end
        line, lineAlpha = line or STYLE.trim, 0.55
    elseif well then
        UI.Paint(made.bg, color, alpha or 0.85)
        local top = shade(frame, -7, 0, 0, 0.45)
        top:SetPoint("TOPLEFT", made.bg)
        top:SetPoint("TOPRIGHT", made.bg)
        top:SetHeight(10)
        made.shades[1] = top
        line, lineAlpha = line or STYLE.border, lineAlpha or 0.75
    else
        UI.Paint(made.bg, control and STYLE.panelHi or color, alpha or 1)
        local top = shade(frame, -7, 1, 0, control and 0.07 or 0.035)
        top:SetAllPoints(made.bg)
        made.shades[1] = top
        if control then line, lineAlpha = STYLE.edge, 1 end
        line = line or STYLE.border
    end
    made.edges = {}
    for i = 1, 4 do
        made.edges[i] = frame:CreateTexture(nil, "BORDER", nil, -7)
        UI.Paint(made.edges[i], line, lineAlpha)
        mine(made.edges[i])
    end
    mine(made.bg)
    local top, bottom, left, right = made.edges[1], made.edges[2], made.edges[3], made.edges[4]
    top:SetPoint("TOPLEFT", made.bg) top:SetPoint("TOPRIGHT", made.bg) top:SetHeight(1)
    bottom:SetPoint("BOTTOMLEFT", made.bg) bottom:SetPoint("BOTTOMRIGHT", made.bg) bottom:SetHeight(1)
    left:SetPoint("TOPLEFT", made.bg) left:SetPoint("BOTTOMLEFT", made.bg) left:SetWidth(1)
    right:SetPoint("TOPRIGHT", made.bg) right:SetPoint("BOTTOMRIGHT", made.bg) right:SetWidth(1)
    return made
end
Skin.Plate = plate

local function clear(region)
    if region and region.SetAlpha then region:SetAlpha(0) end
end

local function isType(object, kind)
    return type(object) == "table" and object.GetObjectType and object:GetObjectType() == kind
end

local primary = setmetatable({}, { __mode = "k" }) -- the one main button of a window
local buttons = setmetatable({}, { __mode = "k" }) -- button -> its plate

-- our button art on one of the game's buttons; in a flat window a plain box with a thin line instead
-- the colours of a painted window (opts.painted), whatever the theme
local AMBER, BRONZE = { 0.91, 0.70, 0.29 }, { 0.42, 0.37, 0.28 }
local DARKBTN, AMBERBTN = { 0.16, 0.14, 0.12 }, { 0.55, 0.39, 0.12 }
Skin.AMBER = AMBER

-- a box with round corners and a thin line, in place of a square plate: Set(fill, line, alpha)
local function round(frame, inset, grow)
    local box = {}
    for i, file in ipairs({ "round", "roundline" }) do
        local t = frame:CreateTexture(nil, i == 1 and "BACKGROUND" or "BORDER", nil, i == 1 and -6 or -7)
        t:SetTexture("Interface\\AddOns\\MonraUI\\media\\" .. file .. ".tga")
        if t.SetTextureSliceMargins then t:SetTextureSliceMargins(9, 9, 9, 9) end
        local i2, up = inset or 0, grow or 0
        t:SetPoint("TOPLEFT", i2, up - i2)
        t:SetPoint("BOTTOMRIGHT", -i2, i2 - up)
        mine(t)
        box[i] = t
    end
    function box.Set(fill, line, alpha)
        box[1]:SetVertexColor(fill[1], fill[2], fill[3], alpha or 1)
        box[2]:SetVertexColor(line[1], line[2], line[3], alpha or 1)
    end
    function box:SetShown(on) self[1]:SetShown(on) self[2]:SetShown(on) end
    return box
end
Skin.Round = round

local function dressButton(b, flat)
    if flat then
        local made = plate(b, STYLE.panel, nil, nil, STYLE.edge)
        made.flat, made.gold = true, flat == "gold"
        buttons[b] = made
        return made
    end
    local made = plate(b, STYLE.panel, nil, nil, STYLE.trim)
    made.art = UI.ButtonArt(b)
    for _, t in ipairs(made.art.slices) do mine(t) end
    buttons[b] = made
    return made
end

-- looked at again on every pass: on, off, or the window's main action
local function paintButton(b)
    local made = buttons[b]
    if not made then return end
    local on = (not b.IsEnabled or b:IsEnabled()) and true or false
    local main = on and (primary[b] and true or false) or false
    if made._on == on and made._main == main then return end
    made._on, made._main = on, main
    if made.gold then
        made:SetShown(false)
        made.round = made.round or round(b, 1)
        made.round.Set(main and AMBERBTN or DARKBTN, main and AMBER or BRONZE, on and 1 or 0.5)
        local words = b.GetFontString and b:GetFontString()
        if words then UI.Color(words, on and STYLE.text or STYLE.dim) end
        return
    end
    if made.flat then
        made.bg:SetAlpha(1)
        UI.Paint(made.bg, STYLE.panel)
        made.shades[1]:SetShown(false)
        for _, edge in ipairs(made.edges) do
            edge:SetAlpha(1)
            UI.Paint(edge, main and STYLE.accent or STYLE.edge, on and 1 or 0.35)
        end
        local words = b.GetFontString and b:GetFontString()
        if words then UI.Color(words, main and STYLE.accent or on and STYLE.text or STYLE.dim) end
        return
    end
    made.art.Set(on and (main and "buttonmain" or "button") or "buttonoff")
    made.bg:SetColorTexture(0, 0, 0, 0)
    made.shades[1]:SetAlpha(0)
    for _, edge in ipairs(made.edges) do edge:SetColorTexture(0, 0, 0, 0) end
    local text = b.GetFontString and b:GetFontString()
    if text then
        if on then text:SetTextColor(0.96, 0.89, 0.72) else UI.Color(text, STYLE.dim) end
    end
end

local function hoverWash(b, made)
    local highlight = b.GetHighlightTexture and b:GetHighlightTexture()
    if highlight then
        highlight:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.14)
        highlight:ClearAllPoints()
        highlight:SetPoint("TOPLEFT", made.bg, 3, -3)
        highlight:SetPoint("BOTTOMRIGHT", made.bg, -3, 3)
    end
end

-- a red game button (three slices)
local function skinButton(b, flat)
    if not buttons[b] then
        clear(b.Left) clear(b.Middle) clear(b.Right) clear(b.Center)
        hoverWash(b, dressButton(b, flat))
    end
    paintButton(b)
end

-- a tab hanging from the window's bottom edge: the window's own dark, no top edge so the two read as one piece. The
-- picked one (the game shows its *Active slices) is lit from below in the accent colour. A tab over a page inside the
-- window (the game marks it isTopTab) is the other way up: a top edge, open towards the page under it.
local tabs = setmetatable({}, { __mode = "k" }) -- tab -> its pieces
local TAB_CLEAR_KEYS = { "Left", "Middle", "Right", "LeftActive", "MiddleActive", "RightActive",
    "LeftHighlight", "MiddleHighlight", "RightHighlight" }

local function tabPieces(tab)
    for _, key in ipairs(TAB_CLEAR_KEYS) do
        clear(tab[key])
    end
    local made = { edges = {} }
    made.bg = tab:CreateTexture(nil, "BACKGROUND", nil, -8)
    local upper = tab.isTopTab
    made.bg:SetPoint("TOPLEFT", 2, upper and -5 or 0)
    made.bg:SetPoint("BOTTOMRIGHT", -2, upper and 0 or 3)
    made.glow = tab:CreateTexture(nil, "BACKGROUND", nil, -7)
    made.glow:SetPoint("BOTTOMLEFT", made.bg)
    made.glow:SetPoint("BOTTOMRIGHT", made.bg)
    made.glow:SetHeight(20)
    made.glow:SetTexture(WHITE)
    for i = 1, 3 do
        made.edges[i] = tab:CreateTexture(nil, "BORDER")
        made.edges[i]:SetColorTexture(1, 1, 1, 0.13)
    end
    local left, right, bottom = made.edges[1], made.edges[2], made.edges[3]
    left:SetPoint("TOPLEFT", made.bg) left:SetPoint("BOTTOMLEFT", made.bg) left:SetWidth(1)
    right:SetPoint("TOPRIGHT", made.bg) right:SetPoint("BOTTOMRIGHT", made.bg) right:SetWidth(1)
    local lid = upper and "TOP" or "BOTTOM"
    bottom:SetPoint(lid .. "LEFT", made.bg) bottom:SetPoint(lid .. "RIGHT", made.bg) bottom:SetHeight(1)
    made.line = tab:CreateTexture(nil, "OVERLAY")
    made.line:SetPoint("BOTTOMLEFT", made.bg)
    made.line:SetPoint("BOTTOMRIGHT", made.bg)
    made.line:SetHeight(2)
    local wash = tab:CreateTexture(nil, "HIGHLIGHT")
    wash:SetColorTexture(1, 1, 1, 0.07)
    wash:SetAllPoints(made.bg)
    mine(made.bg, made.glow, made.line, wash, unpack(made.edges))
    return made
end

local function paintedTabSlice(parent, file, layer, sub)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    t:SetTexture("Interface\\AddOns\\MonraUI\\media\\" .. file)
    if t.SetTextureSliceMargins then t:SetTextureSliceMargins(9, 9, 9, 9) end
    t:SetAllPoints()
    mine(t)
    return t
end

local function tabHangs(tab)
    if tab.isTopTab then return false end
    -- Walk up past tiny holder frames (e.g. LibAHTab's 10x10 rootFrame) to the actual window frame.
    local host = tab.GetParent and tab:GetParent()
    while host and host ~= UIParent do
        local h = host.GetHeight and host:GetHeight()
        if not UI.Secret(h) and h and h >= 100 then break end
        host = host.GetParent and host:GetParent()
    end
    if host and host ~= UIParent and tab.GetCenter and host.GetTop and host.GetBottom then
        local _, cy = tab:GetCenter()
        local pTop, pBot = host:GetTop(), host:GetBottom()
        if cy and pTop and pBot and not UI.Secret(cy) and not UI.Secret(pTop) and not UI.Secret(pBot) then
            return math.abs(cy - pBot) < math.abs(pTop - cy)
        end
    end
    return false
end

-- Rounded button-like tab matching the approved Auction House mockup (AuctionKit.lua): resting thin cream outline,
-- hover bright gold rim with a low bottom light and white text, active taller with soft gold light from its foot.
local function paintPaintedTab(tab, made, hang)
    local p = made.tabArt
    if not p then
        local clip = CreateFrame("Frame", nil, tab)
        if clip.SetClipsChildren then clip:SetClipsChildren(true) end
        local art = CreateFrame("Frame", nil, clip)
        p = {
            clip = clip,
            art = art,
            back = paintedTabSlice(art, "box6.tga", "BACKGROUND", -6),
            light = art:CreateTexture(nil, "BACKGROUND", nil, -5),
            line = paintedTabSlice(art, "box6line.tga", "BORDER", 0),
            bold = paintedTabSlice(art, "box6bold.tga", "BORDER", 1),
        }
        p.light:SetTexture(WHITE)
        p.light:SetPoint("BOTTOMLEFT", clip, "BOTTOMLEFT", 1, 0)
        p.light:SetPoint("BOTTOMRIGHT", clip, "BOTTOMRIGHT", -1, 0)
        mine(clip, art, p.light)
        made.tabArt = p
        tab:HookScript("OnEnter", function()
            made._hover = true
            if made._painted then paintPaintedTab(tab, made, tabHangs(tab)) end
        end)
        tab:HookScript("OnLeave", function()
            made._hover = nil
            if made._painted then paintPaintedTab(tab, made, tabHangs(tab)) end
        end)
        tab:HookScript("OnHide", function()
            made._hover = nil
            if made._painted then paintPaintedTab(tab, made, tabHangs(tab)) end
        end)
    end
    local picked = made._picked
    local hover = made._hover and not picked
    -- keep the rounded box behind the game tab's own FontString (which sits on `tab`), while above the window canvas
    local level = math.max(0, (tab:GetFrameLevel() or 2) - 1)
    p.clip:SetFrameLevel(level)
    p.art:SetFrameLevel(level)
    if hang == nil then hang = tabHangs(tab) end
    made._hang = hang
    local h = picked and 34 or 30
    p.clip:ClearAllPoints()
    if hang then
        p.clip:SetPoint("TOPLEFT", tab, "TOPLEFT", 1, 0)
        p.clip:SetPoint("TOPRIGHT", tab, "TOPRIGHT", -1, 0)
        p.clip:SetHeight(h)
        p.art:ClearAllPoints()
        p.art:SetPoint("TOPLEFT", 0, 10)
        p.art:SetPoint("BOTTOMRIGHT", 0, 0)
    else
        p.clip:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", 1, 0)
        p.clip:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -1, 0)
        p.clip:SetHeight(h)
        p.art:ClearAllPoints()
        p.art:SetPoint("TOPLEFT", 0, 0)
        p.art:SetPoint("BOTTOMRIGHT", 0, -10)
    end
    p.clip:Show()
    p.back:SetVertexColor(picked and 0.17 or 0.09, picked and 0.15 or 0.078, picked and 0.126 or 0.07,
        picked and 0.92 or 0.65)
    p.light:ClearAllPoints()
    if hang then
        p.light:SetPoint("TOPLEFT", p.clip, "TOPLEFT", 1, 0)
        p.light:SetPoint("TOPRIGHT", p.clip, "TOPRIGHT", -1, 0)
    else
        p.light:SetPoint("BOTTOMLEFT", p.clip, "BOTTOMLEFT", 1, 0)
        p.light:SetPoint("BOTTOMRIGHT", p.clip, "BOTTOMRIGHT", -1, 0)
    end
    p.light:SetShown(picked or hover or false)
    if picked then
        local a0, a1 = 0.5, 0
        if hang then a0, a1 = a1, a0 end
        p.light:SetGradient("VERTICAL", CreateColor(0.84, 0.62, 0.23, a0), CreateColor(0.84, 0.62, 0.23, a1))
        p.light:SetHeight(h * 0.85)
    elseif hover then
        local a0, a1 = 0.66, 0
        if hang then a0, a1 = a1, a0 end
        p.light:SetGradient("VERTICAL", CreateColor(0.84, 0.62, 0.23, a0), CreateColor(0.84, 0.62, 0.23, a1))
        p.light:SetHeight(h * 0.34)
    end
    local strong = picked or hover
    p.line:SetShown(not strong)
    p.bold:SetShown(strong or false)
    local label = tab.GetFontString and tab:GetFontString()
    if picked then
        p.bold:SetVertexColor(0.91, 0.76, 0.38, 1)
        if label then label:SetTextColor(1, 0.93, 0.73, 1) end
    elseif hover then
        p.bold:SetVertexColor(1, 0.886, 0.59, 1)
        if label then label:SetTextColor(1, 1, 1, 1) end
    else
        p.line:SetVertexColor(1, 0.925, 0.78, 0.36)
        if label then label:SetTextColor(0.91, 0.87, 0.776, 0.9) end
    end
    if label then
        label:ClearAllPoints()
        label:SetPoint("CENTER", p.clip, "CENTER", 0, 0)
    end
end

local function skinTab(tab, painted)
    local made = tabs[tab]
    if not made then
        made = tabPieces(tab)
        tabs[tab] = made
    end
    local picked = tab.LeftActive and tab.LeftActive:IsShown() and true or false
    local isPainted = painted and true or false
    local c = isPainted and AMBER or STYLE.accent
    local hang = isPainted and tabHangs(tab) or false
    if made._picked == picked and made._painted == isPainted and made._color == c
        and (not isPainted or made._hang == hang) then return end
    made._picked, made._painted, made._color = picked, isPainted, c
    if isPainted then
        made.bg:SetAlpha(0)
        for _, edge in ipairs(made.edges) do edge:SetAlpha(0) end
        made.glow:SetShown(false)
        made.line:SetShown(false)
        paintPaintedTab(tab, made, hang)
        return
    end
    if made.tabArt then made.tabArt.clip:Hide() end
    made.bg:SetAlpha(1)
    for _, edge in ipairs(made.edges) do edge:SetAlpha(1) end
    UI.Paint(made.bg, STYLE.bg, 1)
    made.glow:SetGradient("VERTICAL", CreateColor(c[1], c[2], c[3], 0.28), CreateColor(c[1], c[2], c[3], 0))
    made.glow:SetShown(picked)
    UI.Paint(made.line, c)
    made.line:SetShown(picked)
    local label = tab.GetFontString and tab:GetFontString()
    if label then UI.Color(label, picked and STYLE.text or STYLE.dim) end
end

-- a list's column header (it carries the sort arrow): no box, its name over a thin line that runs out
local headers = setmetatable({}, { __mode = "k" })
local function skinHeader(b)
    if not headers[b] then
        headers[b] = true
        clear(b.Left) clear(b.Middle) clear(b.Right)
        local line = b:CreateTexture(nil, "BACKGROUND", nil, -5)
        UI.Paint(line, STYLE.edge, 0.7)
        line:SetHeight(1)
        line:SetPoint("BOTTOMLEFT", 2, 0)
        line:SetPoint("BOTTOMRIGHT", -2, 0)
        local wash = b:CreateTexture(nil, "HIGHLIGHT")
        wash:SetColorTexture(1, 1, 1, 0.05)
        wash:SetAllPoints()
        mine(line, wash)
    end
    local label = b.GetFontString and b:GetFontString()
    if label then UI.Color(label, STYLE.dim) end
end

-- the plate the common dressing put under a frame, taken out of sight: that window draws the area its own way
function Skin.Unbox(frame)
    local made = frame and plates[frame]
    -- hidden, not only clear: a shade's gradient carries its own alpha and stayed to be seen in the game
    if made and made.bg then made:SetShown(false) end
end

-- a strip in the theme's bar colour along a window's bottom for money and other totals, with a thin line over it.
-- Called again, it only takes the new height (a window whose pages need more or less room).
local footers = setmetatable({}, { __mode = "k" })
function Skin.Footer(frame, height)
    local strip = footers[frame]
    if not strip then
        strip = frame:CreateTexture(nil, "BACKGROUND", nil, -3)
        footers[frame] = strip
        UI.Paint(strip, STYLE.bar)
        strip:SetPoint("BOTTOMLEFT", 1, 1)
        strip:SetPoint("BOTTOMRIGHT", -1, 1)
        local line = frame:CreateTexture(nil, "BACKGROUND", nil, -2)
        UI.Paint(line, STYLE.edge, 0.55)
        line:SetPoint("BOTTOMLEFT", strip, "TOPLEFT")
        line:SetPoint("BOTTOMRIGHT", strip, "TOPRIGHT")
        line:SetHeight(1)
        mine(strip, line)
    end
    strip:SetHeight(height)
end

local checks = setmetatable({}, { __mode = "k" }) -- check box -> its plate and tick
local CHECK_TEXTURES = { "GetNormalTexture", "GetPushedTexture", "GetCheckedTexture", "GetDisabledCheckedTexture" }
local PLAIN_TEXTURES = { "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture" }
local CLOSE_TEXTURES = { "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture", "GetHighlightTexture" }

local function isCheck(frame)
    if not isType(frame, "CheckButton") or frame.Icon or frame.icon then return false end
    local w, h = frame:GetSize()
    if not w or not h or UI.Secret(w) or UI.Secret(h) then return false end
    return w > 8 and w <= 34 and math.abs(w - h) < 6
end

local function skinCheck(b)
    local made = checks[b]
    if not made then
        made = {}
        checks[b] = made
        local w = b:GetWidth()
        local size = math.min(16, (not UI.Secret(w) and w and w or 20) - 4)
        if size < 4 then size = 12 end
        made.box = b:CreateTexture(nil, "BACKGROUND", nil, -6)
        made.box:SetSize(size, size)
        made.box:SetPoint("CENTER")
        made.edges = {}
        for i = 1, 4 do made.edges[i] = b:CreateTexture(nil, "BORDER") end
        local top, bottom, left, right = made.edges[1], made.edges[2], made.edges[3], made.edges[4]
        top:SetPoint("TOPLEFT", made.box) top:SetPoint("TOPRIGHT", made.box) top:SetHeight(1)
        bottom:SetPoint("BOTTOMLEFT", made.box) bottom:SetPoint("BOTTOMRIGHT", made.box) bottom:SetHeight(1)
        left:SetPoint("TOPLEFT", made.box) left:SetPoint("BOTTOMLEFT", made.box) left:SetWidth(1)
        right:SetPoint("TOPRIGHT", made.box) right:SetPoint("BOTTOMRIGHT", made.box) right:SetWidth(1)
        made.tick = b:CreateTexture(nil, "OVERLAY")
        made.tick:SetAtlas("checkmark-minimal")
        made.tick:SetDesaturated(true)
        made.tick:SetSize(size, size)
        made.tick:SetPoint("CENTER", made.box)
        mine(made.box, made.tick, unpack(made.edges))
        local highlight = b.GetHighlightTexture and b:GetHighlightTexture()
        if highlight then
            highlight:SetColorTexture(1, 1, 1, 0.1)
            highlight:ClearAllPoints()
            highlight:SetAllPoints(made.box)
        end
    end
    for _, get in ipairs(CHECK_TEXTURES) do
        clear(b[get] and b[get](b))
    end
    local on, ticked = (not b.IsEnabled or b:IsEnabled()) and true or false, b:GetChecked() and true or false
    -- only our own pieces from here: a theme change repaints them by itself (UI.Paint remembers the colour)
    if made._on == on and made._ticked == ticked then return end
    made._on, made._ticked = on, ticked
    UI.Paint(made.box, ticked and (STYLE.strong or STYLE.accent) or STYLE.field, 1)
    for _, edge in ipairs(made.edges) do UI.Paint(edge, STYLE.edge, on and 1 or 0.5) end
    made.tick:SetShown(ticked)
    made.tick:SetAlpha(on and 1 or 0.5)
end

local function skinEditBox(box, painted)
    if not ((box.Left and box.Right) or box.NineSlice) then return end
    clear(box.Left) clear(box.Middle) clear(box.Right) clear(box.NineSlice)
    if done[box] or plates[box] then return end
    if painted then
        done[box] = true
        Skin.Round(box).Set({ 0.04, 0.04, 0.045 }, { 0.3, 0.27, 0.21 }, 0.9)
        return
    end
    plate(box, STYLE.field)
end

-- a button drawn as one picture (the confirmation boxes): the game may put the art back, so cleared each look
local function skinPlainButton(b, flat)
    for _, get in ipairs(PLAIN_TEXTURES) do
        clear(b[get] and b[get](b))
    end
    if not buttons[b] then
        hoverWash(b, dressButton(b, flat))
    end
    paintButton(b)
end

local function skinClose(b)
    if not b or done[b] then return end
    for _, get in ipairs(CLOSE_TEXTURES) do
        clear(b[get] and b[get](b))
    end
    done[b] = true
    local x = UI.Font(b, 14, "CENTER")
    x:SetPoint("CENTER")
    x:SetText("X")
    UI.Color(x, STYLE.muted or STYLE.text)
    local wash = b:CreateTexture(nil, "HIGHLIGHT")
    wash:SetColorTexture(1, 1, 1, 0.12)
    wash:SetPoint("TOPLEFT", 3, -3)
    wash:SetPoint("BOTTOMRIGHT", -3, 3)
end

Skin.Check = skinCheck

-- the metal frame of a window or of an inset in it
local function stripBorder(frame)
    local slice = frame.NineSlice
    if type(slice) == "table" and slice.SetAlpha then slice:SetAlpha(0) end
end

-- Every texture of every open window is judged on every pass, so an answer is kept: by the art, not the region (the
-- game gives a region new art), and by the list's table (a list is never changed once it is in use).
local lowered = {} -- art -> its name in lower case; no more of them than the game has pictures
local judged = setmetatable({}, { __mode = "k" }) -- pattern list -> art -> true / false

local function artOf(region)
    local art = region.GetAtlas and region:GetAtlas()
    if UI.Secret(art) then return nil end
    if type(art) ~= "string" then
        art = region.GetTexture and region:GetTexture()
        if UI.Secret(art) then return nil end
    end
    if type(art) == "string" or type(art) == "number" then return art end
end

local function has(art, list)
    if not art then return false end
    local known = judged[list]
    if not known then
        known = {}
        judged[list] = known
    end
    local hit = known[art]
    if hit == nil then
        local name = lowered[art]
        if not name then
            name = tostring(art):lower()
            lowered[art] = name
        end
        hit = false
        for _, pattern in ipairs(list) do
            if name:find(pattern, 1, true) then
                hit = true
                break
            end
        end
        known[art] = hit
    end
    return hit
end

local function matches(region, list)
    return has(artOf(region), list)
end

-- dark ink was written for parchment: on our panels it turns into the theme's light text
local function lighten(text)
    local words = text:GetText()
    if not UI.Secret(words) and words and words:find("|cff000000", 1, true) then
        -- black written into the text itself (quest titles in a conversation): drop it, the font's colour shows
        text:SetText((words:gsub("|cff000000(.-)|r", "%1")))
    end
    local r, g, b = text:GetTextColor()
    if r and g and b and not UI.Secret(r) and not UI.Secret(g) and not UI.Secret(b)
        and math.max(r, g, b) < 0.5 and 0.2126 * r + 0.7152 * g + 0.0722 * b < 0.3 then
        local _, size = text:GetFont()
        UI.Color(text, (size or 0) >= 15 and STYLE.heading or STYLE.text) -- big ink is a heading
        text:SetShadowColor(0, 0, 0, 1)
    end
end

-- the game's gold lettering takes the theme's heading colour
local function gild(text, flat)
    local r, g, b = text:GetTextColor()
    if r and g and b and not UI.Secret(r) and not UI.Secret(g) and not UI.Secret(b)
        and r > 0.98 and math.abs(g - 0.82) < 0.02 and b < 0.02 then
        UI.Color(text, flat and STYLE.muted or STYLE.heading)
    end
end

-- the art of the game's controls (slot rings, lists, scroll arrows, side tabs): greyed, then in the theme's colour
local CONTROLS = { "ui-quickslot2", "common-dropdown", "minimal-scrollbar", "common-search-border", "common-sidetab",
    "professions-slot-frame", "gearslot", "common-button-square-gray", "ui-squarebutton", "common-framedivider",
    "ui-merchant-",
    "130766", "525911" } -- the empty slot ring and the gold edge round money, known only by number

-- pieces of the old frames that only double our lines
local GONE = { "ui-frame-inner", "common-framedivider", "diamondmetal", "common-dropdown-textholder",
    "common-dropdown-b-button", "common-dropdown-c-button" }
local ARROW_PAT = { "minimal-scrollbar-arrow" }
local TRACK_PAT = { "minimal-scrollbar-track" }
local THUMB_PAT = { "minimal_sliderbar", "minimal-scrollbar-thumb" }
local DROPDOWN_PAT = { "common-dropdown" }
local SELECTED_PAT = { "selected" }
local SORT_ARROW_PAT = { "sortarrow" }
local QUEST_HIDE_PAT = { "questbg", "questlog-background" }
local HTML_TAGS = { "p", "h1", "h2", "h3" }
local FULL_COORDS = { 0, 1, 0, 1 }

local function regions(frame, opts)
    local button = isType(frame, "Button") -- (its lettering changes with the pointer: the game's)
    for _, region in ipairs({ frame:GetRegions() }) do
        local kind = region:GetObjectType()
        if kind == "Texture" then
            local art = artOf(region)
            if opts.tint and has(art, opts.tint) then
                region:SetDesaturated(true)
                region:SetVertexColor(0.3, 0.3, 0.34)
            elseif opts.hide and has(art, opts.hide) then
                region:SetAlpha(0)
            elseif opts.fade and has(art, opts.fade) then
                region:SetAlpha(0.3)
            elseif has(art, ARROW_PAT) then
                region:SetAlpha(0)
            elseif has(art, TRACK_PAT) then
                region:SetAlpha(0.25)
            elseif has(art, THUMB_PAT) then
                region:SetDesaturated(true)
                UI.Tint(region, STYLE.muted or STYLE.edge, 1)
            elseif has(art, GONE) then
                region:SetAlpha(0)
                -- a dropdown loses its art and gets the control's plate
                if button and has(art, DROPDOWN_PAT) then
                    local box = plate(frame, STYLE.panel, nil, 2, opts.flat and STYLE.edge or STYLE.trim)
                    if opts.flat and box.shades[1] then box.shades[1]:SetShown(false) end
                end
            elseif has(art, CONTROLS) then
                region:SetDesaturated(true)
                UI.Tint(region, has(art, SELECTED_PAT) and STYLE.trim or STYLE.edge, 1)
            end
        elseif kind == "FontString" then
            if opts.ink then lighten(region) end
            if not button then gild(region, opts.flat) end
        end
    end
end

-- text written into a box or a page of its own (a letter's body) is not a region: coloured through the widget
local function inkBody(frame)
    if isType(frame, "EditBox") then
        local r, g, b = frame:GetTextColor()
        if r and g and b and not UI.Secret(r) and not UI.Secret(g) and not UI.Secret(b)
            and math.max(r, g, b) < 0.5 then
            frame:SetTextColor(STYLE.text[1], STYLE.text[2], STYLE.text[3])
        end
    elseif isType(frame, "SimpleHTML") then
        local c = STYLE.text
        for _, tag in ipairs(HTML_TAGS) do frame:SetTextColor(tag, c[1], c[2], c[3]) end
    end
end

-- a tab hanging on a window's side (character, professions, finder): the grey stone tile goes, the picture stays on a
-- flat plate; the picked one is lighter with a strip of the accent towards the window
local sides = setmetatable({}, { __mode = "k" })

local function skinSideTab(tab)
    local made = sides[tab]
    if not made then
        -- no box: the icon alone, and a gold wash behind the open one
        made = { plate = plate(tab, STYLE.panel, 0, 3, STYLE.border, 0) }
        made.plate:SetAlpha(0)
        made.wash = tab:CreateTexture(nil, "BACKGROUND", nil, -3)
        mine(made.wash)
        made.wash:SetPoint("TOPLEFT", made.plate.bg)
        made.wash:SetPoint("BOTTOMRIGHT", made.plate.bg)
        made.wash:SetTexture(WHITE)
        made.wash:SetGradient("HORIZONTAL", CreateColor(0.89, 0.75, 0.47, 0.45), CreateColor(0.89, 0.75, 0.47, 0))
        sides[tab] = made
        made.mark = tab:CreateTexture(nil, "OVERLAY")
        made.mark:SetWidth(3)
        made.mark:SetPoint("TOPLEFT", made.plate.bg)
        made.mark:SetPoint("BOTTOMLEFT", made.plate.bg)
        UI.Paint(made.mark, STYLE.accent)
        mine(made.mark)
    end
    clear(tab.Background) clear(tab.SelectedTexture) clear(tab.TabGlow)
    local hover = tab.HighlightTexture or (tab.GetHighlightTexture and tab:GetHighlightTexture())
    if hover and hover.SetColorTexture then
        hover:SetColorTexture(1, 1, 1, 0.10)
        hover:ClearAllPoints()
        hover:SetAllPoints(made.plate.bg)
    end
    local picked = tab.SelectedTexture:IsShown() and true or false
    if tab.Icon and tab.Icon.SetDesaturated then
        tab.Icon:SetDesaturated(false)
        tab.Icon:SetVertexColor(1, 1, 1)
        tab.Icon:SetAlpha(picked and 1 or 0.6)
    end
    made.wash:SetShown(picked)
    made.mark:SetShown(picked)
end

-- a painting inside a sunken area, faint and grey, fading out upwards: an atlas, or a file and the part of it shown
function Skin.Painting(frame, art, alpha)
    if not frame or done[art] == frame then return end
    if art.atlas and not (C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(art.atlas)) then return end
    local t = frame:CreateTexture(nil, "BACKGROUND", nil, -5)
    mine(t)
    if art.atlas then
        t:SetAtlas(art.atlas)
    else
        t:SetTexture(art.file)
        t:SetTexCoord(unpack(art.coords or FULL_COORDS))
    end
    t:SetPoint("BOTTOMLEFT", 1, 1)
    t:SetPoint("BOTTOMRIGHT", -1, 1)
    if art.height then t:SetHeight(art.height) else t:SetPoint("TOPLEFT", 1, -1) end
    t:SetDesaturated(true)
    t:SetGradient("VERTICAL", CreateColor(1, 1, 1, alpha), CreateColor(1, 1, 1, art.height and 0 or alpha * 0.35))
    done[art] = frame
    return t
end

-- tabs a module dresses itself: the walk leaves their look alone
local ownTabs = setmetatable({}, { __mode = "k" })
function Skin.OwnTab(tab)
    if tab then ownTabs[tab] = true end
end

local function walk(frame, opts, depth)
    if not frame or (frame.IsForbidden and frame:IsForbidden()) then return end
    regions(frame, opts)
    -- the rows of any list: a bar under each
    local target = frame.ScrollTarget
    if target and not (target.IsForbidden and target:IsForbidden()) and target.GetChildren then
        for _, row in ipairs({ target:GetChildren() }) do
            if not (row.IsForbidden and row:IsForbidden()) then
                local h = row:GetHeight()
                if not UI.Secret(h) and h and h >= 14 and h <= 60 and isType(row, "Button") then Skin.Band(row) end
            end
        end
    end
    if opts.ink then inkBody(frame) end
    if depth > 0 and frame.CloseButton then skinClose(frame.CloseButton) end
    if depth > 0 then
        if frame.LeftActive and frame.Left then
            if not ownTabs[frame] then skinTab(frame, opts.flat == "gold") end
        elseif frame.Arrow and frame.Left and matches(frame.Arrow, SORT_ARROW_PAT) then
            skinHeader(frame)
        elseif frame.Left and (frame.Middle or frame.Center) and frame.Right and isType(frame, "Button") then
            skinButton(frame, opts.flat)
        elseif isType(frame, "EditBox") then
            skinEditBox(frame, opts.flat == "gold")
        elseif frame.SelectedTexture and frame.Icon and frame.Background then
            if not ours[frame] and not opts.skipSideTabs then skinSideTab(frame) end
        elseif isCheck(frame) then
            skinCheck(frame)
        elseif frame.NineSlice and frame.NineSlice.IsShown and frame.NineSlice:IsShown() then
            stripBorder(frame)
            clear(frame.Bg)
            local parent = frame:GetParent()
            local w, h = frame:GetSize()
            local pw, ph
            if parent then pw, ph = parent:GetSize() end
            local readable = w and h and pw and ph
                and not UI.Secret(w) and not UI.Secret(h) and not UI.Secret(pw) and not UI.Secret(ph)
            if not readable or pw - w >= 8 or ph - h >= 8 then plate(frame, STYLE.field, 0.7) end
        end
    end
    if depth >= 9 then return end
    for _, child in ipairs({ frame:GetChildren() }) do
        if not (child.IsForbidden and child:IsForbidden()) and child:IsShown()
            and not (opts.skip and opts.skip[child]) then
            walk(child, opts, depth + 1)
        end
    end
end

local titles = setmetatable({}, { __mode = "k" }) -- the game's font string -> ours
local untitled = setmetatable({}, { __mode = "k" }) -- the game's font string -> a window draws its own title
local OTHER_SCRIPTS = { ruRU = true, koKR = true, zhCN = true, zhTW = true }
local function largeTitle(frame, text, size, x, y)
    local label = titles[text]
    if not label then
        label = frame:CreateFontString(nil, "OVERLAY")
        label:SetFont(STANDARD_TEXT_FONT, size, "")
        label:SetTextColor(0.91, 0.91, 0.93)
        label:SetShadowColor(0, 0, 0, 1)
        label:SetShadowOffset(1, -1)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(false)
        label:SetPoint("TOPLEFT", frame, "TOPLEFT", x, y)
        label._size = size
        titles[text] = label
        -- hooks only: the game goes on writing its own, unseen
        hooksecurefunc(text, "SetText", function(_, words)
            label:SetText(words)
            label._text = UI.Secret(words) and nil or words
        end)
        hooksecurefunc(text, "SetFormattedText", function(self)
            local words = self:GetText()
            label:SetText(words)
            label._text = UI.Secret(words) and nil or words
        end)
    end
    text:SetAlpha(0)
    local raw = text:GetText()
    local words = (UI.Secret(raw) or raw ~= nil) and raw or ""
    if UI.Secret(words) or label._text ~= words then
        label:SetText(words)
        label._text = UI.Secret(words) and nil or words
    end
    label:SetShown(not untitled[text])
end

-- a centred title is set in the face of the bags' titles; it has Latin letters only

local function title(frame, centred)
    local container = frame.TitleContainer
    local text = (container and container.TitleText) or frame.TitleText
    if not text then return end
    if centred then
        largeTitle(frame, text, 16, 0, -6)
        local label = titles[text]
        if not label._centred then
            label._centred = true
            label:ClearAllPoints()
            label:SetPoint("TOP", frame, "TOP", 0, -5)
            label:SetJustifyH("CENTER")
            if not OTHER_SCRIPTS[GetLocale()] then label:SetFont("Fonts\\MORPHEUS.TTF", 22, "") end
        end
        return
    end
    local width = frame:GetWidth()
    local narrow = not UI.Secret(width) and width and width < 420
    -- (high in the band: the game's own search boxes and choices start some 26 down)
    largeTitle(frame, text, narrow and 16 or 18, 16, -6)
end

-- the large title the dressing wrote for this window, for a window that moves it to make room
function Skin.Title(frame)
    local container = frame.TitleContainer
    local text = (container and container.TitleText) or frame.TitleText
    return text and titles[text]
end

-- a window that paints its own header takes the dressing's large title away (and gives it back)
function Skin.ShowTitle(text, shown)
    untitled[text] = not shown or nil
    if titles[text] then titles[text]:SetShown(shown) end
end

-- The paintings of the header band, all in the client: a file, or an atlas and the strip of it that is shown.

-- parts: what each module asked for. The window's own frame is dressed once; a `part` (a page of a window two
-- modules share) only by the module that owns it.
-- a painted window: a round canvas under it that reaches `raise` above the frame for the title, no box and no lines
local MEDIA_PATH = "Interface\\AddOns\\MonraUI\\media\\"
local painted = setmetatable({}, { __mode = "k" }) -- frame -> its textures
local extended = setmetatable({}, { __mode = "k" }) -- frame -> how far its canvas reaches past the right edge

-- a side panel of ours lies on the same canvas: it grows to the right by `right` (0 puts it back)
function Skin.Extend(frame, right) extended[frame] = right end

-- wide: the round, worn canvas of the large windows, its rim outside the frame so nothing written lies on it
local function canvas(frame, raise, words, wide)
    local art = painted[frame]
    if not art then
        art = { bg = frame:CreateTexture(nil, "BACKGROUND", nil, -8) }
        painted[frame] = art
        art.bg:SetTexture(MEDIA_PATH .. (wide and "canvas_wide.tga" or "canvas.tga"))
        mine(art.bg)
    end
    local rim, right = wide and 24 or 0, extended[frame] or 0
    local cross = frame.CloseButton or _G[(frame:GetName() or "") .. "CloseButton"]
    if cross then skinClose(cross) end
    if art.right ~= right then
        art.right = right
        art.bg:ClearAllPoints()
        art.bg:SetPoint("TOPLEFT", -rim, raise)
        art.bg:SetPoint("BOTTOMRIGHT", right + rim, wide and -18 or 0)
        if cross then
            cross:ClearAllPoints()
            cross:SetPoint("TOPRIGHT", frame, "TOPRIGHT", right - 4, raise - 6)
        end
    end
    local container = frame.TitleContainer
    local text = (container and container.TitleText) or frame.TitleText
    if not text then return end
    largeTitle(frame, text, 24, 18, raise - 10)
    local label = titles[text]
    if not label._canvasFont then
        label._canvasFont = true
        if not OTHER_SCRIPTS[GetLocale()] then label:SetFont("Fonts\\MORPHEUS.TTF", 28, "") end
    end
    if words and (UI.Secret(words) or label._text ~= words) then
        label:SetText(words)
        label._text = UI.Secret(words) and nil or words
    end
end

local function appendList(dst, src)
    if not src then return dst end
    dst = dst or {}
    for _, v in ipairs(src) do dst[#dst + 1] = v end
    return dst
end

local function dress(frame, parts)
    stripBorder(frame)
    clear(frame.Bg) clear(frame.TopTileStreaks) clear(frame.PortraitContainer)
    skinClose(frame.CloseButton)
    skinClose(frame.ClosePanelButton)
    clear(_G[(frame:GetName() or "") .. "Icon"]) -- the friends window keeps its portrait apart
    local made = plate(frame, STYLE.bg, 1, nil, STYLE.trim, 0.8)
    for _, e in ipairs(made.edges) do e:SetColorTexture(1, 1, 1, 0.13) end
    if not made.bar then
        made.bar = frame:CreateTexture(nil, "BACKGROUND", nil, -5)
        mine(made.bar)
        made.bar:SetPoint("TOPLEFT", 1, -1)
        made.bar:SetPoint("TOPRIGHT", -1, -1)
        made.bar:SetHeight(58)
        made.bar:SetTexture(UI.WHITE)
        made.bar:SetGradient("VERTICAL", CreateColor(0.015, 0.018, 0.027, 0.55), CreateColor(0.015, 0.018, 0.027, 0.96))
        made.line = frame:CreateTexture(nil, "BACKGROUND", nil, -4)
        mine(made.line)
        made.line:SetPoint("TOPLEFT", made.bar, "BOTTOMLEFT")
        made.line:SetPoint("TOPRIGHT", made.bar, "BOTTOMRIGHT")
        made.line:SetHeight(1)
        made.line:SetAlpha(0)
        local edge = frame:CreateTexture(nil, "BACKGROUND", nil, -4)
        mine(edge)
        edge:SetTexture("Interface\\AddOns\\MonraUI\\media\\stroke.tga")
        edge:SetPoint("TOPLEFT", made.bar, "BOTTOMLEFT", 0, 12)
        edge:SetPoint("TOPRIGHT", made.bar, "BOTTOMRIGHT", 0, 12)
        edge:SetHeight(24)
        edge:SetVertexColor(0.015, 0.018, 0.027, 0.9)
        made.edge = edge
    end
    -- a window with its title in the middle is flat to the top, as the bags are: no darker band behind it
    local centred, flat = false, false
    for _, opts in ipairs(parts) do centred, flat = centred or opts.centred or false, flat or opts.flat or false end
    made.bar:SetShown(not centred)
    if made.edge then made.edge:SetShown(not centred) end
    -- and no light or shading over it, the brush strokes alone
    for _, t in ipairs(made.shades or {}) do t:SetShown(not centred or t == made.paint) end
    local paintedOpts, pane
    for _, opts in ipairs(parts) do
        if opts.painted then paintedOpts = opts end
        pane = pane or opts.pane
    end
    if paintedOpts or pane then
        made:SetShown(false)
        made.bar:SetShown(false)
        if made.edge then made.edge:SetShown(false) end
    end
    if paintedOpts then
        local words = paintedOpts.title
        canvas(frame, paintedOpts.painted, words, paintedOpts.wide)
        flat = "gold"
    elseif pane then
        flat = "gold"
        -- a page shown inside another window has no title of its own
        local text = (frame.TitleContainer and frame.TitleContainer.TitleText) or frame.TitleText
        if text then text:SetAlpha(0) end
    else
        title(frame, centred)
    end
    if not parts.primaryResolved then
        local allFound = true
        for _, opts in ipairs(parts) do
            for _, pName in ipairs(opts.primary or {}) do
                local b = _G
                for key in pName:gmatch("[^%.]+") do b = b and b[key] end
                if b then primary[b] = true else allFound = false end
            end
        end
        if allFound then parts.primaryResolved = true end
    end
    -- what the window's own frame is walked with: put together once (apply drops it when a module adds to it)
    local own = parts.own
    if not own then
        own = { skip = {} }
        for _, opts in ipairs(parts) do
            if not opts.part then
                own.hide = appendList(own.hide, opts.hide)
                own.fade = appendList(own.fade, opts.fade)
                own.tint = appendList(own.tint, opts.tint)
                own.ink = own.ink or opts.ink
                own.skipSideTabs = own.skipSideTabs or opts.skipSideTabs
            end
        end
        parts.own = own
    end
    own.flat = flat
    -- (the pages can arrive after the window, so these are looked up again)
    for frameSkipped in pairs(own.skip) do own.skip[frameSkipped] = nil end
    if parts.shared then
        for _, key in ipairs(parts.shared) do
            if frame[key] then own.skip[frame[key]] = true end
        end
    end
    walk(frame, own, 0)
    for _, opts in ipairs(parts) do
        local part = opts.part and frame[opts.part]
        if part and part:IsShown() then walk(part, opts, 1) end
    end
end

---------------------------------------------------------------------------
-- LB / RB step through a window's tabs. The game's own controller cursor does everything else in these windows.
---------------------------------------------------------------------------
-- A secure button of ours presses the tab, so the click is not an addon's; the keys are ours only while the game's
-- cursor is in that window, and never in combat.
local KEYS = { PADLSHOULDER = -1, PADRSHOULDER = 1 }
local steps, owner, glyphs = {}, nil, {}

local function tabsOf(frame)
    local list, seen = {}, {}
    local function add(tab)
        if type(tab) ~= "table" or seen[tab] then return end
        if tab.IsForbidden and tab:IsForbidden() then return end
        if not (tab.LeftActive and tab:IsShown()) then return end
        local left = tab.GetLeft and tab:GetLeft()
        if UI.Secret(left) or not left then return end
        seen[tab] = true
        list[#list + 1] = tab
    end
    for i = 1, frame.numTabs or (frame.Tabs and #frame.Tabs) or 0 do
        add((frame.Tabs and frame.Tabs[i]) or _G[(frame:GetName() or "") .. "Tab" .. i])
    end
    -- tabs another addon hung in the same row (Auctionator)
    local row = list[1] and list[1]:GetTop()
    if not UI.Secret(row) and row then
        local function near(parent, depth)
            for _, child in ipairs({ parent:GetChildren() }) do
                if not (child.IsForbidden and child:IsForbidden()) then
                    local top = child.LeftActive and child:GetTop()
                    if not UI.Secret(top) and top and math.abs(top - row) < 12 then add(child) end
                    if depth > 0 then near(child, depth - 1) end
                end
            end
        end
        near(frame, 1)
    end
    table.sort(list, function(a, b) return a:GetLeft() < b:GetLeft() end)
    return list
end

local function hasCursor(frame)
    local manager = GamepadMode and GamepadMode.FrameControlsManager
    return manager and manager.isUIFocused and manager:GetActiveFrame() == frame or false
end

local function release()
    if not owner then return end
    ClearOverrideBindings(steps.holder)
    for _, glyph in pairs(glyphs) do glyph:Hide() end
    owner, steps.on = nil, nil
end

local tabGlyphs = setmetatable({}, { __mode = "k" }) -- tab -> key -> its picture
local function picture(tab, key, point, to, x)
    tabGlyphs[tab] = tabGlyphs[tab] or {}
    local text = tabGlyphs[tab][key] or UI.Font(tab, 12, "CENTER")
    tabGlyphs[tab][key] = text
    text:ClearAllPoints()
    text:SetPoint(point, tab, to, x, 0)
    text:SetText(MonraGamepad.ButtonGlyph(key, 20))
    text:Show()
    return text
end

local function shoulder(frame)
    if not (MonraGamepad and MonraGamepad.IsGamepadStyle() and hasCursor(frame)) then
        if owner == frame then release() end
        return
    end
    local list = tabsOf(frame)
    -- a window with the game's own LB / RB pictures steps through its tabs itself: ours would be the same twice
    local theirs = frame.TabIndicators
    if theirs and theirs:IsShown() and theirs:GetNumTabs() >= #list then
        if owner == frame then release() end
        return
    end
    local at = 1
    for i, tab in ipairs(list) do
        if tab.LeftActive:IsShown() then at = i end
    end
    local prevTab = #list > 0 and list[(at - 2) % #list + 1] or nil
    local nextTab = #list > 0 and list[at % #list + 1] or nil
    local state = tostring(frame) .. ":" .. at .. "/" .. #list .. ":" .. tostring(prevTab) .. ":" .. tostring(nextTab)
    if steps.on == state then return end
    release()
    if #list < 2 then return end
    if not steps.holder then
        steps.holder = CreateFrame("Frame")
        for key in pairs(KEYS) do
            local b = CreateFrame("Button", "MonraUI_Tab" .. key, UIParent, "SecureActionButtonTemplate")
            b:RegisterForClicks("AnyUp")
            b:SetAttribute("type", "click")
            b:SetAttribute("useOnKeyDown", false)
            steps[key] = b
        end
    end
    for key, delta in pairs(KEYS) do
        steps[key]:SetAttribute("clickbutton", list[(at - 1 + delta) % #list + 1])
        SetOverrideBindingClick(steps.holder, true, key, "MonraUI_Tab" .. key)
    end
    local first = picture(list[1], "PADLSHOULDER", "RIGHT", "LEFT", -1)
    local last = picture(list[#list], "PADRSHOULDER", "LEFT", "RIGHT", 1)
    glyphs[1], glyphs[2] = first, last
    owner, steps.on = frame, state
end

-- A confirmation box: its dark backdrop and dialog border give way to the flat plate.
local function popup(frame)
    clear(frame.BG) clear(frame.NineSlice) clear(frame.Border)
    plate(frame, STYLE.bg, 1, nil, STYLE.trim, 0.8)
    if frame.CloseButton then skinClose(frame.CloseButton) end
    local container = frame.ButtonContainer
    for _, child in ipairs(container and { container:GetChildren() } or {}) do
        if isType(child, "Button") then skinPlainButton(child) end
    end
    if frame.ExtraButton then skinPlainButton(frame.ExtraButton) end
    if frame.EditBox then skinEditBox(frame.EditBox) end
end

-- The Esc menu: metal border and title ribbon off, its red buttons flat.
local function menu(frame)
    clear(frame.Border) clear(frame.Bg)
    -- the border's pieces one by one: the settings window keeps its title on the same frame
    local slice = frame.NineSlice
    if slice then
        for _, region in ipairs({ slice:GetRegions() }) do
            if isType(region, "Texture") then clear(region)
            elseif isType(region, "FontString") then UI.Color(region, STYLE.heading) end
        end
    end
    skinClose(frame.ClosePanelButton)
    plate(frame, STYLE.bg, 1, nil, STYLE.trim, 0.8)
    local header = frame.Header
    local width = frame:GetWidth()
    -- a narrow menu: the large title on a brush stroke at its top (a wide window keeps its own title)
    if header and header.Text and not UI.Secret(width) and width and width < 420 then
        clear(header.LeftBG) clear(header.CenterBG) clear(header.RightBG)
        Skin.Heading(frame, header.Text)
    elseif header then
        clear(header.LeftBG) clear(header.CenterBG) clear(header.RightBG)
        if header.Text then
            header.Text:SetTextColor(0.96, 0.87, 0.67)
            Skin.Heading(header, header.Text)
        end
    end
    walk(frame, {}, 0)
end

-- A tooltip: only its backdrop. A tooltip set inside another has none, then ours is hidden too.
local function tooltip(frame)
    local slice = frame.NineSlice
    if not slice then return end
    slice:SetAlpha(0)
    -- clear with alpha instead of Hide so the game's frame layout/state isn't disturbed
    if slice.Center then clear(slice.Center) end
    local made = plate(frame, STYLE.bg, 0.97, nil, STYLE.trim, 0.6)
    for _, edge in ipairs(made.edges) do edge:SetAlpha(0) end -- a flat card, no line round it
    local shown = slice:IsShown()
    made:SetShown(shown)
    if frame.CloseButton then skinClose(frame.CloseButton) end
end

-- The world and flight maps: the metal round the map off, a flat plate behind it. The map itself is not walked.
local function map(frame)
    local border = frame.BorderFrame or frame
    clear(border.NineSlice) clear(border.Bg) clear(border.TopTileStreaks) clear(border.PortraitContainer)
    clear(border.Underlay)
    if border.CloseButton then skinClose(border.CloseButton) end
    title(border)
    plate(frame, STYLE.bg, 1, nil, STYLE.trim, 0.8)
    local log = frame == _G.WorldMapFrame and _G.QuestMapFrame
    if log and log:IsShown() then walk(log, { ink = true, hide = QUEST_HIDE_PAT }, 1) end
end

-- four lines just outside a picture
local function around(frame, region, color, alpha)
    local edges = {}
    for i = 1, 4 do
        edges[i] = frame:CreateTexture(nil, "OVERLAY")
        UI.Paint(edges[i], color, alpha)
    end
    local top, bottom, left, right = edges[1], edges[2], edges[3], edges[4]
    top:SetPoint("BOTTOMLEFT", region, "TOPLEFT", -1, 0) top:SetPoint("BOTTOMRIGHT", region, "TOPRIGHT", 1, 0) top:SetHeight(1)
    bottom:SetPoint("TOPLEFT", region, "BOTTOMLEFT", -1, 0) bottom:SetPoint("TOPRIGHT", region, "BOTTOMRIGHT", 1, 0) bottom:SetHeight(1)
    left:SetPoint("TOPRIGHT", region, "TOPLEFT") left:SetPoint("BOTTOMRIGHT", region, "BOTTOMLEFT") left:SetWidth(1)
    right:SetPoint("TOPLEFT", region, "TOPRIGHT") right:SetPoint("BOTTOMLEFT", region, "BOTTOMRIGHT") right:SetWidth(1)
    return edges
end

-- The minimap: square, a thin line round it. Addons that put buttons round it ask GetMinimapShape.
local function minimap(frame)
    if not plates[frame] then
        plates[frame] = { edges = around(frame, frame, STYLE.trim) }
        frame:SetMaskTexture(UI.WHITE)
        GetMinimapShape = function() return "SQUARE" end
    end
    clear(_G.MinimapCompassTexture)
    local top = _G.MinimapCluster and MinimapCluster.BorderTop
    if top then
        clear(top)
        if top.CreateTexture then plate(top, STYLE.field, 0.9, nil, STYLE.trim, 0.5) end
    end
end

-- Buffs and debuffs in the corner: the icons trimmed and lined. A debuff keeps the game's coloured ring.
local AURA_EDGE = { 0, 0, 0 }
local function auras(frame)
    for _, aura in ipairs(frame.auraFrames or {}) do
        local icon = aura.Icon
        if icon and icon.SetTexCoord and not done[icon] and not (aura.IsForbidden and aura:IsForbidden()) then
            done[icon] = true
            icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            if frame ~= _G.DebuffFrame then around(aura, icon, AURA_EDGE) end
        end
    end
end

-- One clock of our own looks at the open windows. Deliberately no script on the game's frames, not even OnShow on a
-- child of them: it would run inside the game's own opening of the window and taint what follows.
local windows = {} -- the game frames to dress: { frame, parts, shown, slow }
-- never closed, so dressing them as often as a window would go on for the whole session
local SLOW = { Minimap = true, BuffFrame = true, DebuffFrame = true }
local SLOW_EVERY = 1
-- for this long after a window opens, after a click and when its contents arrive, it is dressed often: on the first
-- frames, so the game's own look is not seen before ours, then every GAP, and once more at the end
local BURST = 0.4
local QUICK = 2 -- frames dressed one by one after the opening, the click or the event
local GAP = 0.05
local LATE = { "MERCHANT_SHOW", "MERCHANT_UPDATE", "MAIL_SHOW", "MAIL_INBOX_UPDATE", "AUCTION_HOUSE_SHOW",
    "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED",
    "OWNED_AUCTIONS_UPDATED" }
local seenErrors = {}
local function reportError(err)
    local key = tostring(err)
    if seenErrors[key] then return end
    seenErrors[key] = true
    geterrorhandler()(err)
end

local function isMouseOver(frame)
    if frame.IsMouseOver then return frame:IsMouseOver() end
    return MouseIsOver and MouseIsOver(frame)
end

local bursting = 0 -- what is left of the newest burst; without one an idle frame leaves the windows alone
local clock = CreateFrame("Frame")
local wait, slowWait = 0, 0
local clockActive = false

local function hurry(window)
    window.burst, window.quick, window.since = BURST, QUICK, 0
    bursting = BURST
end

-- the game's gold glow round the window the controller is in is shaped for its metal frame, not for ours
local function noGlow(frame)
    local glow = frame.GetFocusFrameGlow and frame:GetFocusFrameGlow()
    if not glow then return end
    if glow.GlowTexture then glow.GlowTexture:Hide() end
    if glow.HeaderGlowTexture then glow.HeaderGlowTexture:Hide() end
end

local function onClockUpdate(_, elapsed)
    wait = wait + elapsed
    local due = wait >= EVERY
    if due then wait = 0 end
    slowWait = slowWait + elapsed
    local slowDue = slowWait >= SLOW_EVERY
    if slowDue then slowWait = 0 end
    local hurried = bursting > 0
    if hurried then
        bursting = math.max(0, bursting - elapsed)
    elseif not due and not slowDue then
        return
    end
    for _, window in ipairs(windows) do
        local step = false -- a burst's own pass
        if window.burst > 0 then
            window.burst = math.max(0, window.burst - elapsed)
            window.since = window.since + elapsed
            step = window.quick > 0 or window.since >= GAP or window.burst == 0
            window.quick = math.max(0, window.quick - 1)
        end
        local shown = window.frame:IsVisible() and true or false
        -- at once when it opens, then now and again for what the game adds as it is used
        local now = due or step
        if window.slow then now = slowDue end
        if shown and not window.shown and not window.slow then
            hurry(window)
            now = true
        end
        if shown and (now or not window.shown) then
            window.since = 0
            local ok, err = pcall(window.parts.dress or dress, window.frame, window.parts)
            if not ok then reportError(err) end
            if not window.parts.dress then UI.Try(noGlow, window.frame) end
            if window.parts.tabs and not InCombatLockdown() then UI.Try(shoulder, window.frame) end
        elseif not shown and window.shown and owner == window.frame then
            release()
        end
        window.shown = shown
    end
end

local function wakeClock()
    if clockActive or #windows == 0 then return end
    clockActive = true
    clock:SetScript("OnUpdate", onClockUpdate)
end

-- the last moment bindings can change before a fight
clock:RegisterEvent("PLAYER_REGEN_DISABLED")
clock:RegisterEvent("GLOBAL_MOUSE_UP")
for _, event in ipairs(LATE) do pcall(clock.RegisterEvent, clock, event) end
clock:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then return release() end
    if event == "GLOBAL_MOUSE_UP" then
        -- only burst the visible window actually under the cursor
        for _, window in ipairs(windows) do
            if not window.slow and window.frame:IsVisible() and isMouseOver(window.frame) then
                hurry(window)
            end
        end
        return
    end
    bursting = BURST -- a window this event opens is seen on the next frame
    for _, window in ipairs(windows) do
        if not window.slow then hurry(window) end
    end
end)

local function apply(name, opts)
    local frame = _G[name]
    if not frame then return end
    for _, window in ipairs(windows) do
        -- a module's own dresser (Skin.Frame) has an entry of its own: options added to it would never be read
        if window.frame == frame and not window.parts.dress then
            window.parts[#window.parts + 1] = opts
            window.parts.shared = appendList(window.parts.shared, opts.shared)
            window.parts.tabs = window.parts.tabs or opts.tabs
            window.parts.primaryResolved = nil
            window.parts.own = nil
            window.shown = false
            return
        end
    end
    windows[#windows + 1] = { frame = frame, burst = 0, quick = 0, since = 0,
        parts = { opts, shared = appendList(nil, opts.shared), tabs = opts.tabs } }
    wakeClock()
end

-- a frame the game loads later is taken when it arrives: one shared listener
local pendingWait = {}
local waiter = CreateFrame("Frame")
waiter:SetScript("OnEvent", function(self)
    -- (taken out first: what runs here may wait for another frame, which adds to the table)
    local ready = {}
    for name, list in pairs(pendingWait) do
        if _G[name] then ready[name] = list end
    end
    for name in pairs(ready) do pendingWait[name] = nil end
    for _, list in pairs(ready) do
        for _, fn in ipairs(list) do UI.Try(fn) end
    end
    if not next(pendingWait) then self:UnregisterEvent("ADDON_LOADED") end
end)

local function whenThere(name, fn)
    if _G[name] then return fn() end
    local list = pendingWait[name]
    if not list then
        list = {}
        pendingWait[name] = list
    end
    list[#list + 1] = fn
    waiter:RegisterEvent("ADDON_LOADED")
end

-- for the window files: the same dressing of single controls
Skin.Button, Skin.PlainButton, Skin.Tab, Skin.EditBox = skinButton, skinPlainButton, skinTab, skinEditBox
Skin.Close, Skin.Border, Skin.Walk = skinClose, stripBorder, walk
Skin.Check, Skin.Primary, Skin.SideTab = skinCheck, primary, skinSideTab
Skin.When = whenThere -- runs a function once the game's frame of that name exists

-- opts: hide / fade / tint = pieces of texture names (gone, faint, darkened), ink = text written for parchment is made
-- light, art = the header band's painting ("inn" / "hall") with face = "npc" / "player", primary = names of the
-- window's main button, tabs = LB / RB step through the window's tabs (the game's cursor does not), part = the page of the window
-- this is about, shared = all its pages, centred = the title in the middle over a flat top.
function Skin.Window(name, opts)
    whenThere(name, function() apply(name, opts) end)
end

-- the frames that are not the portrait kind, each dressed its own way
local KINDS = { popup = popup, menu = menu, tooltip = tooltip, map = map,
    minimap = minimap, auras = auras }
function Skin.Frame(name, kind)
    whenThere(name, function()
        -- a module may hand in a dresser of its own
        windows[#windows + 1] = { frame = _G[name], slow = SLOW[name], burst = 0, quick = 0, since = 0,
            parts = { dress = type(kind) == "function" and kind or KINDS[kind] } }
        wakeClock()
    end)
end
