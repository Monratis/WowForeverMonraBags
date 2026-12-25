-- Nameplates drawn like our other bars, over the game's own plate. The game's plate stays where it is, only unseen,
-- so clicking a unit works as before. Health, names and casts may be secret in a fight: they only go into widgets.
local UI = MonraUI.UI
local Frames = UI.Frames
local Plates = {}
UI.Plates = Plates

local AURAS, CC_AURAS = 6, 3
local Auras = UI.Auras

local DEFAULTS = {
    width = 132, height = 15, scale = 1, castHeight = 12, text = "percent", name = true, level = true, ink = true,
    cast = true, castTarget = true, debuffs = true, buffs = true, aura = 22, quest = true, combo = true, marker = true,
    mobTarget = false, execute = 0, questColour = true, threat = true, role = "auto", highlight = true, fade = 0.65, class = true,
    friends = "name", focus = true, mouseover = true, absorb = true, cc = true, dispel = true, interrupter = true,
}

function Plates.Settings()
    local db = UI.DB()
    db.nameplates = db.nameplates or {}
    for key, value in pairs(DEFAULTS) do
        if db.nameplates[key] == nil then db.nameplates[key] = value end
    end
    return db.nameplates
end

function Plates.Reset()
    UI.DB().nameplates = nil
    Plates.Apply()
end

---------------------------------------------------------------------------
-- Colours
---------------------------------------------------------------------------
local HOSTILE, NEUTRAL, FRIENDLY = { 0.86, 0.16, 0.10 }, { 0.95, 0.72, 0.10 }, { 0.45, 0.82, 0.08 }
local TAPPED = { 0.45, 0.45, 0.48 }
local QUEST = { 0.95, 0.45, 0.05 }
-- what a threat status means depends on the job: a tank wants the mob, everybody else does not
local THREAT = {
    tank = { [0] = { 1.00, 0.35, 0.05 }, [1] = { 1.00, 0.35, 0.05 }, [2] = { 0.95, 0.80, 0.20 }, [3] = { 0.20, 0.55, 0.95 } },
    damage = { [1] = { 1.00, 0.50, 0.05 }, [2] = { 0.80, 0.22, 0.85 }, [3] = { 0.80, 0.22, 0.85 } },
}
Plates.THREAT = THREAT

local function known(value)
    return not UI.Secret(value) and value or nil
end

function Plates.Role()
    local set = Plates.Settings().role
    if set ~= "auto" then return set end
    if UnitGroupRolesAssigned and known(UnitGroupRolesAssigned("player")) == "TANK" then return "tank" end
    local _, class = UnitClass("player")
    local form = GetShapeshiftForm and known(GetShapeshiftForm()) or 0
    -- a warrior in Defensive Stance, a druid as a bear
    if class == "WARRIOR" and form == 2 then return "tank" end
    if class == "DRUID" and UnitPowerType and known(select(2, UnitPowerType("player"))) == "RAGE" then return "tank" end
    return "damage"
end

-- alone without a pet every mob is on the player: threat would say nothing
local function threatMatters()
    return (IsInGroup and IsInGroup()) or (UnitExists("pet") and true) or false
end

local CLASS_COLORS = {}

local function healthColour(unit, set, quest)
    if UnitIsTapDenied and known(UnitIsTapDenied(unit)) then return TAPPED end
    if set.class and known(UnitIsPlayer(unit)) then
        local _, class = UnitClass(unit)
        if class and not UI.Secret(class) then
            local cached = CLASS_COLORS[class]
            if cached then return cached end
            local c = RAID_CLASS_COLORS[class]
            if c then
                cached = { c.r, c.g, c.b }
                CLASS_COLORS[class] = cached
                return cached
            end
        end
    end
    if set.threat and UnitThreatSituation and threatMatters() and known(UnitCanAttack("player", unit)) then
        local status = UnitThreatSituation("player", unit)
        if not UI.Secret(status) and status then
            local c = THREAT[Plates.Role()][status]
            if c then return c end
        end
    end
    if quest and set.questColour then return QUEST end
    local reaction = known(UnitReaction(unit, "player"))
    if not reaction or reaction <= 3 then return HOSTILE end
    return reaction == 4 and NEUTRAL or FRIENDLY
end

local function paint(f, c)
    f.health:SetStatusBarColor(c[1], c[2], c[3])
    f.health.bg:SetColorTexture(c[1] * 0.18, c[2] * 0.18, c[3] * 0.18, 0.95)
end

