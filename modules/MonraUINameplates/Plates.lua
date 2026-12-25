-- Nameplates drawn like our other bars, over the game's own plate. The game's plate stays where it is, only unseen,
-- so clicking a unit works as before. Health, names and casts may be secret in a fight: they only go into widgets.
local UI = MonraUI.UI
local Frames = UI.Frames
local Plates = {}
UI.Plates = Plates

local Auras = UI.Auras

local DEFAULTS = {
    width = 132, height = 15, scale = 1, castHeight = 12, text = "percent", name = true, level = true, ink = true,
    cast = true, castTarget = true, debuffs = true, buffs = true, aura = 22, quest = true, combo = true, marker = true,
    mobTarget = false, execute = 0, questColour = true, threat = true, threatText = true, role = "auto", highlight = true, fade = 0.65, class = true,
    friends = "name", focus = true, mouseover = true, absorb = true, cc = true, dispel = true, interrupter = true,
}

-- asked many times for every event of every plate: the defaults are filled in once for each table
local filled
function Plates.Settings()
    local db = UI.DB()
    local set = db.nameplates
    if set and set == filled then return set end
    set = set or {}
    db.nameplates, filled = set, set
    for key, value in pairs(DEFAULTS) do
        if set[key] == nil then set[key] = value end
    end
    return set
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
-- another tank has it: nothing to do
local OFF_TANK = { 0.30, 0.62, 0.60 }
Plates.THREAT = THREAT

local function known(value)
    if UI.Secret(value) then return nil end
    return value
end

local roleNow
local tanks = {} -- the group's other tanks, as unit tokens

local function findRole()
    if UnitHasEffectivelyTankAura and known(UnitHasEffectivelyTankAura("player")) then return "tank" end
    if UnitGroupRolesAssigned and known(UnitGroupRolesAssigned("player")) == "TANK" then return "tank" end
    local _, class = UnitClass("player")
    local form = GetShapeshiftForm and known(GetShapeshiftForm()) or 0
    -- a warrior in Defensive Stance, a druid as a bear
    if class == "WARRIOR" and form == 2 then return "tank" end
    if class == "DRUID" and UnitPowerType and known(select(2, UnitPowerType("player"))) == "RAGE" then return "tank" end
    return "damage"
end

function Plates.Role()
    local set = Plates.Settings().role
    if set ~= "auto" then return set end
    roleNow = roleNow or findRole()
    return roleNow
end

