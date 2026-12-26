-- The painted look's shared pieces (the auction window and the talent window): lettering, and the quiet outlined
-- button with a soft gold light. Our own textures; positions are units measured from a top left corner.
local UI = MonraUI.UI

local P = {}
UI.Painted = P

local MEDIA = "Interface\\AddOns\\MonraUI\\media\\"
local FLAT = "Interface\\Buttons\\WHITE8x8"
P.CREAM = { 1, 0.93, 0.73 }
P.GOLD = { 0.91, 0.76, 0.38 }
P.TEXT = { 0.88, 0.86, 0.82 }
P.MUTED = { 0.59, 0.565, 0.52 }

-- GW2 UI's lettering when it is installed (never shipped with us), else the game's
local HEADLINE = { "Interface\\AddOns\\GW2_UI\\fonts\\headlines.ttf", "Fonts\\MORPHEUS.TTF" }
local BODY = { "Interface\\AddOns\\GW2_UI\\fonts\\menomonia.ttf" }
local OTHER_SCRIPTS = { ruRU = true, koKR = true, zhCN = true, zhTW = true }

-- A soft shadow, not the game's outline: at these sizes the outline runs the letters into each other.
function P.face(text, size, head)
    local set = false
    if not OTHER_SCRIPTS[GetLocale()] then
        for _, file in ipairs(head and HEADLINE or BODY) do
            local ok, done = pcall(text.SetFont, text, file, size, "")
            if ok and done ~= false then set = true break end
        end
    end
    if not set then text:SetFont(STANDARD_TEXT_FONT, size, "") end
    text:SetShadowColor(0, 0, 0, 1)
    text:SetShadowOffset(1, -1)
end

function P.color(region, c, alpha)
    region:SetTextColor(c[1], c[2], c[3], alpha or 1)
end

function P.place(region, parent, x, y, width, height, point)
    region:ClearAllPoints()
    region:SetPoint(point or "TOPLEFT", parent, "TOPLEFT", x, -y)
    if width then region:SetSize(width, height) end
    return region
end

function P.words(parent, size, color, head, justify)
    local text = parent:CreateFontString(nil, "OVERLAY")
    P.face(text, size, head)
    text:SetJustifyH(justify or "LEFT")
    text:SetWordWrap(false)
    P.color(text, color or P.TEXT)
    return text
end

-- a small drawn "v" or "^": the game's fonts have no such signs
function P.chevron(parent, up, color)
    local mark = CreateFrame("Frame", nil, parent)
    mark:SetSize(9, 6)
    if mark.CreateLine then
        for i = 1, 2 do
            local line = mark:CreateLine(nil, "OVERLAY")
            line:SetThickness(1.5)
            line:SetColorTexture(color[1], color[2], color[3], 1)
            local x = i == 1 and 0 or 9
            line:SetStartPoint("BOTTOMLEFT", mark, x, up and 0 or 6)
            line:SetEndPoint("BOTTOMLEFT", mark, 4.5, up and 6 or 0)
        end
    end
    return mark
end

---------------------------------------------------------------------------
-- Rounded boxes and the light inside them
---------------------------------------------------------------------------
function P.slice(parent, file, margin, layer, sub)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(MEDIA .. file)
    if t.SetTextureSliceMargins then t:SetTextureSliceMargins(margin, margin, margin, margin) end
    return t
end

-- gold light: clear at one end, `from` strong at the other
function P.fade(t, orientation, from, to)
    t:SetTexture(FLAT)
    t:SetGradient(orientation, CreateColor(0.84, 0.62, 0.23, from), CreateColor(0.84, 0.62, 0.23, to))
end

---------------------------------------------------------------------------
-- The button: a quiet rounded outline. The main one of a screen holds a soft gold light from the left; under the
-- mouse the light stays at the left edge and ends before the word, so the word stays readable.
---------------------------------------------------------------------------
local function paintButton(b)
    local hover = b.hover and not b.off
    local main = b.main and not b.off
    local width = b:GetWidth()
    b.light:SetShown(hover or main)
    b.floor:SetShown(main and not hover)
    if hover then
        P.fade(b.light, "HORIZONTAL", 0.75, 0)
        b.light:SetWidth(width * 0.32)
    elseif main then
        P.fade(b.light, "HORIZONTAL", 0.46, 0.05)
        b.light:SetWidth(width * 0.82 - 1)
    end
    b.line:SetShown(not hover)
    b.bold:SetShown(hover or false)
    if b.off then
        b.line:SetVertexColor(1, 1, 1, 0.13)
        b.words:SetTextColor(1, 1, 1, 0.32)
    elseif hover then
        b.bold:SetVertexColor(1, 0.886, 0.59, 1)
        b.words:SetTextColor(1, 1, 1, 1)
    elseif main then
        b.line:SetVertexColor(0.91, 0.76, 0.38, 0.8)
        P.color(b.words, P.CREAM)
    else
        b.line:SetVertexColor(1, 0.925, 0.78, 0.26)
        b.words:SetTextColor(0.9, 0.86, 0.77, 0.8)
    end
    if b.mark then b.mark:SetAlpha(b.off and 0.3 or 1) end
end

-- opts: main, size, click, mark ("down")
function P.button(parent, x, y, width, height, label, opts)
    opts = opts or {}
    local b = CreateFrame("Button", nil, parent)
    P.place(b, parent, x, y, width, height)
    local back = P.slice(b, "box4.tga", 6, "BACKGROUND", -6)
    back:SetAllPoints()
    back:SetVertexColor(0.09, 0.078, 0.07, 0.65)
    b.light = b:CreateTexture(nil, "BACKGROUND", nil, -5)
    b.light:SetPoint("TOPLEFT", 1, -1)
    b.light:SetPoint("BOTTOMLEFT", 1, 1)
    b.floor = b:CreateTexture(nil, "BACKGROUND", nil, -4)
    b.floor:SetPoint("TOPLEFT", width * 0.82, -1)
    b.floor:SetPoint("BOTTOMRIGHT", -1, 1)
    b.floor:SetColorTexture(0.84, 0.62, 0.23, 0.05)
    b.line = P.slice(b, "box4line.tga", 6, "BORDER", 0)
    b.line:SetAllPoints()
    b.bold = P.slice(b, "box4bold.tga", 6, "BORDER", 1)
    b.bold:SetAllPoints()
    b.words = P.words(b, opts.size or 13, P.TEXT, false, "CENTER")
    b.words:SetPoint("CENTER", opts.mark and -7 or 0, 0)
    b.words:SetText(label)
    if opts.mark then
        b.mark = P.chevron(b, false, P.CREAM)
        b.mark:SetPoint("LEFT", b.words, "RIGHT", 6, -1)
    end
    b.main = opts.main
    function b:SetLabel(value) self.words:SetText(value) end
    function b:SetOff(off)
        self.off = off and true or nil
        self:SetEnabled(not off)
        paintButton(self)
    end
    function b:SetMain(main)
        self.main = main
        paintButton(self)
    end
    b:SetScript("OnEnter", function(self) self.hover = true paintButton(self) end)
    b:SetScript("OnLeave", function(self) self.hover = nil paintButton(self) end)
    b:SetScript("OnHide", function(self) self.hover = nil paintButton(self) end)
    if opts.click then b:SetScript("OnClick", opts.click) end
    paintButton(b)
    return b
end
