-- Player, target, target of target, pet and focus: their cast bars, auras and the resources in the middle.
local F = MonraUI
local UI = F.UI
local Frames = UI.Frames
local bar, border, font, paintHealth, unitColor = Frames.bar, Frames.border, Frames.font, Frames.paintHealth, Frames.unitColor
local createMarks, watchMarks, setElite, ELITE = Frames.createMarks, Frames.watchMarks, Frames.setElite, Frames.ELITE
local unitButton, portrait, sizePortrait, drawPortrait = Frames.unitButton, Frames.portrait, Frames.sizePortrait, Frames.drawPortrait
local Units = {}
UI.Units = Units

---------------------------------------------------------------------------
-- Cast bars
---------------------------------------------------------------------------
local CAST_EVENTS = { "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_CHANNEL_START",
    "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_CHANNEL_UPDATE" }

local function updateCast(bar)
    if bar.off then return bar:Hide() end
    local unit = bar.unit
    local channel = false
    local name, _, icon, startMs, endMs = UnitCastingInfo(unit)
    if type(name) == "nil" then
        name, _, icon, startMs, endMs = UnitChannelInfo(unit)
        channel = true
    end
    if type(name) == "nil" then return bar:Hide() end
    bar.name:SetText(name)
    bar.icon:SetTexture(icon)
    bar.channel, bar.duration, bar.from, bar.to = channel, nil, nil, nil
    local get = channel and UnitChannelDuration or UnitCastingDuration
    if get and bar.SetTimerDuration then
        bar.duration = get(unit)
        if bar.duration then
            local direction = Enum.StatusBarTimerDirection
            bar:SetTimerDuration(bar.duration, Enum.StatusBarInterpolation.Immediate,
                channel and direction.RemainingTime or direction.ElapsedTime)
        end
    elseif not UI.Secret(startMs) then
        bar.from, bar.to = startMs / 1000, endMs / 1000
        bar:SetMinMaxValues(0, bar.to - bar.from)
    end
    bar:Show()
end

local function tickCast(bar)
    if bar.duration then
        bar.time:SetFormattedText("%.1f", bar.duration:GetRemainingDuration())
    elseif bar.to then
        local left = math.max(bar.to - GetTime(), 0)
        bar:SetValue(bar.channel and left or (bar.to - bar.from - left))
        bar.time:SetFormattedText("%.1f", left)
    end
end

local function sizeCast(bar, width, height)
    bar:SetSize(width - height, height)
    bar.icon:SetSize(height, height)
end

local function castBar(unit, width, height)
    local bar = bar(UIParent)
    bar.unit = unit
    bar:SetStatusBarColor(1.0, 0.76, 0.16)
    Frames.plate(bar)
    border(bar)
    bar.icon = bar:CreateTexture(nil, "ARTWORK")
    bar.icon:SetPoint("RIGHT", bar, "LEFT")
    bar.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    bar.name = font(bar, 12)
    bar.name:SetPoint("LEFT", 5, 0)
    bar.name:SetPoint("RIGHT", -34, 0)
    bar.time = font(bar, 12, "RIGHT")
    bar.time:SetPoint("RIGHT", -5, 0)
    sizeCast(bar, width, height)
    bar:Hide()
    for _, event in ipairs(CAST_EVENTS) do pcall(bar.RegisterUnitEvent, bar, event, unit) end
    if unit == "target" then bar:RegisterEvent("PLAYER_TARGET_CHANGED") end
    if unit == "focus" then bar:RegisterEvent("PLAYER_FOCUS_CHANGED") end
    bar:SetScript("OnEvent", updateCast)
    bar:SetScript("OnUpdate", tickCast)
    updateCast(bar)
    return bar
end

---------------------------------------------------------------------------
-- Buffs and debuffs over a frame
---------------------------------------------------------------------------
local AURA, PER_ROW = 24, 8

