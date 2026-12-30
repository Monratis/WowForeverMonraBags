-- The game's group manager (the drawer on the screen's left edge: markers, ready check, leave party), painted like
-- our windows and put wherever the player drags it, by its empty places or its arrow. The frame, its buttons and what
-- they do stay the game's. The game places it only when it opens or closes it, so those two are followed.
local UI = MonraUI and MonraUI.UI
if not UI then return end

local S = UI.STYLE
local MEDIA = "Interface\\AddOns\\MonraUI\\media\\"
local KEY = "groupManager"
local HIDDEN = 200 -- how far the game slides the closed drawer past its place
local GOLD = { 0.89, 0.75, 0.47 }

local made = setmetatable({}, { __mode = "k" }) -- frame -> our textures
local hooked, pending, held

local function manager() return _G.CompactRaidFrameManager end

local function saved() return UI.DB().pos[KEY] end

-- the frame may only be touched in a fight when nothing protected is in it
local function barred(f)
    return InCombatLockdown() and (not f.IsProtected or f:IsProtected())
end

local waiter = CreateFrame("Frame")

local function place()
    local f = manager()
    if not f then return end
    local at = saved()
    if barred(f) then
        pending = true
        return waiter:RegisterEvent("PLAYER_REGEN_ENABLED")
    end
    local closed = f.collapsed and true or false
    local x, y = 0, -140 -- the game's own place
    if at then x, y = at[1], at[2] end
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", closed and x - HIDDEN or x, y)
    -- away from the edge the unseen part of a closed drawer must not take clicks
    if f.SetHitRectInsets then f:SetHitRectInsets((closed and at) and HIDDEN or 0, 0, 0, 0) end
end

waiter:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_REGEN_ENABLED")
    if pending then
        pending = false
        place()
    end
end)

---------------------------------------------------------------------------
-- Dragging: our own clock moves the drawer with the pointer
---------------------------------------------------------------------------
local mover = CreateFrame("Frame")
mover:Hide()
mover:SetScript("OnUpdate", function(self)
    local f = manager()
    if not (f and held) or InCombatLockdown() then return self:Hide() end
    local cx, cy = GetCursorPosition()
    local scale = f:GetEffectiveScale()
    local x, y = held.x + (cx - held.cx) / scale, held.y + (cy - held.cy) / scale
    local wide, tall = UIParent:GetWidth(), UIParent:GetHeight()
    x = math.max(0, math.min(x, wide - f:GetWidth()))
    y = math.max(60 - tall, math.min(y, 0))
    UI.DB().pos[KEY] = { math.floor(x + 0.5), math.floor(y + 0.5) }
    place()
end)

local function grab()
    if InCombatLockdown() then return end
    local at = saved()
    local cx, cy = GetCursorPosition()
    held = { x = at and at[1] or 0, y = at and at[2] or -140, cx = cx, cy = cy }
    mover:Show()
end

local function drop()
    held = nil
    mover:Hide()
end

local function draggable(part)
    if not (part and part.RegisterForDrag) then return end
    part:RegisterForDrag("LeftButton")
    part:HookScript("OnDragStart", grab)
    part:HookScript("OnDragStop", drop)
end

---------------------------------------------------------------------------
-- The look
---------------------------------------------------------------------------
-- a flat plate with a gold top edge under a button of the game's
local function plate(b)
    local art = made[b]
    if not art then
        art = UI.ButtonArt(b)
        made[b] = art
    end
    return art
end

local function atlasOf(texture)
    local atlas = texture.GetAtlas and texture:GetAtlas()
    if UI.Secret(atlas) or not atlas then return "" end
    return string.lower(atlas)
end

-- the drawer's own pictures: found by what they show, whatever the game calls the frame holding them
local function strip(frame, depth)
    if not frame or (frame.IsForbidden and frame:IsForbidden()) then return end
    for _, region in ipairs({ frame:GetRegions() }) do
        if region:GetObjectType() == "Texture" then
            local atlas = atlasOf(region)
            if atlas:find("gm-bgopen", 1, true) or atlas == "gm-tab-body" then
                region:SetAlpha(0)
            elseif atlas:find("common-button", 1, true) or atlas:find("common-dropdown", 1, true)
                or atlas:find("128-redbutton", 1, true) then
                region:SetAlpha(0)
                plate(frame)
            end
        end
    end
    -- a red button cut in three slices
    if frame.Left and frame.Right and (frame.Middle or frame.Center) and frame.RegisterForClicks then
        for _, key in ipairs({ "Left", "Middle", "Center", "Right" }) do
            if frame[key] then frame[key]:SetAlpha(0) end
        end
        plate(frame)
    end
    if depth < 6 and frame.GetChildren then
        for _, child in ipairs({ frame:GetChildren() }) do strip(child, depth + 1) end
    end
end

-- a marker's round frame becomes a square one; what the game said with its picture is said by the edge
local function marker(b)
    if not (b and b.backgroundTexture) then return end
    local m = made[b]
    if not m then
        m = { box = UI.Skin.Round(b, 1) }
        made[b] = m
    end
    b.backgroundTexture:SetAlpha(0)
    local atlas = atlasOf(b.backgroundTexture)
    local state = (atlas:find("applied", 1, true) or atlas:find("selected", 1, true)) and "on"
        or atlas:find("hover", 1, true) and "over" or "off"
    if m.state ~= state then
        m.state = state
        if state == "on" then
            m.box.Set({ 0.27, 0.22, 0.12 }, GOLD, 0.95)
        else
            m.box.Set({ 0.11, 0.105, 0.11 }, state == "over" and GOLD or { 0.28, 0.26, 0.22 }, 0.95)
        end
    end