---------------------------------------------------------------------------
-- The pieces of one plate
---------------------------------------------------------------------------
local function auraIcon(row, i)
    local icon = row.icons[i]
    if icon then return icon end
    icon = CreateFrame("Frame", nil, row)
    icon.texture = icon:CreateTexture(nil, "ARTWORK")
    icon.texture:SetPoint("TOPLEFT", 1, -1)
    icon.texture:SetPoint("BOTTOMRIGHT", -1, 1)
    icon.texture:SetTexCoord(0.08, 0.92, 0.12, 0.88)
    icon.cooldown = CreateFrame("Cooldown", nil, icon, "CooldownFrameTemplate")
    icon.cooldown:SetAllPoints(icon.texture)
    icon.cooldown:SetReverse(true)
    if icon.cooldown.SetHideCountdownNumbers then icon.cooldown:SetHideCountdownNumbers(false) end
    local top = CreateFrame("Frame", nil, icon)
    top:SetAllPoints()
    top:SetFrameLevel(icon.cooldown:GetFrameLevel() + 2)
    for _, edge in ipairs(UI.Border(top)) do
        if row.harmful then edge:SetColorTexture(0, 0, 0, 1) else edge:SetColorTexture(0.35, 0.65, 1, 1) end
    end
    icon.count = UI.Font(top, 10, "RIGHT")
    icon.count:SetPoint("BOTTOMRIGHT", 1, 0)
    row.icons[i] = icon
    return icon
end

local function placeAura(row, i, size, noPoint)
    local icon = auraIcon(row, i)
    icon:SetSize(size, size * 0.8)
    if not noPoint then
        icon:ClearAllPoints()
        icon:SetPoint(row.right and "BOTTOMRIGHT" or "BOTTOMLEFT", (i - 1) * (size + 2) * (row.right and -1 or 1), 0)
    end
    return icon
end

local function auraRow(f, harmful)
    local row = CreateFrame("Frame", nil, f)
    row.icons, row.harmful, row.right = {}, harmful, not harmful
    return row
end

function Plates.Create(parent, preview)
    local f = CreateFrame("Frame", nil, parent)
    f.ink = CreateFrame("Frame", nil, f)
    f.ink:SetAllPoints()
    Frames.plate(f.ink)
    f.health = Frames.bar(f)
    f.health:SetAllPoints()
    f.health:SetFrameLevel(f.ink:GetFrameLevel() + 1)
    -- a shield lies over the health from the right end, so it shows at full health too
    f.absorb = Frames.bar(f.health)
    f.absorb.bg:Hide()
    f.absorb:SetAllPoints()
    f.absorb:SetReverseFill(true)
    f.absorb:SetStatusBarColor(0.82, 0.95, 1, 0.70)
    f.absorb:SetFrameLevel(f.health:GetFrameLevel() + 1)
    f.absorb:SetValue(0)
    local top = CreateFrame("Frame", nil, f)
    top:SetAllPoints()
    top:SetFrameLevel(f.health:GetFrameLevel() + 2)
    f.top = top
    f.edges = Frames.border(top)
    -- the target's gold rim and arrows
    f.glow = CreateFrame("Frame", nil, f)
    f.glow:SetPoint("TOPLEFT", -2, 2)
    f.glow:SetPoint("BOTTOMRIGHT", 2, -2)
    for _, edge in ipairs(UI.Border(f.glow)) do edge:SetColorTexture(1, 0.86, 0.45, 1) end
    for side, point in pairs({ LEFT = "RIGHT", RIGHT = "LEFT" }) do
        local arrow = f.glow:CreateTexture(nil, "OVERLAY")
        arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
        arrow:SetSize(14, 14)
        arrow:SetPoint(point, f.glow, side, side == "LEFT" and -2 or 2, 0)
        if side == "RIGHT" then arrow:SetTexCoord(1, 0, 0, 1) end
        arrow:SetVertexColor(1, 0.86, 0.45)
    end
    -- the focus has an orange rim, the unit under the mouse is lit
    f.focusRim = CreateFrame("Frame", nil, f)
    f.focusRim:SetPoint("TOPLEFT", -2, 2)
    f.focusRim:SetPoint("BOTTOMRIGHT", 2, -2)
    for i, edge in ipairs(UI.Border(f.focusRim)) do
        edge:SetColorTexture(1, 0.49, 0.04, 1)
        if i <= 2 then edge:SetHeight(2) else edge:SetWidth(2) end
    end
    f.focusRim:Hide()
    f.hover = top:CreateTexture(nil, "BACKGROUND")
    f.hover:SetAllPoints()
    f.hover:SetColorTexture(1, 1, 1, 0.22)
    f.hover:Hide()
    -- a line where finishing moves such as Execute start to work
    f.line = top:CreateTexture(nil, "ARTWORK")
    f.line:SetColorTexture(1, 1, 1, 0.75)
    f.line:SetWidth(2)

    f.name = Frames.font(top, 11, "CENTER")
    f.name:SetPoint("BOTTOM", f, "TOP", 0, 2)
    f.level = Frames.font(top, 11, "LEFT")
    f.level:SetPoint("LEFT", 3, 0)
    f.percent = Frames.font(top, 11, "RIGHT")
    f.percent:SetPoint("RIGHT", -3, 0)
    f.quest = Frames.font(top, 11, "LEFT")
    f.quest:SetPoint("LEFT", f, "RIGHT", 18, 0)
    f.quest:SetTextColor(1, 0.82, 0.2)
    f.mobTarget = Frames.font(top, 10, "RIGHT")
    f.mobTarget:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", 0, 2)
    f.mobTarget:SetTextColor(0.75, 0.8, 0.9)

    f.marker = top:CreateTexture(nil, "OVERLAY")
    f.marker:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
    f.marker:SetSize(22, 22)
    f.marker:SetPoint("RIGHT", f, "LEFT", -18, 0)

    -- combo points: five pieces along the foot of the bar, clear of the name and the cast bar
    f.combo = {}
    for i = 1, 5 do
        local pip = top:CreateTexture(nil, "ARTWORK", nil, 2)
        pip:SetHeight(3)
        pip:Hide()
        f.combo[i] = pip
    end

    local cast = Frames.bar(f)
    cast:SetFrameLevel(f.health:GetFrameLevel() + 1)
    Frames.border(cast)
    cast.icon = cast:CreateTexture(nil, "ARTWORK")
    cast.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    cast.icon:SetPoint("TOPRIGHT", cast, "TOPLEFT", -1, 0)
    cast.name = Frames.font(cast, 10)
    cast.name:SetPoint("LEFT", 3, 0)
    cast.name:SetPoint("RIGHT", -26, 0)
    cast.time = Frames.font(cast, 10, "RIGHT")
    cast.time:SetPoint("RIGHT", -2, 0)
    -- shown when the cast cannot be interrupted
    cast.shield = cast:CreateTexture(nil, "OVERLAY")
    cast.shield:SetAtlas("nameplates-InterruptShield")
    cast.shield:SetPoint("CENTER", cast.icon)
    cast.target = Frames.font(cast, 10, "CENTER")
    cast.target:SetPoint("TOP", cast, "BOTTOM", 0, -1)
    cast.target:SetTextColor(1, 0.9, 0.6)
    cast:Hide()
    f.cast = cast

    f.debuffs, f.buffs, f.control = auraRow(f, true), auraRow(f, false), auraRow(f, true)
    if not preview then UI.Dots.Attach(f) end
    f.glow:Hide()
    f.marker:Hide()
    return f
