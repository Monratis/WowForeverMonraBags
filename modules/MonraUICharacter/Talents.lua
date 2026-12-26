-- New look: Talents, painted (docs/ART_DIRECTION.md): each tree stands on a patch of ink under a head with its icon
-- in a ring and a stroke of gold, every talent has a rim and its rank on a small plate. No boxes or columns.
-- Only what is drawn changes: the game's buttons, lines, clicks and tooltips stay as they are.
local UI = MonraUI.UI
local P = UI.Painted
local OURS = UI.Skin.Ours
local MEDIA = "Interface\\AddOns\\MonraUI\\media\\"
local STROKE = { 0.9, 0.65, 0.24 }

local made = setmetatable({}, { __mode = "k" }) -- the game's frame -> what we made for it
local iconCache = {}

local function forbidden(obj)
    return not obj or (obj.IsForbidden and obj:IsForbidden())
end

local function mine(region)
    OURS[region] = true
    return region
end

local function clear(region)
    if region and region.SetAlpha and not OURS[region] then region:SetAlpha(0) end
end

local function art(parent, file, layer, level, r, g, b, a)
    local tex = mine(parent:CreateTexture(nil, layer, nil, level))
    tex:SetTexture(MEDIA .. file)
    tex:SetVertexColor(r, g, b, a or 1)
    return tex
end

local function rounded(parent, file, margin, layer, level, r, g, b, a)
    local tex = mine(P.slice(parent, file, margin, layer, level))
    tex:SetVertexColor(r, g, b, a or 1)
    return tex
end

-- a region around another one, `by` wider on every side
local function around(tex, region, by)
    tex:ClearAllPoints()
    tex:SetPoint("TOPLEFT", region, "TOPLEFT", -by, by)
    tex:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", by, -by)
    return tex
end

---------------------------------------------------------------------------
-- The ink each tree stands on, and the rule under the header
---------------------------------------------------------------------------
local function ground(talents)
    local ours = made[talents]
    if not ours then
        ours = { ink = {}, rule = mine(talents:CreateTexture(nil, "BACKGROUND", nil, -6)) }
        made[talents] = ours
        for i = 1, 3 do ours.ink[i] = art(talents, "ink.tga", "BACKGROUND", -7, 1, 1, 1, 0.65) end
        ours.rule:SetColorTexture(0.91, 0.76, 0.38, 0.3)
        ours.rule:SetHeight(1)
    end
    clear(talents.ClassBackground)
    local w, h, top = talents:GetWidth(), talents:GetHeight(), talents:GetTop()
    if UI.Secret(w) or not w or w <= 0 or UI.Secret(h) or not h then return end
    local head = talents.treeHeaders and talents.treeHeaders[1]
    local headTop = 76
    if head and not forbidden(head) and not UI.Secret(top) and top then
        local y = head:GetTop()
        if not UI.Secret(y) and y then headTop = top - y end
    end
    if ours.w == w and ours.h == h and ours.headTop == headTop then return end
    ours.w, ours.h, ours.headTop = w, h, headTop
    for i, ink in ipairs(ours.ink) do
        ink:ClearAllPoints()
        ink:SetPoint("TOPLEFT", talents, "TOPLEFT", (i - 1) * w / 3 + 14, -(headTop + 30))
        ink:SetSize(w / 3 - 28, math.max(1, h - headTop - 76))
    end
    ours.rule:ClearAllPoints()
    ours.rule:SetPoint("TOPLEFT", talents, "TOPLEFT", 20, -(headTop - 10))
    ours.rule:SetPoint("TOPRIGHT", talents, "TOPRIGHT", -20, -(headTop - 10))
end

