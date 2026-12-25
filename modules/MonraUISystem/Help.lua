-- New look: Help (Customer Support), what the common dressing (MonraUI/Skin.lua) does not reach.
-- The browser page is the game's own and stays as it is. Only the metal frame and the inner gold lines round it go, so
-- one thin line of ours is left where the game drew two or three. Art only: no script is set on the game's frames and
-- no field is written on them.
local UI = MonraUI.UI

local MAX_DEPTH = 3

local function quiet(region)
    if region and region.SetAlpha and not (UI.Skin.Ours and UI.Skin.Ours[region]) then region:SetAlpha(0) end
end

-- the atlas (or the texture's name) of a region, lower case: "" when there is none
local function artOf(region)
    local art = region.GetAtlas and region:GetAtlas()
    if type(art) ~= "string" then art = region.GetTexture and region:GetTexture() end
    if type(art) ~= "string" and type(art) ~= "number" then return "" end
    if UI.Secret(art) then return "" end
    return tostring(art):lower()
end

-- the game's metal corners and edges, and the gold inner lines of an inset (the browser's and the ones round it)
local METAL = { "frame-metal", "uiframemetal" }
local INNER = { "frame-inner", "uiframe", "innertile" }

local function hasAny(text, list)
    for _, pattern in ipairs(list) do
        if text:find(pattern, 1, true) then return true end
    end
    return false
end

local function strip(frame, depth)
    if depth > MAX_DEPTH or not frame then return end
    for _, region in ipairs({ frame:GetRegions() }) do
        if region.GetObjectType and region:GetObjectType() == "Texture" then
            local art = artOf(region)
            if hasAny(art, METAL) or hasAny(art, INNER) then quiet(region) end
        end
    end
    for _, child in ipairs({ frame:GetChildren() }) do
        if not (child.IsForbidden and child:IsForbidden()) then strip(child, depth + 1) end
    end
end

-- the window's own top streaks (the game's stone-tile texture under the title bar)
local function dress(frame)
    if not frame then return end
    for _, region in ipairs({ frame:GetRegions() }) do
        if region.GetObjectType and region:GetObjectType() == "Texture" and artOf(region):find("streak", 1, true) then
            quiet(region)
        end
    end
    strip(frame, 0)
end

UI.Module("skinsystem", function()
    UI.Skin.Frame("HelpFrame", dress)
end)