end

local layoutVersion = 0

-- sizes and what is shown, after the player's choices
function Plates.Layout(f, set)
    f.layoutVersion = layoutVersion
    f:SetSize(set.width, set.height)
    f:SetScale(set.scale)
    local pip = (set.width - 6) / 5
    for i, combo in ipairs(f.combo) do
        combo:SetWidth(pip)
        combo:ClearAllPoints()
        combo:SetPoint("BOTTOMLEFT", 1 + (i - 1) * (pip + 1), 1)
    end
    f.ink:SetShown(set.ink)
    f.name:SetShown(set.name)
    f.name:SetWidth(set.width + 40)
    f.percent:SetShown(set.text ~= "none")
    f.level:SetShown(set.level)
    f.line:ClearAllPoints()
    f.line:SetPoint("TOP", f, "TOPLEFT", set.width * set.execute / 100, 0)
    f.line:SetPoint("BOTTOM", f, "BOTTOMLEFT", set.width * set.execute / 100, 0)
    f.line:SetShown(set.execute > 0)
    local cast = f.cast
    cast:ClearAllPoints()
    cast:SetPoint("TOPLEFT", f, "BOTTOMLEFT", set.castHeight + 1, -3)
    cast:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", 0, -3)
    cast:SetHeight(set.castHeight)
    cast.icon:SetSize(set.castHeight, set.castHeight)
    cast.shield:SetSize(set.castHeight + 4, set.castHeight + 6)
    local above = set.name and 16 or 4
    for _, row in ipairs({ f.debuffs, f.buffs }) do
        row:SetSize(set.width, set.aura)
        row:ClearAllPoints()
    end
    f.debuffs:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 0, above)
    f.buffs:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", 0, above + set.aura)
    -- crowd control stands over the debuffs, in the middle and larger
    f.control:ClearAllPoints()
    f.control:SetSize(set.width, set.aura * 1.4)
    f.control:SetPoint("BOTTOM", f, "TOP", 0, above + set.aura)
    if f.list then
        f.list:ClearAllPoints()
        f.list:SetPoint("BOTTOM", f, "TOP", 0, set.name and 18 or 6)
    end
    f.absorb:SetShown(set.absorb)
end

---------------------------------------------------------------------------
-- What a live plate shows
---------------------------------------------------------------------------
local function updateColour(f)
    Frames.Brush(f.health, f.unit)
    paint(f, healthColour(f.unit, Plates.Settings(), f.hasQuest))
end

