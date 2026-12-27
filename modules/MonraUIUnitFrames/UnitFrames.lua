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

-- the player's own, under the middle of the screen: short, whatever the bars below it span
local CAST_WIDTH = 250

local function updateCast(cb)
    if cb.off then return cb:Hide() end
    local unit = cb.unit
    local channel = false
    local name, _, icon, startMs, endMs = UnitCastingInfo(unit)
    if type(name) == "nil" then
        name, _, icon, startMs, endMs = UnitChannelInfo(unit)
        channel = true
    end
    if type(name) == "nil" then return cb:Hide() end
    cb.name:SetText(name)
    cb.icon:SetTexture(icon)
    cb.channel, cb.duration, cb.from, cb.to = channel, nil, nil, nil
    local get = channel and UnitChannelDuration or UnitCastingDuration
    if get and cb.SetTimerDuration then
        cb.duration = get(unit)
        if cb.duration then
            local direction = Enum.StatusBarTimerDirection
            cb:SetTimerDuration(cb.duration, Enum.StatusBarInterpolation.Immediate,
                channel and direction.RemainingTime or direction.ElapsedTime)
        end
    end
    -- the game may have no duration to give although it has the function for it
    if not cb.duration and type(startMs) ~= "nil" and type(endMs) ~= "nil"
        and not UI.Secret(startMs) and not UI.Secret(endMs) then
        cb.from, cb.to = startMs / 1000, endMs / 1000
        cb:SetMinMaxValues(0, cb.to - cb.from)
    end
    -- nothing to count: the last cast's seconds must not stay
    if not cb.duration and not cb.to then cb.time:SetText("") end
    cb.textTimer = 1
    cb:Show()
end

local function tickCast(cb, elapsed)
    cb.textTimer = (cb.textTimer or 0) + (elapsed or 0)
    local updateText = cb.textTimer >= 0.08
    if updateText then cb.textTimer = 0 end
    if cb.duration then
        if updateText then cb.time:SetFormattedText("%.1f", cb.duration:GetRemainingDuration()) end
    elseif cb.to then
        local left = math.max(cb.to - GetTime(), 0)
        cb:SetValue(cb.channel and left or (cb.to - cb.from - left))
        if updateText then cb.time:SetFormattedText("%.1f", left) end
    end
end

local function sizeCast(cb, width, height)
    cb:SetSize(width - height - 3, height)
    cb.icon:SetSize(height, height)
    if cb.spark then cb.spark:SetSize(12, height * 2) end -- the preview's bar has none
end

local function castBar(unit, width, height)
    local cb = bar(UIParent)
    cb.unit = unit
    cb:SetStatusBarColor(0.86, 0.63, 0.2)
    Frames.plate(cb)
    border(cb)
    local fill = cb:GetStatusBarTexture()
    -- a spark at the head of the fill
    local spark = cb:CreateTexture(nil, "ARTWORK", nil, 3)
    spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
    spark:SetBlendMode("ADD")
    spark:SetPoint("CENTER", fill, "RIGHT")
    spark:SetSize(12, height * 2)
    cb.spark = spark
    -- the spell's picture in a frame of its own beside the bar
    cb.icon = cb:CreateTexture(nil, "ARTWORK")
    cb.icon:SetPoint("RIGHT", cb, "LEFT", -3, 0)
    local frame = cb:CreateTexture(nil, "BACKGROUND", nil, -8)
    frame:SetPoint("TOPLEFT", cb.icon, -1, 1)
    frame:SetPoint("BOTTOMRIGHT", cb.icon, 1, -1)
    frame:SetColorTexture(0, 0, 0, 0.95)
    cb.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    cb.name = font(cb, 12)
    cb.name:SetPoint("LEFT", 5, 0)
    cb.name:SetPoint("RIGHT", -34, 0)
    cb.time = font(cb, 12, "RIGHT")
    cb.time:SetPoint("RIGHT", -5, 0)
    sizeCast(cb, width, height)
    cb:Hide()
    for _, event in ipairs(CAST_EVENTS) do pcall(cb.RegisterUnitEvent, cb, event, unit) end
    if unit == "target" then cb:RegisterEvent("PLAYER_TARGET_CHANGED") end
    if unit == "focus" then cb:RegisterEvent("PLAYER_FOCUS_CHANGED") end
    cb:SetScript("OnEvent", updateCast)
    cb:SetScript("OnUpdate", tickCast)
    updateCast(cb)
    return cb
