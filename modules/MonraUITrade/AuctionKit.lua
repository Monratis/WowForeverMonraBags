-- The pieces of our own auction window (AuctionWindow.lua and its pages): painted textures, lettering, the outlined
-- buttons and page tabs with a soft gold light, coins, fields and item icons. Our own frames only; positions are the
-- units of the approved design (docs/ART_DIRECTION.md), measured from a window's top left corner.
local UI = MonraUI.UI

local A = { pages = {}, handlers = {} }
UI.Auction = A

local MEDIA = "Interface\\AddOns\\MonraUI\\media\\"
local FLAT = "Interface\\Buttons\\WHITE8x8"
A.MEDIA = MEDIA
A.CREAM = { 1, 0.93, 0.73 }
A.GOLD = { 0.91, 0.76, 0.38 }
A.TEXT = { 0.88, 0.86, 0.82 }
A.MUTED = { 0.59, 0.565, 0.52 }
local STROKE = { 0.9, 0.65, 0.24 }
A.STROKE = STROKE

-- GW2 UI's lettering when it is installed (never shipped with us), else the game's
local HEADLINE = { "Interface\\AddOns\\GW2_UI\\fonts\\headlines.ttf", "Fonts\\MORPHEUS.TTF" }
local BODY = { "Interface\\AddOns\\GW2_UI\\fonts\\menomonia.ttf" }
local OTHER_SCRIPTS = { ruRU = true, koKR = true, zhCN = true, zhTW = true }

-- A soft shadow, not the game's outline: at these sizes the outline runs the letters into each other.
function A.face(text, size, head)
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

function A.color(region, c, alpha)
    region:SetTextColor(c[1], c[2], c[3], alpha or 1)
end

function A.place(region, parent, x, y, width, height, point)
    region:ClearAllPoints()
    region:SetPoint(point or "TOPLEFT", parent, "TOPLEFT", x, -y)
    if width then region:SetSize(width, height) end
    return region
end

-- a painted texture of ours, tinted
function A.img(parent, file, x, y, width, height, tint, alpha, layer, sub)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
    t:SetTexture(MEDIA .. file)
    t:SetVertexColor(tint and tint[1] or 1, tint and tint[2] or 1, tint and tint[3] or 1, alpha or 1)
    if x then A.place(t, parent, x, y, width, height) end
    return t
end

function A.box(parent, x, y, width, height, r, g, b, a, layer, sub)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
    t:SetColorTexture(r, g, b, a or 1)
    if x then A.place(t, parent, x, y, width, height) end
    return t
end

-- gold rule, and the faint hairline under a row
function A.rule(parent, x, y, width, alpha)
    return A.box(parent, x, y, width, 1, 0.91, 0.76, 0.38, alpha or 0.35)
end

function A.words(parent, size, color, head, justify)
    local text = parent:CreateFontString(nil, "OVERLAY")
    A.face(text, size, head)
    text:SetJustifyH(justify or "LEFT")
    text:SetWordWrap(false)
    A.color(text, color or A.TEXT)
    return text
end

-- words placed as in the design: anchor is where x, y falls on the line ("LEFT", "RIGHT" or "CENTER")
function A.label(parent, x, y, value, size, color, head, anchor, width)
    anchor = anchor or "LEFT"
    local text = A.words(parent, size, color, head, anchor)
    text:SetPoint(anchor, parent, "TOPLEFT", x, -y)
    if width then text:SetWidth(width) end
    text:SetText(value or "")
    return text
end

-- a section's name on a stroke of gold
function A.caption(parent, x, y, width, value)
    A.img(parent, "stroke.tga", x - 22, y - 15, width + 22, 30, STROKE, 0.42, "BORDER")
    return A.label(parent, x + 4, y, value, 16, A.CREAM, true)
end

-- a small drawn "v" or "^": the game's fonts have no such signs
function A.chevron(parent, up, color)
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
local function slice(parent, file, margin, layer, sub)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(MEDIA .. file)
    if t.SetTextureSliceMargins then t:SetTextureSliceMargins(margin, margin, margin, margin) end
    return t
end

local function fade(t, orientation, from, to)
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
        fade(b.light, "HORIZONTAL", 0.75, 0)
        b.light:SetWidth(width * 0.32)
    elseif main then
        fade(b.light, "HORIZONTAL", 0.46, 0.05)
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
        A.color(b.words, A.CREAM)
    else
        b.line:SetVertexColor(1, 0.925, 0.78, 0.26)
        b.words:SetTextColor(0.9, 0.86, 0.77, 0.8)
    end
    if b.mark then b.mark:SetAlpha(b.off and 0.3 or 1) end
