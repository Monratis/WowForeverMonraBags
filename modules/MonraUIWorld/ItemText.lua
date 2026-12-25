-- New look: ItemText, the books, letters and plaques (the common look is in MonraUI/Skin.lua).
local UI = MonraUI.UI
local STYLE, Skin = UI.STYLE, UI.Skin

-- The book window: the parchment and the book's corner icon go, the page arrows become flat squares with a chevron
-- (or the pad's picture of the key), the page text is light with gold headings, the page sits on a flat field.
local made = setmetatable({}, { __mode = "k" }) -- game region or frame -> what we made for it

local function clear(region)
    if region and region.SetAlpha and not MonraUI.UI.Skin.Ours[region] then region:SetAlpha(0) end
end

local function isType(object, kind)
    return type(object) == "table" and object.GetObjectType and object:GetObjectType() == kind
end

-- the parchment the game puts on the page, by the names the game gives it
local PARCHMENT = { "ItemTextFramePageBg", "ItemTextMaterialTopLeft", "ItemTextMaterialTopRight",
    "ItemTextMaterialBotLeft", "ItemTextMaterialBotRight" }

local HEADING_TAGS = { "h1", "h2", "h3" }

-- the book's own icon, laid over the top left of the title bar: the game gives it by file id, so by its size (53 x 51)
local function bookIcon(frame)
    for _, region in ipairs({ frame:GetRegions() }) do
        if isType(region, "Texture") then
            local w, h = region:GetSize()
            if not (UI.Secret(w) or UI.Secret(h)) and w == 53 and h == 51 then clear(region) end
        end
    end
end

-- the pad's picture of a direction, or the plain sign when the game has none
local function padKey(key, sign)
    local glyph = MonraGamepad and MonraGamepad.ButtonGlyph and (MonraGamepad.ButtonGlyph(key, 18))
    return glyph or sign
end

-- a page arrow: a flat square with the chevron in it; the labels beside it are the game's own text
local function arrow(button, glyph)
    if not button or not button.GetRegions then return end
    local mine = made[button]
    if not mine then
        mine = { plate = Skin.Plate(button, STYLE.panel, nil, 0, STYLE.trim, 0.55) }
        made[button] = mine
        local hover = button.GetHighlightTexture and button:GetHighlightTexture()
        if hover then
            hover:SetColorTexture(1, 1, 1, 0.08)
            hover:ClearAllPoints()
            hover:SetAllPoints(mine.plate.bg)
        end
        mine.glyph = UI.Font(button, 16, "CENTER")
        mine.glyph:SetPoint("CENTER", mine.plate.bg)
        mine.glyph:SetText(glyph)
    end
    for _, get in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture" }) do
        clear(button[get] and button[get](button))
    end
    local on = true
    if button.IsEnabled then on = button:IsEnabled() and true or false end
    if mine.on ~= on then
        mine.on = on
        for _, edge in ipairs(mine.plate.edges) do
            UI.Paint(edge, on and STYLE.trim or STYLE.edge, on and 0.55 or nil)
        end
        for _, region in ipairs({ button:GetRegions() }) do
            if isType(region, "FontString") then UI.Color(region, on and STYLE.heading or STYLE.dim) end
        end
    end
end

-- the page text: its headings in the theme's heading colour, on a flat field; the page number dimmed
local function page()
    local text = _G.ItemTextPageText
    if text and text.SetTextColor then
        local h = STYLE.heading
        for _, tag in ipairs(HEADING_TAGS) do text:SetTextColor(tag, h[1], h[2], h[3]) end
    end
    local scroll = _G.ItemTextScrollFrame
    if scroll then Skin.Plate(scroll, STYLE.field, 0.6, nil, STYLE.trim, 0.25) end
    local number = _G.ItemTextCurrentPage
    if number then UI.Color(number, STYLE.dim) end
end

-- the progress bar of a translation: the game's border goes, a flat bar in the accent colour
local function progress(bar)
    if not bar or not bar.GetStatusBarTexture or made[bar] then return end
    local fill = bar:GetStatusBarTexture()
    for _, region in ipairs({ bar:GetRegions() }) do
        if isType(region, "Texture") and region ~= fill then clear(region) end
    end
    bar:SetStatusBarTexture(UI.WHITE)
    local accent = STYLE.accent
    bar:SetStatusBarColor(accent[1], accent[2], accent[3])
    made[bar] = Skin.Plate(bar, STYLE.field, 0.9, nil, STYLE.trim, 0.5)
end

local function dress(frame)
    for _, name in ipairs(PARCHMENT) do clear(_G[name]) end
    bookIcon(frame)
    arrow(_G.ItemTextPrevPageButton, "<")
    arrow(_G.ItemTextNextPageButton, ">")
    arrow(_G.GamepadItemTextPrevPageButton, padKey("PADDLEFT", "<"))
    arrow(_G.GamepadItemTextNextPageButton, padKey("PADDRIGHT", ">"))
    page()
    progress(_G.ItemTextStatusBar)
end

UI.Module("skinworld", function()
    UI.Skin.Frame("ItemTextFrame", dress)
end)