end

---------------------------------------------------------------------------
-- One redraw a frame
---------------------------------------------------------------------------
-- Effects and power change several times within one frame: each owner is redrawn once, at the frame's end.
local stale = {} -- owner -> its redraw
local flusher = CreateFrame("Frame")
flusher:Hide()
flusher:SetScript("OnUpdate", function(self)
    self:Hide()
    for owner, redraw in pairs(stale) do
        stale[owner] = nil
        redraw(owner)
    end
end)

local function later(owner, redraw)
    stale[owner] = redraw
    flusher:Show()
end

-- at once, e.g. on a new target: the last one's effects must not be seen on it
local function now(owner, redraw)
    stale[owner] = nil
    redraw(owner)
end

---------------------------------------------------------------------------
-- Buffs and debuffs over a frame
---------------------------------------------------------------------------
local AURA, PER_ROW = 24, 8

local function auraIcon(row, i)
    local icon = row.icons[i]
    if icon then return icon end
    icon = CreateFrame("Frame", nil, row)
    icon:SetSize(row.size, row.size)
    icon:SetPoint(row.fromRight and "BOTTOMRIGHT" or "BOTTOMLEFT", (i - 1) * (row.size + 2) * (row.fromRight and -1 or 1), 0)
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
    local unit, shown, index = row.unit, 0, 0
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    while get and shown < row.count and UnitExists(unit) do
        index = index + 1
        local ok, aura = pcall(get, unit, index, row.filter)
        if not ok or not aura then break end
        if not UI.Auras.Lasting(aura) then
            shown = shown + 1
            local icon = auraIcon(row, shown)
            icon.texture:SetTexture(aura.icon)
            local id = aura.auraInstanceID
            local counted, count = pcall(C_UnitAuras.GetAuraApplicationDisplayCount, unit, id, 2)
            if counted and type(count) ~= "nil" then icon.count:SetText(count) else icon.count:SetText("") end
            local timed, duration = pcall(C_UnitAuras.GetAuraDuration, unit, id)
            if timed and duration then icon.cooldown:SetCooldownFromDurationObject(duration) else icon.cooldown:Clear() end
            icon:Show()
        end
    end
    for i = shown + 1, #row.icons do row.icons[i]:Hide() end
end

local function auraRow(f, unit, harmful, y, fromRight)
    local row = CreateFrame("Frame", nil, f)
    row.size, row.count = AURA, PER_ROW
    row.filter = harmful and "HARMFUL" or "HELPFUL"
    row:SetSize(row.count * (row.size + 2), row.size)
    row:SetPoint(fromRight and "BOTTOMRIGHT" or "BOTTOMLEFT", f, fromRight and "TOPRIGHT" or "TOPLEFT", 0, y)
    row.unit, row.harmful, row.fromRight, row.icons = unit, harmful, fromRight, {}
    row:RegisterUnitEvent("UNIT_AURA", unit)
    row:RegisterEvent("PLAYER_ENTERING_WORLD")
    if unit == "target" then row:RegisterEvent("PLAYER_TARGET_CHANGED") end
    row:SetScript("OnEvent", function(self, event)
        if event == "UNIT_AURA" then return later(self, updateAuras) end
        now(self, updateAuras)
    end)
    updateAuras(row)
end

