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
    mobTarget = false, execute = 0, questColour = true, threatText = true, highlight = true, fade = 0.65, class = true,
    aggroColour = { 1, 0.02, 0.02 }, friends = "name", focus = true, mouseover = true, absorb = true, cc = true, dispel = true, interrupter = true,
    combatShow = true,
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
local QUEST_TAB = 32
local GLOW = "Interface\\AddOns\\MonraUI\\media\\glow.tga"
-- what a threat status means depends on the job: a tank wants the mob, everybody else does not
local THREAT = {
    tank = { [0] = { 1.00, 0.35, 0.05 }, [1] = { 1.00, 0.35, 0.05 }, [2] = { 0.95, 0.80, 0.20 }, [3] = { 0.20, 0.55, 0.95 } },
    damage = { [1] = { 1.00, 0.50, 0.05 }, [2] = { 0.00, 0.78, 0.86 }, [3] = { 0.00, 0.78, 0.86 } },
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
    return UI.Aggro.IsTank("player") and "tank" or "damage"
end

-- always read from the character, never picked by hand: a stance change changes what the colours should say
function Plates.Role()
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
local function threatOf(unit)
    if not (UnitThreatSituation and threatMatters()) then return nil end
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
    f.prediction = Frames.Prediction(f.health)
    local top = CreateFrame("Frame", nil, f)
    top:SetAllPoints()
    top:SetFrameLevel(f.health:GetFrameLevel() + 2)
    f.top = top
    f.edges = Frames.border(top)
    -- an enemy on the player: a light round the plate, under the bar
    local aggro = CreateFrame("Frame", nil, f)
    aggro:SetFrameLevel(f.ink:GetFrameLevel())
    aggro:SetPoint("TOPLEFT", -2, 2)
    aggro:SetPoint("BOTTOMRIGHT", 2, -2)
    local light = aggro:CreateTexture(nil, "BORDER")
    light:SetTexture(GLOW)
    light:SetBlendMode("ADD")
    light:SetPoint("TOPLEFT", -28, 16)
    light:SetPoint("BOTTOMRIGHT", 28, -16)
    aggro.light, aggro.edges = light, UI.Border(aggro)
    for i, edge in ipairs(aggro.edges) do
        if i <= 2 then edge:SetHeight(2) else edge:SetWidth(2) end
    end
    aggro:Hide()
    f.aggro = aggro
    -- the target's gold rim
    f.glow = CreateFrame("Frame", nil, f)
    f.glow:SetPoint("TOPLEFT", -2, 2)
    f.glow:SetPoint("BOTTOMRIGHT", 2, -2)
    for _, edge in ipairs(UI.Border(f.glow)) do edge:SetColorTexture(1, 0.86, 0.45, 1) end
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
    f.percent = Frames.font(top, 11, "RIGHT")
    f.percent:SetPoint("RIGHT", -3, 0)
    -- the quest count has its own tab on the right end of the bar, so it never covers the health
    local tab = CreateFrame("Frame", nil, top)
    tab:SetPoint("TOPLEFT", f, "TOPRIGHT", 1, 0)
    tab:SetPoint("BOTTOMLEFT", f, "BOTTOMRIGHT", 1, 0)
    tab:SetWidth(QUEST_TAB)
    local back = tab:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0.08, 0.06, 0.04, 0.95)
    Frames.border(tab)
    tab:Hide()
    f.questTab = tab
    f.quest = Frames.font(tab, 10, "CENTER")
    f.quest:SetPoint("CENTER")
    f.quest:SetTextColor(1, 0.85, 0.25)
    -- threat in words, left of the bar
    f.threat = Frames.font(top, 11, "RIGHT")
    f.threat:SetPoint("RIGHT", f, "LEFT", -6, 0)
    f.mobTarget = Frames.font(top, 10, "RIGHT")
    f.mobTarget:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", 0, 2)
    f.mobTarget:SetTextColor(0.75, 0.8, 0.9)

    f.marker = top:CreateTexture(nil, "OVERLAY")
    f.marker:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
    f.marker:SetSize(22, 22)
    f.marker:SetPoint("RIGHT", f, "LEFT", -6, 0)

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

    f.list = Auras.List(f, preview and DEFAULTS.aura or Plates.Settings().aura, DEFAULTS.width)
    f.list.personal = true
    -- where the crowd control starts: past the plate's right end
    f.beside = CreateFrame("Frame", nil, f)
    f.beside:SetSize(1, 1)
    f.beside:SetPoint("LEFT", f, "RIGHT", 6, 0)
    f.list.beside = f.beside
    if not preview then
        Auras.Prepare(f.list)
        UI.Dots.Attach(f)
    end
    f.glow:Hide()
    f.marker:Hide()
    return f
