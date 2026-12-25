-- What the target frame and the nameplates agree on about effects, so the two never tell different things: crowd
-- control from anyone, the player's own debuffs, and what an enemy has on itself, with a rim on what can be taken away.
local UI = MonraUI.UI
local Auras = { CC = "HARMFUL|CROWD_CONTROL", PURGE = "HELPFUL|RAID_PLAYER_DISPELLABLE" }
UI.Auras = Auras

-- whether the game counts this aura among those of a filter
function Auras.In(unit, id, filter)
    local ask = C_UnitAuras and C_UnitAuras.IsAuraFilteredOutByInstanceID
    if not ask then return false end
    local ok, out = pcall(ask, unit, id, filter)
    return ok and not UI.Secret(out) and out == false
end

-- a bright rim for a buff the player or the group can take away
function Auras.PurgeMark(icon, on)
    if on and not icon.purge then
        local rim = CreateFrame("Frame", nil, icon)
        rim:SetPoint("TOPLEFT", -2, 2)
        rim:SetPoint("BOTTOMRIGHT", 2, -2)
        rim:SetFrameLevel(icon.cooldown:GetFrameLevel() + 3)
        for i, edge in ipairs(UI.Border(rim)) do
            edge:SetColorTexture(1, 0.92, 0.35, 1)
            if i <= 2 then edge:SetHeight(2) else edge:SetWidth(2) end
        end
        icon.purge = rim
    end
    if icon.purge then icon.purge:SetShown(on) end
end

---------------------------------------------------------------------------
-- The effects on a target: one row of icons with the seconds left on each and a rim in the colour of its kind.
-- Times and stacks may be secret, so they are only handed to widgets.
---------------------------------------------------------------------------
local SIZE, GAP, MOST = 26, 2, 8
local PURGEABLE = { 0.93, 0.82, 0.25 }
-- crowd control first, then what the player put there, then the enemy's own buffs; each with its colour
local KINDS = {
    { filter = Auras.CC, color = { 0.95, 0.68, 0.16 } },
    { filter = "HARMFUL|PLAYER", skip = Auras.CC, color = { 0.55, 0.24, 0.85 } },
    { filter = "HELPFUL", color = { 0.22, 0.48, 0.86 }, buff = true },
}

local function makeIcon(list, i)
    local icon = CreateFrame("Frame", nil, list)
    icon:SetSize(SIZE, SIZE)
    icon:SetPoint("BOTTOMLEFT", (i - 1) * (SIZE + GAP), 0)
    icon.texture = icon:CreateTexture(nil, "ARTWORK")
    icon.texture:SetPoint("TOPLEFT", 2, -2)
    icon.texture:SetPoint("BOTTOMRIGHT", -2, 2)
    icon.texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon.cooldown = CreateFrame("Cooldown", nil, icon, "CooldownFrameTemplate")
    icon.cooldown:SetAllPoints(icon.texture)
    icon.cooldown:SetReverse(true)
    -- the seconds are written below, the same size on every client
    if icon.cooldown.SetHideCountdownNumbers then icon.cooldown:SetHideCountdownNumbers(true) end
    local top = CreateFrame("Frame", nil, icon)
    top:SetAllPoints()
    top:SetFrameLevel(icon.cooldown:GetFrameLevel() + 2)
    icon.rim = UI.Border(top)
    for k, edge in ipairs(icon.rim) do
        if k <= 2 then edge:SetHeight(2) else edge:SetWidth(2) end
    end
    icon.time = UI.Font(top, 13, "CENTER")
    icon.time:SetPoint("CENTER", 0, 0)
    icon.count = UI.Font(top, 10, "RIGHT")
    icon.count:SetPoint("BOTTOMRIGHT", 0, 0)
    list.icons[i] = icon
    return icon
end

local function fill(icon, unit, aura, kind, hostile)
    local id = aura.auraInstanceID
    icon.texture:SetTexture(aura.icon)
    local counted, count = pcall(C_UnitAuras.GetAuraApplicationDisplayCount, unit, id, 2)
    -- avoid boolean tests on potentially secret values
    if counted and count ~= nil then
        icon.count:SetText(count)
    else
        icon.count:SetText("")
    end
    local c = kind.color
    if kind.buff and hostile and Auras.In(unit, id, Auras.PURGE) then c = PURGEABLE end
    for _, edge in ipairs(icon.rim) do edge:SetColorTexture(c[1], c[2], c[3], 1) end
    local timed, duration = pcall(C_UnitAuras.GetAuraDuration, unit, id)
    -- an effect with no end has no time and no sweep
    local endless = not UI.Secret(aura.duration) and aura.duration == 0
    if timed and not endless and duration ~= nil then
        icon.duration = duration
    else
        icon.duration = nil
    end
    if icon.duration then
        icon.cooldown:SetCooldownFromDurationObject(icon.duration)
    else
        icon.cooldown:Clear()
        icon.time:SetText("")
    end
    icon:Show()
end

local function tick(list)
    local any = false
    for _, icon in ipairs(list.icons) do
        if icon:IsShown() and icon.duration then
            local rem = icon.duration:GetRemainingDuration()
            if rem ~= nil then
                any = true
                icon.time:SetFormattedText("%.0f", rem)
            end
        end
    end
    if not any then list:SetScript("OnUpdate", nil) end
end

local function refresh(list, unit)
    local shown, hasTimed = 0, false
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    local exists = unit and UnitExists(unit)
    local hostile = exists and UnitCanAttack("player", unit)
    hostile = not UI.Secret(hostile) and hostile and true or false
    if get and exists then
        for _, kind in ipairs(KINDS) do
            local index = 0
            while shown < MOST do
                index = index + 1
                local ok, aura = pcall(get, unit, index, kind.filter)
                if not ok or not aura then break end
                if not (kind.skip and Auras.In(unit, aura.auraInstanceID, kind.skip)) then
                    shown = shown + 1
                    local icon = list.icons[shown] or makeIcon(list, shown)
                    fill(icon, unit, aura, kind, hostile)
                    if icon.duration then hasTimed = true end
                end
            end
        end
    end
    for i = shown + 1, #list.icons do
        list.icons[i].duration = nil
        list.icons[i]:Hide()
    end
    if hasTimed then
        tick(list)
        list:SetScript("OnUpdate", list.onUpdate)
    else
        list:SetScript("OnUpdate", nil)
    end
    -- as wide as what it shows, so that anchored by its middle it stays centred
    list:SetWidth(math.max(shown, 1) * (SIZE + GAP) - GAP)
end

-- anchor it by its bottom corner or middle; list:Refresh(unit) fills it
function Auras.List(parent)
    local list = CreateFrame("Frame", nil, parent)
    list:SetSize(SIZE, SIZE)
    list.icons = {}
    list.Refresh = refresh
    local since = 0
    list.onUpdate = function(self, elapsed)
        since = since + elapsed
        if since < 0.1 then return end
        since = 0
        tick(self)
    end
    return list
end