local function auraIcon(row, i)
    local icon = row.icons[i]
    if icon then return icon end
    icon = CreateFrame("Frame", nil, row)
    icon:SetSize(AURA, AURA)
    icon:SetPoint(row.fromRight and "BOTTOMRIGHT" or "BOTTOMLEFT", (i - 1) * (AURA + 2) * (row.fromRight and -1 or 1), 0)
    icon.texture = icon:CreateTexture(nil, "ARTWORK")
    icon.texture:SetPoint("TOPLEFT", 1, -1)
    icon.texture:SetPoint("BOTTOMRIGHT", -1, 1)
    icon.texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon.cooldown = CreateFrame("Cooldown", nil, icon, "CooldownFrameTemplate")
    icon.cooldown:SetAllPoints(icon.texture)
    icon.cooldown:SetReverse(true)
    local top = CreateFrame("Frame", nil, icon)
    top:SetAllPoints()
    top:SetFrameLevel(icon.cooldown:GetFrameLevel() + 2)
    for _, edge in ipairs(UI.Border(top)) do
        if row.harmful then edge:SetColorTexture(0.75, 0.22, 0.17, 1) end
    end
    icon.count = UI.Font(top, 11, "RIGHT")
    icon.count:SetPoint("BOTTOMRIGHT", -1, 1)
    row.icons[i] = icon
    return icon
end

-- An aura's picture, stacks and time may be secret: they are only handed to widgets.
local function updateAuras(row)
    local unit, shown = row.unit, 0
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    while get and shown < PER_ROW and UnitExists(unit) do
        local ok, aura = pcall(get, unit, shown + 1, row.harmful and "HARMFUL" or "HELPFUL")
        if not ok or not aura then break end
        shown = shown + 1
        local icon = auraIcon(row, shown)
        icon.texture:SetTexture(aura.icon)
        local id = aura.auraInstanceID
        local counted, count = pcall(C_UnitAuras.GetAuraApplicationDisplayCount, unit, id, 2)
        icon.count:SetText(counted and count or "")
        local timed, duration = pcall(C_UnitAuras.GetAuraDuration, unit, id)
        if timed and duration then icon.cooldown:SetCooldownFromDurationObject(duration) else icon.cooldown:Clear() end
        icon:Show()
    end
    for i = shown + 1, #row.icons do row.icons[i]:Hide() end
end

local function auraRow(f, unit, harmful, y, fromRight)
    local row = CreateFrame("Frame", nil, f)
    row:SetSize(PER_ROW * (AURA + 2), AURA)
    row:SetPoint(fromRight and "BOTTOMRIGHT" or "BOTTOMLEFT", f, fromRight and "TOPRIGHT" or "TOPLEFT", 0, y)
    row.unit, row.harmful, row.fromRight, row.icons = unit, harmful, fromRight, {}
    row:RegisterUnitEvent("UNIT_AURA", unit)
    row:RegisterEvent("PLAYER_ENTERING_WORLD")
    if unit == "target" then row:RegisterEvent("PLAYER_TARGET_CHANGED") end
    row:SetScript("OnEvent", updateAuras)
    updateAuras(row)
end

---------------------------------------------------------------------------
-- The middle: what the player's own frame does not show, and the player's cast bar
---------------------------------------------------------------------------
local ORB, ORB_GAP, ORBS = 26, 6, 5
local ORB_ART = "Interface\\AddOns\\MonraUIUnitFrames\\media\\orb"

-- Five seconds after mana is spent, spirit starts to restore it again. A spark runs along each mana bar meanwhile.
local REGEN_WAIT = 5

local function spentMana(spell)
    if not spell or UI.Secret(spell) then return false end
    local costs = C_Spell and C_Spell.GetSpellPowerCost and C_Spell.GetSpellPowerCost(spell)
    for _, cost in ipairs(costs or {}) do
        -- a cost the game hides is taken as paid
        if cost.type == 0 and (UI.Secret(cost.cost) or cost.cost > 0) then return true end
    end
    return false