local function findTanks()
    wipe(tanks)
    if not (UnitGroupRolesAssigned and IsInGroup and IsInGroup()) then return end
    local prefix, size = "party", 4
    if IsInRaid and IsInRaid() then prefix, size = "raid", 40 end
    for i = 1, size do
        local unit = prefix .. i
        if UnitExists(unit) and known(UnitGroupRolesAssigned(unit)) == "TANK"
            and not (UnitIsUnit and known(UnitIsUnit(unit, "player"))) then
            tanks[#tanks + 1] = unit
        end
    end
end

-- alone without a pet every mob is on the player: threat would say nothing
local function threatMatters()
    return (IsInGroup and IsInGroup()) or (UnitExists("pet") and true) or false
end

local function otherTankHas(unit)
    for _, tank in ipairs(tanks) do
        if known(UnitThreatSituation(tank, unit)) == 3 then return true end
    end
    return false
end

-- an enemy that is fighting the group although the player is not on its list yet: fresh adds on the healer
local function loose(unit)
    if not (UnitAffectingCombat and known(UnitAffectingCombat(unit))) then return false end
    local victim = unit .. "target"
    return known(UnitExists(victim)) and (known(UnitInParty(victim)) or known(UnitInRaid(victim))
        or (UnitIsUnit and known(UnitIsUnit(victim, "pet")))) and true or false
end

-- what there is to say about threat ("held", "losing", "off", "lost", "aggro", "over", "safe", "hidden") and the
-- colour it paints the bar, or nil where threat says nothing
local function threatOf(unit, set)
    if not (set.threat and UnitThreatSituation and threatMatters()) then return nil end
    if known(UnitIsPlayer(unit)) or not known(UnitCanAttack("player", unit)) then return nil end
    local status = UnitThreatSituation("player", unit)
    if UI.Secret(status) then return "hidden" end
    local role = Plates.Role()
    local colour = status and THREAT[role][status]
    if role ~= "tank" then
        if not status then return nil end
        if status >= 2 then return "aggro", colour end
        return status == 1 and "over" or "safe", colour
    end
    if status == 3 then return "held", colour end
    if status == 2 then return "losing", colour end
    if otherTankHas(unit) then return "off", OFF_TANK end
    if status or loose(unit) then return "lost", THREAT.tank[0] end
end

local CLASS_COLORS = {}

local function healthColour(unit, set, quest, threat)
    if UnitIsTapDenied and known(UnitIsTapDenied(unit)) then return TAPPED end
    if set.class and known(UnitIsPlayer(unit)) then
        local _, class = UnitClass(unit)
        if not UI.Secret(class) and class then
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
    if threat then return threat end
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
    -- the quest count sits inside the bar, on a dark patch, so it takes no room beside the plate
    f.quest = Frames.font(top, 10, "CENTER")
    f.quest:SetTextColor(1, 0.85, 0.25)
    f.questBack = top:CreateTexture(nil, "BORDER")
    f.questBack:SetPoint("TOPLEFT", f.quest, -4, 1)
    f.questBack:SetPoint("BOTTOMRIGHT", f.quest, 4, -1)
    f.questBack:SetColorTexture(0, 0, 0, 0.85)
    f.questBack:Hide()
    -- threat in words, left of the bar past the target's arrow
    f.threat = Frames.font(top, 11, "RIGHT")
    f.threat:SetPoint("RIGHT", f, "LEFT", -18, 0)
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

    f.list = Auras.List(f, DEFAULTS.aura, DEFAULTS.width)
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
    -- health in two numbers is long: the quest count moves out of its way
    f.quest:ClearAllPoints()
    f.quest:SetPoint("CENTER", f, "CENTER", set.text == "both" and -14 or 0, 0)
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
    local above = set.name and 18 or 6
    Auras.Resize(f.list, set.aura, set.width)
    f.list:ClearAllPoints()
    f.list:SetPoint("BOTTOM", f, "TOP", 0, above)
    f.absorb:SetShown(set.absorb)
end

---------------------------------------------------------------------------
-- What a live plate shows
---------------------------------------------------------------------------
local THREAT_WORDS = {
    aggro = { "AGGRO", 1.00, 0.35, 0.95 },
    lost = { "LOST", 1.00, 0.40, 0.10 },
    losing = { "LOSING", 1.00, 0.85, 0.20 },
    off = { "OFF", 0.45, 0.80, 0.78 },
}

-- how close to pulling: the percent may be hidden in a fight, then it goes into the text unread
local function sayPercent(text, unit, state)
    local scaled = UnitDetailedThreatSituation and select(3, UnitDetailedThreatSituation("player", unit))
    if type(scaled) == "nil" then return false end
    text:SetFormattedText("%.0f%%", scaled)
    local value = known(scaled)
    if state == "over" then
        text:SetTextColor(1, 0.55, 0.10)
    elseif value and value >= 80 then
        text:SetTextColor(1, 0.85, 0.20)
    else
        text:SetTextColor(0.80, 0.82, 0.86)
    end
    return true
end

local function sayThreat(f, state, set)
    local shown = false
    local words = THREAT_WORDS[state]
    if set.threatText and words then
        -- a tank who lost an enemy reads whom it turned on, to take it off them
        local victim = f.unit .. "target"
        local there = state == "lost" and UnitExists(victim)
        if not UI.Secret(there) and there then
            f.threat:SetText(UnitName(victim))
        else
            f.threat:SetText(words[1])
        end
        f.threat:SetTextColor(words[2], words[3], words[4])
        shown = true
    elseif set.threatText and (state == "safe" or state == "over" or state == "hidden") then
        shown = sayPercent(f.threat, f.unit, state)
    end
    f.threat:SetShown(shown)
    -- the raid marker stands further out while there are words
    if shown then
        f.marker:SetPoint("RIGHT", f.threat, "LEFT", -4, 0)
    else
        f.marker:SetPoint("RIGHT", f, "LEFT", -18, 0)
    end
end

local function updateMobTarget(f)
    local set = Plates.Settings()
    local who = f.unit .. "target"
    local exists = UnitExists(who)
    local shown = set.mobTarget and not UI.Secret(exists) and exists and true or false
    f.mobTarget:SetShown(shown)
    if shown then f.mobTarget:SetText(UnitName(who)) end
end

local function updateColour(f)
    local set = Plates.Settings()
    local state, threat = threatOf(f.unit, set)
    f.threatState = state
    Frames.Brush(f.health, f.unit)
    paint(f, healthColour(f.unit, set, f.hasQuest, threat))
    sayThreat(f, state, set)
end

local function updateAbsorb(f)
    if not UnitGetTotalAbsorbs then return end
    f.absorb:SetMinMaxValues(0, UnitHealthMax(f.unit))
    f.absorb:SetValue(UnitGetTotalAbsorbs(f.unit))
end

local function updateHealth(f)
    local unit, mode = f.unit, Plates.Settings().text
    local health, max = UnitHealth(unit), UnitHealthMax(unit)
    f.health:SetMinMaxValues(0, max)
    f.health:SetValue(health)
    if mode == "none" then return end
    if mode == "value" then return f.percent:SetFormattedText("%d", health) end
    local percent = UnitHealthPercent and CurveConstants and CurveConstants.ScaleTo100
        and UnitHealthPercent(unit, true, CurveConstants.ScaleTo100)
    if type(percent) == "nil" then
        local now, full = known(health), known(max)
        percent = now and full and full > 0 and now / full * 100 or nil
    end
    if type(percent) == "nil" then
        f.percent:SetText("")
    elseif mode == "both" then
        f.percent:SetFormattedText("%d | %.0f%%", health, percent)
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

local function updateAuras(f)
    local set = Plates.Settings()
    local canAttack = UnitCanAttack("player", f.unit)
    if not UI.Secret(canAttack) and not canAttack then
        return f.list:Refresh(nil, set)
    end
    f.list:Refresh(f.unit, set)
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
    local text = (set.quest or set.questColour) and not known(UnitIsPlayer(f.unit)) and questProgress(f.unit)
    f.hasQuest = text and true or false
    f.quest:SetText(text and set.quest and text or "")
    f.questBack:SetShown(f.hasQuest and set.quest)
end

-- whether our plate writes a quest count for this unit, so another addon need not mark it too
function Plates.CountsFor(unit)
    local set = Plates.Settings()
    if not (Plates.built and set.quest) or known(UnitIsPlayer(unit)) then return false end
    -- a friend's plate is a bare name unless full bars were asked for
    if set.friends ~= "bar" and not known(UnitCanAttack("player", unit)) then return false end
    return questProgress(unit) ~= nil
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
    end
    -- the game may have no duration to give although it has the function for it
    if not cast.duration and type(startMs) ~= "nil" and type(endMs) ~= "nil"
        and not UI.Secret(startMs) and not UI.Secret(endMs) then
        cast.from, cast.to = startMs / 1000, endMs / 1000
        cast:SetMinMaxValues(0, cast.to - cast.from)
    end
    -- nothing to count: the last cast's seconds must not stay
    if not cast.duration and not cast.to then cast.time:SetText("") end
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
    local c = known_ and not UI.Secret(class) and class and RAID_CLASS_COLORS[class]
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

-- an unseen frame of the game would still read every health, aura and cast event: it is told to stop. The game
-- registers them again when the plate gets its next unit.
local function quiet(frame)
    if not frame then return end
    frame:UnregisterAllEvents()
    local casts = frame.CastBarsContainer
    local castBar = casts and casts.castBar or frame.castBar
    if castBar then castBar:UnregisterAllEvents() end
    if frame.AurasFrame then frame.AurasFrame:UnregisterAllEvents() end
    if frame.ClassificationFrame then frame.ClassificationFrame:UnregisterAllEvents() end
end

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

local function updateTarget(f, refreshTarget, target, focus)
    local set = Plates.Settings()
    local wasTarget = f.isTarget
    f.isTarget = target ~= nil and target == f.base
    f.glow:SetShown(set.highlight and f.isTarget and not f.nameOnly)
    local focused = focus == f.base
    f.focusRim:SetShown(set.focus and focused and not f.isTarget and not f.nameOnly)
    f:SetAlpha((target and not f.isTarget and not (set.focus and focused)) and set.fade or 1)
    if refreshTarget and not f.nameOnly and wasTarget ~= f.isTarget then
        updateCombo(f)
        updateAuras(f)
    end
end

local function targetPlates()
    return C_NamePlate.GetNamePlateForUnit("target"), C_NamePlate.GetNamePlateForUnit("focus")
end

local function showParts(f)
    local bare = f.nameOnly
    f.health:SetShown(not bare)
    f.top:SetShown(true)
    for _, part in ipairs({ f.ink, f.list }) do part:SetShown(not bare) end
    f.percent:SetShown(not bare and Plates.Settings().text ~= "none")
    f.level:SetShown(not bare and Plates.Settings().level)
    if bare then
        f.ink:Hide()
        f.cast:Hide()
        f.line:Hide()
        f.name:Show()
    else
        -- a plate reused from a bare name: Layout does not run again for it
        f.ink:SetShown(Plates.Settings().ink)
        f.name:SetShown(Plates.Settings().name)
        f.line:SetShown(Plates.Settings().execute > 0)
    end
    -- the edge belongs to the text layer, which a bare name keeps; marked so a new look leaves it off
    f.edges.off = bare
    for _, edge in ipairs(f.edges) do edge:SetShown(not bare and Frames.Look().border > 0) end
    -- a bare name never asks for combo points again: a plate that had them must lose them here
    if bare then
        for _, pip in ipairs(f.combo) do pip:Hide() end
    end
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
            local c = not UI.Secret(class) and class and RAID_CLASS_COLORS[class]
            if c then f.name:SetTextColor(c.r, c.g, c.b) end
        end
        f.quest:SetText("")
        f.questBack:Hide()
        f.threat:Hide()
        f.marker:SetPoint("RIGHT", f, "LEFT", -18, 0)
        f.threatState = nil
        f.mobTarget:Hide()
    else
        f.name:SetTextColor(0.98, 0.92, 0.75)
        updateQuest(f)
        updateColour(f)
        updateHealth(f)
        updateAbsorb(f)
        updateAuras(f)
        updateCast(f)
        updateMobTarget(f)
    end
    updateMarker(f)
    updateTarget(f, false, targetPlates())
    if not f.nameOnly then updateCombo(f) end
end

-- Health, auras and threat change many times in one frame of a big pull: each is redrawn once, at the frame's end
local stale = { health = {}, absorb = {}, colour = {}, auras = {} }
local redraw = { health = updateHealth, absorb = updateAbsorb, colour = updateColour, auras = updateAuras }
local flusher = CreateFrame("Frame")
flusher:Hide()
flusher:SetScript("OnUpdate", function(self)
    self:Hide()
    for kind, plates in pairs(stale) do
        for f in pairs(plates) do
            plates[f] = nil
            if f.unit and not f.nameOnly then redraw[kind](f) end
        end
    end
end)

local function later(kind, f)
    stale[kind][f] = true
    flusher:Show()
end

-- what a unit's plate is to be: "name" or "bar" of ours, or nil where the game's own stays
local function plateKind(unit)
    local canAttack = UnitCanAttack("player", unit)
    local friend = known(UnitIsFriend("player", unit)) and not UI.Secret(canAttack) and not canAttack
    local bare = UnitNameplateShowsWidgetsOnly and known(UnitNameplateShowsWidgetsOnly(unit))
    if bare or (UnitIsUnit and known(UnitIsUnit(unit, "player"))) then return nil end
    local friends = friend and Plates.Settings().friends
    if friends == "game" then return nil end
    return friends == "name" and "name" or "bar"
end

local function onUnitEvent(f, event, _, _, _, by)
    if not f.unit then return end
    if f.nameOnly then
        if event == "UNIT_FACTION" then return Plates.Added(f.unit) end
        return updateName(f)
    end
    if event == "UNIT_HEALTH" then return later("health", f) end
    if event == "UNIT_MAXHEALTH" then
        later("health", f)
        return later("absorb", f)
    end
    if event == "UNIT_ABSORB_AMOUNT_CHANGED" then return later("absorb", f) end
    if event == "UNIT_AURA" then return later("auras", f) end
    if event == "UNIT_SPELLCAST_INTERRUPTED"
        or (event == "UNIT_SPELLCAST_CHANNEL_STOP" and type(by) ~= "nil") then
        return interrupted(f, by)
    end
    if event:find("SPELLCAST", 1, true) then
        -- the stop or fail that follows an interrupt must not take the red bar away
        if f.cast.held and (event:find("STOP", 1, true) or event == "UNIT_SPELLCAST_FAILED") then return end
        return updateCast(f)
    end
    if event == "UNIT_NAME_UPDATE" or event == "UNIT_LEVEL" or event == "UNIT_CLASSIFICATION_CHANGED" then
        return updateName(f)
    end
    if event == "UNIT_TARGET" then updateMobTarget(f) end
    -- turned friendly: not only another colour, a bare name. A plate that would go to the game stays ours: the
    -- game's frame was told to stop listening and only starts again with its next unit.
    if event == "UNIT_FACTION" and plateKind(f.unit) == "name" then return Plates.Added(f.unit) end
    later("colour", f)
end

-- plates made ahead of a pull, one a frame, so a pack that walks into sight does not build them all at once
local SPARE = 16
local spare = {}

local function build(parent)
    local f = Plates.Create(parent)
    f:SetScript("OnEvent", onUnitEvent)
    f.cast:SetScript("OnUpdate", tickCast)
    return f
end

local function prepare()
    if #spare >= SPARE then return end
    local f = build(UIParent)
    f:Hide()
    spare[#spare + 1] = f
    C_Timer.After(0, prepare)
end

local function create(base)
    local f = table.remove(spare)
    if f then f:SetParent(base) else f = build(base) end
    f.base = base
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
    local kind = plateKind(unit)
    if not kind then return end
    local f = ours[base] or create(base)
    f.unit, f.nameOnly = unit, kind == "name"
    live[unit] = f
    for _, event in ipairs(f.nameOnly and NAME_ONLY_EVENTS or UNIT_EVENTS) do
        pcall(f.RegisterUnitEvent, f, event, unit)
    end
    local game = base.UnitFrame
    hideGame(game, true)
    quiet(game)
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
    roleNow = nil
    layoutVersion = layoutVersion + 1
    local units = {}
    for _, base in ipairs(C_NamePlate.GetNamePlates()) do
        local unit = base.namePlateUnitToken or (base.GetUnit and base:GetUnit())
        if unit then units[#units + 1] = unit end
    end
    for _, unit in ipairs(units) do Plates.Added(unit) end
end

local function staleAll(kind)
    for _, f in pairs(live) do
        if not f.nameOnly then later(kind, f) end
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
    for _, f in pairs(live) do
        if not f.nameOnly then
            local had = f.hasQuest
            updateQuest(f)
            if had ~= f.hasQuest then later("colour", f) end
        end
    end
end

local function onEvent(_, event, unit)
    if event == "NAME_PLATE_UNIT_ADDED" then
        Plates.Added(unit)
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        Plates.Removed(unit)
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
        updateHover()
    elseif event == "PLAYER_TARGET_CHANGED" or event == "PLAYER_FOCUS_CHANGED" then
        local target, focus = targetPlates()
        for _, f in pairs(live) do updateTarget(f, event == "PLAYER_TARGET_CHANGED", target, focus) end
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
    elseif event == "UNIT_AURA" then
        -- the player's own auras: a tank's stance or blessing put on or taken off
        local was = roleNow
        roleNow = findRole()
        if was ~= roleNow then staleAll("colour") end
    else
        -- a fight starting or ending, a new group, a new form: threat colours may change
        roleNow = nil
        findTanks()
        staleAll("colour")
    end
end

function Plates.Build()
    if Plates.built then return end
    Plates.built = true
    local events = CreateFrame("Frame")
    for _, event in ipairs({ "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "PLAYER_TARGET_CHANGED",
        "RAID_TARGET_UPDATE", "QUEST_LOG_UPDATE", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
        "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED", "UPDATE_SHAPESHIFT_FORM", "PLAYER_FOCUS_CHANGED",
        "UPDATE_MOUSEOVER_UNIT" }) do
        pcall(events.RegisterEvent, events, event)
    end
    events:RegisterUnitEvent("UNIT_AURA", "player")
    local _, class = UnitClass("player")
    if class == "ROGUE" or class == "DRUID" then
        events:RegisterUnitEvent("UNIT_POWER_UPDATE", "player")
    end
    events:SetScript("OnEvent", onEvent)
    -- the game sets its plate up for each unit and registers its events again
    if NamePlateDriverFrame and NamePlateDriverFrame.OnNamePlateAdded then
        hooksecurefunc(NamePlateDriverFrame, "OnNamePlateAdded", function(_, unit)
            local f = live[unit]
            if not f then return end
            hideGame(f.base.UnitFrame, true)
            quiet(f.base.UnitFrame)
        end)
    end
    findTanks()
    Plates.Apply()
    C_Timer.After(0, prepare)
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
        self.quest:SetText(set.quest and "3/8" or "")
        self.questBack:SetShown(set.quest)
        local pulled = set.threat and set.role ~= "tank"
        self.threat:SetShown(pulled and set.threatText)
        self.threat:SetText(THREAT_WORDS.aggro[1])
        self.threat:SetTextColor(THREAT_WORDS.aggro[2], THREAT_WORDS.aggro[3], THREAT_WORDS.aggro[4])
        self.marker:SetPoint("RIGHT", pulled and set.threatText and self.threat or self, "LEFT", pulled and set.threatText and -4 or -18, 0)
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
        self.list:Sample({ cc = { { 132298, 4 } }, mine = { { 136207, 12 }, { 135813, 8 }, { 132155, 15 } },
            buffs = { { 136075, 30, true } } }, set)
    end
    return f
end

UI.Module("plates", Plates.Build)
