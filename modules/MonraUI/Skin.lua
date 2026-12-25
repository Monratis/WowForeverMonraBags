-- The game's own windows in Monra UI's look. Only the art changes: the frames, their buttons and what they do stay
-- the game's, so combat, the controller and other addons work as without us. Nothing is moved or replaced, no script
-- is set on the game's frames and no field is written on them.
local F = MonraUI
local UI = F.UI
local STYLE = UI.STYLE
local Skin = {}
local unpack = unpack or table.unpack
UI.Skin = Skin

local done = setmetatable({}, { __mode = "k" }) -- frame or region -> what we made for it
local EVERY = 0.2 -- the game fills its windows as they are used: look again this often while one is open

local function paintEdges(edges, color)
    for _, edge in ipairs(edges) do UI.Paint(edge, color) end
end

-- Four surfaces, lit from above: the window (stone and a drop shadow), the sunken well, the card and the control.
-- The colours a caller hands to plate() say which: the window's ground, the field, the panel with a trim line.
local WHITE = UI.WHITE

local ours = setmetatable({}, { __mode = "k" }) -- what we drew: never swept away with the game's art
Skin.Ours = ours
local function mine(...)
    for i = 1, select("#", ...) do ours[(select(i, ...))] = true end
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
    if not width or UI.Secret(width) then width = 120 end
    local justify = text.GetJustifyH and text:GetJustifyH() or "CENTER"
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
    local on = width > 0 and text:IsShown() and true or false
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
    if not (row and row.CreateTexture) or bands[row] then return end
    local t = row:CreateTexture(nil, "BACKGROUND", nil, -4)
    bands[row] = t
    mine(t)
    t:SetTexture(UI.WHITE)
    inset = inset or 1
    t:SetPoint("TOPLEFT", inset, -1)
    t:SetPoint("BOTTOMRIGHT", -inset, 1)
    t:SetGradient("HORIZONTAL", CreateColor(1, 1, 1, 0.09), CreateColor(1, 1, 1, 0.01))
end

local PLATE = {}
PLATE.__index = PLATE
function PLATE:Each(fn)
    fn(self.bg)
    for _, t in ipairs(self.shades) do fn(t) end
    for _, t in ipairs(self.edges) do fn(t) end