end

local function markers(frame, depth)
    if not frame then return end
    marker(frame)
    if depth < 3 and frame.GetChildren then
        for _, child in ipairs({ frame:GetChildren() }) do markers(child, depth + 1) end
    end
end

local function markerTab(tab)
    if not (tab and tab.GetNormalTexture) then return end
    local picture = tab:GetNormalTexture()
    if not picture then return end
    local m = made[tab]
    if not m then
        m = { box = UI.Skin.Round(tab, 1) }
        made[tab] = m
    end
    picture:SetAlpha(0)
    local picked = atlasOf(picture) == "gm-tab-selected"
    if m.picked ~= picked then
        m.picked = picked
        if picked then
            m.box.Set({ 0.27, 0.22, 0.12 }, GOLD, 0.95)
        else
            m.box.Set({ 0.11, 0.105, 0.11 }, { 0.28, 0.26, 0.22 }, 0.85)
        end
    end
end

-- The arrow is drawn by us, a gold chevron: the game's own picture is a framed block of its old art.
local function arrow(b, way)
    if not (b and b.GetNormalTexture) then return end
    for _, get in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture" }) do
        local picture = b[get] and b[get](b)
        if picture then picture:SetAlpha(0) end
    end
    if made[b] then return end
    local dots = {}
    for step = -4, 4 do
        local dot = b:CreateTexture(nil, "OVERLAY")
        dot:SetSize(3, 3)
        dot:SetPoint("CENTER", way * (4 - math.abs(step) * 2), step * 2)
        dots[#dots + 1] = dot
    end
    made[b] = dots
    local function light(alpha)
        for _, dot in ipairs(dots) do dot:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], alpha) end
    end
    light(0.85)
    b:HookScript("OnEnter", function() light(1) end)
    b:HookScript("OnLeave", function() light(0.85) end)
end

local function dress(f)
    if not f or (f.IsForbidden and f:IsForbidden()) then return end
    local art = made[f]
    if not art then
        art = { bg = f:CreateTexture(nil, "BACKGROUND", nil, -8), tab = f:CreateTexture(nil, "BACKGROUND", nil, -7),
            edge = f:CreateTexture(nil, "BACKGROUND", nil, -6) }
        art.edge:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.7)
        art.bg:SetTexture(MEDIA .. "canvas.tga")
        art.bg:SetAllPoints()
        art.tab:SetColorTexture(0.045, 0.043, 0.048, 0.95)
        made[f] = art
    end
    if f.Background then f.Background:SetAlpha(0) end
    local open = f.displayFrame and f.displayFrame:IsShown() and true or false
    art.bg:SetShown(open)
    -- closed, only the arrow shows: it stands on a strip of its own, wherever the drawer was put
    local forward = f.toggleButtonForward
    art.tab:SetShown(not open and forward ~= nil)
    if forward then
        art.tab:ClearAllPoints()
        art.tab:SetPoint("TOPLEFT", forward, -3, 4)
        art.tab:SetPoint("BOTTOMRIGHT", forward, 3, -4)
    end
    art.edge:SetShown(art.tab:IsShown())
    if forward then
        art.edge:ClearAllPoints()
        art.edge:SetPoint("TOPRIGHT", art.tab)
        art.edge:SetPoint("BOTTOMRIGHT", art.tab)
        art.edge:SetWidth(2)
    end
    arrow(forward, 1)
    arrow(f.toggleButtonBack, -1)
    -- the game shows the View picture there; with the map on View the trigger goes with it
    local icon, G = f.GamepadInputIcon, MonraGamepad
    local trigger, button
    if icon and G and G.IsGamepadStyle() and UI.Paddles then trigger, button = UI.Paddles.ToolsCombo() end
    local combo = button == "PADBACK"
    if icon and combo and not art.trigger then
        -- on the icon's own frame, so it comes and goes with it
        art.trigger = icon:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        art.trigger:SetPoint("RIGHT", icon, "LEFT", -1, 0)
    end
    if art.trigger then
        art.trigger:SetShown(combo and true or false)
        if combo then art.trigger:SetText(G.ButtonGlyph(trigger, 24) .. " +") end
    end
    strip(f, 0) -- the dividers lie on the drawer itself
    local display = f.displayFrame
    if display then
        if display.label then UI.Color(display.label, S.heading) end
        if display.RestrictPingsLabel then UI.Color(display.RestrictPingsLabel, S.dim) end
        if display.memberCountLabel then UI.Color(display.memberCountLabel, S.dim) end
        local raidMarkers = display.raidMarkers
        if raidMarkers then
            markers(raidMarkers, 0)
            markerTab(raidMarkers.raidMarkerUnitTab)
            markerTab(raidMarkers.raidMarkerGroundTab)
        end
    end
end

local function follow()
    local f = manager()
    if saved() then place() end
    dress(f)
end

-- the first pass: the hooks and the dragging, then the look again and again as the game redraws the drawer
local function take(f)
    if not hooked then
        hooked = true
        draggable(f)
        draggable(f.toggleButtonForward)
        draggable(f.toggleButtonBack)
        for _, name in ipairs({ "CompactRaidFrameManager_Expand", "CompactRaidFrameManager_Collapse" }) do
            if type(_G[name]) == "function" then hooksecurefunc(name, follow) end
        end
        if UI.ResetPlaces then
            hooksecurefunc(UI, "ResetPlaces", function() if not InCombatLockdown() then place() end end)
        end
        if saved() then place() end
    end
    dress(f)
end

UI.Skin.Frame("CompactRaidFrameManager", take)
