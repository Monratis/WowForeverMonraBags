-- The painted frame of our own windows: a torn canvas, a picture in a ring beside the title, a gold stroke under
-- it (docs/ART_DIRECTION.md). Given to Kit.Window as `dress`. Positions are measured from a window's top left corner.
local UI = MonraUI.UI
local P = UI.Painted

local Shell = {}
UI.Shell = Shell

local MEDIA = "Interface\\AddOns\\MonraUI\\media\\"
local FLAT = "Interface\\Buttons\\WHITE8x8"
local ROUND = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
local BRUSH = { 0.78, 0.58, 0.28 }
Shell.ROUND, Shell.BRUSH, Shell.DIM = ROUND, BRUSH, { 0.44, 0.45, 0.50 }

-- a texture of ours (or any file, given with its path), tinted
function Shell.img(parent, file, x, y, width, height, tint, alpha, layer, sub)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
    t:SetTexture(type(file) == "string" and not file:find("\\") and MEDIA .. file or file)
    t:SetVertexColor(tint and tint[1] or 1, tint and tint[2] or 1, tint and tint[3] or 1, alpha or 1)
    if x then P.place(t, parent, x, y, width, height) end
    return t
end
local img = Shell.img

function Shell.words(parent, size, x, y, color, head, width, justify)
    local text = P.words(parent, size, color, head, justify)
    P.place(text, parent, x, y)
    if width then text:SetWidth(width) end
    return text
end

-- a gold line that runs out to the right
function Shell.rule(parent, alpha)
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetTexture(FLAT)
    local c = P.GOLD
    line:SetGradient("HORIZONTAL", CreateColor(c[1], c[2], c[3], alpha), CreateColor(c[1], c[2], c[3], 0))
    line:SetHeight(1)
    return line
end

-- the dark rounded ground a list or a field lies on
function Shell.ground(parent, x, y, width, height, alpha, sub)
    local back = P.slice(parent, "box6.tga", 9, "BACKGROUND", sub or 1)
    P.place(back, parent, x, y, width, height)
    back:SetVertexColor(0.015, 0.018, 0.028, alpha or 0.6)
    return back
end

-- the light and the bar of the picked row of a list
function Shell.picked(row)
    local glow = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    glow:SetAllPoints()
    P.fade(glow, "HORIZONTAL", 0.24, 0.02)
    local bar = row:CreateTexture(nil, "BORDER")
    bar:SetColorTexture(P.CREAM[1], P.CREAM[2], P.CREAM[3], 1)
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("BOTTOMLEFT")
    bar:SetWidth(2)
    return { SetShown = function(_, shown)
        glow:SetShown(shown)
        bar:SetShown(shown)
    end }
end

-- a place for an icon: glow lights it up, edge is its outline (tinted by the window)
function Shell.slot(place)
    local glow = P.slice(place, "box6.tga", 9, "BACKGROUND", -2)
    glow:SetPoint("TOPLEFT", -5, 5)
    glow:SetPoint("BOTTOMRIGHT", 5, -5)
    glow:SetVertexColor(P.GOLD[1], P.GOLD[2], P.GOLD[3], 0.75)
    local back = P.slice(place, "box4.tga", 6, "BACKGROUND", 0)
    back:SetAllPoints()
    back:SetVertexColor(0.015, 0.018, 0.03, 0.95)
    local edge = P.slice(place, "box4line.tga", 6, "OVERLAY", -1)
    edge:SetAllPoints()
    edge:SetVertexColor(P.GOLD[1], P.GOLD[2], P.GOLD[3], 0.35)
    return glow, edge
end

-- a section name on a stroke with its line: :Set(words) , :Place(x, y, width)
function Shell.section(parent)
    local stroke = img(parent, "brush.tga", nil, nil, nil, nil, BRUSH, 0.65, "ARTWORK")
    local head = P.words(parent, 13, P.CREAM, true)
    local line = Shell.rule(parent, 0.6)
    line:SetPoint("LEFT", head, "RIGHT", 8, 0)
    local section = {}
    function section.Place(_, x, y, width)
        P.place(stroke, parent, x, y + 1, 130, 15)
        P.place(head, parent, x + 8, y + 2)
        line:SetPoint("RIGHT", parent, "TOPLEFT", x + width, -y - 9)
    end
    function section.Set(_, words) head:SetText(words) end
    return section
end

---------------------------------------------------------------------------
-- What stands in the ring
---------------------------------------------------------------------------
local function dot(window, x, y, width, height, color, sub)
    return img(window, ROUND, x, y, width, height, color or P.GOLD, 1, "BORDER", sub or 1)
