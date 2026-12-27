-- The unit button shared by the unit frames and the raid frames modules: health, power, name, marks, portrait and
-- the look of all of them. Health, power and names may be secret in a fight: they only ever go straight into widgets.
local F = MonraUI
local UI = F.UI
local Frames = {}
UI.Frames = Frames

local UNIT_EVENTS = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER",
    "UNIT_NAME_UPDATE", "UNIT_CONNECTION", "UNIT_FACTION", "UNIT_LEVEL", "UNIT_ABSORB_AMOUNT_CHANGED",
    "UNIT_HEAL_PREDICTION", "UNIT_HEAL_ABSORB_AMOUNT_CHANGED" }

local frames = {}
Frames.frames = frames

---------------------------------------------------------------------------
-- The look of every frame: bar texture, dark mode, border and font size (/mui, "Look")
---------------------------------------------------------------------------
local MEDIA = "Interface\\AddOns\\MonraUI\\media\\"
local TEXTURES = { painted = MEDIA .. "bar.tga", flat = "Interface\\Buttons\\WHITE8X8", blizzard = "Interface\\TargetingFrame\\UI-StatusBar",
    raid = "Interface\\RaidFrame\\Raid-Bar-Hp-Fill" }
local bars = setmetatable({}, { __mode = "k" }) -- StatusBar -> true
local borders = setmetatable({}, { __mode = "k" }) -- parent frame -> { edges... }
local fonts = setmetatable({}, { __mode = "k" }) -- FontString -> base size

local LOOK = { texture = "painted", class = false, dark = false, border = 1, font = 0 }
local looked -- the table the defaults are already in

function Frames.Look()
    local db = UI.DB()
    db.look = db.look or {}
    -- once: the painted look takes over, with portraits, also where the flat one was stored
    if not db.look.painted then
        db.look.painted, db.look.texture, db.portraits = true, "painted", true
        for unit, set in pairs(db.frames or {}) do
            local small = unit == "pet" or unit == "targettarget"
            set.portrait = not small and unit ~= "focus"
            if small and set.h and set.h < 32 then set.h = 32 end
        end
    end
    if looked ~= db.look then
        looked = db.look
        for key, value in pairs(LOOK) do
            if db.look[key] == nil then db.look[key] = value end
        end
    end
    return db.look
end

local function paintBar(bar)
    local r, g, b, a = bar:GetStatusBarColor()
    local look = Frames.Look().texture
    bar:SetStatusBarTexture(look == "painted" and bar.brush or TEXTURES[look] or TEXTURES.flat)
    if r then bar:SetStatusBarColor(r, g, b, a) end
end

-- edges.off: their owner hides them for now (a name without a bar), whatever the look says
local function paintBorder(edges)
    local size = Frames.Look().border
    for i, edge in ipairs(edges) do
        edge:SetShown(size > 0 and not edges.off)
        if i <= 2 then edge:SetHeight(math.max(size, 1)) else edge:SetWidth(math.max(size, 1)) end
    end
end

local function paintFont(text, size)
    -- a drop shadow, not an outline: an outline closes up the letters at these sizes on a scaled frame
    text:SetFont(STANDARD_TEXT_FONT, size + Frames.Look().font, "")
    text:SetShadowColor(0, 0, 0, 1)
    text:SetShadowOffset(1, -1)
end

local function bar(parent)
    local b = UI.StatusBar(parent)
    bars[b] = true
    paintBar(b)
    return b
end

