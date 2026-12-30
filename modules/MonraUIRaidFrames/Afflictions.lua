-- What an ally needs help with, in the middle of their frame: a fear, stun or root, else a debuff the group can
-- remove. The rim has the colour of its kind, which the game may hide in a fight: it goes straight into the rim.
local F = MonraUI
local UI = F.UI

local FILTERS = { "HARMFUL|CROWD_CONTROL", "HARMFUL|RAID_PLAYER_DISPELLABLE" }
-- the game's numbers: none, magic, curse, disease, poison
local KINDS = { [0] = { 0.90, 0.15, 0.10 }, { 0.25, 0.60, 1 }, { 0.65, 0.20, 1 }, { 0.70, 0.45, 0.10 }, { 0.15, 0.80, 0.20 } }

local kinds
local function curve()
    if kinds or not (C_CurveUtil and C_CurveUtil.CreateColorCurve) then return kinds end
    kinds = C_CurveUtil.CreateColorCurve()
    if Enum.LuaCurveType then kinds:SetType(Enum.LuaCurveType.Step) end
    for kind = 0, 11 do
        local c = KINDS[kind] or KINDS[0]
        kinds:AddPoint(kind, CreateColor(c[1], c[2], c[3], 1))
    end
    return kinds
end

local function on() return UI.DB().afflictions ~= false end

-- What it is, on hovering the icon itself. The mouse goes on to the frame underneath (hover keys, wheel and clicks
-- stay its own); where the game does not allow that, the icon takes no mouse at all.
local function describe(mark)
    if not (InCombatLockdown() or not mark.SetPropagateMouseMotion or not mark.SetMouseClickEnabled) then
        mark:SetMouseClickEnabled(false)
        mark:SetPropagateMouseMotion(true)
        mark:SetMouseMotionEnabled(true)
        mark:SetScript("OnEnter", function(self)
            local unit = self:GetParent().unit
            if not (unit and self.aura and GameTooltip.SetUnitDebuffByAuraInstanceID) then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if pcall(GameTooltip.SetUnitDebuffByAuraInstanceID, GameTooltip, unit, self.aura) then
                GameTooltip:Show()
            else
                GameTooltip:Hide()
            end
        end)
        mark:SetScript("OnLeave", function(self)
            if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
        end)
    end
end

local function markOf(f)
    if f.affliction then return f.affliction end
    local mark = CreateFrame("Frame", nil, f)
    -- a party frame is large: its mark stays well inside the health bar
    local size = f.party and math.floor(f:GetHeight() * 0.4) or math.max(14, math.floor(f:GetHeight() * 0.6))
    mark:SetSize(size, size)
    mark:SetPoint("CENTER")
    mark:SetFrameLevel(f:GetFrameLevel() + 7)
    mark.rim = UI.Fill(mark, "BACKGROUND", 1, 1, 1, 1)
    mark.rim:SetAllPoints()
    mark.icon = mark:CreateTexture(nil, "ARTWORK")
    mark.icon:SetPoint("TOPLEFT", 2, -2)
    mark.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    mark.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    mark.cooldown = CreateFrame("Cooldown", nil, mark, "CooldownFrameTemplate")
    mark.cooldown:SetAllPoints(mark.icon)
    mark.cooldown:SetReverse(true)
    describe(mark)
    mark:Hide()
    f.affliction = mark
    return mark
end

local function find(unit)
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    for _, filter in ipairs(FILTERS) do
        for index = 1, 40 do
            local ok, aura = pcall(get or error, unit, index, filter)
            if not ok or not aura then break end
            if not UI.Auras.Lasting(aura) then return aura end
        end
    end
end