end

local layoutVersion = 0

local function tintAggro(f, c)
    local light = f.aggro.light
    local strength = light:GetAlpha()
    light:SetVertexColor(c[1], c[2], c[3], 1)
    light:SetAlpha(strength) -- its strength stays, whether or not the game keeps the two alphas in one
    for _, edge in ipairs(f.aggro.edges) do edge:SetColorTexture(c[1] * 0.85, c[2] * 0.85, c[3] * 0.85, 1) end
end

-- the tab is part of the plate: the ink and the rims reach round it
local function showQuest(f, shown)
    f.questTab:SetShown(shown)
    local edge = shown and f.questTab or f
    for _, part in ipairs({ f.glow, f.focusRim, f.aggro }) do part:SetPoint("BOTTOMRIGHT", edge, "BOTTOMRIGHT", 2, -2) end
    f.ink:SetPoint("BOTTOMRIGHT", edge, "BOTTOMRIGHT")
    f.beside:ClearAllPoints()
    f.beside:SetPoint("LEFT", f, "RIGHT", 6 + (shown and QUEST_TAB + 1 or 0), 0)
end

-- A bare name has no bar behind it: bigger letters, an outline and a crisp shadow keep it readable over any ground.
local function styleName(f, set)
    local look = Frames.Look and Frames.Look() or nil
    local add = look and look.font or 0
    if f.nameOnly then
        local font = (UI.ReadableFont and UI.ReadableFont()) or STANDARD_TEXT_FONT
        f.name:SetFont(font, 15 + add, "OUTLINE")
        f.name:SetShadowColor(0, 0, 0, 1)
        f.name:SetShadowOffset(1, -1)
        f.name:SetWidth(set.width + 160)
    else
        f.name:SetFont(STANDARD_TEXT_FONT, 11 + add, "")
        f.name:SetShadowColor(0, 0, 0, 1)
        f.name:SetShadowOffset(1, -1)
        f.name:SetWidth(set.width + 60)
    end
end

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
    f.name:SetShown(f.nameOnly or set.name or set.level)
    styleName(f, set)
    f.percent:SetShown(set.text ~= "none")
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
    local above = (set.name or set.level) and 18 or 6
    Auras.Resize(f.list, set.aura, set.width)
    f.list:ClearAllPoints()
    f.list:SetPoint("BOTTOM", f, "TOP", 0, above)
    f.absorb:SetShown(set.absorb)
    f.prediction.clip:SetShown(set.absorb)
    tintAggro(f, set.aggroColour)
end

---------------------------------------------------------------------------
-- What a live plate shows
---------------------------------------------------------------------------
-- How strong the light round a plate is: how much the enemy is the player's. Full, with the rim, is full aggro;
-- it grows as a damage dealer or healer closes on pulling. A tank is the other way round: what they hold is only
-- faintly lit, so the enemies getting away stand out.
local HELD, LOSING = 0.3, 0.8

local function threatLight(state, scaled)
    if state == "aggro" or state == "lost" then return 1 end
    if state == "held" then return HELD end
    if state == "losing" then return LOSING end
    if state == "over" then return 0.75 end
    if state == "safe" and scaled and scaled > 50 then return 0.15 + math.min(scaled - 50, 50) / 100 end
    return 0
end

local function showLight(f, strength)
    f.aggro:SetShown(strength > 0)
    f.aggro.light:SetAlpha(strength)
    for _, edge in ipairs(f.aggro.edges) do edge:SetShown(strength >= 1) end
end

