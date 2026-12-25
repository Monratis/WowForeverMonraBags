-- New look: Tabard, the guild tabard designer. The common dressing (MonraUI/Skin.lua) leaves its stone, its gold
-- outer frame, the round rotation buttons and the cream arrow pages; this file takes those off. Art only.
local MonraUI = MonraUI
local UI = MonraUI.UI
local STYLE, Skin = UI.STYLE, UI.Skin

-- game button -> the box we drew over it and its chevron
local made = setmetatable({}, { __mode = "k" })

-- the designer's stone and metal, matched by atlas name or texture number. The controller focus ring is
-- "gamepad-uiframemetal-...": not matched on purpose, it must stay visible.
local ART = { hide = {
    "374155", "374154", "136862", "136863", "131143", "525911", -- frame, insets, border, outer frame, rows, money well
    "tooltip-nineslice", "ui-frame-inner", "ui-frame-metal", "ui-frame-portraitmetal", "toptilestreaks",
} }

-- regions of the frame itself, by name: the portrait and the emblem corners
local NAMED = { "TabardFrameEmblem", "TabardFramePortrait" }
local BTN_TEX_GETTERS = { "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture" }

local function clear(region)
    if region and region.SetAlpha and not MonraUI.UI.Skin.Ours[region] then region:SetAlpha(0) end
end

local function field(frame)
    if frame then Skin.Plate(frame, STYLE.field, nil, nil, STYLE.border) end
end

local function text(fs)
    if fs then UI.Color(fs, STYLE.text) end
end

-- the greeting wraps onto the picture's top edge at the game's size: one size smaller, once
local function greeting(fs)
    if not fs then return end
    if not made[fs] then
        made[fs] = true
        local path, _, flags = fs:GetFont()
        if path then fs:SetFont(path, 11, flags) end
    end
    text(fs)
end

local function clearNamed(frame)
    for _, region in ipairs({ frame:GetRegions() }) do
        local name = region.GetName and region:GetName()
        if not UI.Secret(name) and type(name) == "string" then
            for _, prefix in ipairs(NAMED) do
                if name:sub(1, #prefix) == prefix then clear(region) end
            end
        end
    end
end

-- an arrow button of the designer: a flat box with a chevron in it, lit when the button can be pressed
local function arrow(b, glyph, inset)
    if not b then return end
    for _, get in ipairs(BTN_TEX_GETTERS) do
        clear(b[get] and b[get](b))
    end
    local ours = made[b]
    if not ours then
        ours = {}
        made[b] = ours
        local box = Skin.Plate(b, STYLE.panel, nil, inset, STYLE.trim, 0.55)
        local hover = b.GetHighlightTexture and b:GetHighlightTexture()
        if hover then
            hover:SetColorTexture(1, 1, 1, 0.08)
            hover:ClearAllPoints()
            hover:SetAllPoints(box.bg)
        end
        ours.text = UI.Font(b, 14, "CENTER")
        ours.text:SetPoint("CENTER", box.bg)
        ours.text:SetText(glyph)
    end
    local on = b.IsEnabled and b:IsEnabled() and true or false
    if ours.on ~= on then
        ours.on = on
        UI.Color(ours.text, on and STYLE.heading or STYLE.dim)
    end
end

local function dress(frame)
    if not frame or (frame.IsForbidden and frame:IsForbidden()) then return end
    Skin.Walk(frame, ART, 0)
    clearNamed(frame)
    -- the picture's inset, the money well, the cost box and the five colour rows: a flat field and a thin line
    field(_G.TabardFrameInset)
    field(_G.TabardFrameMoneyBg)
    field(_G.TabardFrameCostFrame)
    text(_G.TabardFrameCostLabel)
    greeting(_G.TabardFrameGreetingText)
    for i = 1, 5 do
        field(_G["TabardFrameCustomization" .. i])
        text(_G["TabardFrameCustomization" .. i .. "Text"])
        arrow(_G["TabardFrameCustomization" .. i .. "LeftButton"], "<", 6)
        arrow(_G["TabardFrameCustomization" .. i .. "RightButton"], ">", 6)
    end
    -- turning the tabard in the picture
    arrow(_G.TabardCharacterModelRotateLeftButton, "<", 4)
    arrow(_G.TabardCharacterModelRotateRightButton, ">", 4)
end

UI.Module("skinsocial", function()
    UI.Skin.Frame("TabardFrame", dress)
end)