end

-- opts: main, size, click, mark ("down")
function A.button(parent, x, y, width, height, label, opts)
    opts = opts or {}
    local b = CreateFrame("Button", nil, parent)
    A.place(b, parent, x, y, width, height)
    local back = slice(b, "box4.tga", 6, "BACKGROUND", -6)
    back:SetAllPoints()
    back:SetVertexColor(0.09, 0.078, 0.07, 0.65)
    b.light = b:CreateTexture(nil, "BACKGROUND", nil, -5)
    b.light:SetPoint("TOPLEFT", 1, -1)
    b.light:SetPoint("BOTTOMLEFT", 1, 1)
    b.floor = b:CreateTexture(nil, "BACKGROUND", nil, -4)
    b.floor:SetPoint("TOPLEFT", width * 0.82, -1)
    b.floor:SetPoint("BOTTOMRIGHT", -1, 1)
    b.floor:SetColorTexture(0.84, 0.62, 0.23, 0.05)
    b.line = slice(b, "box4line.tga", 6, "BORDER", 0)
    b.line:SetAllPoints()
    b.bold = slice(b, "box4bold.tga", 6, "BORDER", 1)
    b.bold:SetAllPoints()
    b.words = A.words(b, opts.size or 13, A.TEXT, false, "CENTER")
    b.words:SetPoint("CENTER", opts.mark and -7 or 0, 0)
    b.words:SetText(label)
    if opts.mark then
        b.mark = A.chevron(b, false, A.CREAM)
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
    b:SetScript("OnShow", function(self) self.hover = nil paintButton(self) end)
    if opts.click then b:SetScript("OnClick", opts.click) end
    paintButton(b)
    return b
end

---------------------------------------------------------------------------
-- A page tab: rounded above, standing on the header's rule; the open one is taller, lit from its foot
---------------------------------------------------------------------------
local TAB_FOOT = 62

local function paintTab(tab)
    local height = tab.on and 38 or 34
    A.place(tab, tab:GetParent(), tab.x, TAB_FOOT - height, tab.wide, height)
    local hover = tab.hover and not tab.on
    tab.back:SetVertexColor(tab.on and 0.17 or 0.09, tab.on and 0.15 or 0.078, tab.on and 0.126 or 0.07,
        tab.on and 0.92 or 0.65)
    tab.light:SetShown(tab.on or hover or false)
    if tab.on then
        fade(tab.light, "VERTICAL", 0.5, 0)
        tab.light:SetHeight(height * 0.85)
    elseif hover then
        fade(tab.light, "VERTICAL", 0.66, 0)
        tab.light:SetHeight(height * 0.34)
    end
    local strong = tab.on or hover
    tab.line:SetShown(not strong)
    tab.bold:SetShown(strong or false)
    if tab.on then
        tab.bold:SetVertexColor(0.91, 0.76, 0.38, 1)
        A.color(tab.words, A.CREAM)
    elseif hover then
        tab.bold:SetVertexColor(1, 0.886, 0.59, 1)
        tab.words:SetTextColor(1, 1, 1, 1)
    else
        tab.line:SetVertexColor(1, 0.925, 0.78, 0.36)
        tab.words:SetTextColor(0.91, 0.87, 0.776, 0.9)
    end
end

function A.tab(parent, click)
    local tab = CreateFrame("Button", nil, parent)
    tab.x, tab.wide = 0, 70
    if tab.SetClipsChildren then tab:SetClipsChildren(true) end
    -- the rounded box reaches below the tab and is cut there, so only the upper corners are round
    local art = CreateFrame("Frame", nil, tab)
    art:SetPoint("TOPLEFT")
    art:SetPoint("BOTTOMRIGHT", 0, -10)
    tab.back = slice(art, "box6.tga", 9, "BACKGROUND", -6)
    tab.back:SetAllPoints()
    tab.light = art:CreateTexture(nil, "BACKGROUND", nil, -5)
    tab.light:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", 1, 0)
    tab.light:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -1, 0)
    tab.line = slice(art, "box6line.tga", 9, "BORDER", 0)
    tab.line:SetAllPoints()
    tab.bold = slice(art, "box6bold.tga", 9, "BORDER", 1)
    tab.bold:SetAllPoints()
    local over = CreateFrame("Frame", nil, tab)
    over:SetAllPoints()
    over:SetFrameLevel(art:GetFrameLevel() + 2)
    tab.words = A.words(over, 14, A.TEXT, true, "CENTER")
    tab.words:SetPoint("CENTER")
    tab.over = over
    function tab:Set(x, width, label, on)
        self.x, self.wide, self.on = x, width, on
        self.words:SetText(label)
        paintTab(self)
    end
    function tab:SetOn(on)
        self.on = on
        paintTab(self)
    end
    tab:SetScript("OnEnter", function(self) self.hover = true paintTab(self) end)
    tab:SetScript("OnLeave", function(self) self.hover = nil paintTab(self) end)
    tab:SetScript("OnClick", click)
    return tab