local function sayThreat(f, state, set)
    local scaled
    if (state == "safe" or state == "over" or state == "hidden") and UnitDetailedThreatSituation then
        scaled = select(3, UnitDetailedThreatSituation("player", f.unit))
    end
    local secret = UI.Secret(scaled)
    showLight(f, threatLight(state, not secret and scaled or nil))
    local shown = false
    if set.threatText and state == "lost" then
        -- a tank who lost an enemy reads whom it turned on, to take it off them
        local victim = f.unit .. "target"
        local there = UnitExists(victim)
        if not UI.Secret(there) and there then
            f.threat:SetText(UnitName(victim))
            f.threat:SetTextColor(1, 0.40, 0.10)
            shown = true
        end
    elseif set.threatText and secret then
        -- a percent the game hides cannot set a strength: it is written instead
        f.threat:SetFormattedText("%.0f%%", scaled)
        f.threat:SetTextColor(0.80, 0.82, 0.86)
        shown = true
    end
    f.threat:SetShown(shown)
    -- the raid marker stands further out while there are words
    if shown then
        f.marker:SetPoint("RIGHT", f.threat, "LEFT", -4, 0)
    else
        f.marker:SetPoint("RIGHT", f, "LEFT", -6, 0)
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
    local state, threat = threatOf(f.unit)
    f.threatState = state
    Frames.Brush(f.health, f.unit)
    paint(f, healthColour(f.unit, set, f.hasQuest, threat))
    sayThreat(f, state, set)
end

local function updateAbsorb(f)
    Frames.Predict(f.prediction, f.health, f.unit, UnitHealthMax(f.unit))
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

-- the line over the bar: the level in its difficulty colour, then the name, which may be secret
local function writeTitle(f, set, name, level, r, g, b)
    if type(name) == "nil" or not set.name then name = "" end
    if not (level and set.level) then return f.name:SetText(name) end
    f.name:SetFormattedText("|cff%02x%02x%02x%s|r  %s", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5),
        math.floor(b * 255 + 0.5), level, name)
end

-- WoW Forever players have a first name and a surname returned separately by UnitName.
-- Secret values are handed straight to the FontString without touching them in Lua.
local function setBareName(f, unit)
    local first, surname = UnitName(unit)
    if not known(UnitIsPlayer(unit)) or UI.Secret(first) or type(first) ~= "string" then
        return f.name:SetText(first)
    end
    if not UI.Secret(surname) and type(surname) == "string" and surname ~= "" and not first:find(" ", 1, true) then
        return f.name:SetText(first .. " " .. surname)
    end
    return f.name:SetText(first)
end

local function updateName(f)
    local unit = f.unit
    -- a bare name shows only the name (first and surname for WoW Forever players)
    if f.nameOnly then return setBareName(f, unit) end
    local set = Plates.Settings()
    local level = known(UnitLevel(unit))
    if not level then return writeTitle(f, set, UnitName(unit)) end
    local kind = known(UnitClassification(unit))
    local r, g, b = UI.LevelColor(unit, level)
    if not r then r, g, b = 1, 0.82, 0 end
    writeTitle(f, set, UnitName(unit), (level < 0 and "??" or level) .. (CLASSIFICATION[kind] or ""), r, g, b)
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
    showQuest(f, f.hasQuest and set.quest)
end

-- a mailbox and other things to click: they have no health and no level, so the game's plate stays
local function isObject(unit)
    return UnitIsGameObject and known(UnitIsGameObject(unit)) and true or false
end

-- whether our plate writes a quest count for this unit, so another addon need not mark it too
function Plates.CountsFor(unit)
    local set = Plates.Settings()
    if not (Plates.built and set.quest) or isObject(unit) or known(UnitIsPlayer(unit)) then return false end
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
    "UNIT_FACTION", "UNIT_FLAGS", "UNIT_THREAT_SITUATION_UPDATE", "UNIT_THREAT_LIST_UPDATE", "UNIT_TARGET",
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP",
    "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE", "UNIT_ABSORB_AMOUNT_CHANGED",
    "UNIT_HEAL_PREDICTION", "UNIT_HEAL_ABSORB_AMOUNT_CHANGED" }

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
    if bare then
        f.ink:Hide()
        f.cast:Hide()
        f.line:Hide()
        f.name:Show()
    else
        -- a plate reused from a bare name: Layout does not run again for it
        f.ink:SetShown(Plates.Settings().ink)
        f.name:SetShown(Plates.Settings().name or Plates.Settings().level)
        f.line:SetShown(Plates.Settings().execute > 0)
    end
    styleName(f, Plates.Settings())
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
        f.name:SetTextColor(0.45, 1.0, 0.50)
        if set.class and known(UnitIsPlayer(f.unit)) then
            local _, class = UnitClass(f.unit)
            local c = not UI.Secret(class) and class and RAID_CLASS_COLORS[class]
            if c then f.name:SetTextColor(c.r, c.g, c.b) end
        end
        f.quest:SetText("")
        f.threat:Hide()
        f.aggro:Hide()
        showQuest(f, false)
        f.marker:SetPoint("RIGHT", f, "LEFT", -6, 0)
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

