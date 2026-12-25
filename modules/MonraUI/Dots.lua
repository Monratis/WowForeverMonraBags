-- The player's damage over time: the piece of a health bar those effects are still going to take, on the target frame
-- and on the nameplates alike. When it covers the whole fill, they finish the target off.
-- The target's health and auras may be secret, so neither is calculated with: the amounts come from the player's own
-- casts and the spell's description, and the bar widget does the rest.
local UI = MonraUI.UI
local Frames = UI.Frames
local Dots = {}
UI.Dots = Dots

local EVERY = 0.2
local AMOUNT = { "([%d,]+) %a* ?damage over (%d+%.?%d*) sec", "([%d,]+) over (%d+%.?%d*) sec" }

-- damage and seconds of a description such as "... causing 140 Shadow damage over 18 sec", or nil
function Dots.Read(text)
    if type(text) ~= "string" or not text:lower():find("damage") then return nil end
    -- a finisher lists a number for every combo point: which one applies is not known
    if text:find("%d points?%s*:") then return nil end
    for _, pattern in ipairs(AMOUNT) do
        local amount, seconds = text:match(pattern)
        if amount then return tonumber((amount:gsub(",", ""))), tonumber(seconds) end
    end
end

local running = {} -- target -> spell name -> { amount, from, seconds }
local spellCache = {} -- spellID -> { name, amount, seconds } | false

-- a hidden GUID cannot be a key: then only the current target is followed
local function keyOf(unit)
    if not (unit and UnitExists(unit)) then return nil end
    local guid = UnitGUID(unit)
    -- check secret before boolean test to avoid taint errors
    if not UI.Secret(guid) then
        if not guid then return nil end
        return guid
    end
    local same = unit == "target" or (UnitIsUnit and UnitIsUnit(unit, "target"))
    if not UI.Secret(same) and same then return "target" end
end

-- what is still to come from everything running on this target
function Dots.Pending(key, now)
    local list = running[key]
    if not list then return 0 end
    local sum = 0
    for name, dot in pairs(list) do
        local left = dot.from + dot.seconds - now
        if left <= 0 then
            list[name] = nil
        else
            sum = sum + dot.amount * math.min(left / dot.seconds, 1)
        end
    end
    if not next(list) then running[key] = nil end
    return math.floor(sum)
end

local function sweep(now)
    for key, list in pairs(running) do
        for name, dot in pairs(list) do
            if dot.from + dot.seconds - now <= 0 then
                list[name] = nil
            end
        end
        if not next(list) then running[key] = nil end
    end
end

function Dots.Cast(spell, now)
    if not spell or UI.Secret(spell) or not (C_Spell and C_Spell.GetSpellDescription) then return end
    local canAttack = UnitCanAttack and UnitCanAttack("player", "target")
    if UI.Secret(canAttack) or not canAttack then return end
    -- a channel's damage stops with the channel
    if UnitChannelInfo and type((UnitChannelInfo("player"))) ~= "nil" then return end
    local key = keyOf("target")
    if not key then return end
    local info = spellCache[spell]
    if info == nil then
        local text, name = C_Spell.GetSpellDescription(spell), C_Spell.GetSpellName(spell)
        -- do not memoize unreadable secret values so we retry once readable
        if UI.Secret(text) or UI.Secret(name) or not name then return end
        local amount, seconds = Dots.Read(text)
        if amount and seconds and seconds > 0 then
            info = { name = name, amount = amount, seconds = seconds }
        else
            info = false
        end
        spellCache[spell] = info
    end
    if not info then return end
    running[key] = running[key] or {}
    running[key][info.name] = { amount = info.amount, seconds = info.seconds, from = now }
end

local views = setmetatable({}, { __mode = "k" }) -- frame -> { frame, bite, words, shown }
local driven = false

local function update(view, now)
    if not (view.frame and view.frame:IsVisible()) then
        if view.shown then
            view.bite:Hide()
            view.words:Hide()
            view.shown = false
        end
        return
    end
    local unit = view.frame.unit
    local key = keyOf(unit)
    local pending = key and Dots.Pending(key, now or GetTime()) or 0
    view.shown = pending > 0
    view.bite:SetShown(view.shown)
    if not view.shown then return view.words:Hide() end
    local health = view.frame.health
    view.bite:SetWidth(math.max(health:GetWidth(), 1))
    view.bite:SetMinMaxValues(0, UnitHealthMax(unit))
    view.bite:SetValue(pending)
    -- in words only while the game lets the health be read; the covered bar says it either way
    local left = UnitHealth(unit)
    view.words:SetShown(not UI.Secret(left) and left ~= nil and left > 0 and pending >= left)
end

local function updateAll(now)
    now = now or GetTime()
    for _, view in pairs(views) do update(view, now) end
end

local function drive()
    local driver = CreateFrame("Frame")
    driver:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    driver:RegisterEvent("PLAYER_TARGET_CHANGED")
    driver:RegisterEvent("PLAYER_REGEN_ENABLED")
    local since = 0
    local function onUpdate(self, elapsed)
        since = since + elapsed
        if since < EVERY then return end
        since = 0
        local now = GetTime()
        sweep(now)
        updateAll(now)
        -- stop ticking when no DoTs remain active
        if next(running) == nil then
            self:SetScript("OnUpdate", nil)
        end
    end
    driver:SetScript("OnEvent", function(self, event, _, _, spell)
        if event == "UNIT_SPELLCAST_SUCCEEDED" then
            Dots.Cast(spell, GetTime())
        elseif event == "PLAYER_REGEN_ENABLED" then
            wipe(running)
        else
            running.target = nil
        end
        updateAll()
        if next(running) ~= nil then
            since = 0
            self:SetScript("OnUpdate", onUpdate)
        else
            self:SetScript("OnUpdate", nil)
        end
    end)
end

-- f: a unit's bar with .health, .percent and .unit (a nameplate's unit changes, so it is read each time)
function Dots.Attach(f)
    local health = f.health
    local fill = health:GetStatusBarTexture()
    -- only as far as the health itself reaches
    local clip = CreateFrame("Frame", nil, health)
    clip:SetPoint("TOPLEFT", health)
    clip:SetPoint("BOTTOMRIGHT", fill)
    clip:SetClipsChildren(true)
    clip:SetFrameLevel(health:GetFrameLevel() + 1)
    local bite = Frames.bar(clip)
    bite.bg:Hide()
    bite:SetPoint("TOPRIGHT", fill)
    bite:SetPoint("BOTTOMRIGHT", fill)
    bite:SetReverseFill(true)
    bite:SetStatusBarColor(0.62, 0.20, 0.95, 0.90)
    bite:Hide()
    local words = Frames.font(f.percent:GetParent(), 12, "LEFT")
    words:SetPoint("LEFT", 6, 0)
    words:SetText("DoT KILL")
    words:SetTextColor(1, 0.85, 0.2)
    words:Hide()
    if not driven then
        driven = true
        drive()
    end
    views[f] = { frame = f, bite = bite, words = words, shown = false }
end
