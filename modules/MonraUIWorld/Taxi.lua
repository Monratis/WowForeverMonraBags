-- New look: Taxi, what the common dressing (MonraUI/Skin.lua) does not reach.
local UI = MonraUI.UI
local STYLE = UI.STYLE

-- the metal edge of the window, its title strip and the map inset: the common dressing leaves these pieces of the base
-- template, so they are hidden here. The map (InsetBg) and the game's node icons and flight lines stay as they are.
local METAL = { "TopLeftCorner", "TopRightCorner", "TopBorder", "BotLeftCorner", "BotRightCorner", "BottomBorder",
    "TitleBg", "InsetBorderTopLeft", "InsetBorderTopRight", "InsetBorderBottomLeft", "InsetBorderBottomRight",
    "InsetBorderTop", "InsetBorderBottom", "InsetBorderLeft", "InsetBorderRight" }

local function dress(frame)
    if not frame then return end
    for _, key in ipairs(METAL) do
        local piece = frame[key]
        if piece and piece.SetAlpha then piece:SetAlpha(0) end
    end
    -- the title stays the theme's heading colour whatever the game set it to
    if frame.TitleText then UI.Color(frame.TitleText, STYLE.heading) end
end

UI.Module("skinworld", function()
    UI.Skin.Frame("TaxiFrame", dress)
end)