local function updateHealth(f)
    local unit, mode = f.unit, Plates.Settings().text
    f.health:SetMinMaxValues(0, UnitHealthMax(unit))
    f.health:SetValue(UnitHealth(unit))
    if UnitGetTotalAbsorbs then
        f.absorb:SetMinMaxValues(0, UnitHealthMax(unit))
        f.absorb:SetValue(UnitGetTotalAbsorbs(unit))
    end
    local percent = UnitHealthPercent and CurveConstants and CurveConstants.ScaleTo100
        and UnitHealthPercent(unit, true, CurveConstants.ScaleTo100)
    if type(percent) == "nil" then
        local now, max = known(UnitHealth(unit)), known(UnitHealthMax(unit))
        percent = now and max and max > 0 and now / max * 100 or nil
    end
    if mode == "value" then
        f.percent:SetFormattedText("%d", UnitHealth(unit))
    elseif type(percent) == "nil" then
        f.percent:SetText("")
    elseif mode == "both" then
        f.percent:SetFormattedText("%d | %.0f%%", UnitHealth(unit), percent)
    else
        f.percent:SetFormattedText("%.0f%%", percent)
    end
end

local CLASSIFICATION = { elite = "+", worldboss = " Boss", rare = " R", rareelite = " R+" }

local function updateName(f)
    local unit = f.unit
    f.name:SetText(UnitName(unit))
    local level = known(UnitLevel(unit))
    if not level then return f.level:SetText("") end
    local kind = known(UnitClassification(unit))
    f.level:SetText((level < 0 and "??" or level) .. (CLASSIFICATION[kind] or ""))
    local c = GetCreatureDifficultyColor and GetCreatureDifficultyColor(level < 0 and 999 or level)
    if c then f.level:SetTextColor(c.r, c.g, c.b) end
end

local function updateMarker(f)
    local index = Plates.Settings().marker and GetRaidTargetIndex and GetRaidTargetIndex(f.unit)
    local marked = type(index) == "number" or UI.Secret(index)
    if marked then marked = pcall(SetRaidTargetIconTexture, f.marker, index) end
    f.marker:SetShown(marked and true or false)
end

local function updateMobTarget(f)
    local set = Plates.Settings()
    local who = f.unit .. "target"
    local exists = UnitExists(who)
    local shown = set.mobTarget and not UI.Secret(exists) and exists and true or false
    f.mobTarget:SetShown(shown)
    if shown then f.mobTarget:SetText(UnitName(who)) end
end

local function showAura(f, icon, aura)
    icon.texture:SetTexture(aura.icon)
    local id = aura.auraInstanceID
    local counted, count = pcall(C_UnitAuras.GetAuraApplicationDisplayCount, f.unit, id, 2)
    icon.count:SetText(counted and count or "")
    local timed, duration = pcall(C_UnitAuras.GetAuraDuration, f.unit, id)
    if timed and duration then icon.cooldown:SetCooldownFromDurationObject(duration) else icon.cooldown:Clear() end
    icon:Show()
end

-- up to `most` auras of a filter, without those `skip` names
local function fillAuras(f, row, filter, wanted, most, size, skip, noPoint)
    local shown, index = 0, 0
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    while wanted and get and shown < most do
        index = index + 1
        local ok, aura = pcall(get, f.unit, index, filter)
        if not ok or not aura then break end
        if not (skip and Auras.In(f.unit, aura.auraInstanceID, skip)) then
            shown = shown + 1
            showAura(f, placeAura(row, shown, size, noPoint), aura)
            if not row.harmful then
                Auras.PurgeMark(row.icons[shown], Plates.Settings().dispel and Auras.In(f.unit, aura.auraInstanceID, Auras.PURGE))
            end
        end
    end
    for i = shown + 1, #row.icons do row.icons[i]:Hide() end
    return shown
end

local function centre(row, shown, size)
    for i = 1, shown do
        row.icons[i]:ClearAllPoints()
        row.icons[i]:SetPoint("BOTTOM", row, "BOTTOM", (i - (shown + 1) / 2) * (size + 2), 0)
    end
end

local function updateAuras(f)
    local set = Plates.Settings()
    local hostile = known(UnitCanAttack("player", f.unit))
    local big = math.floor(set.aura * 1.35)
    -- the current target shows the same row of effects as its frame; the others keep to their own
    local same = UnitIsUnit and UnitIsUnit(f.unit, "target")
    local named = not UI.Secret(same) and same and hostile and set.debuffs and true or false
    if named and not f.list then
        f.list = Auras.List(f)
        f.list:SetPoint("BOTTOM", f, "TOP", 0, set.name and 18 or 6)
    end
    if f.list then
        f.list:SetShown(named)
        if named then f.list:Refresh(f.unit) end
    end
    for _, row in ipairs({ f.control, f.debuffs, f.buffs }) do row:SetShown(not named) end
    if named then return end
    -- anyone's stun, fear or root: it says whether the enemy can act
    centre(f.control, fillAuras(f, f.control, Auras.CC, set.cc and hostile, CC_AURAS, big, nil, true), big)
    fillAuras(f, f.debuffs, "HARMFUL|PLAYER", set.debuffs and hostile, AURAS, set.aura, set.cc and Auras.CC)
    -- what an enemy has on itself: worth a purge or a wait
    fillAuras(f, f.buffs, "HELPFUL", set.buffs and hostile, AURAS, set.aura)