local function update(f)
    if not f:IsVisible() then return end
    local unit = f.unit
    local aura = on() and unit and UnitExists(unit) and find(unit)
    if not aura then
        if f.affliction then f.affliction:Hide() end
        return
    end
    local mark, id = markOf(f), aura.auraInstanceID
    mark.aura = id
    mark.icon:SetTexture(aura.icon)
    mark.rim:SetVertexColor(KINDS[0][1], KINDS[0][2], KINDS[0][3], 1)
    if curve() and C_UnitAuras.GetAuraDispelTypeColor then
        local ok, c = pcall(C_UnitAuras.GetAuraDispelTypeColor, unit, id, curve())
        if ok and c then mark.rim:SetVertexColor(c:GetRGBA()) end
    end
    local timed, duration = pcall(C_UnitAuras.GetAuraDuration, unit, id)
    if timed and duration then mark.cooldown:SetCooldownFromDurationObject(duration) else mark.cooldown:Clear() end
    mark:Show()
end

local buttons = {}
local function updateAll()
    for _, f in ipairs(buttons) do update(f) end
end

-- its switch, over two frames as the group would see them: a magic effect and a poison
UI.HubPage(function(api, parent)
    local page, layout = UI.FramesSection(api, parent, "Party and raid")
    local C = UI.HubControls(api, page)
    C.check("afflictions", "Effects to help with, on the frames", on, function(value)
        UI.DB().afflictions = value
        updateAll()
    end, "A fear, stun or root on an ally, else a debuff your group can remove.")
    C.check("groupAggro", "Light on allies with aggro", UI.GroupAggro.On, UI.GroupAggro.Set,
        "For everybody but tanks. The colour is the one picked on the Nameplates page.")
    layout:AddInitializer(api.CreatePreviewInitializer("On a party frame", function(frame)
        local marks = {}
        for i, sample in ipairs({ { 1, 136071 }, { 4, 136016 } }) do
            local f = CreateFrame("Frame", nil, frame)
            f:SetSize(110, 44)
            f.party = true
            f:SetPoint("TOP", (i * 2 - 3) * 64, -4)
            UI.Fill(f, "BACKGROUND", 0.45, 0.82, 0.08, 0.5):SetAllPoints()
            local mark = markOf(f)
            local colour = KINDS[sample[1]]
            mark.rim:SetVertexColor(colour[1], colour[2], colour[3], 1)
            mark.icon:SetTexture(sample[2])
            marks[i] = mark
        end
        local function paint()
            for _, mark in ipairs(marks) do mark:SetShown(on()) end
        end
        paint()
        return 52, paint
    end))
end)

local GROUP_UNITS = { player = true }
for i = 1, 4 do GROUP_UNITS["party" .. i] = true end
for i = 1, 40 do GROUP_UNITS["raid" .. i] = true end

-- auras change many times in one frame of a big pull: each unit is redrawn once, at the frame's end
local stale = {}
local flusher = CreateFrame("Frame")
flusher:Hide()
flusher:SetScript("OnUpdate", function(self)
    self:Hide()
    for _, f in ipairs(buttons) do
        if f.unit and stale[f.unit] then update(f) end
    end
    wipe(stale)
end)

local function build()
    local group = UI.GroupButtons
    if not group then return end
    for _, list in ipairs({ group.party, group.raid }) do
        for _, f in pairs(list) do
            buttons[#buttons + 1] = f
            -- a raid button gets its unit later, and another one when the group is sorted anew
            f:HookScript("OnShow", update)
        end
    end
    for _, f in pairs(group.party) do f.party = true end
    if not InCombatLockdown() then
        for _, f in ipairs(buttons) do markOf(f) end
    end
    local events = CreateFrame("Frame")
    events:RegisterEvent("UNIT_AURA")
    events:RegisterEvent("GROUP_ROSTER_UPDATE")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:SetScript("OnEvent", function(_, event, unit)
        -- a unit the game will not name could be any of them
        if event ~= "UNIT_AURA" or UI.Secret(unit) then
            wipe(stale)
            updateAll()
        elseif GROUP_UNITS[unit] then
            stale[unit] = true
            flusher:Show()
        end
    end)
    updateAll()
end

UI.Module("group", build)