end
function PLATE:SetShown(on) self:Each(function(t) t:SetShown(on) end) end
function PLATE:SetAlpha(a) self:Each(function(t) t:SetAlpha(a) end) end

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
    local pieces = { paint, glow }
    local light = shade(frame, -6, 1, 0, 0.035)
    light:SetPoint("TOPLEFT", made.bg)
    light:SetPoint("TOPRIGHT", made.bg)
    light:SetHeight(120)
    local dark = shade(frame, -6, 0, 0.45, 0)
    dark:SetPoint("TOPLEFT", made.bg, "LEFT")
    dark:SetPoint("BOTTOMRIGHT", made.bg)
    made.shades = { light, dark }
    for _, piece in ipairs(pieces) do made.shades[#made.shades + 1] = piece end
    for _, e in ipairs({
        { "BOTTOMLEFT", "TOPLEFT", "BOTTOMRIGHT", "TOPRIGHT", "VERTICAL", 0.5, 0 },
        { "TOPLEFT", "BOTTOMLEFT", "TOPRIGHT", "BOTTOMRIGHT", "VERTICAL", 0, 0.5 },
        { "TOPRIGHT", "TOPLEFT", "BOTTOMRIGHT", "BOTTOMLEFT", "HORIZONTAL", 0, 0.5 },
        { "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT", "HORIZONTAL", 0.5, 0 },
    }) do
        local t = shade(frame, -8, 0, e[6], e[7], e[5])
        t:SetPoint(e[1], made.bg, e[2])
        t:SetPoint(e[3], made.bg, e[4])
        if e[5] == "VERTICAL" then t:SetHeight(8) else t:SetWidth(8) end
        made.shades[#made.shades + 1] = t
    end
end

local function plate(frame, color, alpha, inset, line, lineAlpha)
    local made = done[frame]
    if made and made.bg then return made end
    made = setmetatable(made or {}, PLATE)
    done[frame] = made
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

-- our button art on one of the game's buttons
local function dressButton(b)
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
    local on = not b.IsEnabled or b:IsEnabled()
    made.art.Set(on and (primary[b] and "buttonmain" or "button") or "buttonoff")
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
local function skinButton(b)
    if not done[b] then
        clear(b.Left) clear(b.Middle) clear(b.Right) clear(b.Center)
        hoverWash(b, dressButton(b))
    end
    paintButton(b)
end

-- a tab: the game shows the *Active slices on the picked one; our button art, the picked one in gold
local function skinTab(tab)
    local made = done[tab]
    if not made then
        for _, key in ipairs({ "Left", "Middle", "Right", "LeftActive", "MiddleActive", "RightActive",
            "LeftHighlight", "MiddleHighlight", "RightHighlight" }) do
            clear(tab[key])
        end
        made = { art = UI.ButtonArt(tab) }
        done[tab] = made
        for _, t in ipairs(made.art.slices) do mine(t) end
    end
    local picked = tab.LeftActive and tab.LeftActive:IsShown() and true or false
    local label = tab.GetFontString and tab:GetFontString()
    if label then
        if picked then label:SetTextColor(0.96, 0.89, 0.72) else UI.Color(label, STYLE.dim) end
    end
    if made.picked ~= picked then
        made.picked = picked
        made.art.Set(picked and "buttonmain" or "button")
    end
end

local checks = setmetatable({}, { __mode = "k" }) -- check box -> its plate and tick

local function isCheck(frame)
    if not isType(frame, "CheckButton") or frame.Icon or frame.icon then return false end
    local w, h = frame:GetSize()
    return w and w > 8 and w <= 34 and math.abs(w - h) < 6
end

local function skinCheck(b)
    local made = checks[b]
    if not made then
        made = {}
        checks[b] = made
        local size = math.min(16, b:GetWidth() - 4)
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
    for _, get in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetCheckedTexture", "GetDisabledCheckedTexture" }) do
        clear(b[get] and b[get](b))
    end
    local on, ticked = b:IsEnabled(), b:GetChecked() and true or false
    UI.Paint(made.box, ticked and STYLE.strong or STYLE.field, 1)
    for _, edge in ipairs(made.edges) do UI.Paint(edge, STYLE.edge, on and 1 or 0.5) end
    made.tick:SetShown(ticked)
    made.tick:SetAlpha(on and 1 or 0.5)
end

local function skinEditBox(box)
    if done[box] or not ((box.Left and box.Right) or box.NineSlice) then return end
    clear(box.Left) clear(box.Middle) clear(box.Right) clear(box.NineSlice)
    plate(box, STYLE.field)
end

-- a button drawn as one picture (the confirmation boxes): the game may put the art back, so cleared each look
local function skinPlainButton(b)
    for _, get in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture" }) do
        clear(b[get] and b[get](b))
    end
    if not done[b] then
        hoverWash(b, dressButton(b))
    end
    paintButton(b)
end

local function skinClose(b)
    if not b or done[b] then return end
    for _, get in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture", "GetHighlightTexture" }) do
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

-- the metal frame of a window or of an inset in it
local function stripBorder(frame)
    local slice = frame.NineSlice
    if type(slice) == "table" and slice.SetAlpha then slice:SetAlpha(0) end
end

local function matches(region, list)
    local art = region.GetAtlas and region:GetAtlas()
    if type(art) ~= "string" then art = region.GetTexture and region:GetTexture() end
    if type(art) ~= "string" and type(art) ~= "number" then return false end
    art = tostring(art):lower()
    for _, pattern in ipairs(list) do
        if art:find(pattern, 1, true) then return true end
    end
    return false
end

-- dark ink was written for parchment: on our panels it turns into the theme's light text
local function lighten(text)
    local words = text:GetText()
    if words and not UI.Secret(words) and words:find("|cff000000", 1, true) then
        -- black written into the text itself (quest titles in a conversation): drop it, the font's colour shows
        text:SetText((words:gsub("|cff000000(.-)|r", "%1")))
    end
    local r, g, b = text:GetTextColor()
    if r and not UI.Secret(r) and math.max(r, g, b) < 0.5 and 0.2126 * r + 0.7152 * g + 0.0722 * b < 0.3 then
        local _, size = text:GetFont()
        UI.Color(text, (size or 0) >= 15 and STYLE.heading or STYLE.text) -- big ink is a heading
        text:SetShadowColor(0, 0, 0, 1)
    end
end

-- the game's gold lettering takes the theme's heading colour
local function gild(text)
    local r, g, b = text:GetTextColor()
    if r and not UI.Secret(r) and r > 0.98 and math.abs(g - 0.82) < 0.02 and b < 0.02 then
        UI.Color(text, STYLE.heading)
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

local function regions(frame, opts)
    local button = isType(frame, "Button") -- (its lettering changes with the pointer: the game's)
    for _, region in ipairs({ frame:GetRegions() }) do
        local kind = region:GetObjectType()
        if kind == "Texture" then
            if opts.tint and matches(region, opts.tint) then
                region:SetDesaturated(true)
                region:SetVertexColor(0.3, 0.3, 0.34)
            elseif opts.hide and matches(region, opts.hide) then
                region:SetAlpha(0)
            elseif opts.fade and matches(region, opts.fade) then
                region:SetAlpha(0.3)
            elseif matches(region, { "minimal-scrollbar-arrow" }) then
                region:SetAlpha(0)
            elseif matches(region, { "minimal-scrollbar-track" }) then
                region:SetAlpha(0.25)
            elseif matches(region, { "minimal_sliderbar", "minimal-scrollbar-thumb" }) then
                region:SetDesaturated(true)
                UI.Tint(region, STYLE.muted or STYLE.edge, 1)
            elseif matches(region, GONE) then
                region:SetAlpha(0)
                -- a dropdown loses its art and gets the control's plate
                if button and matches(region, { "common-dropdown" }) then plate(frame, STYLE.panel, nil, 2, STYLE.trim) end
            elseif matches(region, CONTROLS) then
                region:SetDesaturated(true)
                UI.Tint(region, matches(region, { "selected" }) and STYLE.trim or STYLE.edge, 1)
            end
        elseif kind == "FontString" then
            if opts.ink then lighten(region) end
            if not button then gild(region) end
        end
    end
end

-- text written into a box or a page of its own (a letter's body) is not a region: coloured through the widget
local function inkBody(frame)
    if isType(frame, "EditBox") then
        local r, g, b = frame:GetTextColor()
        if r and not UI.Secret(r) and math.max(r, g, b) < 0.5 then
            frame:SetTextColor(STYLE.text[1], STYLE.text[2], STYLE.text[3])
        end
    elseif isType(frame, "SimpleHTML") then
        local c = STYLE.text
        for _, tag in ipairs({ "p", "h1", "h2", "h3" }) do frame:SetTextColor(tag, c[1], c[2], c[3]) end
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
    local t = frame:CreateTexture(nil, "BACKGROUND", nil, -5)
    mine(t)
    if art.atlas then
        if not C_Texture.GetAtlasInfo(art.atlas) then return end
        t:SetAtlas(art.atlas)
    else
        t:SetTexture(art.file)
        t:SetTexCoord(unpack(art.coords or { 0, 1, 0, 1 }))
    end
    t:SetPoint("BOTTOMLEFT", 1, 1)
    t:SetPoint("BOTTOMRIGHT", -1, 1)
    if art.height then t:SetHeight(art.height) else t:SetPoint("TOPLEFT", 1, -1) end
    t:SetDesaturated(true)
    t:SetGradient("VERTICAL", CreateColor(1, 1, 1, alpha), CreateColor(1, 1, 1, art.height and 0 or alpha * 0.35))
    return t
end

local function walk(frame, opts, depth)
    regions(frame, opts)
    -- the rows of any list: a bar under each
    local target = frame.ScrollTarget
    if target and target.GetChildren then
        for _, row in ipairs({ target:GetChildren() }) do
            local h = row:GetHeight()
            if h and not UI.Secret(h) and h >= 14 and h <= 60 and isType(row, "Button") then Skin.Band(row) end
        end
    end
    if opts.ink then inkBody(frame) end
    if depth > 0 and frame.CloseButton then skinClose(frame.CloseButton) end
    if depth > 0 then
        if frame.LeftActive and frame.Left then
            skinTab(frame)
        elseif frame.Left and (frame.Middle or frame.Center) and frame.Right and isType(frame, "Button") then
            skinButton(frame)
        elseif isType(frame, "EditBox") then
            skinEditBox(frame)
        elseif frame.SelectedTexture and frame.Icon and frame.Background then
            skinSideTab(frame)
        elseif isCheck(frame) then
            skinCheck(frame)
        elseif frame.NineSlice and frame.NineSlice.IsShown and frame.NineSlice:IsShown() then
            stripBorder(frame)
            clear(frame.Bg)
            local parent = frame:GetParent()
            local w, h = frame:GetSize()
            local pw, ph
            if parent then pw, ph = parent:GetSize() end
            if not (w and pw) or UI.Secret(w) or pw - w >= 8 or ph - h >= 8 then plate(frame, STYLE.field, 0.7) end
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
local function largeTitle(frame, text, size, x, y)
    local ours = titles[text]
    if not ours then
        ours = frame:CreateFontString(nil, "OVERLAY")
        ours:SetFont(STANDARD_TEXT_FONT, size, "")
        ours:SetTextColor(0.91, 0.91, 0.93)
        ours:SetShadowColor(0, 0, 0, 1)
        ours:SetShadowOffset(1, -1)
        ours:SetJustifyH("LEFT")
        ours:SetWordWrap(false)
        ours:SetPoint("TOPLEFT", frame, "TOPLEFT", x, y)
        titles[text] = ours
        -- hooks only: the game goes on writing its own, unseen
        hooksecurefunc(text, "SetText", function(_, words) ours:SetText(words) end)
        hooksecurefunc(text, "SetFormattedText", function(self) ours:SetText(self:GetText()) end)
    end
    text:SetAlpha(0)
    ours:SetText(text:GetText() or "")
end

local function title(frame)
    local container = frame.TitleContainer
    local text = (container and container.TitleText) or frame.TitleText
    if not text then return end
    local width = frame:GetWidth()
    local narrow = width and not UI.Secret(width) and width < 420
    -- (high in the band: the game's own search boxes and choices start some 26 down)
    largeTitle(frame, text, narrow and 16 or 18, 16, -6)
end

-- The paintings of the header band, all in the client: a file, or an atlas and the strip of it that is shown.

-- parts: what each module asked for. The window's own frame is dressed once; a `part` (a page of a window two
-- modules share) only by the module that owns it.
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
    end
    title(frame)
    local own = { skip = {} }
    for _, opts in ipairs(parts) do
        for _, name in ipairs(opts.primary or {}) do
            local b = _G
            for key in name:gmatch("[^%.]+") do b = b and b[key] end
            if b then primary[b] = true end
        end
    end
    for _, key in ipairs(parts.shared or {}) do
        if frame[key] then own.skip[frame[key]] = true end
    end
    for _, opts in ipairs(parts) do
        if not opts.part then
            own.hide, own.fade, own.tint, own.ink = opts.hide, opts.fade, opts.tint, opts.ink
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
        if type(tab) == "table" and not seen[tab] and tab.LeftActive and tab:IsShown() and tab:GetLeft() then
            seen[tab] = true
            list[#list + 1] = tab
        end
    end
    for i = 1, frame.numTabs or (frame.Tabs and #frame.Tabs) or 0 do
        add((frame.Tabs and frame.Tabs[i]) or _G[(frame:GetName() or "") .. "Tab" .. i])
    end
    -- tabs another addon hung in the same row (Auctionator)
    local row = list[1] and list[1]:GetTop()
    if row then
        local function near(parent, depth)
            for _, child in ipairs({ parent:GetChildren() }) do
                if not (child.IsForbidden and child:IsForbidden()) then
                    if child.LeftActive and child:GetTop() and math.abs(child:GetTop() - row) < 12 then add(child) end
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

local made = setmetatable({}, { __mode = "k" }) -- tab -> key -> its picture
local function picture(tab, key, point, to, x)
    made[tab] = made[tab] or {}
    local text = made[tab][key] or UI.Font(tab, 12, "CENTER")
    made[tab][key] = text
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
    local at = 1
    for i, tab in ipairs(list) do
        if tab.LeftActive:IsShown() then at = i end
    end
    local state = tostring(frame) .. at .. "/" .. #list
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
            if isType(region, "Texture") then clear(region) else UI.Color(region, STYLE.heading) end
        end
    end
    skinClose(frame.ClosePanelButton)
    plate(frame, STYLE.bg, 1, nil, STYLE.trim, 0.8)
    local header = frame.Header
    local width = frame:GetWidth()
    -- a narrow menu: the large title on a brush stroke at its top (a wide window keeps its own title)
    if header and header.Text and not UI.Secret(width) and width < 420 then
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
    -- the middle piece is coloured by the game on its own: give it the theme's ground, so it never shows as a box
    if slice.Center then slice.Center:Hide() end
    local made = plate(frame, STYLE.bg, 0.97, nil, STYLE.trim, 0.6)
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
    if log and log:IsShown() then walk(log, { ink = true, hide = { "questbg", "questlog-background" } }, 1) end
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
    if not done[frame] then
        done[frame] = { edges = around(frame, frame, STYLE.trim) }
        frame:SetMaskTexture(UI.WHITE)
        GetMinimapShape = function() return "SQUARE" end
    end
    clear(_G.MinimapCompassTexture)
    local top = _G.MinimapCluster and MinimapCluster.BorderTop
    if top then
        clear(top)
        if top.GetParent then plate(MinimapCluster.BorderTop, STYLE.field, 0.9, nil, STYLE.trim, 0.5) end
    end
end

-- Buffs and debuffs in the corner: the icons trimmed and lined. A debuff keeps the game's coloured ring.
local function auras(frame)
    for _, aura in ipairs(frame.auraFrames or {}) do
        local icon = aura.Icon
        if icon and icon.SetTexCoord and not done[icon] and not (aura.IsForbidden and aura:IsForbidden()) then
            done[icon] = true
            icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            if frame ~= _G.DebuffFrame then around(aura, icon, STYLE.trim) end
        end
    end
end

-- One clock of our own looks at the open windows. Deliberately no script on the game's frames, not even OnShow on a
-- child of them: it would run inside the game's own opening of the window and taint what follows.
local windows = {} -- the game frames to dress: { frame, parts, shown, slow }
-- never closed, so dressing them as often as a window would go on for the whole session
local SLOW = { Minimap = true, BuffFrame = true, DebuffFrame = true }
local SLOW_EVERY = 1
local clock = CreateFrame("Frame")
local wait, slowWait = 0, 0
-- the last moment bindings can change before a fight
clock:RegisterEvent("PLAYER_REGEN_DISABLED")
clock:SetScript("OnEvent", release)
clock:SetScript("OnUpdate", function(_, elapsed)
    wait = wait + elapsed
    local due = wait >= EVERY
    if due then wait = 0 end
    slowWait = slowWait + elapsed
    local slowDue = slowWait >= SLOW_EVERY
    if slowDue then slowWait = 0 end
    for _, window in ipairs(windows) do
        local shown = window.frame:IsVisible() and true or false
        -- at once when it opens, then now and again for what the game adds as it is used
        local now = due
        if window.slow then now = slowDue end
        if shown and (now or not window.shown) then
            local ok, err = pcall(window.parts.dress or dress, window.frame, window.parts)
            if not ok then geterrorhandler()(err) end
        end
        window.shown = shown
        if window.parts.tabs and not InCombatLockdown() then
            if shown then shoulder(window.frame) elseif owner == window.frame then release() end
        end
    end
end)

local function apply(name, opts)
    local frame = _G[name]
    if not frame then return end
    for _, window in ipairs(windows) do
        if window.frame == frame then
            window.parts[#window.parts + 1], window.shown = opts, false
            return
        end
    end
    windows[#windows + 1] = { frame = frame, parts = { opts, shared = opts.shared, tabs = opts.tabs } }
end

-- a frame the game loads later is taken when it arrives
local function whenThere(name, fn)
    if _G[name] then return fn() end
    local waiter = CreateFrame("Frame")
    waiter:RegisterEvent("ADDON_LOADED")
    waiter:SetScript("OnEvent", function(self)
        if not _G[name] then return end
        self:UnregisterAllEvents()
        fn()
    end)
end

-- for the window files: the same dressing of single controls
Skin.Button, Skin.PlainButton, Skin.Tab, Skin.EditBox = skinButton, skinPlainButton, skinTab, skinEditBox
Skin.Close, Skin.Border, Skin.Walk = skinClose, stripBorder, walk
Skin.Check, Skin.Primary, Skin.SideTab = skinCheck, primary, skinSideTab

-- opts: hide / fade / tint = pieces of texture names (gone, faint, darkened), ink = text written for parchment is made
-- light, art = the header band's painting ("inn" / "hall") with face = "npc" / "player", primary = names of the
-- window's main button, tabs = LB / RB step through the window's tabs (the game's cursor does not), part = the page of the window
-- this is about, shared = all its pages.
function Skin.Window(name, opts)
    whenThere(name, function() apply(name, opts) end)
end

-- the frames that are not the portrait kind, each dressed its own way
local KINDS = { popup = popup, menu = menu, tooltip = tooltip, map = map,
    minimap = minimap, auras = auras }
function Skin.Frame(name, kind)
    whenThere(name, function()
        -- a module may hand in a dresser of its own
        windows[#windows + 1] = { frame = _G[name], slow = SLOW[name],
            parts = { dress = type(kind) == "function" and kind or KINDS[kind] } }
    end)
end