---------------------------------------------------------------------------
-- The middle: what the player's own frame does not show, and the player's cast bar
---------------------------------------------------------------------------
local ORB, ORB_GAP, ORBS = 18, 6, 5
local MANA_HEIGHT = 8
local ORB_ART = "Interface\\AddOns\\MonraUIUnitFrames\\media\\orb"

-- Five seconds after mana is spent, spirit starts to restore it again. A spark runs along each mana bar meanwhile.
local REGEN_WAIT = 5

local function spentMana(spell)
    if UI.Secret(spell) or not spell then return false end
    local costs = C_Spell and C_Spell.GetSpellPowerCost and C_Spell.GetSpellPowerCost(spell)
    for _, cost in ipairs(costs or {}) do
        -- a cost the game hides is taken as paid
        if type(cost.type) ~= "nil" and not UI.Secret(cost.type) and cost.type == 0
            and (UI.Secret(cost.cost) or (type(cost.cost) ~= "nil" and cost.cost > 0)) then
            return true
        end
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
            local on = part < 1 and s.target:IsVisible() and (not s.target.showsMana or s.target.showsMana())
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
-- keeps while a form shows rage or energy. They hang under the player's frame, the mana bar as wide as its bars.
local function createResources()
    local width = ORBS * ORB + (ORBS - 1) * ORB_GAP
    local block = CreateFrame("Frame", nil, UIParent)
    block:SetSize(width, MANA_HEIGHT + 2 + ORB)

    local combo = CreateFrame("Frame", nil, block)
    combo:SetSize(width, ORB)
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
    mana:SetHeight(MANA_HEIGHT)
    mana:SetPoint("TOPLEFT")
    mana:SetPoint("TOPRIGHT")
    mana:SetStatusBarColor(0.18, 0.50, 0.88)
    border(mana)

    local druid = select(2, UnitClass("player")) == "DRUID"
    local POWER_EVENTS = { "UNIT_POWER_UPDATE", "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER" }
    local listening = false
    local function update()
        local _, token = UnitPowerType("player")
        local known = type(token) ~= "nil" and not UI.Secret(token)
        -- rogues, and druids as cats
        local showCombo = known and token == "ENERGY" or false
        local showMana = druid and known and token ~= "MANA" or false
        combo:SetShown(showCombo)
        if showCombo then
            -- without a mana bar the orbs move up against the frame
            combo:SetPoint("TOP", 0, showMana and -(MANA_HEIGHT + 2) or -2)
            -- (the count may be secret: never asked whether it is there)
            local count
            if GetComboPoints then count = GetComboPoints("player", "target") else count = UnitPower("player", 4) end
            for _, p in ipairs(points) do p:SetValue(count) end
        end
        mana:SetShown(showMana)
        if showMana then
            mana:SetMinMaxValues(0, UnitPowerMax("player", 0))
            mana:SetValue(UnitPower("player", 0))
        end
        -- power is only heard while something here shows it; most classes never do
        local wanted = showCombo or showMana
        if wanted ~= listening then
            listening = wanted
            for _, event in ipairs(POWER_EVENTS) do
                if wanted then
                    block:RegisterUnitEvent(event, "player")
                else
                    block:UnregisterEvent(event)
                end
            end
        end
    end
    block:RegisterUnitEvent("UNIT_DISPLAYPOWER", "player")
    block:RegisterEvent("PLAYER_TARGET_CHANGED")
    block:RegisterEvent("PLAYER_ENTERING_WORLD")
    -- one change of power is told by more than one event: they make one redraw
    block:SetScript("OnEvent", function(self, event)
        if event == "UNIT_POWER_UPDATE" or event == "UNIT_POWER_FREQUENT" or event == "UNIT_MAXPOWER" then
            return later(self, update)
        end
        now(self, update)
    end)
    update()
    block.mana = mana
    return block
end

