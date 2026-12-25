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
local GOLD = { 0.80, 0.64, 0.32 }
local ROUND = { "MiniMapTracking", "GameTimeFrame", "MiniMapMailFrame", "MiniMapWorldMapButton", "MinimapZoomIn",
    "MinimapZoomOut", "QueueStatusButton", "MiniMapInstanceDifficulty", "GuildInstanceDifficulty",
    "MiniMapChallengeMode" }

---------------------------------------------------------------------------
-- The tray: the buttons other addons hang round the map, gathered behind one button in its corner
---------------------------------------------------------------------------
local CELL, SPACE, COLUMNS = 30, 4, 5
local tray, toggle
local collected = {} -- button -> true once it is ours to place

local function addonButton(child)
    local name = child.GetName and child:GetName()
    if not name or not isType(child, "Button") then return false end
    return name:find("^LibDBIcon10_") ~= nil or name:find("MinimapButton$") ~= nil
end

local function gather(map)
    for _, child in ipairs({ map:GetChildren() }) do
        if child ~= toggle and addonButton(child) and not (child.IsForbidden and child:IsForbidden()) then
            collected[child] = true
        end
    end
end

-- Run again and again: an addon may put its button back on the map, or show and hide it.
local lastTrayW, lastTrayH, lastEmptyShown
local function arrange()
    local list = {}
    for button in pairs(collected) do
        -- a protected or forbidden button cannot be moved in a fight
        if not (button.IsForbidden and button:IsForbidden()) and button:IsShown()
            and not (InCombatLockdown() and button.IsProtected and button:IsProtected()) then
            list[#list + 1] = button
        end
    end
    table.sort(list, function(a, b) return (a:GetName() or "") < (b:GetName() or "") end)
    local trayStrata = tray:GetFrameStrata()
    local trayLevel = tray:GetFrameLevel() + 2
    for i, button in ipairs(list) do
        if button:GetParent() ~= tray and not (InCombatLockdown() and button:IsProtected()) then
            button:SetParent(tray)
            button:RegisterForDrag() -- dragging would send it back round the map
        end
        if button.SetFixedFrameStrata then button:SetFixedFrameStrata(false) end
        if button.SetFixedFrameLevel then button:SetFixedFrameLevel(false) end
        if button:GetFrameStrata() ~= trayStrata then button:SetFrameStrata(trayStrata) end
        if button:GetFrameLevel() ~= trayLevel then button:SetFrameLevel(trayLevel) end
        local alpha = button:GetAlpha()
        if UI.Secret(alpha) or alpha ~= 1 then button:SetAlpha(1) end
        local column, row = (i - 1) % COLUMNS, math.floor((i - 1) / COLUMNS)
        local x = SPACE + CELL / 2 + column * (CELL + SPACE)
        local y = -(SPACE + CELL / 2 + row * (CELL + SPACE))
        if button.lastTrayX ~= x or button.lastTrayY ~= y or button.lastTrayParent ~= tray then
            button.lastTrayX, button.lastTrayY, button.lastTrayParent = x, y, tray
            button:ClearAllPoints()
            button:SetPoint("CENTER", tray, "TOPLEFT", x, y)
        end
    end
    local columns, rows = math.min(#list, COLUMNS), math.ceil(#list / COLUMNS)
    local empty = #list == 0
    if lastEmptyShown ~= empty then
        lastEmptyShown = empty
        tray.empty:SetShown(empty)
    end
    local w = empty and 150 or (SPACE + columns * (CELL + SPACE))
    local h = empty and CELL or (SPACE + rows * (CELL + SPACE))
    if lastTrayW ~= w or lastTrayH ~= h then
        lastTrayW, lastTrayH = w, h
        tray:SetSize(w, h)
    end
end

-- The frame's own lines on a tab: black, gold, black, open towards the map
local function tabArt(f)
    local ground = f:CreateTexture(nil, "BACKGROUND")
    ground:SetColorTexture(0.05, 0.045, 0.035, 1)
    ground:SetAllPoints()
    local function edge(color, from, to, x1, y1, x2, y2, flat)
        local t = f:CreateTexture(nil, "BORDER")
        t:SetColorTexture(color[1], color[2], color[3], 1)
        t:SetPoint(from, f, from, x1, y1)
        t:SetPoint(to, f, to, x2, y2)
        if flat then t:SetHeight(1) else t:SetWidth(1) end
    end
    for i, color in ipairs({ { 0, 0, 0 }, GOLD, { 0, 0, 0 } }) do
        local d = i - 1
        local reach = i == 2 and 1 or 0 -- the gold runs on into the frame's gold
        edge(color, "TOPLEFT", "TOPRIGHT", d, -d, reach, -d, true)
        edge(color, "BOTTOMLEFT", "BOTTOMRIGHT", d, d, reach, d, true)
        edge(color, "TOPLEFT", "BOTTOMLEFT", d, -d, d, d)
    end
end

-- The game's own pieces, each on a tab of its own above the tray's button: tracking and calendar.
-- The list of addons joins the tray, the mail sits inside the map.
local tabs = {}
local function seat(map, index, piece, size)
    if not (piece and piece.SetPoint) or (piece.IsForbidden and piece:IsForbidden()) then return end
    if InCombatLockdown() and piece.IsProtected and piece:IsProtected() then return end
    local tab = tabs[index]
    if not tab then
        tab = CreateFrame("Frame", nil, map)
        tab:SetSize(22, 28)
        tab:SetPoint("BOTTOMRIGHT", map, "BOTTOMLEFT", -1, 58 + (index - 1) * 32)
        tab:SetFrameStrata("HIGH")
        if tab.SetIgnoreParentAlpha then tab:SetIgnoreParentAlpha(true) end
        tabArt(tab)
        tabs[index] = tab
    end
    local shown = piece:IsShown()
    if tab.lastShown ~= shown then
        tab.lastShown = shown
        tab:SetShown(shown) -- no empty tab for a piece the game keeps away
    end
    local width = piece:GetWidth()
    if width and width > 0 then
        local scale = size / width
        if piece.lastSeatScale ~= scale then
            piece.lastSeatScale = scale
            piece:SetScale(scale)
        end
    end
    if piece:GetFrameStrata() ~= "HIGH" then piece:SetFrameStrata("HIGH") end
    local wantLevel = tab:GetFrameLevel() + 3
    if piece:GetFrameLevel() ~= wantLevel then piece:SetFrameLevel(wantLevel) end
    if piece.lastSeatTab ~= tab then
        piece.lastSeatTab = tab
        piece:ClearAllPoints()
        piece:SetPoint("CENTER", tab, "CENTER", 0, 0)
    end
end

-- run again and again: the game lays its pieces out anew
local function seatPieces(map)
    local cluster = _G.MinimapCluster
    if not cluster or (cluster.IsForbidden and cluster:IsForbidden()) then return end
    seat(map, 1, cluster.Tracking or _G.MiniMapTracking, 17)
    seat(map, 2, _G.GameTimeFrame, 17)
    -- day and night is not shown: the clock tells the time
    local diel = cluster.DielFrame
    if diel and not (diel.IsForbidden and diel:IsForbidden()) and not InCombatLockdown() then
        local alpha = diel:GetAlpha()
        if UI.Secret(alpha) or alpha ~= 0 then
            diel:SetAlpha(0)
            diel:EnableMouse(false)
            for _, child in ipairs({ diel:GetChildren() }) do
                if not (child.IsForbidden and child:IsForbidden()) then child:EnableMouse(false) end
            end
        end
    end
    local mail = cluster.IndicatorFrame
    if mail and mail.SetPoint and not (mail.IsForbidden and mail:IsForbidden())
        and not (InCombatLockdown() and mail.IsProtected and mail:IsProtected()) then
        if mail:GetFrameStrata() ~= "MEDIUM" then mail:SetFrameStrata("MEDIUM") end
        local wantLevel = map:GetFrameLevel() + 8
        if mail:GetFrameLevel() ~= wantLevel then mail:SetFrameLevel(wantLevel) end
        if mail.lastMap ~= map then
            mail.lastMap = map
            mail:ClearAllPoints()
            mail:SetPoint("TOPLEFT", map, "TOPLEFT", 4, -14)
        end
    end
    -- the game writes the player's place under the map as well; ours stands by the clock
    local coords = cluster.MinimapContainer and cluster.MinimapContainer.PlayerCoords
    if coords and not (coords.IsForbidden and coords:IsForbidden()) then
        local alpha = coords:GetAlpha()
        if UI.Secret(alpha) or alpha ~= 0 then coords:SetAlpha(0) end
    end
    if _G.AddonCompartmentFrame and not (_G.AddonCompartmentFrame.IsForbidden and _G.AddonCompartmentFrame:IsForbidden()) then
        collected[_G.AddonCompartmentFrame] = true
    end
end

-- The names must not read as a minimap button: OpenMap - MiniMap would lay ours round the edge with the others. It
-- also fades the map's terrain, and these stay seen.
local function createTray(map)
    tray = CreateFrame("Frame", "MonraUI_MapTray", map)
    tray:SetFrameStrata("DIALOG")
        tray:EnableMouse(true)
    if tray.SetIgnoreParentAlpha then tray:SetIgnoreParentAlpha(true) end
    Skin.Plate(tray, STYLE.bg, 0.97, nil, STYLE.trim, 0.55)
    tray.empty = UI.Font(tray, 11, "CENTER")
    tray.empty:SetPoint("CENTER")
    tray.empty:SetText("No addon buttons")
    tray:Hide()

    toggle = CreateFrame("Button", "MonraUI_MapTrayOpener", map)
    -- a tab grown out of the frame's left side, drawn with the frame's own lines: black, gold, black. It ends on
    -- the frame's gold line, so the two read as one piece.
    toggle:SetSize(22, 46)
    toggle:SetPoint("BOTTOMRIGHT", map, "BOTTOMLEFT", -1, 8)
    tray:SetPoint("BOTTOMRIGHT", toggle, "BOTTOMLEFT", -4, 0)
    toggle:SetFrameStrata("HIGH")
    if toggle.SetIgnoreParentAlpha then toggle:SetIgnoreParentAlpha(true) end
    tabArt(toggle)
    -- four small squares
    for i = 0, 3 do
        local dot = toggle:CreateTexture(nil, "ARTWORK")
        dot:SetSize(5, 5)
        dot:SetPoint("CENTER", -2 + (i % 2) * 7, 3 - math.floor(i / 2) * 7)
        dot:SetColorTexture(0.96, 0.87, 0.67, 1)
    end
    local hover = toggle:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.12)
    toggle:SetScript("OnClick", function()
        gather(map)
        arrange()
        tray:SetShown(not tray:IsShown())
    end)
    toggle:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Addon buttons")
        GameTooltip:Show()
    end)
    toggle:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