end

---------------------------------------------------------------------------
-- Coins: numbers with a coin each, ending at the point given; gold only when there is any
---------------------------------------------------------------------------
local COINS = { { 0.78, 0.47, 0.27 }, { 0.77, 0.78, 0.82 }, { 0.94, 0.77, 0.24 } } -- copper, silver, gold

function A.coins(parent, size)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(10, 14)
    local parts = {}
    for i = 1, 3 do
        local coin = row:CreateTexture(nil, "OVERLAY")
        coin:SetTexture(MEDIA .. "coin.tga")
        coin:SetVertexColor(COINS[i][1], COINS[i][2], COINS[i][3])
        coin:SetSize(10, 10)
        local number = A.words(row, size or 11, A.TEXT, false, "RIGHT")
        number:SetPoint("RIGHT", coin, "LEFT", -3, 0)
        parts[i] = { coin = coin, number = number }
    end
    function row:At(x, y)
        A.place(self, self:GetParent(), x, y, 10, 14, "RIGHT")
        return self
    end
    -- nil hides the row
    function row:Set(amount)
        self:SetShown(amount ~= nil)
        if not amount then return self end
        local gold = math.floor(amount / 10000)
        local values = { amount % 100, math.floor(amount / 100) % 100, gold }
        local right = 0
        for i = 1, 3 do
            local show = i == 1 or gold > 0 or (i == 2 and values[2] > 0)
            local part = parts[i]
            part.coin:SetShown(show)
            part.number:SetShown(show)
            if show then
                part.coin:ClearAllPoints()
                part.coin:SetPoint("RIGHT", self, "RIGHT", -right, 0)
                part.number:SetText(values[i])
                -- the step of the design, wider when the gold runs into many digits
                right = right + math.max(46 * (size or 11) / 11, 16 + (part.number:GetStringWidth() or 0) + 10)
            end
        end
        return self
    end
    return row
end

---------------------------------------------------------------------------
-- A field on ink
---------------------------------------------------------------------------
-- opts: letters, numeric, coin (1 copper, 2 silver, 3 gold), left, changed(box), enter(box)
function A.field(parent, x, y, width, opts)
    opts = opts or {}
    local holder = CreateFrame("Frame", nil, parent)
    A.place(holder, parent, x - 6, y - 16, width + 12, 32)
    local back = holder:CreateTexture(nil, "BACKGROUND")
    back:SetTexture(MEDIA .. "ink.tga")
    back:SetAllPoints()
    local box = CreateFrame("EditBox", nil, holder)
    box:SetPoint("TOPLEFT", opts.left and 22 or 8, -4)
    box:SetPoint("BOTTOMRIGHT", opts.coin and -26 or -10, 4)
    box:SetAutoFocus(false)
    A.face(box, 13)
    box:SetTextColor(A.TEXT[1], A.TEXT[2], A.TEXT[3])
    box:SetJustifyH(opts.left and "LEFT" or "RIGHT")
    if opts.numeric then box:SetNumeric(true) end
    if opts.letters then box:SetMaxLetters(opts.letters) end
    if opts.coin then
        local coin = holder:CreateTexture(nil, "OVERLAY")
        coin:SetTexture(MEDIA .. "coin.tga")
        coin:SetVertexColor(COINS[opts.coin][1], COINS[opts.coin][2], COINS[opts.coin][3])
        coin:SetSize(11, 11)
        coin:SetPoint("RIGHT", -12, 0)
    end
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        if opts.enter then opts.enter(self) end
    end)
    box:SetScript("OnTextChanged", function(self, typed)
        if opts.changed then opts.changed(self, typed) end
    end)
    holder:EnableMouse(true)
    holder:SetScript("OnMouseDown", function() box:SetFocus() end)
    box.holder = holder
    return box
