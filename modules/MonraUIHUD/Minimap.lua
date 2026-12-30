-- New look: Minimap in Monra UI's painted style (dark translucent chrome, warm gold hairlines, soft shadow lettering).
-- Owns the minimap frame, header/footer strips inside the edges (so nothing spills over neighbouring frames), a
-- compact vertical rail of matching rounded buttons on the left (addon tray toggle, tracking, calendar), and the
-- expandable addon button tray. OpenMap - MiniMap keeps its own shape/layout when installed.
local UI = MonraUI.UI
local STYLE, Skin = UI.STYLE, UI.Skin
local P = UI.Painted
local MEDIA = "Interface\\AddOns\\MonraUI\\media\\"
local GOLD = { 0.89, 0.75, 0.47 }

local made = setmetatable({}, { __mode = "k" }) -- game region/frame -> what we made for it
local Ours = Skin.Ours

local function mine(...)
    for i = 1, select("#", ...) do
        local obj = select(i, ...)
        if obj ~= nil then Ours[obj] = true end
    end
end

-- the game's ring and frame art on a button: never its icon
local RING = { "border", "ring", "background" }

local function matches(region, list)
    local art = region.GetAtlas and region:GetAtlas()
    if UI.Secret(art) then return false end
    if type(art) ~= "string" then
        art = region.GetTexture and region:GetTexture()
        if UI.Secret(art) then return false end
    end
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
    if region and region.SetAlpha and not Ours[region] then region:SetAlpha(0) end
end

local function openMapLoaded()
    return C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("OpenMap_MiniMap") and true or false
end

-- the text of a frame's regions takes a colour
local function ink(frame, color)
    if not frame or not frame.GetRegions then return end
    for _, region in ipairs({ frame:GetRegions() }) do
        if isType(region, "FontString") then UI.Color(region, color) end
    end
end