---------------------------------------------------------------------------
-- The map's window after Guild Wars 2, painted like our health bars: a soft shadow and a thin gold line round the
-- map, the zone's name and the clock each on a stroke of ink across its edge. Everything is our own and anchored to the map; OpenMap - MiniMap keeps what is its own.
---------------------------------------------------------------------------
local SHADOW = 9
local art

-- a frame of the art's own: seen also while the map's terrain is faded
local function layer(map)
    local f = CreateFrame("Frame", nil, map)
    if f.SetIgnoreParentAlpha then f:SetIgnoreParentAlpha(true) end
    return f
end

-- one-pixel lines round the frame, `out` pixels outside it
local function ring(f, out, alpha, color)
    local function line(from, to, x1, y1, x2, y2, flat)
        local t = f:CreateTexture(nil, "BACKGROUND")
        t:SetColorTexture(color and color[1] or 0, color and color[2] or 0, color and color[3] or 0, alpha)
        t:SetPoint(from, f, from, x1, y1)
        t:SetPoint(to, f, to, x2, y2)
        if flat then t:SetHeight(1) else t:SetWidth(1) end
    end
    line("TOPLEFT", "TOPRIGHT", -out, out, out, out, true)
    line("BOTTOMLEFT", "BOTTOMRIGHT", -out, -out, out, -out, true)
    line("TOPLEFT", "BOTTOMLEFT", -out, out - 1, -out, -out + 1)
    line("TOPRIGHT", "BOTTOMRIGHT", out, out - 1, out, -out + 1)
