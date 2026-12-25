-- New look: Gossip, what the common dressing (MonraUI/Skin.lua) does not reach.
-- The conversation with an NPC: the greeting text, the options as flat rows (lit under the pointer or the controller's
-- cursor), the NPC friendship bar. The common dressing does the frame, the title, the Goodbye button and the scrollbar.
local UI = MonraUI.UI
local STYLE = UI.STYLE

local made = setmetatable({}, { __mode = "k" }) -- game region or frame -> what we made for it

local function clear(region)
    if region and region.SetAlpha and not MonraUI.UI.Skin.Ours[region] then region:SetAlpha(0) end
end

local function isType(object, kind)
    return type(object) == "table" and object.GetObjectType and object:GetObjectType() == kind
end

-- one option: no bar of its own, a thin line under it and a gold wash under the pointer
local function option(button)
    UI.Skin.NoBand(button)
    if made[button] then return end
    made[button] = true
    local line = button:CreateTexture(nil, "BACKGROUND")
    line:SetColorTexture(0.89, 0.75, 0.47, 0.16)
    line:SetPoint("BOTTOMLEFT")
    line:SetPoint("BOTTOMRIGHT")
    line:SetHeight(1)
    UI.Skin.Ours[line] = true
    local hover = button.GetHighlightTexture and button:GetHighlightTexture()
    if hover then
        hover:SetColorTexture(0.89, 0.75, 0.47, 0.18)
        hover:ClearAllPoints()
        hover:SetAllPoints(button)
    end
end

local function dress(frame)
    -- the game's parchment ground and the stone of the greeting panel
    clear(frame.Background)
    local panel = frame.GreetingPanel
    if panel and not made[panel] then
        made[panel] = true
        UI.Skin.Painting(frame, { file = "Interface\\LFGFrame\\UI-LFG-BACKGROUND-Deadmines",
            coords = { 0.15, 0.85, 0, 1 }, height = 210 }, 0.3)
    end
    if panel then
        for _, region in ipairs({ panel:GetRegions() }) do
            if isType(region, "Texture") then clear(region) end
        end
        local box = panel.ScrollBox
        local rows = box and box.GetFrames and box:GetFrames() or {}
        for _, child in ipairs(rows) do
            if isType(child, "Button") then option(child) end
        end
    end
    -- the friendship bar with an NPC: its own red-gold edges go, the plate stays
    local bar = frame.FriendshipStatusBar
    if bar and bar:IsShown() then
        for _, region in ipairs({ bar:GetRegions() }) do
            if isType(region, "Texture") then clear(region) end
        end
        if not made[bar] then
            made[bar] = true
            UI.Skin.Plate(bar, STYLE.field, nil, 0, STYLE.trim, 0.5)
        end
    end
end

UI.Module("skinworld", function()
    UI.Skin.Frame("GossipFrame", dress)
end)