-- Health and threat change many times in one frame of a big pull: each is redrawn once, at the frame's end
local stale = { health = {}, absorb = {}, colour = {} }
local redraw = { health = updateHealth, absorb = updateAbsorb, colour = updateColour }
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
    if bare or isObject(unit) or (UnitIsUnit and known(UnitIsUnit(unit, "player"))) then return nil end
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
    if event == "UNIT_ABSORB_AMOUNT_CHANGED" or event == "UNIT_HEAL_PREDICTION"
        or event == "UNIT_HEAL_ABSORB_AMOUNT_CHANGED" then
        return later("absorb", f)
    end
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
    if event == "UNIT_FACTION" then
        if plateKind(f.unit) == "name" then return Plates.Added(f.unit) end
        updateAuras(f)
    end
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
    f.list:Refresh(nil)
    f:UnregisterAllEvents()
    f:Hide()
    f.hover:Hide()
    hideGame(f.base.UnitFrame, false)
    if Plates.GiveBack then Plates.GiveBack(f.base.UnitFrame) end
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
    -- what quests, events and the gamepad interact icon hang on a plate stays in sight
    local widgets = game and game.WidgetContainer
    if widgets and widgets.SetIgnoreParentAlpha then widgets:SetIgnoreParentAlpha(true) end
    local soft = game and game.SoftTargetFrame
    if soft and soft.SetIgnoreParentAlpha then soft:SetIgnoreParentAlpha(true) end
    f:Show()
    updateAll(f)
    if Plates.Watch then Plates.Watch(unit) end
end

-- our frame on a unit's plate, while it has one
function Plates.Of(unit)
    return live[unit]
end

-- only the light's colour: the game's colour picker reports every move of the mouse
function Plates.TintAggro()
    local c = Plates.Settings().aggroColour
    -- the spare ones too: a plate taken up again is not laid out anew for a colour
    for _, f in pairs(ours) do
        if f.aggro then tintAggro(f, c) end
    end
end

-- the choices on every plate on screen
function Plates.Apply()
    if not Plates.built then return end
    roleNow = nil
    layoutVersion = layoutVersion + 1
    if Plates.SyncFriendly then Plates.SyncFriendly(true) end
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

---------------------------------------------------------------------------
-- Friendly nameplates in dungeons and raids (like EllesmereUI): addons cannot replace
-- forbidden instance frames, so Name only drives the game's own CVars and shared font objects.
---------------------------------------------------------------------------
local NP_FONTS = { "SystemFont_NamePlate", "SystemFont_NamePlate_Outlined" }
local NP_ALPHABETS = { "roman", "russian", "korean", "simplifiedchinese", "traditionalchinese" }
local fontSnap, fontApplied, fontFaceNow, fontSizeNow
local friendlyPending, fontReapplyPending = false, false

local function inInstance()
    if not IsInInstance then return false end
    local ok, inside = pcall(IsInInstance)
    return ok and not UI.Secret(inside) and inside and true or false
end

local function setOwnedCVar(cvar, value, saved)
    if not (GetCVar and SetCVar) then return end
    if value == nil then
        local prev = saved[cvar]
        if prev ~= nil then
            saved[cvar] = nil
            pcall(SetCVar, cvar, prev)
        end
        return
    end
    local ok, cur = pcall(GetCVar, cvar)
    if not ok or UI.Secret(cur) or cur == nil then return end
    cur = tostring(cur)
    if saved[cvar] == nil then saved[cvar] = cur end
    if cur ~= value then pcall(SetCVar, cvar, value) end
end

local function snapshotFont(obj)
    if type(obj) ~= "table" or not obj.GetFont then return nil end
    local snap = {}
    local ok, face, size, flags = pcall(obj.GetFont, obj)
    if ok and type(face) == "string" and type(size) == "number" and size > 0 then
        snap.own = { face = face, size = size, flags = type(flags) == "string" and flags or "" }
    end
    if obj.GetFontObjectForAlphabet then
        snap.members = {}
        for _, alpha in ipairs(NP_ALPHABETS) do
            local mok, member = pcall(obj.GetFontObjectForAlphabet, obj, alpha)
            if mok and type(member) == "table" and member.GetFont then
                local fok, mface, msize, mflags = pcall(member.GetFont, member)
                if fok and type(mface) == "string" and type(msize) == "number" and msize > 0 then
                    snap.members[alpha] = { face = mface, size = msize, flags = type(mflags) == "string" and mflags or "" }
                end
            end
        end
    end
    return snap
end