end

-- "3/8" or "45%" of the first quest objective this unit still counts for, from its tooltip
local function questProgress(unit)
    local lines = C_TooltipInfo and C_TooltipInfo.GetUnit and C_TooltipInfo.GetUnit(unit)
    local kinds = Enum and Enum.TooltipDataLineType
    if not (lines and lines.lines and kinds) then return nil end
    for _, line in ipairs(lines.lines) do
        local text = line.type == kinds.QuestObjective and known(line.leftText)
        if text then
            local have, need = text:match("(%d+)%s*/%s*(%d+)")
            if have and tonumber(have) < tonumber(need) then return have .. "/" .. need end
            local percent = text:match("(%d+)%%")
            if percent and tonumber(percent) < 100 then return percent .. "%" end
        end
    end
end
Plates.QuestProgress = questProgress

local function updateQuest(f)
    local set = Plates.Settings()
    local text = not known(UnitIsPlayer(f.unit)) and questProgress(f.unit)
    f.hasQuest = text and true or false
    local marked = _G.QuestTrackerProAPI ~= nil
    f.quest:SetPoint("LEFT", f, "RIGHT", marked and 40 or 18, 0)
    f.quest:SetText(text and set.quest and (marked and text or "! " .. text) or "")
end

local function updateCombo(f)
    local count = 0
    if f.isTarget and Plates.Settings().combo and GetComboPoints then
        count = known(GetComboPoints("player", "target")) or 0
    end
    for i, dot in ipairs(f.combo) do
        dot:SetShown(i <= count)
        dot:SetColorTexture(1, i == 5 and 0.35 or 0.90, 0.30, 1)
    end
end

---------------------------------------------------------------------------
-- Cast bar
---------------------------------------------------------------------------
local CAN, CANNOT = { 1.0, 0.76, 0.16 }, { 0.55, 0.55, 0.60 }
local CAN_COLOR = CreateColor and CreateColor(CAN[1], CAN[2], CAN[3])
local CANNOT_COLOR = CreateColor and CreateColor(CANNOT[1], CANNOT[2], CANNOT[3])

local function castColour(cast, locked)
    local fill = cast:GetStatusBarTexture()
    cast:SetStatusBarColor(1, 1, 1)
    if UI.Secret(locked) and fill.SetVertexColorFromBoolean then
        fill:SetVertexColorFromBoolean(locked, CANNOT_COLOR, CAN_COLOR)
        cast.shield:Show()
        cast.shield:SetAlphaFromBoolean(locked, 1, 0)
    else
        local c = known(locked) and CANNOT or CAN
        fill:SetVertexColor(c[1], c[2], c[3])
        cast.shield:SetAlpha(1)
        cast.shield:SetShown(known(locked) and true or false)
    end
end

local function updateCast(f)
    local cast, set, unit = f.cast, Plates.Settings(), f.unit
    cast.held = nil
    if not set.cast then return cast:Hide() end
    local channel = false
    local name, _, icon, startMs, endMs, _, _, locked = UnitCastingInfo(unit)
    if type(name) == "nil" then
        name, _, icon, startMs, endMs, _, locked = UnitChannelInfo(unit)
        channel = true
    end
    if type(name) == "nil" then return cast:Hide() end
    cast.name:SetTextColor(1, 1, 1)
    cast.name:SetText(name)
    cast.icon:SetTexture(icon)
    cast.channel, cast.duration, cast.from, cast.to = channel, nil, nil, nil
    local get = channel and UnitChannelDuration or UnitCastingDuration
    if get and cast.SetTimerDuration then
        cast.duration = get(unit)
        if cast.duration then
            local direction = Enum.StatusBarTimerDirection
            cast:SetTimerDuration(cast.duration, Enum.StatusBarInterpolation.Immediate,
                channel and direction.RemainingTime or direction.ElapsedTime)
        end
    elseif type(startMs) ~= "nil" and type(endMs) ~= "nil" and not UI.Secret(startMs) and not UI.Secret(endMs) then
        cast.from, cast.to = startMs / 1000, endMs / 1000
        cast:SetMinMaxValues(0, cast.to - cast.from)
    end
    castColour(cast, locked)
    local who = unit .. "target"
    local exists = UnitExists(who)
    local aimed = set.castTarget and not UI.Secret(exists) and exists and true or false
    cast.target:SetShown(aimed)
    if aimed then cast.target:SetText(UnitName(who)) end
    cast.textTimer = 1
    cast:Show()
end

-- who stopped it, by name and in class colour; the name may be hidden, it only goes into the text
local function sayInterrupted(cast, by)
    cast.name:SetText("Interrupted")
    cast.name:SetTextColor(1, 1, 1)
    if not Plates.Settings().interrupter or type(by) == "nil" or not UnitNameFromGUID then return end
    local ok, who = pcall(UnitNameFromGUID, by)
    if not ok or type(who) == "nil" then return end
    cast.name:SetFormattedText("Interrupted: %s", who)
    local known_, _, class = pcall(UnitClassFromGUID or GetPlayerInfoByGUID, by)
    local c = known_ and class and not UI.Secret(class) and RAID_CLASS_COLORS[class]
    if c then cast.name:SetTextColor(c.r, c.g, c.b) end