-- the school's own picture from the spellbook: the game leaves a tree head without one
local function schoolIcon(name)
    if UI.Secret(name) or not name then return nil end
    local cached = iconCache[name]
    if cached ~= nil then return cached or nil end
    if not (C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines) then return nil end
    local count = C_SpellBook.GetNumSpellBookSkillLines()
    if UI.Secret(count) or not count then return nil end
    for i = 1, count do
        local line = C_SpellBook.GetSpellBookSkillLineInfo(i)
        if line and not UI.Secret(line.name) and line.name and line.name == name then
            iconCache[name] = line.iconID or false
            return line.iconID
        end
    end
    iconCache[name] = false
    return nil
end

-- A tree's head, laid out in its third of the window whatever the game's own head frame does: its picture in a ring,
-- the name on a stroke of gold, the points at the far end.
local function makeHead(head)
    local icon = mine(head:CreateTexture(nil, "ARTWORK", nil, 1))
    icon:SetSize(39, 39) -- the ring's opening: its rim covers the icon's edge
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    -- round, like the ring around it
    if head.CreateMaskTexture and icon.AddMaskTexture then
        local mask = mine(head:CreateMaskTexture())
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE",
            "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(icon)
        icon:AddMaskTexture(mask)
    end
    local ring = art(head, "ring.tga", "ARTWORK", 2, 1, 1, 1)
    ring:SetPoint("CENTER", icon)
    ring:SetSize(52, 52)
    local stroke = art(head, "stroke.tga", "BACKGROUND", 1, STROKE[1], STROKE[2], STROKE[3])
    local name = mine(P.words(head, 18, P.CREAM, true))
    name:SetPoint("LEFT", icon, "RIGHT", 20, 0)
    local points = mine(P.words(head, 22, P.CREAM, true, "RIGHT"))
    local now = mine(P.words(head, 16, P.TEXT, false, "RIGHT"))
    now:SetPoint("RIGHT", points, "LEFT", -6, -1)
    return { icon = icon, ring = ring, stroke = stroke, name = name, points = points, now = now }
end

local function placeHead(ours, talents, left, width, middle)
    if ours.left == left and ours.width == width and ours.middle == middle then return end
    ours.left, ours.width, ours.middle = left, width, middle
    ours.icon:ClearAllPoints()
    ours.icon:SetPoint("CENTER", talents, "TOPLEFT", left + 62, -middle)
    ours.stroke:ClearAllPoints()
    ours.stroke:SetPoint("LEFT", talents, "TOPLEFT", left + 70, -middle)
    ours.stroke:SetSize(width - 100, 40)
    ours.points:ClearAllPoints()
    ours.points:SetPoint("RIGHT", talents, "TOPLEFT", left + width - 40, -middle)
end

local function treeHead(head, ours, planned)
    clear(head.MainRing)
    clear(head.TextBackground)
    clear(head.Divider)
    clear(head.Icon)
    clear(head.Text)
    clear(head.Name)
    local raw = head.Name and head.Name:GetText()
    local name = not UI.Secret(raw) and raw or nil
    -- (the spellbook is searched only until it has answered for this name)
    if ours.school == nil or ours.schoolName ~= name then
        ours.schoolName, ours.school = name, name and schoolIcon(name) or nil
    end
    local texID = ours.school or (head.Icon and head.Icon:GetTexture()) or 134400
    if ours.texID ~= texID then
        ours.texID = texID
        ours.icon:SetTexture(texID)
    end
    ours.name:SetText(raw or "")
    local text = head.Text and head.Text:GetText()
    local spent = (not UI.Secret(text) and text and tonumber(text)) or 0
    local total = planned or spent
    if ours.spent ~= spent or ours.total ~= total then
        ours.spent, ours.total = spent, total
        local used = total > 0
        ours.icon:SetDesaturated(not used)
        ours.ring:SetAlpha(used and 1 or 0.45)
        ours.stroke:SetAlpha(used and 0.42 or 0.18)
        ours.points:SetText(total)
        P.color(ours.points, used and P.CREAM or P.MUTED)
        P.color(ours.name, used and P.CREAM or P.MUTED)
        -- (in plan mode: what is in the tree now, and what the plan makes of it)
        ours.now:SetText(total ~= spent and (spent .. "  \194\187") or "")
    end