local function restoreFont(obj, snap)
    if type(obj) ~= "table" or not snap then return end
    if snap.own and obj.SetFont then
        pcall(obj.SetFont, obj, snap.own.face, snap.own.size, snap.own.flags)
    end
    if snap.members and obj.GetFontObjectForAlphabet then
        for alpha, s in pairs(snap.members) do
            local mok, member = pcall(obj.GetFontObjectForAlphabet, obj, alpha)
            if mok and type(member) == "table" and member.SetFont then
                pcall(member.SetFont, member, s.face, s.size, s.flags)
            end
        end
    end
end

local function withOutline(flags)
    flags = type(flags) == "string" and flags or ""
    if flags:find("OUTLINE", 1, true) then return flags end
    return flags == "" and "OUTLINE" or (flags .. ", OUTLINE")
end

local function applyFontMember(member, face, size, origFlags)
    if type(member) ~= "table" or not member.SetFont then return end
    local ok, curFace, curSize, curFlags = false, nil, nil, nil
    if member.GetFont then ok, curFace, curSize, curFlags = pcall(member.GetFont, member) end
    local flags = withOutline(origFlags or (ok and curFlags) or "")
    local setOk = pcall(member.SetFont, member, face, size, flags)
    if not setOk and ok and type(curFace) == "string" and curSize then
        pcall(member.SetFont, member, curFace, size, flags)
    end
end

local function restoreFriendlyFonts()
    if not fontApplied or not fontSnap then return end
    fontApplied, fontFaceNow, fontSizeNow = false, nil, nil
    for _, name in ipairs(NP_FONTS) do
        restoreFont(_G[name], fontSnap[name])
    end
end

local function applyFriendlyFonts(force)
    local look = Frames.Look and Frames.Look() or nil
    local face = (UI.ReadableFont and UI.ReadableFont()) or STANDARD_TEXT_FONT
    if type(face) ~= "string" then return end
    local size = 15 + (look and look.font or 0)
    if not force and fontApplied and fontFaceNow == face and fontSizeNow == size then return end
    if not fontSnap then
        fontSnap = {}
        for _, name in ipairs(NP_FONTS) do
            fontSnap[name] = snapshotFont(_G[name])
        end
    end
    -- restore first when re-applying: the game ignores SetFont with the same face/size
    if fontApplied then restoreFriendlyFonts() end
    for _, name in ipairs(NP_FONTS) do
        local obj, snap = _G[name], fontSnap[name]
        if type(obj) == "table" and snap then
            applyFontMember(obj, face, size, snap.own and snap.own.flags)
            if snap.members and obj.GetFontObjectForAlphabet then
                for alpha, s in pairs(snap.members) do
                    local mok, member = pcall(obj.GetFontObjectForAlphabet, obj, alpha)
                    if mok and type(member) == "table" then
                        applyFontMember(member, face, size, s.flags)
                    end
                end
            end
        end
    end
    fontApplied, fontFaceNow, fontSizeNow = true, face, size
end

function Plates.SyncFriendly(forceFont)
    local set = Plates.Settings()
    local mode = set.friends
    if mode == "name" then
        applyFriendlyFonts(forceFont)
    else
        restoreFriendlyFonts()
    end
    if InCombatLockdown and InCombatLockdown() then
        friendlyPending = true
        return
    end
    friendlyPending = false
    local db = UI.DB()
    local saved = db.platesFriendlyWas
    if not saved then
        saved = {}
        db.platesFriendlyWas = saved
    end
    local inside = inInstance()
    if mode == "name" then
        setOwnedCVar("nameplateShowOnlyNameForFriendlyPlayerUnits", "1", saved)
        setOwnedCVar("nameplateUseClassColorForFriendlyPlayerUnitNames", set.class and "1" or "0", saved)
        setOwnedCVar("nameplateShowFriendlyNPCs", inside and "0" or nil, saved)
        setOwnedCVar("nameplateShowFriendlyNpcs", inside and "0" or nil, saved)
    elseif mode == "bar" then
        setOwnedCVar("nameplateShowOnlyNameForFriendlyPlayerUnits", "0", saved)
        setOwnedCVar("nameplateUseClassColorForFriendlyPlayerUnitNames", set.class and "1" or "0", saved)
        setOwnedCVar("nameplateShowFriendlyNPCs", inside and "0" or nil, saved)
        setOwnedCVar("nameplateShowFriendlyNpcs", inside and "0" or nil, saved)
    else
        setOwnedCVar("nameplateShowOnlyNameForFriendlyPlayerUnits", nil, saved)
        setOwnedCVar("nameplateUseClassColorForFriendlyPlayerUnitNames", nil, saved)
        setOwnedCVar("nameplateShowFriendlyNPCs", nil, saved)
        setOwnedCVar("nameplateShowFriendlyNpcs", nil, saved)
    end
    if next(saved) == nil then db.platesFriendlyWas = nil end