end

---------------------------------------------------------------------------
-- An item's icon inside a rim of its quality
---------------------------------------------------------------------------
-- the game's quality colours are too deep for small words on dark paint (the blue above all): lifted towards white
function A.quality(quality)
    local c = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if not c then return A.TEXT end
    local lift = quality == 3 and 0.38 or quality == 4 and 0.3 or 0.12
    return { c.r + (1 - c.r) * lift, c.g + (1 - c.g) * lift, c.b + (1 - c.b) * lift }
end

function A.icon(parent, size, layer)
    local rim = parent:CreateTexture(nil, layer or "ARTWORK", nil, 1)
    rim:SetSize(size + 3, size + 3)
    local art = parent:CreateTexture(nil, layer or "ARTWORK", nil, 2)
    art:SetSize(size, size)
    art:SetPoint("CENTER", rim)
    art:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    local icon = {}
    function icon:At(x, y)
        rim:ClearAllPoints()
        rim:SetPoint("TOPLEFT", parent, "TOPLEFT", x - 1.5, -(y - 1.5))
        return self
    end
    function icon:Set(texture, quality)
        rim:SetShown(texture ~= nil)
        art:SetShown(texture ~= nil)
        if not texture then return end
        local c = A.quality(quality)
        rim:SetColorTexture(c[1], c[2], c[3], 1)
        art:SetTexture(texture)
    end
    return icon
end

---------------------------------------------------------------------------
-- Small shared things
---------------------------------------------------------------------------
-- one row of a list: lit under the mouse, a stroke and a bar when picked
function A.row(parent, x, y, width, height, click, picked)
    local row = CreateFrame("Button", nil, parent)
    A.place(row, parent, x, y, width, height)
    local lit = row:CreateTexture(nil, "HIGHLIGHT")
    lit:SetColorTexture(0.91, 0.76, 0.38, 0.1)
    lit:SetAllPoints()
    local glow = row:CreateTexture(nil, "BACKGROUND")
    glow:SetTexture(MEDIA .. "stroke.tga")
    glow:SetVertexColor(STROKE[1], STROKE[2], STROKE[3], picked or 0.28)
    glow:SetPoint("TOPLEFT", -8, 0)
    glow:SetPoint("BOTTOMRIGHT", 8, 0)
    glow:Hide()
    row.glow = glow
    function row:SetPicked(on)
        self.glow:SetShown(on)
        if self.bar then self.bar:SetShown(on) end
    end
    if click then row:SetScript("OnClick", click) end
    return row
end

-- the wheel over an area moves a list: move(by) changes its offset and redraws
function A.wheel(parent, x, y, width, height, move)
    local area = CreateFrame("Frame", nil, parent)
    A.place(area, parent, x, y, width, height)
    area:EnableMouseWheel(true)
    area:SetScript("OnMouseWheel", function(_, delta) move(-delta * 3) end)
    return area
end

function A.tooltip(owner, itemKey, link)
    if not GameTooltip or not (itemKey or link) then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    local ok
    if link then
        ok = pcall(GameTooltip.SetHyperlink, GameTooltip, link)
    elseif GameTooltip.SetItemKey then
        ok = pcall(GameTooltip.SetItemKey, GameTooltip, itemKey.itemID, itemKey.itemLevel, itemKey.itemSuffix,
            C_AuctionHouse.GetItemKeyRequiredLevel and C_AuctionHouse.GetItemKeyRequiredLevel(itemKey))
    end
    if not ok and itemKey then ok = pcall(GameTooltip.SetItemByID, GameTooltip, itemKey.itemID) end
    if ok then GameTooltip:Show() else GameTooltip:Hide() end
end

local BANDS = { [0] = "Short", "Medium", "Long", "Very long" }
function A.timeLeft(seconds, band)
    if seconds then
        band = seconds < 1800 and 0 or seconds < 7200 and 1 or seconds < 43200 and 2 or 3
    end
    return BANDS[band] or ""
end

-- the game's events, shared by the window and its pages
function A.on(event, fn)
    local list = A.handlers[event]
    if not list then
        list = {}
        A.handlers[event] = list
    end
    list[#list + 1] = fn
end