-- Connected GW2/Monra tab frame: black, gold, black, open towards the map so its gold line merges flush into the map's
-- gold border (out = 1 outside map). Subtle paint.tga texture matches the painted brush style.
local function tabArt(f)
    local ground = f:CreateTexture(nil, "BACKGROUND", nil, -6)
    ground:SetColorTexture(0.05, 0.045, 0.038, 0.96)
    ground:SetAllPoints()
    local wash = f:CreateTexture(nil, "BACKGROUND", nil, -5)
    wash:SetTexture(MEDIA .. "paint.tga")
    wash:SetVertexColor(0.28, 0.25, 0.20, 0.28)
    wash:SetAllPoints()
    mine(ground, wash)
    local edges = {}
    local function edge(color, from, to, x1, y1, x2, y2, flat, alpha)
        local t = f:CreateTexture(nil, "BORDER", nil, 0)
        t:SetColorTexture(color[1], color[2], color[3], alpha or 1)
        t:SetPoint(from, f, from, x1, y1)
        t:SetPoint(to, f, to, x2, y2)
        if flat then t:SetHeight(1) else t:SetWidth(1) end
        mine(t)
        return t
    end
    for i, color in ipairs({ { 0, 0, 0 }, GOLD, { 0, 0, 0 } }) do
        local d = i - 1
        local reach = i == 2 and 1 or 0 -- the gold line joins the minimap's own gold rim
        local a = i == 2 and 0.85 or 0.95
        edges[#edges + 1] = edge(color, "TOPLEFT", "TOPRIGHT", d, -d, reach, -d, true, a)
        edges[#edges + 1] = edge(color, "BOTTOMLEFT", "BOTTOMRIGHT", d, d, reach, d, true, a)
        edges[#edges + 1] = edge(color, "TOPLEFT", "BOTTOMLEFT", d, -d, d, d, false, a)
    end
    return {
        SetLit = function(_, lit)
            local c = lit and { 1, 0.90, 0.62 } or GOLD
            local a = lit and 1 or 0.85
            for idx = 4, 6 do edges[idx]:SetColorTexture(c[1], c[2], c[3], a) end
        end,
    }
end

local function paintedSlot(frame)
    return tabArt(frame)
end

-- Strips the game's circular ring/border/background art from a minimap button without hiding its icon.
local function stripRing(b)
    if not b then return end
    for _, region in ipairs({ b:GetRegions() }) do
        if isType(region, "Texture") and matches(region, RING) then clear(region) end
    end
    for _, get in ipairs({ "GetPushedTexture", "GetDisabledTexture" }) do
        clear(b[get] and b[get](b))
    end
    for _, key in ipairs({ "Border", "Background" }) do clear(b[key]) end
    local normal = b.GetNormalTexture and b:GetNormalTexture()
    if normal and matches(normal, RING) then clear(normal) end
end

-- a round game button outside our left rail: ring off, painted rounded plate, icon kept clean
local function flatButton(b)
    if not isType(b, "Button") then return end
    local ours = made[b]
    if not ours then
        ours = {}
        made[b] = ours
        stripRing(b)
        local hover = b.GetHighlightTexture and b:GetHighlightTexture()
        if hover then
            hover:SetColorTexture(1, 0.93, 0.73, 0.12)
            hover:ClearAllPoints()
            hover:SetPoint("TOPLEFT", 2, -2)
            hover:SetPoint("BOTTOMRIGHT", -2, 2)
        end
        ours.slot = paintedSlot(b, 6, 0.30, false)
    end
    local icon = b.Icon or (b.GetNormalTexture and b:GetNormalTexture())
    if icon and isType(icon, "Texture") and not (icon.GetAtlas and matches(icon, RING)) then
        icon:SetDesaturated(true)
        UI.Tint(icon, P.CREAM, 0.92)
    end
end

-- the buttons the game puts round the map (Tracking, Calendar and the group finder eye live in our left rail instead)
local ROUND = { "MiniMapMailFrame", "MiniMapWorldMapButton", "MinimapZoomIn",
    "MinimapZoomOut", "MiniMapInstanceDifficulty", "GuildInstanceDifficulty",
    "MiniMapChallengeMode" }

---------------------------------------------------------------------------
-- The tray: the buttons other addons hang round the map, gathered behind one button on the left rail
---------------------------------------------------------------------------
local CELL, SPACE, COLUMNS = 30, 4, 5
local RAIL_W, RAIL_H, RAIL_TOGGLE_H, RAIL_GAP, RAIL_OUT = 24, 26, 34, 4, 1
local tray, toggle, toggleSlot
local collected = {} -- button -> true once it is ours to place

local function addonButton(child)
    local name = child.GetName and child:GetName()
    if not name or not isType(child, "Button") then return false end
    return name:find("^LibDBIcon10_") ~= nil or name:find("MinimapButton$") ~= nil
end

local function gather(map)
    for _, child in ipairs({ map:GetChildren() }) do
        if child ~= toggle and addonButton(child)
            and not (child.IsForbidden and child:IsForbidden())
            and not (child.IsProtected and child:IsProtected()) then
            collected[child] = true
        end
    end
end

local function placedAt(button, x, y)
    if button.GetNumPoints and button:GetNumPoints() ~= 1 then return false end
    if not button.GetPoint then return true end
    local point, relativeTo, relativePoint, px, py = button:GetPoint(1)
    if UI.Secret(point) or UI.Secret(relativeTo) or UI.Secret(relativePoint)
        or UI.Secret(px) or UI.Secret(py) then
        return false
    end
    return point == "CENTER" and relativeTo == tray and relativePoint == "TOPLEFT"
        and type(px) == "number" and math.abs(px - x) <= 0.5
        and type(py) == "number" and math.abs(py - y) <= 0.5
end

-- Run again and again: an addon may put its button back on the map, or show and hide it.
local lastTrayW, lastTrayH, lastEmptyShown
local function arrange()
    local list = {}
    local inCombat = InCombatLockdown()
    for button in pairs(collected) do
        -- Never touch or reparent forbidden/protected buttons (toggles tray in combat safely).
        if not (button.IsForbidden and button:IsForbidden()) and not (button.IsProtected and button:IsProtected())
            and button:IsShown() then
            list[#list + 1] = button
        end
    end
    table.sort(list, function(a, b) return (a:GetName() or "") < (b:GetName() or "") end)
    local trayStrata = tray:GetFrameStrata()
    local trayLevel = tray:GetFrameLevel() + 2
    for i, button in ipairs(list) do
        if not inCombat and button:GetParent() ~= tray then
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
        -- Verify the real anchor as well: an addon may re-anchor its button back to the minimap while leaving it
        -- parented to the tray (or after reparenting), which cached coordinates alone cannot detect.
        if button:GetParent() == tray
            and (button.lastTrayX ~= x or button.lastTrayY ~= y or button.lastTrayParent ~= tray
                or not placedAt(button, x, y)) then
            button.lastTrayX, button.lastTrayY, button.lastTrayParent = x, y, tray
            if not inCombat and button.RegisterForDrag then button:RegisterForDrag() end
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
    local w = empty and 140 or (SPACE + columns * (CELL + SPACE))
    local h = empty and (CELL + SPACE * 2) or (SPACE + rows * (CELL + SPACE))
    if lastTrayW ~= w or lastTrayH ~= h then
        lastTrayW, lastTrayH = w, h
        tray:SetSize(w, h)
    end
end

-- Left rail slots: tray opener at the bottom, then Tracking, Calendar and the group finder eye stacked tightly with no
-- gaps when one hides.
local tabs = {}
local tabOrder = { "tracking", "calendar", "queue" }

local function railSlot(map, key)
    local tab = tabs[key]
    if not tab then
        tab = CreateFrame("Frame", nil, map)
        tab:SetSize(RAIL_W, RAIL_H)
        tab:SetFrameStrata("HIGH")
        if tab.SetIgnoreParentAlpha then tab:SetIgnoreParentAlpha(true) end
        tab.slot = paintedSlot(tab)
        tabs[key] = tab
    end
    return tab
end

local function layoutRail(map)
    local y = 8 + RAIL_TOGGLE_H + RAIL_GAP
    for _, key in ipairs(tabOrder) do
        local tab = tabs[key]
        if tab and tab.lastShown then
            if tab.lastRailY ~= y then
                tab.lastRailY = y
                tab:ClearAllPoints()
                tab:SetPoint("BOTTOMRIGHT", map, "BOTTOMLEFT", -RAIL_OUT, y)
            end
            y = y + RAIL_H + RAIL_GAP
        end
    end
end

local function seat(map, key, piece, iconSize)
    if not (piece and piece.SetPoint) or (piece.IsForbidden and piece:IsForbidden()) then
        if tabs[key] then
            tabs[key].lastShown = false
            tabs[key]:Hide()
        end
        return
    end
    if InCombatLockdown() and piece.IsProtected and piece:IsProtected() then return end
    local tab = railSlot(map, key)
    local shown = piece:IsShown() and true or false
    if tab.lastShown ~= shown then
        tab.lastShown = shown
        tab:SetShown(shown)
    end
    if not made[piece] then
        made[piece] = { rail = true }
        stripRing(piece)
        if piece.Button then stripRing(piece.Button) end
        local hover = piece.GetHighlightTexture and piece:GetHighlightTexture()
        if hover then
            hover:SetColorTexture(1, 0.93, 0.73, 0.14)
            hover:ClearAllPoints()
            hover:SetPoint("TOPLEFT", tab, "TOPLEFT", 2, -2)
            hover:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -2, 2)
        end
    end
    local icon = piece.Icon or (piece.GetNormalTexture and piece:GetNormalTexture())
        or (piece.Button and piece.Button.StateTexture)
    if icon and isType(icon, "Texture") and not (icon.GetAtlas and matches(icon, RING)) then
        -- Keep the calendar readable (gold tint) and tracking consistent with our cream palette
        if key == "tracking" then
            icon:SetDesaturated(true)
            UI.Tint(icon, P.CREAM, 0.95)
        else
            icon:SetDesaturated(true)
            UI.Tint(icon, GOLD, 1)
        end
    end
    local width = piece:GetWidth()
    if type(width) == "number" and not UI.Secret(width) and width > 4 then
        local scale = math.max(0.5, math.min(1.5, iconSize / width))
        if piece.lastSeatScale ~= scale then
            piece.lastSeatScale = scale
            piece:SetScale(scale)
        end
    end
    if piece:GetFrameStrata() ~= "HIGH" then piece:SetFrameStrata("HIGH") end
    local wantLevel = tab:GetFrameLevel() + 3
    if piece:GetFrameLevel() ~= wantLevel then piece:SetFrameLevel(wantLevel) end
    -- (the game puts its eye back where it wants it whenever it lays its bars out: seen by the anchor)
    local anchor = piece.GetPoint and select(2, piece:GetPoint(1))
    if piece.lastSeatTab ~= tab or UI.Secret(anchor) or anchor ~= tab then
        piece.lastSeatTab = tab
        piece:ClearAllPoints()
        piece:SetPoint("CENTER", tab, "CENTER", 0, 0)
    end
end

-- run again and again: the game lays its pieces out anew
local function seatPieces(map)
    local cluster = _G.MinimapCluster
    if not cluster or (cluster.IsForbidden and cluster:IsForbidden()) then return end
    seat(map, "tracking", cluster.Tracking or _G.MiniMapTracking, 20)
    seat(map, "calendar", _G.GameTimeFrame, 20)
    -- shown only while listed or queued; it keeps the game's own animation
    seat(map, "queue", _G.QueueStatusButton, 23)
    layoutRail(map)
    -- the game's day and night dial is hidden: ours stands with the biomes (Biomes.lua)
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
            mail:SetPoint("TOPLEFT", map, "TOPLEFT", 5, -24)
        end
    end
    -- the game writes the player's place under the map as well; ours stands inside the bottom strip
    local coords = cluster.MinimapContainer and cluster.MinimapContainer.PlayerCoords
    if coords and not (coords.IsForbidden and coords:IsForbidden()) then
        local alpha = coords:GetAlpha()
        if UI.Secret(alpha) or alpha ~= 0 then coords:SetAlpha(0) end
    end
    -- Hide Blizzard's addon compartment counter instead of putting a bare number button into the tray.
    local addonComp = _G.AddonCompartmentFrame
    if addonComp and not (addonComp.IsForbidden and addonComp:IsForbidden())
        and not (addonComp.IsProtected and addonComp:IsProtected()) and not InCombatLockdown() then
        local alpha = addonComp:GetAlpha()
        if UI.Secret(alpha) or alpha ~= 0 then
            addonComp:SetAlpha(0)
            addonComp:EnableMouse(false)
        end
    end
end

local function createTray(map)
    tray = CreateFrame("Frame", "MonraUI_MapTray", map)
    tray:SetFrameStrata("DIALOG")
    tray:EnableMouse(true)
    if tray.SetIgnoreParentAlpha then tray:SetIgnoreParentAlpha(true) end
    local bg = P.slice(tray, "box6.tga", 8, "BACKGROUND", -6)
    bg:SetAllPoints()
    bg:SetVertexColor(0.06, 0.055, 0.052, 0.96)
    local line = P.slice(tray, "box6line.tga", 8, "BORDER", 0)
    line:SetAllPoints()
    line:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 0.45)
    local topGlow = tray:CreateTexture(nil, "BACKGROUND", nil, -5)
    topGlow:SetTexture(UI.WHITE)
    topGlow:SetPoint("TOPLEFT", 2, -1)
    topGlow:SetPoint("TOPRIGHT", -2, -1)
    topGlow:SetHeight(16)
    topGlow:SetGradient("VERTICAL",
        CreateColor(GOLD[1], GOLD[2], GOLD[3], 0), CreateColor(GOLD[1], GOLD[2], GOLD[3], 0.08))
    mine(bg, line, topGlow)
    tray.empty = P.words(tray, 11.5, P.MUTED, false, "CENTER")
    tray.empty:SetPoint("CENTER")
    tray.empty:SetText("No addon buttons")
    tray:Hide()

    toggle = CreateFrame("Button", "MonraUI_MapTrayOpener", map)
    toggle:SetSize(RAIL_W, RAIL_TOGGLE_H)
    toggle:SetPoint("BOTTOMRIGHT", map, "BOTTOMLEFT", -RAIL_OUT, 8)
    toggle:SetFrameStrata("HIGH")
    if toggle.SetIgnoreParentAlpha then toggle:SetIgnoreParentAlpha(true) end
    toggleSlot = paintedSlot(toggle)
    tray:SetPoint("BOTTOMRIGHT", toggle, "BOTTOMLEFT", -6, 0)
    -- four small cream squares centered neatly inside the tray tab
    for i = 0, 3 do
        local dot = toggle:CreateTexture(nil, "ARTWORK")
        dot:SetSize(5, 5)
        dot:SetPoint("CENTER", -2.5 + (i % 2) * 7, 3.5 - math.floor(i / 2) * 7)
        dot:SetColorTexture(P.CREAM[1], P.CREAM[2], P.CREAM[3], 0.95)
        mine(dot)
    end
    local hover = toggle:CreateTexture(nil, "HIGHLIGHT")
    hover:SetPoint("TOPLEFT", 2, -2)
    hover:SetPoint("BOTTOMRIGHT", -2, 2)
    hover:SetColorTexture(1, 0.93, 0.73, 0.10)
    mine(hover)
    local function syncToggleLit()
        toggleSlot:SetLit(toggle.hovered or tray:IsShown())
    end
    toggle:SetScript("OnClick", function()
        -- Show first so any button OnShow handler that re-anchors to the minimap runs before arrange() snaps it back.
        tray:SetShown(not tray:IsShown())
        if tray:IsShown() then
            gather(map)
            arrange()
        end
        syncToggleLit()
    end)
    toggle:SetScript("OnEnter", function(self)
        self.hovered = true
        syncToggleLit()
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Addon buttons")
        GameTooltip:Show()
    end)
    toggle:SetScript("OnLeave", function(self)
        self.hovered = nil
        syncToggleLit()
        GameTooltip:Hide()
    end)
end

---------------------------------------------------------------------------
-- Map frame: soft outer shadow, thin dark bezel + warm gold hairline, header and footer strips seated cleanly inside
-- the map edges so nothing spills out or collides with neighbouring frames.
---------------------------------------------------------------------------
local SHADOW = 7
local art

local function layer(map)
    local f = CreateFrame("Frame", nil, map)
    if f.SetIgnoreParentAlpha then f:SetIgnoreParentAlpha(true) end
    return f
end

local function ring(f, out, alpha, color)
    local function line(from, to, x1, y1, x2, y2, flat)
        local t = f:CreateTexture(nil, "BACKGROUND")
        t:SetColorTexture(color and color[1] or 0, color and color[2] or 0, color and color[3] or 0, alpha)
        t:SetPoint(from, f, from, x1, y1)
        t:SetPoint(to, f, to, x2, y2)
        if flat then t:SetHeight(1) else t:SetWidth(1) end
        mine(t)
    end
    line("TOPLEFT", "TOPRIGHT", -out, out, out, out, true)
    line("BOTTOMLEFT", "BOTTOMRIGHT", -out, -out, out, -out, true)
    line("TOPLEFT", "BOTTOMLEFT", -out, out - 1, -out, -out + 1)
    line("TOPRIGHT", "BOTTOMRIGHT", out, out - 1, out, -out + 1)
end

-- Our signature ink brush stroke (3-slice ink.tga with ragged ends), registered in Ours so Skin.lua keeps it.
local INK_END, INK_CUT = 24, 0.18
local function inkStroke(parent, width, height, padX, padY)
    local box = CreateFrame("Frame", nil, parent)
    box:SetFrameLevel(parent:GetFrameLevel() + 1)
    box:SetSize(width, height)
    local function piece(from, to)
        local t = box:CreateTexture(nil, "BACKGROUND", nil, -4)
        t:SetTexture(MEDIA .. "ink.tga")
        t:SetTexCoord(from, to, 0, 1)
        mine(t)
        return t
    end
    local left, middle, right = piece(0, INK_CUT), piece(INK_CUT, 1 - INK_CUT), piece(1 - INK_CUT, 1)
    left:SetPoint("TOPLEFT", -padX, padY)
    left:SetPoint("BOTTOMLEFT", -padX, -padY)
    left:SetWidth(INK_END)
    right:SetPoint("TOPRIGHT", padX, padY)
    right:SetPoint("BOTTOMRIGHT", padX, -padY)
    right:SetWidth(INK_END)
    middle:SetPoint("TOPLEFT", left, "TOPRIGHT")
    middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
    return box
end

local function createArt(map)
    art = {}
    art.shadow = layer(map)
    art.shadow:SetAllPoints(map)
    for i = 1, SHADOW do
        ring(art.shadow, 2 + i, 0.42 * (1 - i / (SHADOW + 1)))
    end

    art.words = layer(map)
    art.words:SetAllPoints(map)
    art.words:SetFrameLevel(map:GetFrameLevel() + 5)
    -- dark inner hairline, warm gold trim, dark outer edge
    ring(art.words, 0, 1)
    ring(art.words, 1, 0.85, GOLD)
    ring(art.words, 2, 1)

    local mapW = map:GetWidth() or 190
    if UI.Secret(mapW) or mapW < 100 then mapW = 190 end

    -- Top zone name on a ragged ink brush stroke seated flush inside the top edge (symmetrical with bottom bar).
    local topBar = inkStroke(art.words, math.max(120, mapW - 44), 20, 16, 2)
    art.zone = P.words(topBar, 13, P.CREAM, true, "CENTER")
    art.zone:SetPoint("LEFT", topBar, "LEFT", 4, 0)
    art.zone:SetPoint("RIGHT", topBar, "RIGHT", -4, 0)

    -- Bottom clock + coords on a ragged ink brush stroke seated FLUSH inside the bottom edge so it never spills down
    -- onto Quest Tracker Pro or anything placed below the minimap.
    local botBar = inkStroke(art.words, math.max(132, mapW - 36), 17, 12, 2)
    art.clock = P.words(botBar, 11, P.TEXT, false, "LEFT")
    art.clock:SetPoint("LEFT", botBar, "LEFT", 8, 0)
    art.coords = P.words(botBar, 11, GOLD, false, "RIGHT")
    art.coords:SetPoint("RIGHT", botBar, "RIGHT", -8, 0)
    art.topBar, art.botBar = topBar, botBar
    art.lastMapW = mapW
end

-- Edit Mode's "Header Underneath": the game moves its zone name under the map, so our two strips change places
local function seatBars()
    local header = _G.MinimapCluster and _G.MinimapCluster.ZoneTextButton
    local point = header and header:GetPoint(1)
    local under = not UI.Secret(point) and type(point) == "string" and point:find("BOTTOM", 1, true) ~= nil
    if art.under == under then return end
    art.under = under
    local upper, lower = art.topBar, art.botBar
    if under then upper, lower = lower, upper end
    upper:ClearAllPoints()
    upper:SetPoint("TOP", art.words, "TOP", 0, -3)
    lower:ClearAllPoints()
    lower:SetPoint("BOTTOM", art.words, "BOTTOM", 0, 3)
end

local ZONE_COLORS = {
    sanctuary = { 0.48, 0.82, 0.94 },
    friendly = { 0.46, 0.88, 0.46 },
    contested = { 0.95, 0.77, 0.34 },
    hostile = { 0.92, 0.38, 0.34 },
}

-- Level ranges by map id: the game's own C_Map.GetMapLevels answers 0 everywhere on WoW Forever.
local LEVELS = {
    -- Eastern Kingdoms
    [1416] = { 30, 40 }, [1417] = { 30, 40 }, [1418] = { 35, 45 }, [1419] = { 45, 55 }, [1420] = { 1, 10 },
    [1421] = { 10, 20 }, [1422] = { 51, 58 }, [1423] = { 53, 60 }, [1424] = { 20, 30 }, [1425] = { 40, 50 },
    [1426] = { 1, 10 }, [1427] = { 43, 50 }, [1428] = { 50, 58 }, [1429] = { 1, 10 }, [1430] = { 55, 60 },
    [1431] = { 18, 30 }, [1432] = { 10, 20 }, [1433] = { 15, 25 }, [1434] = { 30, 45 }, [1435] = { 35, 45 },
    [1436] = { 10, 20 }, [1437] = { 20, 30 },
    -- Kalimdor
    [1411] = { 1, 10 }, [1412] = { 1, 10 }, [1413] = { 10, 25 }, [1438] = { 1, 10 }, [1439] = { 10, 20 },
    [1440] = { 18, 30 }, [1441] = { 25, 35 }, [1442] = { 15, 27 }, [1443] = { 30, 40 }, [1444] = { 40, 50 },
    [1445] = { 35, 45 }, [1446] = { 40, 50 }, [1447] = { 45, 55 }, [1448] = { 48, 55 }, [1449] = { 48, 55 },
    [1451] = { 55, 60 }, [1452] = { 55, 60 },
    -- zones new in WoW Forever
    [2482] = { 55, 60 }, [2521] = { 1, 12 }, [2548] = { 35, 45 }, [2652] = { 35, 45 },
}

-- The level range of the zone the player is in, in the difficulty colour the world map uses, or nil (cities and
-- places without one). Caves and floors have maps of their own, so the search climbs up to the zone, never past it.
local function zoneLevels()
    if not (C_Map and C_Map.GetMapInfo and C_Map.GetBestMapForUnit) then return nil end
    local mapID = C_Map.GetBestMapForUnit("player")
    local zoneType = Enum.UIMapType.Zone
    while type(mapID) == "number" and not UI.Secret(mapID) and mapID > 0 do
        local info = C_Map.GetMapInfo(mapID)
        if not info or info.mapType < zoneType then return nil end
        local range = LEVELS[mapID]
        if range then
            local low, high = range[1], range[2]
            local level = UnitLevel("player")
            local color
            if not UI.Secret(level) and level < low then
                color = GetQuestDifficultyColor(low)
            elseif not UI.Secret(level) and level > high then
                color = GetQuestDifficultyColor(high - 2)
            else
                color = QuestDifficultyColors.difficult
            end
            return string.format("|cff%02x%02x%02x%d-%d|r", math.floor(color.r * 255 + 0.5),
                math.floor(color.g * 255 + 0.5), math.floor(color.b * 255 + 0.5), low, high)
        end
        mapID = info.parentMapID
    end
end

-- what follows the zone, the time and the player's place
local lastZone, lastLevels, lastZonePvp, lastClock, lastCoords, lastSquare, lastHasCoords
local function refreshArt()
    -- a round map (OpenMap's choice) has its own ring: the square art stays away
    local square = not GetMinimapShape or GetMinimapShape() == "SQUARE"
    if lastSquare ~= square then
        lastSquare = square
        art.shadow:SetShown(square)
        art.words:SetShown(square)
    end
    -- the game's header says the same: unseen while ours is up, not hidden (disable mouse so clicks don't leak)
    if square or art.veiled then
        local cluster = _G.MinimapCluster
        local wantAlpha = square and 0 or 1
        local inCombat = InCombatLockdown()
        for _, region in pairs({
            top = cluster and cluster.BorderTop,
            zone = cluster and cluster.ZoneTextButton,
            clock = _G.TimeManagerClockButton,
        }) do
            local alpha = region:GetAlpha()
            if UI.Secret(alpha) or alpha ~= wantAlpha then region:SetAlpha(wantAlpha) end
            if region.EnableMouse and not inCombat
                and not (region.IsForbidden and region:IsForbidden())
                and not (region.IsProtected and region:IsProtected()) then
                region:EnableMouse(not square)
            end
        end
        art.veiled = square
    end
    if not square then return end
    seatBars()
    if UI.Biomes then UI.Biomes.Refresh(art.words, art.topBar, art.under) end
    local curW = art.words:GetWidth()
    if type(curW) == "number" and not UI.Secret(curW) and curW >= 100 and curW ~= art.lastMapW then
        art.lastMapW = curW
        art.topBar:SetWidth(math.max(120, curW - 44))
        art.botBar:SetWidth(math.max(132, curW - 36))
    end
    local zoneText = GetMinimapZoneText()
    local levels = zoneLevels()
    if UI.Secret(zoneText) or zoneText ~= lastZone or levels ~= lastLevels then
        lastZone = not UI.Secret(zoneText) and zoneText or nil
        lastLevels = levels
        -- on the left of the name, so a long name is cut at its end and the range stays
        art.zone:SetText(levels and not UI.Secret(zoneText) and (levels .. "  " .. zoneText) or zoneText)
    end
    local pvp = C_PvP and C_PvP.GetZonePVPInfo and C_PvP.GetZonePVPInfo()
    local pvpKey = (not UI.Secret(pvp) and pvp) or false
    if lastZonePvp ~= pvpKey then
        lastZonePvp = pvpKey
        local color = pvpKey and ZONE_COLORS[pvpKey] or P.CREAM
        art.zone:SetTextColor(color[1], color[2], color[3])
    end
    local zone = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    if UI.Secret(zone) then zone = nil end
    local place = zone and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(zone, "player")
    local x, y
    if place then x, y = place:GetXY() end
    local hasCoords = type(x) ~= "nil" and type(y) ~= "nil" and not UI.Secret(x) and not UI.Secret(y)
    local now = date(UI.Clock() == "12" and "%I:%M %p" or "%H:%M")
    if lastClock ~= now then
        lastClock = now
        art.clock:SetText(now)
    end
    local coordText = hasCoords and string.format("%.1f, %.1f", x * 100, y * 100) or ""
    if lastCoords ~= coordText then
        lastCoords = coordText
        art.coords:SetText(coordText)
    end
    if lastHasCoords ~= hasCoords then
        lastHasCoords = hasCoords
        art.clock:ClearAllPoints()
        if hasCoords then
            art.clock:SetJustifyH("LEFT")
            art.clock:SetPoint("LEFT", art.botBar, "LEFT", 8, 0)
        else
            art.clock:SetJustifyH("CENTER")
            art.clock:SetPoint("CENTER", art.botBar, "CENTER", 0, 0)
        end
    end
end

local masked
local function paintMap(map)
    if not masked then
        masked = true
        -- Keep OpenMap - MiniMap's chosen shape when it is installed; otherwise default to a square minimap.
        if not openMapLoaded() then
            map:SetMaskTexture(UI.WHITE)
            GetMinimapShape = function() return "SQUARE" end
        end
    end
    if not art then createArt(map) end
    refreshArt()
end

-- The game's cluster keeps room for the header art we hide, so a map left in its corner stands well off the
-- screen's edges: it is moved into the corner. A cluster the player has taken elsewhere is left alone.
local NEAR, EDGE = 90, 4
local function corner(map)
    local cluster = _G.MinimapCluster
    if openMapLoaded() or not (cluster and cluster.GetRight) or InCombatLockdown() then return end
    local right, top, scale = cluster:GetRight(), cluster:GetTop(), cluster:GetEffectiveScale()
    local wide, high, own = UIParent:GetRight(), UIParent:GetTop(), UIParent:GetEffectiveScale()
    if not (right and top and wide and high) or UI.Secret(right) or UI.Secret(top) then return end
    if wide * own - right * scale > NEAR or high * own - top * scale > NEAR then return end
    local point, to, _, x, y = map:GetPoint(1)
    if map:GetNumPoints() == 1 and point == "TOPRIGHT" and to == UIParent and x == -EDGE and y == -EDGE then return end
    map:ClearAllPoints()
    map:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -EDGE, -EDGE)
end

-- Skin.lua calls dress() every SLOW_EVERY (1 s), so no second ticker is needed here.
local function dress(frame)
    if not frame then return end
    paintMap(frame)
    corner(frame)
    if not tray then createTray(frame) end
    seatPieces(frame)
    gather(frame)
    arrange()
    -- the game's round metal ring inside the square, and the ring on its header (leave alone on round OpenMap maps)
    if not GetMinimapShape or GetMinimapShape() == "SQUARE" then
        for _, name in ipairs({ "MinimapBorder", "MinimapBorderTop", "MinimapCompassTexture" }) do clear(_G[name]) end
        for _, region in ipairs({ frame:GetRegions() }) do
            if isType(region, "Texture") and matches(region, { "minimapborder", "minimap-border", "ring" }) then
                clear(region)
            end
        end
    end
    local cluster = _G.MinimapCluster
    if cluster then
        ink(cluster.ZoneTextButton, STYLE.heading)
        ink(_G.TimeManagerClockButton, STYLE.text)
        local tracking = cluster.Tracking or _G.MiniMapTracking
        local calendar = _G.GameTimeFrame
        for _, name in ipairs(ROUND) do flatButton(_G[name]) end
        for _, child in ipairs({ cluster:GetChildren() }) do
            if isType(child, "Button") and child:IsShown() and not (child.IsForbidden and child:IsForbidden())
                and child.GetNormalTexture and child:GetNormalTexture()
                and child ~= cluster.ZoneTextButton and child ~= tracking and child ~= calendar then
                flatButton(child)
            end
        end
    end
end

UI.Module("skinhud", function()
    Skin.Frame("Minimap", dress)
end)