end

local function treeHeads(talents)
    local w, top = talents:GetWidth(), talents:GetTop()
    if UI.Secret(w) or not w or w <= 0 or UI.Secret(top) or not top then return end
    local totals = UI.TalentPlan and UI.TalentPlan.Totals()
    for i, head in ipairs(talents.treeHeaders or {}) do
        local y, height
        if not forbidden(head) then y, height = head:GetTop(), head:GetHeight() end
        if not UI.Secret(y) and not UI.Secret(height) and y and height then
            local ours = made[head]
            if not ours then
                ours = makeHead(head)
                made[head] = ours
            end
            placeHead(ours, talents, (i - 1) * w / 3, w / 3, top - y + height / 2)
            treeHead(head, ours, totals and totals[i])
        end
    end
end

---------------------------------------------------------------------------
-- A talent: a rim around the picture and the rank on a small plate at its foot
---------------------------------------------------------------------------
local RIM_TAKEN = { 0.91, 0.76, 0.38 }
local RIM_OPEN = { 0.56, 0.52, 0.44 }
local RIM_SHUT = { 0.3, 0.29, 0.26 }

local function dressNode(button)
    local icon = button.Icon
    local ours = {
        outline = around(rounded(button, "round.tga", 9, "BACKGROUND", 1, 0.015, 0.012, 0.012), icon, 4),
        rim = around(rounded(button, "round.tga", 9, "BACKGROUND", 2, 1, 1, 1), icon, 2),
        plate = rounded(button, "round.tga", 9, "OVERLAY", 4, 0.03, 0.027, 0.024, 0.96),
        line = rounded(button, "roundline.tga", 9, "OVERLAY", 5, 0.47, 0.41, 0.27),
        rank = mine(P.words(button, 13, P.TEXT, false, "CENTER")),
    }
    ours.plate:SetPoint("CENTER", icon, "BOTTOM", 0, 1)
    ours.plate:SetSize(36, 17)
    ours.line:SetAllPoints(ours.plate)
    ours.rank:SetDrawLayer("OVERLAY", 6)
    ours.rank:SetPoint("CENTER", ours.plate, "CENTER", 0, 0)
    return ours
end