local function border(f)
    local edges = UI.Border(f)
    -- keep edges anchored to f's lifetime so borders aren't collected early
    local list = borders[f]
    if not list then
        list = {}
        borders[f] = list
    end
    list[#list + 1] = edges
    paintBorder(edges)
    return edges
end

local function font(parent, size, justify)
    local text = UI.Font(parent, size, justify)
    fonts[text] = size
    paintFont(text, size)
    return text
end

-- Only textures and fonts of ours: this may change at any time.
function Frames.ApplyLook()
    for b in pairs(bars) do paintBar(b) end
    for _, list in pairs(borders) do
        for _, edges in ipairs(list) do paintBorder(edges) end
    end
    for text, size in pairs(fonts) do paintFont(text, size) end
    for _, f in ipairs(Frames.frames) do Frames.Update(f) end
end

function Frames.ResetLook()
    -- preserve painted flag so resetting look doesn't re-run migration and clobber portraits/sizes
    UI.DB().look = { painted = true }
    Frames.ApplyLook()
end

-- With the painted look, whose bar it is shows in the brush too: our side long level strokes, an enemy hard slashes,
-- a pet short flicks.
local function brushFor(unit)
    if unit == "pet" then return MEDIA .. "bar-pet.tga" end
    local hostile = unit and unit ~= "player" and UnitCanAttack and UnitCanAttack("player", unit)
    if not UI.Secret(hostile) and hostile then return MEDIA .. "bar-enemy.tga" end
end

-- the brush of whoever the bar belongs to, repainted only when that changes
function Frames.Brush(health, unit)
    local brush = brushFor(unit)
    if health.brush ~= brush then
        health.brush = brush
        paintBar(health)
    end
end

-- The health bar and the name of a frame in the class or reaction colour, or dark with a coloured name.
local function paintHealth(f, r, g, b, reaction)
    local look = Frames.Look()
    Frames.Brush(f.health, f.unit)
    if f.plated and look.texture == "painted" and not look.class and not look.dark then
        if type(reaction) == "nil" then
            reaction = f.unit and UnitReaction and UnitReaction(f.unit, "player")
        end
        if not UI.Secret(reaction) and reaction and reaction <= 3 then
            r, g, b = 0.86, 0.16, 0.10
        elseif not UI.Secret(reaction) and reaction == 4 then
            r, g, b = 0.95, 0.72, 0.10
        else
            r, g, b = 0.45, 0.82, 0.08
        end
        f.health:SetStatusBarColor(r, g, b)
        f.health.bg:SetColorTexture(r * 0.18, g * 0.18, b * 0.18, 0.95)
        f.name:SetTextColor(1, 1, 1)
    elseif look.dark then
        f.health:SetStatusBarColor(0.16, 0.16, 0.18)
        f.health.bg:SetColorTexture(r * 0.55, g * 0.55, b * 0.55, 0.95)
        f.name:SetTextColor(r, g, b)
    else
        -- white text has to read on it: bright class colours (druid orange, priest white) are toned down
        local light = 0.2126 * r + 0.7152 * g + 0.0722 * b
        local k = light > 0.42 and 0.42 / light or 1
        f.health:SetStatusBarColor(r * k, g * k, b * k)
        f.health.bg:SetColorTexture(r * 0.2, g * 0.2, b * 0.2, 0.95)
        f.name:SetTextColor(1, 1, 1)
    end
end

---------------------------------------------------------------------------
-- Marks on a frame: raid marker, group leader, combat, elite or rare
---------------------------------------------------------------------------
-- written, not drawn: the sign after the level, gold for an elite, silver for a rare
local ELITE = { elite = { "+", 1, 0.82, 0.2 }, worldboss = { "BOSS", 1, 0.82, 0.2 }, rare = { "R", 0.8, 0.85, 0.9 },
    rareelite = { "R+", 0.8, 0.85, 0.9 } }

local function setElite(text, sign)
    text:SetText(sign[1])
    text:SetTextColor(sign[2], sign[3], sign[4])
end

local function createMarks(f)
    local holder = CreateFrame("Frame", nil, f)
    holder:SetAllPoints()
    holder:SetFrameLevel(f:GetFrameLevel() + 6)
    local function icon(size, point, x, y)
        local t = holder:CreateTexture(nil, "OVERLAY")
        t:SetSize(size, size)
        t:SetPoint("CENTER", holder, point, x, y)
        t:Hide()
        return t
    end
    local marks = { holder = holder, marker = icon(22, "TOP", 0, 0), leader = icon(16, "TOPLEFT", 9, 2),
        combat = icon(20, "BOTTOMLEFT", 0, 0), elite = holder:CreateFontString(nil, "OVERLAY") }
    marks.elite:SetFont(STANDARD_TEXT_FONT, 14, "THICKOUTLINE")
    marks.elite:SetPoint("RIGHT", holder, "TOPRIGHT", -3, 0)
    marks.elite:Hide()
    marks.marker:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
    marks.leader:SetTexture("Interface\\GroupFrame\\UI-Group-LeaderIcon")
    marks.combat:SetTexture("Interface\\CharacterFrame\\UI-StateIcon")
    marks.combat:SetTexCoord(0.5, 1, 0, 0.49)
    f.marks = marks
    return marks
end

-- A marker, a leader or a classification the game hides in a fight is left off, never guessed.
local function updateMarks(f)
    local marks, set, unit = f.marks, f.set, f.unit
    if not marks or not set or not unit then return end
    local exists = UnitExists(unit)
    local index = exists and set.marker and GetRaidTargetIndex and GetRaidTargetIndex(unit)
    -- the index may be secret: only asked whether it is present (and not false), then handed on
    local marked = type(index) ~= "nil" and (UI.Secret(index) or index ~= false)
        and pcall(SetRaidTargetIconTexture, marks.marker, index)
    marks.marker:SetShown(marked and true or false)
    local leader = exists and set.leader and UnitIsGroupLeader(unit)
    marks.leader:SetShown(not UI.Secret(leader) and leader and true or false)
    local fighting = exists and set.combat and UnitAffectingCombat(unit)
    marks.combat:SetShown(not UI.Secret(fighting) and fighting and true or false)
    local kind = exists and set.elite and UnitClassification(unit)
    local sign = not UI.Secret(kind) and kind and ELITE[kind]
    if sign then setElite(marks.elite, sign) end
    marks.elite:SetShown(sign and true or false)
end

local function listenMarks(f)
    local holder = f.marks and f.marks.holder
    if not holder then return end
    for _, event in ipairs({ "UNIT_FLAGS", "UNIT_CLASSIFICATION_CHANGED" }) do
        holder:UnregisterEvent(event)
        if f.unit then pcall(holder.RegisterUnitEvent, holder, event, f.unit) end
    end
end

local function watchMarks(f)
    local holder = createMarks(f).holder
    for _, event in ipairs({ "RAID_TARGET_UPDATE", "PARTY_LEADER_CHANGED", "GROUP_ROSTER_UPDATE",
        "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED",
        "PLAYER_ENTERING_WORLD" }) do
        holder:RegisterEvent(event)
    end
    listenMarks(f)
    holder:SetScript("OnEvent", function() updateMarks(f) end)
end

local function unitColor(unit)
    local isPlayer = UnitIsPlayer(unit)
    if not UI.Secret(isPlayer) and isPlayer then
        local _, class = UnitClass(unit)
        if not UI.Secret(class) and class then
            local c = (CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS)[class]
            if c then return c.r, c.g, c.b end
        end
    end
    local reaction = UnitReaction(unit, "player")
    if not UI.Secret(reaction) and reaction then
        if reaction <= 3 then return 0.72, 0.20, 0.17, reaction end
        if reaction == 4 then return 0.80, 0.68, 0.16, reaction end
    end
    return 0.18, 0.55, 0.20, reaction
end

local function setPercent(text, unit, maxHp)
    if UnitHealthPercent and CurveConstants and CurveConstants.ScaleTo100 then
        text:SetFormattedText("%.0f%%", UnitHealthPercent(unit, true, CurveConstants.ScaleTo100))
        return
    end
    local now = UnitHealth(unit)
    local max = maxHp
    if type(max) == "nil" then max = UnitHealthMax(unit) end
    if UI.Secret(now) or UI.Secret(max) or not now or not max or max == 0 then return text:SetText("") end
    text:SetFormattedText("%.0f%%", now / max * 100)
end

local function setHealthText(text, unit, mode, maxHp)
    if mode == "value" then return text:SetFormattedText("%d", UnitHealth(unit)) end
    if mode == "both" then
        if UnitHealthPercent and CurveConstants and CurveConstants.ScaleTo100 then
            return text:SetFormattedText("%d | %.0f%%", UnitHealth(unit),
                UnitHealthPercent(unit, true, CurveConstants.ScaleTo100))
        end
        local now = UnitHealth(unit)
        local max = maxHp
        if type(max) == "nil" then max = UnitHealthMax(unit) end
        if UI.Secret(now) or UI.Secret(max) or not now or not max or max == 0 then return text:SetText("") end
        return text:SetFormattedText("%d | %.0f%%", now, now / max * 100)
    end
    setPercent(text, unit, maxHp)
end

-- Healing on its way lies after the health, healing that will be swallowed eats into it from the same edge.
-- The amounts may be secret: they only go into bars, which hang on the health's own fill.
local function prediction(health)
    local fill = health:GetStatusBarTexture()
    local clip = CreateFrame("Frame", nil, health)
    clip:SetAllPoints()
    clip:SetClipsChildren(true)
    clip:SetFrameLevel(health:GetFrameLevel() + 1)
    local function piece(point, reverse, r, g, b, a)
        local p = Frames.bar(clip)
        p.bg:Hide()
        p:SetPoint("TOP" .. point, fill, "TOPRIGHT")
        p:SetPoint("BOTTOM" .. point, fill, "BOTTOMRIGHT")
        p:SetReverseFill(reverse)
        p:SetStatusBarColor(r, g, b, a)
        p:SetValue(0)
        return p
    end
    return { clip = clip, heal = piece("LEFT", false, 0.45, 1.00, 0.60, 0.55),
        eaten = piece("RIGHT", true, 0.45, 0.02, 0.12, 0.85) }
end
Frames.Prediction = prediction

function Frames.Predict(p, health, unit, maxHp)
    local width = math.max(health:GetWidth(), 1)
    for _, piece in ipairs({ p.heal, p.eaten }) do
        piece:SetWidth(width)
        piece:SetMinMaxValues(0, maxHp)
    end
    -- these may be secret: only asked whether they are there, never tested for truth
    local heal = UnitGetIncomingHeals and UnitGetIncomingHeals(unit)
    if type(heal) == "nil" then heal = 0 end
    local eaten = UnitGetTotalHealAbsorbs and UnitGetTotalHealAbsorbs(unit)
    if type(eaten) == "nil" then eaten = 0 end
    p.heal:SetValue(heal)
    p.eaten:SetValue(eaten)
end

local function placePercent(text, centered)
    if text.centered == centered then return end
    text.centered = centered
    text:ClearAllPoints()
    if centered then
        text:SetPoint("CENTER", 0, 0)
        text:SetJustifyH("CENTER")
    else
        text:SetPoint("RIGHT", -7, 0)
        text:SetJustifyH("RIGHT")
    end
end

local function updateHealth(f)
    local unit = f.unit
    if not unit or not UnitExists(unit) then return end
    local maxHp = UnitHealthMax(unit)
    f.health:SetMinMaxValues(0, maxHp)
    f.health:SetValue(UnitHealth(unit))
    -- the amount may be secret: it only goes into the bar, which shows nothing for no shield
    if f.shield and UnitGetTotalAbsorbs then
        f.shield:SetMinMaxValues(0, maxHp)
        f.shield:SetValue(UnitGetTotalAbsorbs(unit))
    end
    if f.prediction then Frames.Predict(f.prediction, f.health, unit, maxHp) end
    if f.percent then
        local dead, connected = UnitIsDeadOrGhost(unit), UnitIsConnected(unit)
        if not UI.Secret(connected) and not connected then
            placePercent(f.percent, true)
            f.percent:SetText("Offline")
        elseif not UI.Secret(dead) and dead then
            placePercent(f.percent, true)
            f.percent:SetText("Dead")
        else
            placePercent(f.percent, false)
            setHealthText(f.percent, unit, f.textMode, maxHp)
        end
    end
end

-- the game's own power colours are pure and glaring on a flat bar
local POWER = { MANA = { 0.18, 0.50, 0.88 }, RAGE = { 0.78, 0.22, 0.18 }, ENERGY = { 0.85, 0.76, 0.22 },
    FOCUS = { 0.85, 0.52, 0.22 } }

local function updatePower(f)
    if not f.power then return end
    local unit = f.unit
    if not unit or not UnitExists(unit) then return end
    local _, token = UnitPowerType(unit)
    local c = not UI.Secret(token) and token and POWER[token] or POWER.MANA
    f.power:SetStatusBarColor(c[1], c[2], c[3])
    f.power:SetMinMaxValues(0, UnitPowerMax(unit))
    f.power:SetValue(UnitPower(unit))
end

local BADGE_TEXT = { 0.96, 0.87, 0.67 }

-- The level of an attackable unit in its difficulty colour; the player, the pet and friends keep the badge's own.
local function levelColor(unit, level)
    if unit and unit ~= "player" and unit ~= "pet" then
        local r, g, b, con = UI.LevelColor(unit, level)
        if con then
            -- the game's trivial grey is hard to read on the dark badge
            if r == g and g == b and r < 0.62 then return 0.62, 0.62, 0.62, true end
            return r, g, b, true
        end
    end
    return BADGE_TEXT[1], BADGE_TEXT[2], BADGE_TEXT[3], false
end

local function colorHex(r, g, b)
    local function ch(v) return math.floor(math.max(0, math.min(1, v)) * 255 + 0.5) end
    return ("%02x%02x%02x"):format(ch(r), ch(g), ch(b))
end

-- a group member's name in the colour of their class. The raid's names lie on a bar which is in that colour
-- already, so they stay white (with dark bars the name carries the colour, painted with the health).
local function className(f, unit)
    if not f.plated then
        if not Frames.Look().dark then f.name:SetTextColor(0.96, 0.96, 0.96) end
        return
    end
    local _, class = UnitClass(unit)
    local c = not UI.Secret(class) and class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then f.name:SetTextColor(c.r, c.g, c.b) end
end

-- what a group member is there for, in the game's own role pictures
local ROLES = { TANK = { 0, 19, 22, 41 }, HEALER = { 20, 39, 1, 20 }, DAMAGER = { 20, 39, 22, 41 } }

local function updateRole(f)
    local role = UnitGroupRolesAssigned and UnitGroupRolesAssigned(f.unit)
    if UI.Secret(role) then role = nil end
    -- a group made by hand may give no roles: a tank still shows by what is on them
    if not ROLES[role] and UI.Aggro.IsTank(f.unit) then role = "TANK" end
    local c = ROLES[role]
    f.role:SetShown(c ~= nil)
    if c then f.role:SetTexCoord(c[1] / 64, c[2] / 64, c[3] / 64, c[4] / 64) end
end

-- the sleeping letters while the player is where rested experience builds up (an inn, a city)
local REST = "|T" .. MEDIA .. "rest.tga:17:17|t"

local function updateName(f)
    local unit = f.unit
    local resting = unit == "player" and IsResting and IsResting() and true or false
    local name = UnitName(unit)
    local badge = f.portrait and f.portrait.badge
    local level = UnitLevel(unit)
    local known = not UI.Secret(level) and level ~= nil
    local levelText = known and (level < 0 and "??" or level) or ""
    local lr, lg, lb, con = BADGE_TEXT[1], BADGE_TEXT[2], BADGE_TEXT[3], false
    if known then lr, lg, lb, con = levelColor(unit, level) end
    if badge then
        badge.text:SetText(levelText)
        badge.text:SetTextColor(lr, lg, lb)
        if badge.rim then
            if con then badge.rim:SetVertexColor(lr, lg, lb) else badge.rim:SetVertexColor(1, 1, 1) end
        end
        badge:SetShown((f.withLevel and f.set and f.set.portrait and known) and true or false)
        if badge.rest then badge.rest:SetShown(resting) end
    end
    if f.withLevel and not (badge and badge:IsShown()) then
        if resting and known then levelText = levelText .. " " .. REST end
        if type(name) == "nil" then
            f.name:SetText("")
        elseif not known then
            f.name:SetText(name)
        elseif con then
            f.name:SetFormattedText("|cff%s%s|r %s", colorHex(lr, lg, lb), levelText, name)
        else
            f.name:SetFormattedText("%s %s", levelText, name)
        end
    else
        if type(name) == "nil" then name = "" end
        -- no level on the frame: the letters stand by the name, unless the badge carries them
        if resting and not (badge and badge:IsShown()) then
            f.name:SetFormattedText("%s %s", name, REST)
        else
            f.name:SetText(name)
        end
    end
    local r, g, b, reaction = unitColor(unit)
    paintHealth(f, r, g, b, reaction)
    if f.plated then f.name:SetTextColor(0.98, 0.86, 0.52) end
    if f.classNames then className(f, unit) end
    if f.role then updateRole(f) end
end

function Frames.Update(f)
    if not f.unit or not UnitExists(f.unit) then return end
    updateName(f)
    updateHealth(f)
    updatePower(f)
    updateMarks(f)
end

local function updateRange(f)
    local unit = f.unit
    if not f.fades or not unit or not UnitExists(unit) then return end
    if unit == "player" or not UnitInRange then return f:SetAlpha(1) end
    local inRange, checked = UnitInRange(unit)
    if UI.Secret(inRange) then
        if f.SetAlphaFromBoolean then
            f:SetAlphaFromBoolean(inRange, 1, 0.45)
        else
            f:SetAlpha(1)
        end
    elseif not UI.Secret(checked) then
        f:SetAlpha((not checked or inRange) and 1 or 0.45)
    end
end

local function onEvent(self, event)
    if event == "UNIT_IN_RANGE_UPDATE" then return updateRange(self) end
    if event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" or event == "UNIT_ABSORB_AMOUNT_CHANGED"
        or event == "UNIT_HEAL_PREDICTION" or event == "UNIT_HEAL_ABSORB_AMOUNT_CHANGED" then
        return updateHealth(self)
    end
    if event == "UNIT_POWER_UPDATE" or event == "UNIT_MAXPOWER" then return updatePower(self) end
    Frames.Update(self)
    updateRange(self)
end

local function listen(f)
    local unit = f.unit
    f:UnregisterAllEvents()
    if not unit then return end
    for _, event in ipairs(UNIT_EVENTS) do pcall(f.RegisterUnitEvent, f, event, unit) end
    -- the colour of another unit's level also changes with the player's own
    if unit ~= "player" and unit ~= "pet" then pcall(f.RegisterUnitEvent, f, "UNIT_LEVEL", unit, "player") end
    if f.fades then pcall(f.RegisterUnitEvent, f, "UNIT_IN_RANGE_UPDATE", unit) end
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    if unit:find("target", 1, true) then f:RegisterEvent("PLAYER_TARGET_CHANGED") end
    if unit:find("focus", 1, true) then f:RegisterEvent("PLAYER_FOCUS_CHANGED") end
    if unit ~= "player" and unit ~= "pet" then f:RegisterEvent("PLAYER_LEVEL_UP") end
    if unit == "player" then f:RegisterEvent("PLAYER_UPDATE_RESTING") end
    f:RegisterEvent("GROUP_ROSTER_UPDATE")
    if f.role then f:RegisterEvent("PLAYER_ROLES_ASSIGNED") end
    if unit == "pet" then pcall(f.RegisterUnitEvent, f, "UNIT_PET", "player") end
end
---------------------------------------------------------------------------
-- A stroke of ink behind a frame, its ragged ends past the bars; the name lies on it
---------------------------------------------------------------------------
local END, CUT = 24, 0.18

local function plate(f)
    local function piece(from, to)
        local t = f:CreateTexture(nil, "BACKGROUND", nil, -4)
        t:SetTexture(MEDIA .. "ink.tga")
        t:SetTexCoord(from, to, 0, 1)
        return t
    end
    local left, middle, right = piece(0, CUT), piece(CUT, 1 - CUT), piece(1 - CUT, 1)
    left:SetPoint("TOPLEFT", -14, 6)
    left:SetPoint("BOTTOMLEFT", -14, -7)
    left:SetWidth(END)
    right:SetPoint("TOPRIGHT", 14, 6)
    right:SetPoint("BOTTOMRIGHT", 14, -7)
    right:SetWidth(END)
    middle:SetPoint("TOPLEFT", left, "TOPRIGHT")
    middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
    f.plate = { left, middle, right }
end
Frames.plate = plate

-- the room a plate keeps for the name, by the frame's height
local function nameRoom(height)
    return height >= 46 and 18 or height >= 30 and 14 or 11
end
Frames.nameRoom = nameRoom

-- Draws our look on a secure unit button. opts: power (height), percent, level, font, center, fades.
function Frames.Dress(f, opts)
    f.withLevel, f.fades, f.classNames = opts.level, opts.fades, opts.classNames
    local power = opts.power or 0
    f.plated = opts.plate
    local room = opts.plate and nameRoom(f:GetHeight()) or 0
    if opts.plate then plate(f) end
    -- the thin edge goes round the bars; a plate has its own rim
    local box = CreateFrame("Frame", nil, f)
    box:SetPoint("TOPLEFT", 0, -room)
    box:SetPoint("BOTTOMRIGHT")
    f.box = box
    f.health = bar(f)
    box:SetFrameLevel(f.health:GetFrameLevel() + 1)
    border(box)
    f.health:SetPoint("TOPLEFT", 1, -1 - room)
    f.health:SetPoint("BOTTOMRIGHT", -1, power > 0 and power + 1 or 1)
    -- a shield lies over the health from the right end, so it shows at full health too
    f.shield = bar(f.health)
    f.shield.bg:Hide()
    f.shield:SetAllPoints()
    f.shield:SetReverseFill(true)
    f.shield:SetStatusBarColor(0.82, 0.95, 1, 0.70)
    f.shield:SetFrameLevel(f.health:GetFrameLevel() + 1)
    f.shield:SetValue(0)
    f.prediction = prediction(f.health)
    if power > 0 then
        f.power = bar(f)
        f.power:SetPoint("BOTTOMLEFT", 1, 1)
        f.power:SetPoint("BOTTOMRIGHT", -1, 1)
        f.power:SetHeight(power)
    end
    local top = CreateFrame("Frame", nil, f)
    top:SetAllPoints(f.health)
    top:SetFrameLevel(f.health:GetFrameLevel() + 2)
    local size = (opts.font or 12) + 1
    f.name = font(top, opts.plate and size - 1 or size, opts.center and "CENTER" or "LEFT")
    if opts.percent then
        f.percent = font(top, size + 1, "RIGHT")
        f.percent:SetPoint("RIGHT", -7, 0)
    end
    if opts.plate and opts.role then
        -- the role's picture, then the name beside it
        f.role = top:CreateTexture(nil, "OVERLAY")
        f.role:SetTexture("Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES")
        f.role:SetSize(14, 14)
        f.role:SetPoint("TOPLEFT", f, "TOPLEFT", 6, 2)
        f.name:SetPoint("LEFT", f.role, "RIGHT", 4, 0)
        f.name:SetPoint("RIGHT", f, "RIGHT", -8, 0)
        f.name:SetJustifyH("LEFT")
    elseif opts.plate then
        f.name:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -2)
        f.name:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -2)
    else
        local bare = opts.center and not opts.percent -- a small frame: the name gets all its width
        f.name:SetPoint("LEFT", bare and 2 or 7, 0)
        f.name:SetPoint("RIGHT", opts.percent and -52 or bare and -2 or -4, 0)
    end

    f:SetScript("OnEvent", onEvent)
    f:SetScript("OnShow", function(self) Frames.Update(self) updateRange(self) end)
    f:HookScript("OnAttributeChanged", function(self, attribute, value)
        if attribute == "unit" and value ~= self.unit then
            self.unit = value
            listen(self)
            listenMarks(self)
            if self.portrait then Frames.listenPortrait(self) end
            Frames.Update(self)
        end
    end)
    f.unit = f:GetAttribute("unit")
    listen(f)
    frames[#frames + 1] = f
    Frames.Update(f)
end

local function unitButton(name, parent, unit, w, h)
    local f = CreateFrame("Button", name, parent, "SecureUnitButtonTemplate")
    f:SetSize(w, h)
    f:SetAttribute("unit", unit)
    f:SetAttribute("type1", "target")
    f:SetAttribute("*type2", "togglemenu")
    f:RegisterForClicks("AnyUp")
    f:SetScript("OnEnter", function(self)
        if not self.unit then return end
        GameTooltip_SetDefaultAnchor(GameTooltip, self)
        GameTooltip:SetUnit(self.unit)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return f
end

---------------------------------------------------------------------------
-- Portraits, a choice of the player: /mui portraits
---------------------------------------------------------------------------
local portraits = setmetatable({}, { __mode = "k" }) -- holder -> true
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
UI.CIRCLE = CIRCLE

local function circle(parent, layer, size)
    local t = parent:CreateTexture(nil, layer)
    t:SetSize(size, size)
    local mask = parent:CreateMaskTexture()
    mask:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(t)
    t:AddMaskTexture(mask)
    return t
end

local function listenPortrait(f)
    local holder = f.portrait
    if not holder then return end
    holder:UnregisterEvent("UNIT_PORTRAIT_UPDATE")
    if f.unit then
        local ok = pcall(holder.RegisterUnitEvent, holder, "UNIT_PORTRAIT_UPDATE", f.unit)
        if not ok then holder:RegisterEvent("UNIT_PORTRAIT_UPDATE") end
    end
end
Frames.listenPortrait = listenPortrait

local function drawPortrait(holder, event, who)
    if not holder:IsVisible() then return end
    local unit = holder.frame.unit
    if event == "UNIT_PORTRAIT_UPDATE" and who ~= unit then return end
    if event == "PLAYER_TARGET_CHANGED" and not (unit and unit:find("target", 1, true)) then return end
    if event == "PLAYER_FOCUS_CHANGED" and not (unit and unit:find("focus", 1, true)) then return end
    if unit and UnitExists(unit) then SetPortraitTexture(holder.face, unit) end
end

-- the level in a small circle at the foot of a portrait
function Frames.Badge(holder, right)
    local badge = CreateFrame("Frame", nil, holder)
    badge:SetSize(26, 26)
    badge:SetPoint("CENTER", holder, right and "BOTTOMRIGHT" or "BOTTOMLEFT", right and -9 or 9, 9)
    badge:SetFrameLevel(holder:GetFrameLevel() + 2)
    local ground = circle(badge, "BACKGROUND", 21)
    ground:SetColorTexture(0.05, 0.045, 0.035, 1)
    ground:SetPoint("CENTER")
    local rim = badge:CreateTexture(nil, "BORDER")
    rim:SetTexture(MEDIA .. "ring.tga")
    rim:SetSize(26, 26)
    rim:SetPoint("CENTER")
    badge.rim = rim
    badge.text = UI.Font(badge, 11, "CENTER")
    badge.text:SetPoint("CENTER")
    badge.text:SetTextColor(BADGE_TEXT[1], BADGE_TEXT[2], BADGE_TEXT[3])
    -- shown by the player's frame only, over the badge's shoulder
    local rest = badge:CreateTexture(nil, "OVERLAY")
    rest:SetTexture(MEDIA .. "rest.tga")
    rest:SetSize(20, 20)
    rest:SetPoint("BOTTOMLEFT", badge, "CENTER", 4, 4)
    rest:Hide()
    badge.rest = rest
    holder.badge = badge
end

local function sizePortrait(holder)
    local size = holder.frame:GetHeight() + 14
    holder:SetSize(size, size)
    holder.ring:SetSize(size, size)
    holder.ground:SetSize(size - 8, size - 8)
    holder.face:SetSize(size - 10, size - 10)
end

local function portrait(f, right)
    local size = f:GetHeight() + 14
    local holder = CreateFrame("Frame", nil, f)
    holder.frame = f
    holder:SetSize(size, size)
    -- the ring sits on the plate's end
    holder:SetPoint(right and "LEFT" or "RIGHT", f, right and "RIGHT" or "LEFT", right and -7 or 7, 0)
    holder:SetFrameLevel(f:GetFrameLevel() + 8)
    local ground = circle(holder, "BACKGROUND", size - 8)
    ground:SetColorTexture(0.015, 0.018, 0.027, 1)
    ground:SetPoint("CENTER")
    holder.ground = ground
    holder.face = circle(holder, "ARTWORK", size - 10)
    holder.face:SetPoint("CENTER")
    -- the gold ring lies over the face
    local ring = holder:CreateTexture(nil, "OVERLAY")
    ring:SetTexture(MEDIA .. "ring.tga")
    ring:SetSize(size, size)
    ring:SetPoint("CENTER")
    holder.ring = ring
    f.portrait = holder
    listenPortrait(f)
    holder:RegisterEvent("PLAYER_ENTERING_WORLD")
    holder:RegisterEvent("PLAYER_TARGET_CHANGED")
    holder:RegisterEvent("PLAYER_FOCUS_CHANGED")
    holder:RegisterEvent("GROUP_ROSTER_UPDATE")
    holder:SetScript("OnEvent", drawPortrait)
    holder:SetScript("OnShow", drawPortrait)
    holder:SetShown(UI.DB().portraits)
    drawPortrait(holder)
    portraits[holder] = true
    return holder
end

-- Only textures of ours: this may switch at any time.
function Frames.ShowPortraits(on)
    -- the single frames keep a choice of their own each
    if UI.Units then
        UI.Units.SetPortraits(on)
        for unit in pairs(UI.Units.single) do UI.Units.Apply(unit) end
    end
    for holder in pairs(portraits) do
        local show = on
        if holder.frame and holder.frame.set and holder.frame.set.portrait ~= nil then
            show = holder.frame.set.portrait
        end
        holder:SetShown(show and true or false)
    end
end


for name, value in pairs({ bar = bar, border = border, font = font, paintHealth = paintHealth, unitColor = unitColor,
    createMarks = createMarks, watchMarks = watchMarks, setElite = setElite, ELITE = ELITE, POWER = POWER,
    unitButton = unitButton, portrait = portrait, sizePortrait = sizePortrait, drawPortrait = drawPortrait }) do
    Frames[name] = value
end
