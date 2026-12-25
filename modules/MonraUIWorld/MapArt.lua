-- The painted pieces of the map window. With GW2 UI on the disk its textures and fonts are used (they are not ours
-- to ship); without it the same places are filled from Monra UI's own media and the game's icons.
local UI = MonraUI.UI
local Kit = UI.Kit

local Art = {}
UI.MapArt = Art

local GW = "Interface\\AddOns\\GW2_UI\\"
local MEDIA = Kit.MEDIA

Art.GOLD = Kit.GOLD
Art.LIGHT = { 1, 0.93, 0.73 }

local gw2
function Art.GW2()
    if gw2 == nil then
        gw2 = C_AddOns and C_AddOns.DoesAddOnExist and C_AddOns.DoesAddOnExist("GW2_UI") and true or false
    end
    return gw2
end

-- name -> GW2 UI's texture, else ours: { file, red, green, blue, alpha }
local PIECES = {
    body = { "character\\worldmap-background", { MEDIA .. "paint.tga", 0.22, 0.22, 0.24, 1 } },
    header = { "bag\\bagheader", { MEDIA .. "brush.tga", 0.36, 0.27, 0.16, 0.95 } },
    headerRight = { "bag\\bagheader-right", { MEDIA .. "brush.tga", 0.20, 0.17, 0.14, 0.8 } },
    footer = { "bag\\bagfooter", { MEDIA .. "paint.tga", 0.30, 0.21, 0.19, 1 } },
    crumbs = { "character\\worldmap-header", { MEDIA .. "paint.tga", 0.13, 0.13, 0.15, 1 } },
    page = { "character\\worldmap-questlog-background", { MEDIA .. "paint.tga", 0.16, 0.17, 0.19, 1 } },
    emblem = { "character\\worldmap-window-icon", { "Interface\\Icons\\INV_Misc_Map_01" }, round = true },
    line = { "bag\\bag-sep", { "Interface\\Buttons\\WHITE8x8", 0.89, 0.75, 0.47, 0.45 } },
    star = { "icons\\autoquest-icon", { "Interface\\GossipFrame\\ActiveQuestIcon" } },
    buddy = { "uistuff\\watchiconactive", { "Interface\\GossipFrame\\ActiveQuestIcon" } },
    quests = { "character\\questlog-window-icon", { "Interface\\QuestFrame\\UI-QuestLog-BookIcon" } },
    party = { "icons\\icon-module", { "Interface\\Icons\\INV_Misc_GroupLooking" }, coords = { 0.5, 0.75, 0, 0.25 } },
    you = { "icons\\player_arrow", { "Interface\\Minimap\\MinimapArrow" } },
    clock = { "icons\\clock", { "Interface\\Icons\\INV_Misc_PocketWatch_01" }, round = true },
    close = { "uistuff\\window-close-button-normal", { "Interface\\Buttons\\UI-StopButton" } },
    expand = { "uistuff\\maximize_button", { "Interface\\Buttons\\UI-Panel-BiggerButton-Up" } },
    shrink = { "uistuff\\minimize_button", { "Interface\\Buttons\\UI-Panel-SmallerButton-Up" } },
    arrow = { "uistuff\\arrow_right", { "Interface\\ChatFrame\\ChatFrameExpandArrow" } },
}

-- puts a piece on a texture
function Art.Set(texture, name)
    local piece = PIECES[name]
    if Art.GW2() then
        texture:SetTexture(GW .. "Textures\\" .. piece[1] .. ".png")
        local c = piece.coords
        if c then texture:SetTexCoord(c[1], c[2], c[3], c[4]) end
        return
    end
    local own = piece[2]
    texture:SetTexture(own[1])
    if piece.round and SetPortraitToTexture then SetPortraitToTexture(texture, own[1]) end
    texture:SetVertexColor(own[2] or 1, own[3] or 1, own[4] or 1, own[5] or 1)
