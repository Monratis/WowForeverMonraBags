-- New look: Inspect, what the common dressing (MonraUI/Skin.lua) does not reach.
-- The common dressing does the window, its tabs and the text. This takes the gold rings off the gear slots, the
-- filigree round the model and the faction picture (shown when the model cannot draw), so the page reads flat like the
-- rest. Only art changes: the slots, the model, the tabs and their highlights stay the game's.
local UI = MonraUI.UI
local STYLE, Skin = UI.STYLE, UI.Skin
local OURS = Skin.Ours

local made = setmetatable({}, { __mode = "k" }) -- game frame or region -> what we made for it

local function forbidden(obj)
    return not obj or (obj.IsForbidden and obj:IsForbidden())
end

local function clear(region)
    if region and not forbidden(region) and region.SetAlpha and not OURS[region] then region:SetAlpha(0) end
end

local function isType(object, kind)
    return type(object) == "table" and object.GetObjectType and object:GetObjectType() == kind
end

-- the atlas or file name of a texture, lower case; "" when it is not a readable name
local function artOf(region)
    local art = region.GetAtlas and region:GetAtlas()
    if type(art) ~= "string" or UI.Secret(art) then
        art = region.GetTexture and region:GetTexture()
    end
    if type(art) ~= "string" or UI.Secret(art) then return "" end
    return art:lower()
end

-- a gear slot: the bright ring the game draws round it goes, a flat square with a thin line stays. The icon, the
-- quality border and the hover highlight are the game's and are left alone.
local function slot(button)
    if not button or (button.IsForbidden and button:IsForbidden()) then return end
    if made[button] then return end
    clear(button:GetNormalTexture())
    for _, region in ipairs({ button:GetRegions() }) do
        if isType(region, "Texture") and artOf(region):find("char-", 1, true) then clear(region) end
    end
    made[button] = Skin.Plate(button, STYLE.field, 1, nil, STYLE.border, 1)
end

-- the model's frame of gold corners and lines (named after the frame) goes; a flat plate with a thin line takes its place
local function model(frame)
    if not frame or (frame.IsForbidden and frame:IsForbidden()) then return end
    if made[frame] then return end
    for _, region in ipairs({ frame:GetRegions() }) do
        local name = isType(region, "Texture") and region.GetName and region:GetName()
        if type(name) == "string" and name:find("^InspectModelFrame") then clear(region) end
    end
    made[frame] = Skin.Plate(frame, STYLE.field, 1, nil, STYLE.border, 1)
end

-- the faction picture the game draws when the model cannot: greyed and faint, so it does not shout over the page
local function faction(texture)
    if not isType(texture, "Texture") or made[texture] then return end
    made[texture] = true
    texture:SetDesaturated(true)
    texture:SetAlpha(0.2)
end

-- runs every 0.2 s while the window is open, after the common dressing
local function dress(frame)
    if forbidden(frame) or not frame:IsShown() then return end
    for _, slotName in pairs(INSPECTPAPERDOLLFRAME_SLOTS or {}) do slot(_G[slotName]) end
    model(_G.InspectModelFrame)
    faction(_G.InspectFaction)
end

UI.Module("skinchar", function()
    UI.Skin.Frame("InspectFrame", dress)
end)