end

-- a stroke of ink across the map's edge with words on it
local function stroke(parent, point, width, height, size)
    local box = CreateFrame("Frame", nil, parent)
    box:SetFrameLevel(parent:GetFrameLevel() + 1)
    box:SetSize(width, height)
    box:SetPoint("CENTER", parent, point)
    UI.Frames.plate(box)
    local text = UI.Font(box, size, "CENTER")
    text:SetPoint("CENTER", 0, 0)
    text:SetWidth(width)
    text:SetWordWrap(false)
    return text
end

local function createArt(map)
    art = {}
    art.shadow = layer(map)
    art.shadow:SetAllPoints(map)
    ring(art.shadow, 0, 1)
    for i = 1, SHADOW do ring(art.shadow, i, 0.55 * (1 - i / (SHADOW + 1))) end


    art.words = layer(map)
    art.words:SetAllPoints(map)
    art.words:SetFrameLevel(map:GetFrameLevel() + 5)
    ring(art.words, 0, 1)
    ring(art.words, 1, 0.85, GOLD)
    ring(art.words, 2, 1)
    art.zone = stroke(art.words, "TOP", map:GetWidth() - 40, 18, 13)
    art.clock = stroke(art.words, "BOTTOM", 160, 14, 11)
end

local ZONE_COLORS = { sanctuary = { 0.41, 0.80, 0.94 }, friendly = { 0.35, 0.95, 0.35 },
    contested = { 1.00, 0.75, 0.20 }, hostile = { 1.00, 0.30, 0.25 } }