end

-- a soft light from the left: GW2 UI's painted one, else a fade of our own
function Art.Glow(texture, color, alpha)
    if Art.GW2() then
        texture:SetTexture(GW .. "Textures\\uistuff\\rowglow.png")
        texture:SetVertexColor(color[1], color[2], color[3], alpha)
        return
    end
    texture:SetTexture(UI.WHITE)
    texture:SetGradient("HORIZONTAL", CreateColor(color[1], color[2], color[3], alpha),
        CreateColor(color[1], color[2], color[3], 0))
end

function Art.Tex(parent, name, layer, sub)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
    UI.Skin.Ours[t] = true
    if name then Art.Set(t, name) end
    return t
end

function Art.Text(parent, size, color, headline)
    local t = UI.Font(parent, size, "LEFT")
    local file = headline and "headlines.ttf" or "menomonia.ttf"
    -- (a font that will not load raises on some clients and returns false on others)
    local ok, set = false, false
    if Art.GW2() then ok, set = pcall(t.SetFont, t, GW .. "Fonts\\" .. file, size, "") end
    if not (ok and set ~= false) then
        t:SetFont(STANDARD_TEXT_FONT, size, "")
    end
    t:SetShadowColor(0, 0, 0, 0.95)
    t:SetShadowOffset(1, -1)
    t:SetWordWrap(false)
    t:SetTextColor(color[1], color[2], color[3])
    return t
end

local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

-- a dark disc in a coloured ring with a mark in it (a step's number, "?" for a hand-in)
function Art.Badge(parent, size)
    local badge = CreateFrame("Frame", nil, parent)
    badge:SetSize(size, size)
    local function disc(sub, inset)
        local t = Art.Tex(badge, nil, "ARTWORK", sub)
        t:SetPoint("TOPLEFT", inset, -inset)
        t:SetPoint("BOTTOMRIGHT", -inset, inset)
        t:SetTexture(CIRCLE)
        return t
    end
    local ring = disc(0, 0)
    local face = disc(1, 2)
    face:SetVertexColor(0.07, 0.065, 0.07, 1)
    local text = Art.Text(badge, math.floor(size * 0.6), Art.LIGHT)
    text:SetPoint("CENTER", 0, 0)
    -- a quest to hand in carries the game's own gold mark instead of the disc
    local ready = Art.Tex(badge, nil, "OVERLAY", 0)
    ready:SetTexture("Interface\\GossipFrame\\ActiveQuestIcon")
    ready:SetPoint("CENTER")
    ready:SetSize(math.floor(size * 0.7), math.floor(size * 0.7))
    function badge:Set(mark, color)
        local done = mark == "?"
        ready:SetShown(done)
        ring:SetShown(not done)
        face:SetShown(not done)
        text:SetShown(not done)
        ring:SetVertexColor(color[1], color[2], color[3], 1)
        text:SetTextColor(color[1], color[2], color[3])
        text:SetText(mark)
    end
    return badge
end

-- the controller's A button on what its cursor is over
local function mark(button, on)
    local pad = _G.MonraGamepad
    if pad and pad.MarkButton then
        pad.MarkButton(button, on and pad.IsGamepadStyle and pad.IsGamepadStyle() and "PAD1" or nil,
            { size = 18, point = "RIGHT", x = -9, y = 0 })
    end
end

-- what a click does, said beside the pointer (`tip` set on the button, two lines at most)
function Art.Hover(b)
    b:SetScript("OnEnter", function(self)
        mark(self, true)
        if not self.tip then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(self.tip[1], 1, 1, 1)
        if self.tip[2] then GameTooltip:AddLine(self.tip[2], 0.7, 0.7, 0.7) end
        GameTooltip:Show()
    end)
    local function leave(self)
        mark(self, false)
        if self.tip and GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    end
    b:SetScript("OnLeave", leave)
    b:SetScript("OnHide", leave)
end
