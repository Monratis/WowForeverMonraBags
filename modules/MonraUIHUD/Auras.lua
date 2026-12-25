-- New look: the buffs and debuffs in the corner. The common dressing (MonraUI/Skin.lua) trims the icons and lines the
-- buffs; here each icon gets a flat ground under it, the durations read in the theme's text colour and the collapse
-- arrow takes the theme's colour. A debuff keeps the game's coloured ring: it tells the dispel type.
local UI = MonraUI.UI
local STYLE = UI.STYLE

local made = setmetatable({}, { __mode = "k" }) -- aura or frame -> what we made for it

-- a flat ground behind the icon, made once per aura button (the game reuses the buttons)
local function ground(aura)
    local m = made[aura]
    if m then return m end
    m = {}
    made[aura] = m
    local icon = aura.Icon
    if type(icon) ~= "table" or not icon.GetObjectType or icon:GetObjectType() ~= "Texture" then return m end
    m.bg = aura:CreateTexture(nil, "BACKGROUND", nil, -8)
    m.bg:SetAllPoints(icon)
    UI.Paint(m.bg, STYLE.field, 1)
    return m
end

-- the time under an icon: once per button, so a colour the game sets for a short time is not undone each look
local function duration(aura)
    local m = made[aura]
    if m.durationDone then return end
    m.durationDone = true
    local text = aura.Duration
    if type(text) == "table" and text.GetObjectType and text:GetObjectType() == "FontString" then
        -- a little larger with an outline: the time must read over bright icons
        text:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
        UI.Color(text, STYLE.text)
    end
end

local function auras(frame)
    for _, aura in ipairs(frame.auraFrames or {}) do
        if type(aura) == "table" and not aura.isAuraAnchor and not (aura.IsForbidden and aura:IsForbidden()) then
            local m = ground(aura)
            if m.bg then duration(aura) end
        end
    end
end

-- the arrow that folds the buffs: the game's own picture, in the theme's dim colour (its hover light stays)
local function arrow(frame)
    local button = frame.CollapseAndExpandButton
    if type(button) ~= "table" or not button.GetObjectType then return end
    local m = made[button]
    if m and m.arrowDone then return end
    m = m or {}
    m.arrowDone = true
    made[button] = m
    for _, key in ipairs({ "NormalTexture", "PushedTexture" }) do
        local region = button[key]
        if type(region) == "table" and region.SetDesaturated then
            region:SetDesaturated(true)
            UI.Tint(region, STYLE.dim, 1)
        end
    end
end

local function dressBuffs(frame)
    auras(frame)
    arrow(frame)
end

local function dressDebuffs(frame)
    auras(frame)
end

UI.Module("skinhud", function()
    UI.Skin.Frame("BuffFrame", dressBuffs)
    UI.Skin.Frame("DebuffFrame", dressDebuffs)
end)