-- what follows the zone, the time and the player's place
local lastZone, lastZonePvp, lastClock, lastSquare
local function refreshArt()
    -- a round map (OpenMap's choice) has its own ring: the square art stays away
    local square = not GetMinimapShape or GetMinimapShape() == "SQUARE"
    local words = square
    if lastSquare ~= square then
        lastSquare = square
        art.shadow:SetShown(square)
        art.words:SetShown(words)
    end
    -- the game's header says the same: unseen while ours is up, not hidden
    if words or art.veiled then
        local cluster = _G.MinimapCluster
        -- any of them may be missing on a client: pairs, so one gap does not end the list
        local wantAlpha = words and 0 or 1
        for _, region in pairs({ top = cluster and cluster.BorderTop, zone = cluster and cluster.ZoneTextButton,
            clock = _G.TimeManagerClockButton }) do
            local alpha = region:GetAlpha()
            if UI.Secret(alpha) or alpha ~= wantAlpha then region:SetAlpha(wantAlpha) end
        end
        art.veiled = words
    end
    if not words then return end
    local zoneText = GetMinimapZoneText()
    if UI.Secret(zoneText) or zoneText ~= lastZone then
        lastZone = not UI.Secret(zoneText) and zoneText or nil
        art.zone:SetText(zoneText)
    end
    local pvp = C_PvP and C_PvP.GetZonePVPInfo and C_PvP.GetZonePVPInfo()
    local pvpKey = (not UI.Secret(pvp) and pvp) or false
    if lastZonePvp ~= pvpKey then
        lastZonePvp = pvpKey
        local color = pvpKey and ZONE_COLORS[pvpKey] or { 1, 0.92, 0.70 }
        art.zone:SetTextColor(color[1], color[2], color[3])
    end
    local zone = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local place = zone and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(zone, "player")
    local x, y
    if place then x, y = place:GetXY() end
    -- an instance gives no place
    local clockText
    local now = date(UI.Clock() == "12" and "%I:%M %p" or "%H:%M")
    if type(x) ~= "nil" and type(y) ~= "nil" and not UI.Secret(x) and not UI.Secret(y) then
        clockText = string.format("%s   %.1f, %.1f", now, x * 100, y * 100)
    else
        clockText = now
    end
    if lastClock ~= clockText then
        lastClock = clockText
        art.clock:SetText(clockText)
    end
end

local ticker
local function paintMap(map)
    if not art then createArt(map) end
    refreshArt()
end

local function dress(frame)
    if not frame then return end
    paintMap(frame)
    if not tray then createTray(frame) end
    if not ticker then
        -- one ticker refreshes art, re-seats game pieces, and gathers late addon buttons
        ticker = C_Timer.NewTicker(1, function()
            refreshArt()
            seatPieces(frame)
            gather(frame)
            arrange()
        end)
    end
    seatPieces(frame)
    gather(frame)
    arrange()
    -- the square and its line come from the common dressing; the map keeps its mask there
    -- the game's round metal ring inside the square, and the ring on its header
    for _, name in ipairs({ "MinimapBorder", "MinimapBorderTop", "MinimapCompassTexture" }) do clear(_G[name]) end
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