end

local function scheduleFontReapply()
    if fontReapplyPending or Plates.Settings().friends ~= "name" then return end
    fontReapplyPending = true
    C_Timer.After(0, function()
        fontReapplyPending = false
        if Plates.Settings().friends == "name" then applyFriendlyFonts(true) end
    end)
end

-- Enemy plates switched off (V) come on for a fight and go off again after it. The game still takes the change
-- when a fight is only starting; what we switched on is remembered, so a reload in between gives it back too.
local ENEMIES = "nameplateShowEnemies"
-- With "always show" off the game keeps them to itself too, so that is switched with them.
local SHOWN = { { ENEMIES, "platesWereOff" }, { "nameplateShowAll", "platesWereAuto" } }

function Plates.ShowForFight(fighting)
    local db = UI.DB()
    for _, pair in ipairs(SHOWN) do
        local cvar, was = pair[1], pair[2]
        if fighting then
            if Plates.Settings().combatShow and GetCVar(cvar) == "0" then
                db[was] = true
                SetCVar(cvar, "1")
            end
        elseif db[was] and not InCombatLockdown() then
            db[was] = nil
            SetCVar(cvar, "0")
        end
    end
end

-- There is no V on a pad: the first time the Gamepad UI is used, enemy plates are switched on for good. Once only, a
-- player who switches them off afterwards keeps them off.
function Plates.PadDefault()
    local db = UI.DB()
    if db.padPlatesOn or InCombatLockdown() then return end
    if not (C_InputInterfaceStyle and Enum and Enum.InputDeviceInterfaceType
        and C_InputInterfaceStyle.GetCurrentStyle() == Enum.InputDeviceInterfaceType.Gamepad) then return end
    db.padPlatesOn = true
    for _, pair in ipairs(SHOWN) do
        db[pair[2]] = nil
        SetCVar(pair[1], "1")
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
    elseif event == "UNIT_LEVEL" then
        -- the player's own level: every other level is ranked against it
        for _, f in pairs(live) do updateName(f) end
    elseif event == "UNIT_AURA" then
        -- the player's own auras: a tank's stance or blessing put on or taken off
        local was = roleNow
        roleNow = findRole()
        if was ~= roleNow then staleAll("colour") end
    elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        Plates.SyncFriendly(true)
        roleNow = nil
        findTanks()
        staleAll("colour")
    else
        if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
            Plates.ShowForFight(event == "PLAYER_REGEN_DISABLED")
            if event == "PLAYER_REGEN_ENABLED" and friendlyPending then Plates.SyncFriendly() end
        end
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
        "UPDATE_MOUSEOVER_UNIT", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" }) do
        pcall(events.RegisterEvent, events, event)
    end
    events:RegisterUnitEvent("UNIT_AURA", "player")
    events:RegisterUnitEvent("UNIT_LEVEL", "player")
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
    -- the game resets its shared nameplate fonts whenever options update; re-apply ours for Name only
    if NamePlateDriverFrame and NamePlateDriverFrame.UpdateNamePlateOptions then
        hooksecurefunc(NamePlateDriverFrame, "UpdateNamePlateOptions", scheduleFontReapply)
    end
    findTanks()
    Plates.Apply()
    Plates.ShowForFight(false)
    Plates.PadDefault()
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
        local threat = Plates.Role() == "tank" and THREAT.tank[3] or THREAT.damage[2]
        paint(self, threat)
        self.health:SetMinMaxValues(0, 100)
        self.health:SetValue(64)
        self.absorb:SetMinMaxValues(0, 100)
        self.absorb:SetValue(14)
        writeTitle(self, set, "Defias Pillager", "18+", 1, 0.82, 0)
        self.name:SetTextColor(0.98, 0.92, 0.75)
        self.percent:SetText(set.text == "value" and "812" or set.text == "both" and "812 | 64%" or "64%")
        self.quest:SetText(set.quest and "3/8" or "")
        self.aggro:Show()
        showQuest(self, set.quest)
        self.threat:Hide()
        self.marker:SetPoint("RIGHT", self, "LEFT", -6, 0)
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