end

-- a stopped cast stays for a moment, in red
local function interrupted(f, by)
    local cast = f.cast
    if not cast:IsShown() then return end
    cast.duration, cast.to = nil, nil
    cast:SetMinMaxValues(0, 1)
    cast:SetValue(1)
    local fill = cast:GetStatusBarTexture()
    fill:SetVertexColor(0.85, 0.15, 0.10)
    sayInterrupted(cast, by)
    cast.time:SetText("")
    cast.shield:Hide()
    cast.held = GetTime() + 0.8
end

local function tickCast(cast, elapsed)
    if cast.held then
        if GetTime() >= cast.held then
            cast.held = nil
            cast:Hide()
        end
        return
    end
    cast.textTimer = (cast.textTimer or 0) + (elapsed or 0)
    local updateText = cast.textTimer >= 0.08
    if updateText then cast.textTimer = 0 end
    if cast.duration then
        if updateText then cast.time:SetFormattedText("%.1f", cast.duration:GetRemainingDuration()) end
    elseif cast.to then
        local left = math.max(cast.to - GetTime(), 0)
        cast:SetValue(cast.channel and left or (cast.to - cast.from - left))
        if updateText then cast.time:SetFormattedText("%.1f", left) end
    end
end

---------------------------------------------------------------------------
-- The plates in the world
---------------------------------------------------------------------------
local NAME_ONLY_EVENTS = { "UNIT_NAME_UPDATE", "UNIT_FACTION" }
local UNIT_EVENTS = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_NAME_UPDATE", "UNIT_LEVEL", "UNIT_CLASSIFICATION_CHANGED",
    "UNIT_FACTION", "UNIT_FLAGS", "UNIT_THREAT_SITUATION_UPDATE", "UNIT_THREAT_LIST_UPDATE", "UNIT_TARGET", "UNIT_AURA",
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP",
    "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE", "UNIT_ABSORB_AMOUNT_CHANGED" }

local live = {} -- unit token -> our frame
local ours = {} -- the game's plate -> our frame, kept for the plate's next unit
local unseen = {} -- the game's unit frames we hold invisible
local hooked = {}

local function hideGame(frame, hide)
    if not frame then return end
    unseen[frame] = hide or nil
    if hide and not hooked[frame] then
        hooked[frame] = true
        -- the game sets the alpha again on its own, e.g. for range
        hooksecurefunc(frame, "SetAlpha", function(self, alpha)
            if unseen[self] and (UI.Secret(alpha) or alpha ~= 0) then self:SetAlpha(0) end
        end)
    end
    frame:SetAlpha(hide and 0 or 1)
end

local function updateTarget(f, refreshTarget)
    local set = Plates.Settings()
    local target = C_NamePlate.GetNamePlateForUnit("target")
    local wasTarget = f.isTarget
    f.isTarget = target ~= nil and target == f.base
    f.glow:SetShown(set.highlight and f.isTarget and not f.nameOnly)
    local focused = C_NamePlate.GetNamePlateForUnit("focus") == f.base
    f.focusRim:SetShown(set.focus and focused and not f.isTarget and not f.nameOnly)
    f:SetAlpha((target and not f.isTarget and not (set.focus and focused)) and set.fade or 1)
    if refreshTarget and not f.nameOnly and wasTarget ~= f.isTarget then
        updateCombo(f)
        updateAuras(f)
    end
end

local function showParts(f)
    local bare = f.nameOnly
    f.health:SetShown(not bare)
    f.top:SetShown(true)
    for _, part in ipairs({ f.ink, f.debuffs, f.buffs, f.control }) do part:SetShown(not bare) end
    f.percent:SetShown(not bare and Plates.Settings().text ~= "none")
    f.level:SetShown(not bare and Plates.Settings().level)
    if bare then
        f.ink:Hide()
        f.cast:Hide()
        f.line:Hide()
        f.name:Show()
    else
        f.ink:SetShown(Plates.Settings().ink)
    end
    -- the edge belongs to the text layer, which a bare name keeps
    for _, edge in ipairs(f.edges) do edge:SetShown(not bare and Frames.Look().border > 0) end
end

local function updateAll(f)
    local set = Plates.Settings()
    if f.layoutVersion ~= layoutVersion then Plates.Layout(f, set) end
    showParts(f)
    updateName(f)
    if f.nameOnly then
        f.name:SetTextColor(0.55, 0.9, 0.55)
        if set.class and known(UnitIsPlayer(f.unit)) then
            local _, class = UnitClass(f.unit)
            local c = class and not UI.Secret(class) and RAID_CLASS_COLORS[class]
            if c then f.name:SetTextColor(c.r, c.g, c.b) end
        end
        f.quest:SetText("")
        f.mobTarget:Hide()
    else
        f.name:SetTextColor(0.98, 0.92, 0.75)
        updateQuest(f)
        updateColour(f)
        updateHealth(f)
        updateAuras(f)
        updateCast(f)
        updateMobTarget(f)
    end
    updateMarker(f)
    updateTarget(f, false)
    if not f.nameOnly then updateCombo(f) end