end

local EMBLEMS = {
    pad = function(window)
        local function part(x, y, width, height, margin)
            local piece = P.slice(window, "round.tga", margin, "BORDER", 1)
            P.place(piece, window, x, y, width, height)
            piece:SetVertexColor(P.GOLD[1], P.GOLD[2], P.GOLD[3])
        end
        part(17, 25, 32, 17, 8)
        part(17, 32, 12, 17, 6)
        part(37, 32, 12, 17, 6)
        for _, at in ipairs({ { 25, 33 }, { 40, 30 }, { 43, 36 } }) do
            dot(window, at[1] - 2, at[2] - 2, 4, 4, { 0.05, 0.055, 0.08 }, 2)
        end
    end,
    -- the ring is left empty: the window puts its own picture there
    picture = function() end,
    people = function(window)
        for _, head in ipairs({ { 20, 18, 14 }, { 34, 22, 12 } }) do
            local x, y, size = head[1], head[2], head[3]
            dot(window, x, y, size, size)
            local body = P.slice(window, "round.tga", 7, "BORDER", 1)
            P.place(body, window, x - 3, y + size + 1, size + 6, size - 2)
            body:SetVertexColor(P.GOLD[1], P.GOLD[2], P.GOLD[3])
        end
    end,
    glass = function(window)
        dot(window, 20, 19, 22, 22)
        dot(window, 24, 23, 14, 14, { 0.03, 0.04, 0.06 }, 2)
        local handle = window:CreateLine(nil, "BORDER", nil, 1)
        handle:SetThickness(5)
        handle:SetColorTexture(P.GOLD[1], P.GOLD[2], P.GOLD[3], 1)
        handle:SetStartPoint("TOPLEFT", window, 37, -36)
        handle:SetEndPoint("TOPLEFT", window, 46, -45)
    end,
    paw = function(window)
        dot(window, 24, 31, 19, 17)
        for _, toe in ipairs({ { 18, 27 }, { 24, 19 }, { 35, 19 }, { 42, 27 } }) do
            dot(window, toe[1], toe[2], 8, 10)
        end
    end,
    flight = function(window) img(window, "map-flight.tga", 17, 17, 32, 32, nil, 1, "BORDER", 1) end,
    book = function(window)
        for _, x in ipairs({ 18, 35 }) do
            local page = P.slice(window, "round.tga", 5, "BORDER", 1)
            P.place(page, window, x, 21, 14, 24)
            page:SetVertexColor(P.GOLD[1], P.GOLD[2], P.GOLD[3])
        end
    end,
}

function Shell.ring(window, emblem)
    img(window, ROUND, 8, 8, 50, 50, { 0.03, 0.04, 0.06 }, 0.95, "BORDER", 0)
    EMBLEMS[emblem](window)
    img(window, "ring.tga", 2, 2, 62, 62, nil, 1, "ARTWORK", 0)
end

-- the cross in the corner
function Shell.close(window, x, y)
    local close = CreateFrame("Button", nil, window)
    P.place(close, window, x, y, 30, 30)
    local cross = P.words(close, 20, P.MUTED, false, "CENTER")
    cross:SetPoint("CENTER")
    cross:SetText("×")
    close:SetScript("OnEnter", function() P.color(cross, P.TEXT) end)
    close:SetScript("OnLeave", function() P.color(cross, P.MUTED) end)
    close:SetScript("OnClick", function() window:Hide() end)
    close.padSkip = true -- B closes
    window.close = close
    return close
end

local function canvas(window, file)
    local back = img(window, file or "canvas.tga", nil, nil, nil, nil, nil, 1, "BACKGROUND", -8)
    local rim = file == "canvas_wide.tga" and 24 or 8
    back:SetPoint("TOPLEFT", -rim, rim)
    back:SetPoint("BOTTOMRIGHT", rim, -rim)
end
Shell.canvas = canvas

-- the header for a window `width` wide; window.title and window.sub take the words
function Shell.head(window, width, emblem, file)
    canvas(window, file)
    Shell.ring(window, emblem)
    img(window, "brush.tga", 66, 29, 250, 21, BRUSH, 0.75, "BORDER")
    window.title = Shell.words(window, 22, 74, 14, P.TEXT, true, width - 120)
    window.sub = Shell.words(window, 11, 74, 48, P.MUTED, false, width - 100)
    Shell.close(window, width - 38, 10)
    window.tabs = {}
end

-- for Kit.Window's opts.dress: one page, no tabs
function Shell.dress(emblem, file)
    return function(window) Shell.head(window, window:GetWidth(), emblem, file) end
end