local function createCore(width, top)
    local resources = createResources()
    local player = Units.single.player
    -- "resources", not the old "combo": a place saved while it floated on its own must not keep it apart
    UI.Movable(resources, "resources", "Combo points and mana", 0, top - 11, {
        stick = function(frame)
            -- one line up: the two borders make one
            frame:SetPoint("TOPLEFT", player, "BOTTOMLEFT", 0, 1)
            frame:SetPoint("TOPRIGHT", player, "BOTTOMRIGHT", 0, 1)
        end })
    local own = player.power
    if own then
        own.showsMana = function()
            local _, token = UnitPowerType("player")
            return type(token) ~= "nil" and not UI.Secret(token) and token == "MANA"
        end
        regenSparks(own, resources.mana)
    else
        regenSparks(resources.mana)
    end
    local cast = castBar("player", CAST_WIDTH, Units.Settings("player").castHeight)
    cast.width = CAST_WIDTH
    cast.off = not Units.Settings("player").cast
    Units.casts.player = cast
    UI.Movable(cast, "playercast", "Cast bar", 13, top - 44)
end

---------------------------------------------------------------------------
-- The single frames
---------------------------------------------------------------------------
local SINGLE = {
    { unit = "player", label = "Player", x = -260, w = 188, h = 52, power = 8, text = "percent", font = 14, auras = true,
        cast = 26, level = true },
    { unit = "target", label = "Target", x = 260, w = 188, h = 52, power = 8, text = "percent", font = 14, cast = 18,
        level = true, auras = true, right = true },
    -- under the target's cast bar, right side
    { unit = "targettarget", label = "Target of target", x = 305, y = -332, w = 120, h = 32, center = true },
    -- the player's frame in small, hanging under it until placed elsewhere
    { unit = "pet", label = "Pet", x = -285, dy = -50, w = 134, h = 39, power = 5, text = "percent", font = 12,
        under = "player" },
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
    -- once: the narrower player and target also where the old default was stored; a width the player chose stays
    if not db.slim then
        db.slim = true
        for _, key in ipairs({ "player", "target" }) do
            local old = db.frames[key]
            if old and old.w == 260 then old.w = Units.SPECS[key].w end
        end
    end
    -- once: a little narrower again; only a width still at the last default moves
    if not db.slimmer then
        db.slimmer = true
        for key, width in pairs({ player = 210, target = 210, pet = 150 }) do
            local old = db.frames[key]
            if old and old.w == width then old.w = Units.SPECS[key].w end
        end
    end
    -- once: a pet frame nobody resized is the old plain strip; it takes the new small copy of the player's
    if not db.petCopy then
        db.petCopy = true
        local old = db.frames.pet
        if old and old.w == 120 and old.h == 32 then db.frames.pet = nil end
    end
    -- once: the player's level shows by default now, also where the old "off" was stored; switched off later, it stays
    if not db.playerLevel then
        db.playerLevel = true
        if db.frames.player then db.frames.player.level = true end
    end
    local set = db.frames[unit] or {}
    db.frames[unit] = set
    for key, value in pairs(defaults(Units.SPECS[unit])) do
        if set[key] == nil then set[key] = value end
    end
    return set
end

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
    Frames.Badge(f.portrait)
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
        local badge = self.portrait.badge
        local showBadge = (set.level and set.portrait and not spec.center) and true or false
        if badge then
            badge:ClearAllPoints()
            badge:SetPoint("CENTER", self.portrait, spec.right and "BOTTOMRIGHT" or "BOTTOMLEFT",
                spec.right and -9 or 9, 9)
            badge.text:SetText("18")
            if unit == "target" then
                badge.text:SetTextColor(1, 0.5, 0.25)
                if badge.rim then badge.rim:SetVertexColor(1, 0.5, 0.25) end
            else
                badge.text:SetTextColor(0.96, 0.87, 0.67)
                if badge.rim then badge.rim:SetVertexColor(1, 1, 1) end
            end
            badge:SetShown(showBadge)
        end
        local name = unit == "player" and UnitName("player") or spec.label
        if set.level and not showBadge then
            self.name:SetText((unit == "target" and "|cffff804018|r " or "18 ") .. name)
        else
            self.name:SetText(name)
        end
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
        local host = spec.under and Units.single[spec.under]
        UI.Movable(f, spec.unit, spec.label, spec.x, spec.y or (row + (spec.dy or 0)),
            { width = sizeOf(spec.unit, "w", "w"), height = sizeOf(spec.unit, "h", "h"),
                stick = host and function(frame) frame:SetPoint("TOPLEFT", host, "BOTTOMLEFT", 12, -18) end })
        RegisterUnitWatch(f)
        portrait(f, spec.right)
        if not spec.center then Frames.Badge(f.portrait, spec.right) end
        watchMarks(f)
        Units.single[spec.unit] = f
        if spec.unit == "target" then UI.Dots.Attach(f) end
        if spec.cast and spec.unit ~= "player" then
            local cast = castBar(spec.unit, set.w, set.castHeight)
            cast:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", 0, -2)
            cast.off = not set.cast
            Units.casts[spec.unit] = cast
        end
        if spec.unit == "target" then
            -- the target's effects, laid out as on its nameplate
            local list = UI.Auras.List(f, 26)
            list:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 0, 6)
            list:RegisterEvent("PLAYER_TARGET_CHANGED")
            list:RegisterEvent("PLAYER_ENTERING_WORLD")
            list:RegisterUnitEvent("UNIT_FACTION", "target")
            list:SetScript("OnEvent", function(self) self:Refresh("target") end)
            list:Refresh("target")
        elseif spec.auras then
            -- debuffs nearest; the player's own buffs are already in the corner by the map
            auraRow(f, spec.unit, true, 8, spec.right)
        end
        -- nothing fires when the target's target changes
        if spec.unit == "targettarget" then
            local since, lastGuid, lastHp, lastMax, lastName, lastExists = 0
            f:SetScript("OnUpdate", function(self, elapsed)
                since = since + elapsed
                if since < 0.2 then return end
                since = 0
                local exists = UnitExists("targettarget")
                if not UI.Secret(exists) then
                    if not exists then
                        if lastExists ~= false then
                            lastExists, lastGuid, lastHp, lastMax, lastName = false, nil, nil, nil, nil
                            Frames.Update(self)
                        end
                        return
                    end
                    local guid = UnitGUID and UnitGUID("targettarget")
                    local hp = UnitHealth("targettarget")
                    local maxHp = UnitHealthMax("targettarget")
                    local name = UnitName("targettarget")
                    if not UI.Secret(guid) and not UI.Secret(hp) and not UI.Secret(maxHp) and not UI.Secret(name) then
                        if lastExists == true and lastGuid == guid and lastHp == hp and lastMax == maxHp
                            and lastName == name then
                            return
                        end
                        lastExists, lastGuid, lastHp, lastMax, lastName = true, guid, hp, maxHp, name
                    else
                        lastExists = nil
                    end
                else
                    lastExists = nil
                end
                Frames.Update(self)
            end)
        end
    end
    UI.CreateXP()
    createCore(pad and 340 or 513, pad and -230 or -354) -- the gamepad cross is taller than the bars
    for _, spec in ipairs(SINGLE) do Units.Apply(spec.unit) end
    for _, name in ipairs({ "PlayerFrame", "TargetFrame", "FocusFrame", "PetFrame" }) do
        UI.HideGameFrame(name, true)
    end
    UI.HideGameFrame("PlayerCastingBarFrame", true)
end

function Units.SetPortraits(on)
    for unit, spec in pairs(Units.SPECS) do
        Units.Settings(unit).portrait = on and not spec.center and spec.unit ~= "focus" or false
    end
end

UI.Module("units", Units.CreateSingles)