end

local function onUnitEvent(f, event, _, _, _, by)
    if not f.unit then return end
    if event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then return f.nameOnly or updateHealth(f) end
    if f.nameOnly then
        if event == "UNIT_FACTION" then return Plates.Added(f.unit) end
        return updateName(f)
    end
    if event == "UNIT_ABSORB_AMOUNT_CHANGED" then return updateHealth(f) end
    if event == "UNIT_AURA" then return updateAuras(f) end
    if event == "UNIT_SPELLCAST_INTERRUPTED"
        or (event == "UNIT_SPELLCAST_CHANNEL_STOP" and type(by) ~= "nil") then
        return interrupted(f, by)
    end
    if event:find("SPELLCAST", 1, true) then
        -- the stop or fail that follows an interrupt must not take the red bar away
        if f.cast.held and (event:find("STOP", 1, true) or event == "UNIT_SPELLCAST_FAILED") then return end
        return updateCast(f)
    end
    if event == "UNIT_TARGET" then
        updateMobTarget(f)
        return updateColour(f)
    end
    if event == "UNIT_NAME_UPDATE" or event == "UNIT_LEVEL" or event == "UNIT_CLASSIFICATION_CHANGED" then
        return updateName(f)
    end
    updateColour(f)
end

local function create(base)
    local f = Plates.Create(base)
    f.base = base
    f:SetScript("OnEvent", onUnitEvent)
    f.cast:SetScript("OnUpdate", tickCast)
    ours[base] = f
    return f
end

function Plates.Removed(unit)
    local f = live[unit]
    if not f then return end
    live[unit] = nil
    f.unit = nil
    f:UnregisterAllEvents()
    f:Hide()
    f.hover:Hide()
    hideGame(f.base.UnitFrame, false)
end

function Plates.Added(unit)
    Plates.Removed(unit)
    -- friendly plates in dungeons are the game's alone: they are not handed out to addons
    local base = C_NamePlate.GetNamePlateForUnit(unit)
    if not base then return end
    local canAttack = UnitCanAttack("player", unit)
    local friend = known(UnitIsFriend("player", unit)) and not UI.Secret(canAttack) and not canAttack
    local bare = UnitNameplateShowsWidgetsOnly and known(UnitNameplateShowsWidgetsOnly(unit))
    if bare or (UnitIsUnit and known(UnitIsUnit(unit, "player")))
        or (friend and Plates.Settings().friends == "game") then
        return
    end
    local f = ours[base] or create(base)
    f.unit, f.nameOnly = unit, friend and Plates.Settings().friends == "name"
    live[unit] = f
    for _, event in ipairs(f.nameOnly and NAME_ONLY_EVENTS or UNIT_EVENTS) do
        pcall(f.RegisterUnitEvent, f, event, unit)
    end
    local game = base.UnitFrame
    hideGame(game, true)
    -- where the game's health bar is, so a click lands on what is seen
    local container = game and game.HealthBarsContainer
    f:ClearAllPoints()
    f:SetPoint("CENTER", container or base, "CENTER")
    -- what quests and events hang on a plate stays in sight
    local widgets = game and game.WidgetContainer
    if widgets and widgets.SetIgnoreParentAlpha then widgets:SetIgnoreParentAlpha(true) end
    f:Show()
    updateAll(f)
end