end

-- bars: status bars that show mana; each may carry showsMana() when it sometimes shows something else
local function regenSparks(...)
    local sparks = {}
    for _, target in ipairs({ ... }) do
        local layer = CreateFrame("Frame", nil, target)
        layer:SetAllPoints()
        layer:SetFrameLevel(target:GetFrameLevel() + 1)
        local trail = layer:CreateTexture(nil, "ARTWORK")
        trail:SetColorTexture(1, 1, 1, 0.20)
        trail:SetPoint("TOPLEFT")
        trail:SetPoint("BOTTOMLEFT")
        local spark = layer:CreateTexture(nil, "OVERLAY")
        spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
        spark:SetBlendMode("ADD")
        layer:Hide()
        sparks[#sparks + 1] = { layer = layer, trail = trail, spark = spark, target = target }
    end
    local started
    local driver = CreateFrame("Frame")
    local function draw()
        local part = (GetTime() - started) / REGEN_WAIT
        for _, s in ipairs(sparks) do
            local on = part < 1 and (not s.target.showsMana or s.target.showsMana())
            s.layer:SetShown(on)
            if on then
                local width, height = s.target:GetWidth(), s.target:GetHeight()
                s.trail:SetWidth(math.max(width * part, 1))
                s.spark:SetSize(14, height * 2.6)
                s.spark:ClearAllPoints()
                s.spark:SetPoint("CENTER", s.layer, "LEFT", width * part, 0)
            end
        end
        if part >= 1 then driver:SetScript("OnUpdate", nil) end
    end
    driver:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    driver:SetScript("OnEvent", function(_, _, _, _, spell)
        if not spentMana(spell) then return end
        started = GetTime()
        driver:SetScript("OnUpdate", draw)
        draw()
    end)
end

-- Health and the current power are on the player frame. Here: combo points as five star orbs, and the mana a druid
-- keeps while a form shows rage or energy.
local function createResources()
    local width = ORBS * ORB + (ORBS - 1) * ORB_GAP
    local block = CreateFrame("Frame", nil, UIParent)
    block:SetSize(width, ORB + 11)

    local combo = CreateFrame("Frame", nil, block)
    combo:SetSize(width, ORB)
    combo:SetPoint("TOP")
    -- each orb is a bar from i-1 to i: the count goes in unread
    local points = {}
    for i = 1, ORBS do
        local p = CreateFrame("StatusBar", nil, combo)
        p:SetSize(ORB, ORB)
        p:SetPoint("LEFT", (i - 1) * (ORB + ORB_GAP), 0)
        local empty = p:CreateTexture(nil, "BACKGROUND")
        empty:SetTexture(ORB_ART .. "_empty")
        empty:SetAllPoints()
        p:SetStatusBarTexture(ORB_ART .. i)
        p:SetMinMaxValues(i - 1, i)
        points[i] = p
    end

    local mana = bar(block)
    mana:SetSize(width, 8)
    mana:SetPoint("BOTTOM")
    mana:SetStatusBarColor(0.18, 0.50, 0.88)
    border(mana)

    local druid = select(2, UnitClass("player")) == "DRUID"
    local function update()
        local _, token = UnitPowerType("player")
        local known = token and not UI.Secret(token)
        -- rogues, and druids as cats
        combo:SetShown(known and token == "ENERGY" or false)
        local count = GetComboPoints and GetComboPoints("player", "target") or UnitPower("player", 4)
        for _, p in ipairs(points) do p:SetValue(count) end
        mana:SetShown(druid and known and token ~= "MANA" or false)
        if druid then
            mana:SetMinMaxValues(0, UnitPowerMax("player", 0))
            mana:SetValue(UnitPower("player", 0))
        end
    end
    for _, event in ipairs({ "UNIT_POWER_UPDATE", "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }) do
        block:RegisterUnitEvent(event, "player")
    end
    block:RegisterEvent("PLAYER_TARGET_CHANGED")
    block:RegisterEvent("PLAYER_ENTERING_WORLD")
    block:SetScript("OnEvent", update)
    update()
    block.mana = mana
    return block
end

local function createCore(width, top)
    local resources = createResources()
    UI.Movable(resources, "combo", "Combo points and mana", 0, top - 11)
    local own = Units.single.player and Units.single.player.power
    if own then
        own.showsMana = function()
            local _, token = UnitPowerType("player")
            return token ~= nil and not UI.Secret(token) and token == "MANA"
        end
        regenSparks(own, resources.mana)
    else
        regenSparks(resources.mana)
    end
    local cast = castBar("player", width, Units.Settings("player").castHeight)
    cast.width = width
    cast.off = not Units.Settings("player").cast
    Units.casts.player = cast
    UI.Movable(cast, "playercast", "Cast bar", 13, top - 44)
end

---------------------------------------------------------------------------
-- The single frames
---------------------------------------------------------------------------
local SINGLE = {
    { unit = "player", label = "Player", x = -260, w = 260, h = 52, power = 8, text = "percent", font = 14, auras = true,
        cast = 26 },
    { unit = "target", label = "Target", x = 260, w = 260, h = 52, power = 8, text = "percent", font = 14, cast = 18,
        level = true, auras = true, right = true },
    -- under the target's cast bar, right side
    { unit = "targettarget", label = "Target of target", x = 336, y = -332, w = 120, h = 32, center = true },
    -- directly under the player frame, left-aligned with it
    { unit = "pet", label = "Pet", x = -336, dy = -50, w = 120, h = 32, center = true },
    -- right of the centre column, below the target's cast bar
    { unit = "focus", label = "Focus", x = 524, y = -308, w = 164, h = 38, power = 5, text = "percent", cast = 18 },
}

---------------------------------------------------------------------------
-- What the player chose for each single frame (/mui opens the window)
---------------------------------------------------------------------------
Units.SPECS, Units.ORDER = {}, {}
for _, spec in ipairs(SINGLE) do
    Units.SPECS[spec.unit] = spec
    Units.ORDER[#Units.ORDER + 1] = spec.unit
end
Units.single, Units.casts = {}, {}
Units.LIMITS = { w = { 60, 400 }, h = { 16, 80 }, power = { 0, 24 }, castHeight = { 10, 32 } }

local function defaults(spec)
    return { w = spec.w, h = spec.h, power = spec.power or 0, text = spec.text or "none", name = true,
        level = spec.level or false, portrait = not spec.center and spec.unit ~= "focus" and UI.DB().portraits or false, cast = spec.cast ~= nil,
        castHeight = spec.cast or 18, marker = true, leader = spec.unit == "player" or spec.unit == "target",
        combat = spec.unit == "player", elite = spec.unit == "target" }
end

function Units.Settings(unit)
    local db = UI.DB()
    db.frames = db.frames or {}
    local set = db.frames[unit] or {}
    db.frames[unit] = set
    for key, value in pairs(defaults(Units.SPECS[unit])) do
        if set[key] == nil then set[key] = value end
    end
    return set
end

local TEXT_ROOM = { percent = 52, value = 62, both = 114, none = 4 }

-- The inside of a frame after the player's choices: ours and the preview in the window.
function Units.Layout(f, spec, set)
    f:SetSize(set.w, set.h)
    local power = math.min(set.power, set.h - 8)
    if power > 0 and not f.power then
        f.power = bar(f)
        f.power:SetPoint("BOTTOMLEFT", 1, 1)
        f.power:SetPoint("BOTTOMRIGHT", -1, 1)
    end
    local room = f.plated and Frames.nameRoom(set.h) or 0
    power = math.max(0, math.min(power, set.h - room - 6))
    if f.box then f.box:SetPoint("TOPLEFT", 0, set.name and -room or 0) end
    if not set.name then room = 0 end
    for _, piece in ipairs(f.plate or {}) do piece:SetShown(true) end
    f.health:ClearAllPoints()
    f.health:SetPoint("TOPLEFT", 1, -1 - room)
    f.health:SetPoint("BOTTOMRIGHT", -1, power > 0 and power + 1 or 1)
    if f.power then
        f.power:SetShown(power > 0)
        if power > 0 then f.power:SetHeight(power) end
    end
    f.textMode, f.withLevel, f.set = set.text, set.level, set
    f.percent:SetShown(set.text ~= "none")
    f.name:SetShown(set.name)
    f.name:ClearAllPoints()
    f.name:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -2)
    f.name:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -2)
    f.name:SetJustifyH("CENTER")
    if f.portrait then
        sizePortrait(f.portrait)
        f.portrait:SetShown(set.portrait)
    end
end

-- Puts the choices on the live frame. A secure frame cannot change size in a fight: false then.
function Units.Apply(unit)
    local f = Units.single[unit]
    if InCombatLockdown() then return false end
    local set = Units.Settings(unit)
    local cast = Units.casts[unit]
    if cast then
        cast.off = not set.cast
        sizeCast(cast, cast.width or set.w, set.castHeight)
        updateCast(cast)
    end
    if f then
        Units.Layout(f, Units.SPECS[unit], set)
        Frames.Update(f)
    end
    if MonraEditMode then MonraEditMode.Follow("MonraUI:" .. unit) end
    return true
end

-- the edit mode's "same width / height": one side of a frame, in the screen's units
local function sizeOf(unit, key, fallback)
    local function scale()
        local f = Units.single[unit]
        return f and f:GetScale() or 1
    end
    return {
        get = function() return Units.Settings(unit)[key] * scale() end,
        set = function(value)
            local limit = Units.LIMITS[fallback]
            local set = Units.Settings(unit)
            set[key] = math.max(limit[1], math.min(limit[2], math.floor(value / scale() + 0.5)))
            Units.Apply(unit)
        end,
    }
end

function Units.Reset(unit)
    if InCombatLockdown() then return false end
    Units.Settings(unit)
    UI.DB().frames[unit] = nil
    return Units.Apply(unit)
end

-- A look-alike for the settings window: no unit button, sample numbers.
function Units.Preview(parent)
    local f = CreateFrame("Frame", nil, parent)
    f.unit, f.plated = "player", true
    Frames.plate(f)
    f.box = CreateFrame("Frame", nil, f)
    f.box:SetPoint("BOTTOMRIGHT")
    f.health = bar(f)
    f.box:SetFrameLevel(f.health:GetFrameLevel() + 1)
    border(f.box)
    local top = CreateFrame("Frame", nil, f)
    top:SetAllPoints(f.health)
    top:SetFrameLevel(f.health:GetFrameLevel() + 3)
    f.name = font(top, 15)
    f.percent = font(top, 16, "RIGHT")
    f.percent:SetPoint("RIGHT", -7, 0)
    portrait(f)
    local cast = bar(f)
    border(cast)
    cast:SetStatusBarColor(0.88, 0.65, 0.15)
    cast:SetMinMaxValues(0, 1)
    cast:SetValue(0.58)
    cast.icon = cast:CreateTexture(nil, "ARTWORK")
    cast.icon:SetPoint("RIGHT", cast, "LEFT")
    cast.icon:SetTexture(136085)
    cast.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    createMarks(f)
    cast.name = font(cast, 12)
    cast.name:SetPoint("LEFT", 5, 0)
    cast.name:SetText("Regrowth")
    cast:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", 0, -2)

    function f:Show_(unit)
        local spec, set = Units.SPECS[unit], Units.Settings(unit)
        Units.Layout(self, spec, set)
        -- a wide frame with its portrait is shrunk to stay on the stage
        self:SetScale(math.min(1, 440 / (set.w + (set.portrait and set.h + 9 or 0) * 2)))
        -- on the side the real frame has it
        self.portrait:ClearAllPoints()
        self.portrait:SetPoint(spec.right and "LEFT" or "RIGHT", self, spec.right and "RIGHT" or "LEFT",
            spec.right and 3 or -3, 0)
        local r, g, b = unitColor("player")
        if unit == "target" then r, g, b = 0.72, 0.20, 0.17 end
        paintHealth(self, r, g, b)
        -- sample marks: a skull, the crown, swords and the elite dragon
        local marks = self.marks
        SetRaidTargetIconTexture(marks.marker, 8)
        marks.marker:SetShown(set.marker)
        marks.leader:SetShown(set.leader)
        marks.combat:SetShown(set.combat)
        setElite(marks.elite, ELITE.elite)
        marks.elite:SetShown(set.elite and unit ~= "player" and unit ~= "pet")
        self.health:SetMinMaxValues(0, 100)
        self.health:SetValue(72)
        if self.power then
            self.power:SetStatusBarColor(0.18, 0.50, 0.88)
            self.power:SetMinMaxValues(0, 100)
            self.power:SetValue(60)
        end
        local name = unit == "player" and UnitName("player") or spec.label
        self.name:SetText((set.level and "18 " or "") .. name)
        self.percent:SetText(set.text == "value" and "1250" or set.text == "both" and "1250 | 72%" or "72%")
        sizeCast(cast, set.w, set.castHeight)
        cast:SetShown(spec.cast ~= nil and set.cast)
        drawPortrait(self.portrait)
    end
    return f
end

-- The player and target share one row in every mode (keyboard bars, gamepad cross bar or none).
function Units.CreateSingles(pad)
    local row = -260
    for _, spec in ipairs(SINGLE) do
        local set = Units.Settings(spec.unit)
        local f = unitButton("MonraUI_" .. spec.unit, UIParent, spec.unit, set.w, set.h)
        -- the text and the power bar are always built: the player may ask for them later
        Frames.Dress(f, { power = spec.power, font = spec.font, center = spec.center, percent = true, plate = true })
        UI.Movable(f, spec.unit, spec.label, spec.x, spec.y or (row + (spec.dy or 0)),
            { width = sizeOf(spec.unit, "w", "w"), height = sizeOf(spec.unit, "h", "h") })
        RegisterUnitWatch(f)
        portrait(f, spec.right)
        if not spec.center then Frames.Badge(f.portrait) end
        watchMarks(f)
        Units.single[spec.unit] = f
        if spec.cast and spec.unit ~= "player" then
            local cast = castBar(spec.unit, set.w, set.castHeight)
            cast:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", 0, -2)
            cast.off = not set.cast
            Units.casts[spec.unit] = cast
        end
        if spec.auras then
            -- the player's own buffs nearest; on a target the debuffs
            auraRow(f, spec.unit, spec.right or false, 8, spec.right)
            auraRow(f, spec.unit, not spec.right, 10 + AURA, spec.right)
        end
        -- nothing fires when the target's target changes
        if spec.unit == "targettarget" then
            local since = 0
            f:SetScript("OnUpdate", function(self, elapsed)
                since = since + elapsed
                if since < 0.2 then return end
                since = 0
                Frames.Update(self)
            end)
        end
    end
    createCore(pad and 340 or 513, pad and -230 or -354) -- the gamepad cross is taller than the bars
    for _, spec in ipairs(SINGLE) do Units.Apply(spec.unit) end
    for _, name in ipairs({ "PlayerFrame", "TargetFrame", "FocusFrame", "PetFrame" }) do
        UI.HideGameFrame(name, true)
    end
    UI.HideGameFrame("PlayerCastingBarFrame", true)
end

function Units.SetPortraits(on)
    for unit in pairs(Units.SPECS) do Units.Settings(unit).portrait = on end
end

UI.Module("units", Units.CreateSingles)
