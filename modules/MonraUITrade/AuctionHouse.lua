-- New look: AuctionHouse, what the common dressing (MonraUI/Skin.lua) does not reach.
-- The display tabs under the window (Buy, Sell, Auctions) become flat tabs with a gold line under the one picked, and
-- their lettering is read in the theme's colours. Art only: the game's tabs, clicks and tooltips stay as they are.
local UI = MonraUI.UI
local STYLE = UI.STYLE

local made = setmetatable({}, { __mode = "k" }) -- game frame or region -> what we made for it (once)

local TABS = { "BuyTab", "SellTab", "AuctionsTab" }

-- the game's own textures of a frame, put out once (ours are made after, so they are never in this list)
local function clearTextures(frame, list)
    for _, region in ipairs(list) do region:SetAlpha(0) end
end

-- the game lights the picked tab with its *activetab* art: that art being shown is what "picked" means
local function picked(tab)
    for _, region in ipairs({ tab:GetRegions() }) do
        local art = region.GetAtlas and region:GetAtlas()
        if type(art) == "string" and art:find("activetab", 1, true) and region:IsShown() then return true end
    end
    return false
end

local function tab(frame)
    if not frame or (frame.IsForbidden and frame:IsForbidden()) then return end
    if not made[frame] then
        local game = {}
        for _, region in ipairs({ frame:GetRegions() }) do
            if region:GetObjectType() == "Texture" then game[#game + 1] = region end
        end
        made[frame] = { game = game, line = frame:CreateTexture(nil, "OVERLAY") }
        made[frame].line:SetPoint("BOTTOMLEFT", 8, 2)
        made[frame].line:SetPoint("BOTTOMRIGHT", -8, 2)
        made[frame].line:SetHeight(2)
    end
    local ours = made[frame]
    clearTextures(frame, ours.game)
    local flat = UI.Skin.Plate(frame, STYLE.panel, nil, 2)
    local on = picked(frame)
    -- the picked tab is a step lighter with a gold line, the others flat with a grey edge
    UI.Paint(flat.bg, on and STYLE.panelHi or STYLE.panel)
    for _, edge in ipairs(flat.edges) do UI.Paint(edge, on and STYLE.trim or STYLE.border) end
    UI.Paint(ours.line, STYLE.accent)
    ours.line:SetShown(on)
    local text = frame.GetFontString and frame:GetFontString()
    if text then UI.Color(text, on and STYLE.heading or STYLE.dim) end
end

UI.Module("skintrade", function()
    UI.Skin.Frame("AuctionHouseFrame", function(frame)
        if not frame or (frame.IsForbidden and frame:IsForbidden()) then return end
        for _, key in ipairs(TABS) do tab(frame[key]) end
    end)
end)