-- the choices on every plate on screen
function Plates.Apply()
    if not Plates.built then return end
    layoutVersion = layoutVersion + 1
    local units = {}
    for _, base in ipairs(C_NamePlate.GetNamePlates()) do
        local unit = base.namePlateUnitToken or (base.GetUnit and base:GetUnit())
        if unit then units[#units + 1] = unit end
    end
    for _, unit in ipairs(units) do Plates.Added(unit) end
end

local function each(update)
    for _, f in pairs(live) do
        if not f.nameOnly then update(f) end
    end
end

-- the light goes out when the mouse leaves: the game says nothing then, so it is asked while one plate is lit
local hovered
local hoverDriver = CreateFrame("Frame")

local function unhover()
    if hovered then hovered.hover:Hide() end
    hovered = nil
    hoverDriver:SetScript("OnUpdate", nil)
end

local function watchHover()
    if not hovered or C_NamePlate.GetNamePlateForUnit("mouseover") ~= hovered.base then unhover() end
end

local function updateHover()
    unhover()
    local base = Plates.Settings().mouseover and C_NamePlate.GetNamePlateForUnit("mouseover")
    local f = base and ours[base]
    if not (f and f.unit and not f.nameOnly) then return end
    hovered = f
    f.hover:Show()
    hoverDriver:SetScript("OnUpdate", watchHover)
end

local questPending = false
local function flushQuest()
    questPending = false
    each(updateQuest)
    each(updateColour)
end

local function onEvent(_, event, unit)
    if event == "NAME_PLATE_UNIT_ADDED" then
        Plates.Added(unit)
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        Plates.Removed(unit)
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
        updateHover()
    elseif event == "PLAYER_TARGET_CHANGED" then
        for _, f in pairs(live) do updateTarget(f, true) end
    elseif event == "PLAYER_FOCUS_CHANGED" then
        for _, f in pairs(live) do updateTarget(f, false) end
    elseif event == "RAID_TARGET_UPDATE" then
        for _, f in pairs(live) do updateMarker(f) end
    elseif event == "QUEST_LOG_UPDATE" then
        if not questPending then
            questPending = true
            C_Timer.After(0.25, flushQuest)
        end
    elseif event == "UNIT_POWER_UPDATE" then
        for _, f in pairs(live) do
            if f.isTarget and not f.nameOnly then updateCombo(f) end
        end
    else
        -- a fight starting or ending, a new group, a new form: threat colours may change
        each(updateColour)
    end
end

function Plates.Build()
    if Plates.built then return end
    Plates.built = true
    local events = CreateFrame("Frame")
    for _, event in ipairs({ "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "PLAYER_TARGET_CHANGED",
        "RAID_TARGET_UPDATE", "QUEST_LOG_UPDATE", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
        "GROUP_ROSTER_UPDATE", "UPDATE_SHAPESHIFT_FORM", "PLAYER_FOCUS_CHANGED", "UPDATE_MOUSEOVER_UNIT" }) do
        events:RegisterEvent(event)
    end
    local _, class = UnitClass("player")
    if class == "ROGUE" or class == "DRUID" then
        events:RegisterUnitEvent("UNIT_POWER_UPDATE", "player")
    end
    events:SetScript("OnEvent", onEvent)
    Plates.Apply()
end

-- A look-alike for the settings window, with sample numbers.
function Plates.Preview(parent)
    local f = Plates.Create(parent, true)
    f:SetPoint("CENTER", 0, -6)
    -- set: other settings than the saved ones (a choice's picture); room: the width the picture has; widest: the
    -- widest plate of the pictures side by side, so they share one scale
    function f:Refresh(set, room, widest)
        set = set or Plates.Settings()
        Plates.Layout(self, set)
        self:SetScale(math.min(set.scale, (room or 440) / ((widest or set.width) + 90)))
        local threat = set.role == "tank" and THREAT.tank[3] or THREAT.damage[2]
        paint(self, set.threat and threat or set.questColour and QUEST or HOSTILE)
        self.health:SetMinMaxValues(0, 100)
        self.health:SetValue(64)
        self.absorb:SetMinMaxValues(0, 100)
        self.absorb:SetValue(14)
        self.name:SetText("Defias Pillager")
        self.name:SetTextColor(0.98, 0.92, 0.75)
        self.level:SetText("18+")
        self.level:SetTextColor(1, 0.82, 0)
        self.percent:SetText(set.text == "value" and "812" or set.text == "both" and "812 | 64%" or "64%")
        self.quest:SetText(set.quest and "! 3/8" or "")
        self.mobTarget:SetShown(set.mobTarget)
        self.mobTarget:SetText(UnitName("player"))
        self.glow:SetShown(set.highlight)
        self.marker:SetShown(set.marker)
        SetRaidTargetIconTexture(self.marker, 8)
        for i, dot in ipairs(self.combo) do
            dot:SetShown(set.combo and i <= 3)
            dot:SetColorTexture(1, 0.90, 0.30, 1)
        end
        local cast = self.cast
        cast:SetShown(set.cast)
        cast:SetMinMaxValues(0, 1)
        cast:SetValue(0.55)
        cast.icon:SetTexture(135812)
        cast.name:SetText("Fireball")
        cast.time:SetText("1.4")
        cast.target:SetShown(set.castTarget)
        cast.target:SetText(UnitName("player"))
        castColour(cast, false)
        local big = math.floor(set.aura * 1.35)
        local stun = placeAura(self.control, 1, big)
        stun.texture:SetTexture(132298)
        stun:SetShown(set.cc)
        centre(self.control, 1, big)
        local samples = { { self.debuffs, set.debuffs, { 136207, 135813, 132155 } }, { self.buffs, set.buffs, { 136075 } } }
        for _, sample in ipairs(samples) do
            local row, on, icons = sample[1], sample[2], sample[3]
            for i, texture in ipairs(icons) do
                local icon = placeAura(row, i, set.aura)
                icon.texture:SetTexture(texture)
                icon:SetShown(on)
                if not row.harmful then Auras.PurgeMark(icon, set.dispel) end
            end
        end
    end
    return f
end

UI.Module("plates", Plates.Build)