local function node(button)
    if forbidden(button) or not (button.Icon and button.StateBorder and button.GetNodeInfo) then return end
    local ours = made[button]
    if not ours then
        ours = dressNode(button)
        made[button] = ours
    end
    clear(button.StateBorder)
    clear(button.Glow)
    -- the game's green "can be taken" glow: in plan mode the plan's own marks speak, out of it the game's stays
    if button.SelectableGlow then
        -- (by its colour: the game's own animation drives the alpha)
        button.SelectableGlow:SetVertexColor(1, 1, 1, UI.TalentPlan and UI.TalentPlan.Planning() and 0 or 1)
    end
    clear(button.SpendText)
    for _, shadow in ipairs(button.spendTextShadows or {}) do clear(shadow) end

    local info = button:GetNodeInfo()
    local rank = info and (info.currentRank or info.ranksPurchased)
    local most = info and info.maxRanks
    if UI.Secret(rank) or not rank or type(rank) ~= "number" then rank = 0 end
    if UI.Secret(most) or not most or type(most) ~= "number" then most = 1 end
    -- the game greys the picture of what cannot be taken yet: we follow it
    local shut = button.Icon:IsDesaturated() and rank == 0
    if ours.lastRank == rank and ours.lastMost == most and ours.lastShut == shut then return end
    ours.lastRank, ours.lastMost, ours.lastShut = rank, most, shut

    local rim = rank > 0 and RIM_TAKEN or shut and RIM_SHUT or RIM_OPEN
    ours.rim:SetVertexColor(rim[1], rim[2], rim[3], 1)
    ours.rank:SetText(rank .. "/" .. most)
    P.color(ours.rank, (rank >= most and rank > 0) and RIM_TAKEN or rank > 0 and P.CREAM or shut and P.MUTED or P.TEXT)
end

-- the lines from a talent to the one it needs: the game's are too faint on our paint
local function links(talents)
    local pool = talents.edgePool
    if not (pool and pool.EnumerateActive) then return end
    for edge in pool:EnumerateActive() do
        if not forbidden(edge) and edge.GetRegions then
            for _, region in ipairs({ edge:GetRegions() }) do
                if region.SetVertexColor then region:SetVertexColor(1, 0.86, 0.6) end
            end
        end
    end
end

---------------------------------------------------------------------------
-- The rest: the two spec tabs and the points left
---------------------------------------------------------------------------
-- our rounded outline on one of the game's buttons, lit from the left while it is the picked or main one
local function plate(button, inset)
    local ours = made[button]
    if ours then return ours end
    ours = {
        back = rounded(button, "box6.tga", 9, "BACKGROUND", -2, 0.09, 0.078, 0.07, 0.85),
        light = mine(button:CreateTexture(nil, "BACKGROUND", nil, -1)),
        line = rounded(button, "box6line.tga", 9, "BORDER", 0, 1, 1, 1),
    }
    ours.back:SetPoint("TOPLEFT", inset, -inset)
    ours.back:SetPoint("BOTTOMRIGHT", -inset, inset)
    ours.light:SetPoint("TOPLEFT", ours.back, 2, -2)
    ours.light:SetPoint("BOTTOMRIGHT", ours.back, -2, 2)
    P.fade(ours.light, "HORIZONTAL", 0.46, 0.04)
    ours.line:SetAllPoints(ours.back)
    made[button] = ours
    return ours
end

-- the game's art and the common dressing's own on a button: whatever is not ours
local function bare(button, ours)
    for _, region in ipairs({ button:GetRegions() }) do
        if region.GetObjectType and region:GetObjectType() == "Texture" and region ~= ours.back
            and region ~= ours.light and region ~= ours.line and region ~= ours.lock then
            region:SetAlpha(0)
        end
    end
end

local function light(ours, on)
    ours.light:SetShown(on)
    if on then ours.line:SetVertexColor(0.91, 0.76, 0.38, 0.85)
    else ours.line:SetVertexColor(1, 0.925, 0.78, 0.26) end
end

-- The two spec tabs: equal rounded buttons with their own centred words (the game's sit low and move when picked).
-- The one in use is lit; a spec not unlocked yet is faint and carries a padlock, and the game's tooltip says why.
local LOCK = "Interface\\PetBattles\\PetBattle-LockIcon"

local function paintTab(ours)
    local edge = ours.picked and 0.95 or ours.locked and 0.14 or ours.hover and 0.6 or 0.3
    ours.light:SetShown(ours.picked)
    if ours.picked then ours.line:SetVertexColor(0.91, 0.76, 0.38, edge)
    else ours.line:SetVertexColor(1, 0.925, 0.78, edge) end
    ours.back:SetAlpha(ours.locked and 0.45 or 0.85)
    ours.lock:SetShown(ours.locked)
    ours.words:ClearAllPoints()
    ours.words:SetPoint("CENTER", ours.back, "CENTER", ours.locked and 9 or 0, 0)
    P.color(ours.words, ours.picked and P.CREAM or ours.locked and P.MUTED or P.TEXT)
end

local function dressTab(tab)
    local ours = plate(tab, 3)
    ours.words = mine(P.words(tab, 15, P.TEXT, true, "CENTER"))
    ours.lock = mine(tab:CreateTexture(nil, "ARTWORK"))
    ours.lock:SetTexture(LOCK)
    ours.lock:SetSize(18, 18)
    ours.lock:SetPoint("RIGHT", ours.words, "LEFT", -4, 0)
    tab:HookScript("OnEnter", function() ours.hover = true paintTab(ours) end)
    tab:HookScript("OnLeave", function() ours.hover = false paintTab(ours) end)
    return ours
end

local function specTabs(talents)
    local system = talents.TabSystem
    if forbidden(system) or not system.GetChildren then return end
    for _, tab in ipairs({ system:GetChildren() }) do
        if not forbidden(tab) and tab.LeftActive and tab.Text and tab.LeftActive.IsShown then
            local ours = made[tab]
            if not (ours and ours.words) then ours = dressTab(tab) end
            bare(tab, ours)
            tab.Text:SetAlpha(0)
            local words = tab.Text:GetText()
            if not UI.Secret(words) then ours.words:SetText(words or "") end
            ours.picked = tab.LeftActive:IsShown() and true or false
            local locked = tab.forceDisabled
            ours.locked = not UI.Secret(locked) and locked == true
            paintTab(ours)
        end
    end
end

local function applyButton(talents)
    local button = talents.ApplyButton
    if forbidden(button) or not button.GetRegions then return end
    local ours = plate(button, 0)
    bare(button, ours)
    light(ours, button.IsEnabled and button:IsEnabled() and true or false)
end

local function pointsLeft(talents)
    local display = talents.ClassCurrencyDisplay
    if forbidden(display) then return end
    clear(display.Border)
    if display.UnspentLabel then UI.Color(display.UnspentLabel, P.MUTED) end
    local amount = display.CurrentAmountContainer and display.CurrentAmountContainer.CurrencyAmount
    if not amount then return end
    UI.Color(amount, P.CREAM)
    if not made[amount] then
        local ring = art(display, "ring.tga", "BACKGROUND", 1, 1, 1, 1)
        ring:SetPoint("CENTER", amount)
        ring:SetSize(48, 48)
        made[amount] = ring
    end
end

-- the game's gold dividers, stone inner frame and drifting smoke, by the atlas or file the game gave them
local PAINTED = { "talent-background", "talents-background", "talents-divider", "talents-inner-frame",
    "talents-animations" }

local function painted(region)
    local art = region.GetAtlas and region:GetAtlas()
    if type(art) ~= "string" or UI.Secret(art) then
        art = region.GetTexture and region:GetTexture()
    end
    if type(art) ~= "string" or UI.Secret(art) then return false end
    art = art:lower()
    for _, pattern in ipairs(PAINTED) do
        if art:find(pattern, 1, true) then return true end
    end
    return false
end

local function redraw(talents)
    if not talents:IsShown() then return end
    clear(talents.Background)
    for _, region in ipairs({ talents:GetRegions() }) do
        if region.GetObjectType and region:GetObjectType() == "Texture" and not OURS[region]
            and painted(region) then
            clear(region)
        end
    end
    ground(talents)
    treeHeads(talents)
    specTabs(talents)
    applyButton(talents)
    links(talents)
    pointsLeft(talents)
    if talents.EnumerateAllTalentButtons then
        for button in talents:EnumerateAllTalentButtons() do node(button) end
    end
end

-- a stroke of gold under the window's name
local function titleStroke(frame)
    if made[frame] then return end
    local stroke = art(frame, "stroke.tga", "BACKGROUND", -6, STROKE[1], STROKE[2], STROKE[3], 0.6)
    stroke:SetPoint("LEFT", frame, "TOPLEFT", -4, -16)
    stroke:SetSize(230, 46)
    made[frame] = stroke
end

-- Skin.Frame already ticks every 0.2s (and during burst) while PlayerSpellsFrame is visible
local function dress(frame)
    if forbidden(frame) then return end
    titleStroke(frame)
    local talents = frame.TalentsFrame
    if not (UI.Kit and not forbidden(talents) and talents:IsShown()) then return end
    redraw(talents)
end

UI.Module("skinchar", function()
    local cacheEvents = CreateFrame("Frame")
    cacheEvents:RegisterEvent("SPELLS_CHANGED")
    cacheEvents:SetScript("OnEvent", function()
        for k in pairs(iconCache) do iconCache[k] = nil end
    end)
    UI.Skin.Frame("PlayerSpellsFrame", dress)
end)
