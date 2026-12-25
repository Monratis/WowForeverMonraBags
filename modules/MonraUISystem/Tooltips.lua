-- New look: the tooltips (items, spells, units) and their status bar, on top of the common tooltip look in MonraUI/Skin.lua.
-- Only the art changes: the game still fills the lines and sets the bar's value and colour.
local UI = MonraUI.UI
local STYLE, Skin = UI.STYLE, UI.Skin

local made = setmetatable({}, { __mode = "k" }) -- status bar -> dressed already
local WCAG = 4.5 -- the lines must reach this contrast on the tooltip's ground

-- WCAG contrast ratio of two colours (r, g, b)
local function lin(c)
    if c <= 0.03928 then return c / 12.92 end
    return ((c + 0.055) / 1.055) ^ 2.4
end
local function ratio(a, b)
    local la = 0.2126 * lin(a[1]) + 0.7152 * lin(a[2]) + 0.0722 * lin(a[3])
    local lb = 0.2126 * lin(b[1]) + 0.7152 * lin(b[2]) + 0.0722 * lin(b[3])
    if la < lb then la, lb = lb, la end
    return (la + 0.05) / (lb + 0.05)
end

-- A line too dark for our ground (dim grey, dark blue) is lifted toward white until it reads. Its hue stays, so the
-- quality colours of items and the class colours of units keep their meaning.
local function legible(text)
    local r, g, b = text:GetTextColor()
    if not r or UI.Secret(r) or UI.Secret(g) or UI.Secret(b) then return end
    local ground = STYLE.bg
    if ratio({ r, g, b }, ground) >= WCAG then return end
    for step = 1, 20 do
        local t = step * 0.05
        local c = { r + (1 - r) * t, g + (1 - g) * t, b + (1 - b) * t, 1 }
        if ratio(c, ground) >= WCAG then
            UI.Color(text, c)
            return
        end
    end
end

-- The status bar (health, cast or the like): a flat bar in a thin line just outside it. The game's colour is kept.
local function statusBar(tooltip)
    local name = tooltip:GetName()
    local bar = tooltip.StatusBar or (name and _G[name .. "StatusBar"])
    if not (bar and bar.GetObjectType and bar:GetObjectType() == "StatusBar") then return end
    if not made[bar] then
        made[bar] = true
        bar:SetStatusBarTexture(UI.WHITE)
        Skin.Plate(bar, STYLE.field, 1, -1, STYLE.border, 1)
    end
    -- the value's lettering on the bar: white, with a shadow so it reads on any colour of the fill
    for _, region in ipairs({ bar:GetRegions() }) do
        if region:GetObjectType() == "FontString" then
            UI.Color(region, STYLE.text)
            region:SetShadowColor(0, 0, 0, 1)
            region:SetShadowOffset(1, -1)
        end
    end
end

local function dress(frame)
    if not (frame and frame.GetRegions) then return end
    for _, region in ipairs({ frame:GetRegions() }) do
        if region:GetObjectType() == "FontString" then legible(region) end
    end
    statusBar(frame)
end

-- the tooltips and the comparison tooltips beside them: each gets the same dressing
local TOOLTIPS = { "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2",
    "ItemRefShoppingTooltip1", "ItemRefShoppingTooltip2" }

UI.Module("skinsystem", function()
    for _, name in ipairs(TOOLTIPS) do UI.Skin.Frame(name, dress) end
end)
