-- New look: Minimap, what the common dressing (MonraUI/Skin.lua) does not reach.
-- The common dressing (Skin.Frame("Minimap", "minimap")) makes the square and its line. This adds: the header over the
-- map in the bar colour with the zone name in the heading colour, the clock in the text colour, and the round buttons
-- round the map (tracking, calendar, mail, world map, zoom, difficulty, queue) as flat square plates.
local UI = MonraUI.UI
local STYLE, Skin = UI.STYLE, UI.Skin

local made = setmetatable({}, { __mode = "k" }) -- game region/frame -> what we made for it

-- the game's ring and frame art on a button: never its icon
local RING = { "border", "ring", "background" }

local function matches(region, list)
    local art = region.GetAtlas and region:GetAtlas()
    if type(art) ~= "string" then art = region.GetTexture and region:GetTexture() end
    if type(art) ~= "string" and type(art) ~= "number" then return false end
    art = tostring(art):lower()
    for _, pattern in ipairs(list) do
        if art:find(pattern, 1, true) then return true end
    end
    return false
end

local function isType(object, kind)
    return type(object) == "table" and object.GetObjectType and object:GetObjectType() == kind
end

local function clear(region)
    if region and region.SetAlpha and not MonraUI.UI.Skin.Ours[region] then region:SetAlpha(0) end
end

-- the text of a frame's regions takes a colour
local function ink(frame, color)
    if not frame or not frame.GetRegions then return end
    for _, region in ipairs({ frame:GetRegions() }) do
        if isType(region, "FontString") then UI.Color(region, color) end
    end
end

-- a round game button: its ring and pictures off, a flat square plate, the icon kept in full colour
local function flatButton(b)
    if not isType(b, "Button") then return end
    local ours = made[b]
    if not ours then
        ours = {}
        made[b] = ours
        for _, region in ipairs({ b:GetRegions() }) do
            if isType(region, "Texture") and matches(region, RING) then clear(region) end
        end
        for _, get in ipairs({ "GetPushedTexture", "GetDisabledTexture" }) do
            clear(b[get] and b[get](b))
        end
        for _, key in ipairs({ "Border", "Background" }) do clear(b[key]) end
        local normal = b.GetNormalTexture and b:GetNormalTexture()
        if normal and matches(normal, RING) then clear(normal) end
        local hover = b.GetHighlightTexture and b:GetHighlightTexture()
        if hover then
            hover:SetColorTexture(1, 1, 1, 0.08)
            hover:ClearAllPoints()
            hover:SetAllPoints(b)
        end
        ours.plate = Skin.Plate(b, STYLE.panel, nil, 2, STYLE.trim, 0.55)
    end
    -- the icon (the game's own texture of the button, or its first picture) in the text colour, not the gold
    local icon = b.Icon or (b.GetNormalTexture and b:GetNormalTexture())
    if icon and isType(icon, "Texture") and not (icon.GetAtlas and matches(icon, RING)) then
        icon:SetDesaturated(true)
        UI.Tint(icon, STYLE.text, 1)
    end
end

-- the header over the map: bar colour, the zone's name in the heading colour
local function header(cluster)
    local top = cluster.BorderTop
    if not top then return end
    if not made[top] then
        for _, region in ipairs({ top:GetRegions() }) do
            if isType(region, "Texture") then
                -- the game's border pieces; the plate under it is the common dressing's
                if matches(region, RING) or matches(region, { "border", "edge", "frame" }) then clear(region) end
            end
        end
        made[top] = true
    end
    local plate = Skin.Plate(top, STYLE.bar, 1, nil, STYLE.trim, 0.5)
    if plate and plate.bg then UI.Paint(plate.bg, STYLE.bar, 1) end
    ink(cluster.ZoneTextButton, STYLE.heading)
    ink(top.ZoneTextButton, STYLE.heading)
end

-- the buttons the game puts round the map
local ROUND = { "MiniMapTracking", "GameTimeFrame", "MiniMapMailFrame", "MiniMapWorldMapButton", "MinimapZoomIn",
    "MinimapZoomOut", "QueueStatusButton", "MiniMapInstanceDifficulty", "GuildInstanceDifficulty",
    "MiniMapChallengeMode" }

local function dress(frame)
    if not frame then return end
    -- the square and its line come from the common dressing; the map keeps its mask there
    -- the game's round metal ring inside the square, and the ring on its header
    for _, name in ipairs({ "MinimapBorder", "MinimapBorderTop" }) do clear(_G[name]) end
    for _, region in ipairs({ frame:GetRegions() }) do
        if isType(region, "Texture") and matches(region, { "minimapborder", "minimap-border", "ring" }) then clear(region) end
    end
    local cluster = _G.MinimapCluster
    if cluster then
        header(cluster)
        ink(_G.TimeManagerClockButton, STYLE.text)
        for _, name in ipairs(ROUND) do flatButton(_G[name]) end
        for _, child in ipairs({ cluster:GetChildren() }) do
            if isType(child, "Button") and child:IsShown() and not (child.IsForbidden and child:IsForbidden())
                and child.GetNormalTexture and child:GetNormalTexture() and child ~= _G.MinimapCluster.ZoneTextButton then
                flatButton(child)
            end
        end
    end
end

UI.Module("skinhud", function()
    Skin.Frame("Minimap", dress)
end)
