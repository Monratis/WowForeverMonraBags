-- What the target frame and the nameplates agree on about effects, so the two never tell different things: crowd
-- control from anyone, the player's own debuffs, and what an enemy has on itself.
local UI = MonraUI.UI
local Auras = { CC = "HARMFUL|CROWD_CONTROL|INCLUDE_NAME_PLATE_ONLY", PURGE = "HELPFUL|RAID_PLAYER_DISPELLABLE" }
UI.Auras = Auras

-- whether the game counts this aura among those of a filter
function Auras.In(unit, id, filter)
    local ask = C_UnitAuras and C_UnitAuras.IsAuraFilteredOutByInstanceID
    if not ask then return false end
    local ok, out = pcall(ask, unit, id, filter)
    return ok and not UI.Secret(out) and out == false
end

---------------------------------------------------------------------------
-- The effects on a unit. What an effect is shows in where it stands and how big it is, the rim colour only repeats it:
--   crowd control (anyone's)  on top, in the middle, the largest
--   the player's own debuffs  below, from the left
--   the unit's own buffs      below, from the right, small; one that can be taken away is lit up
-- Times and stacks may be secret, so they are only handed to widgets.
---------------------------------------------------------------------------
local GAP, APART = 2, 10
local MEDIA = "Interface\\AddOns\\MonraUI\\media\\"
local LIT = { 0.85, 0.97, 1 }
local GROUPS = {
    { key = "cc", set = "cc", filter = Auras.CC, scale = 1.4, most = 3, color = { 1, 0.58, 0.08 } },
    { key = "mine", set = "debuffs", filter = "HARMFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY", skip = "cc", scale = 1, most = 6, color = { 0.66, 0.30, 0.95 } },
    { key = "buffs", set = "buffs", filter = "HELPFUL|INCLUDE_NAME_PLATE_ONLY", scale = 0.75, most = 4, color = { 0.22, 0.48, 0.86 } },
}

local function makeIcon(list, group)
    local icon = CreateFrame("Frame", nil, list)
    local size = math.floor(list.size * group.scale)
    icon:SetSize(size, size)
    icon.glow = icon:CreateTexture(nil, "BACKGROUND")
    icon.glow:SetTexture(MEDIA .. "glow.tga")
    icon.glow:SetBlendMode("ADD")
    icon.glow:SetVertexColor(LIT[1], LIT[2], LIT[3], 0.9)
    icon.glow:SetPoint("CENTER")
    icon.glow:SetSize(size * 2, size * 2)
    icon.glow:Hide()
    icon.texture = icon:CreateTexture(nil, "ARTWORK")
    icon.texture:SetPoint("TOPLEFT", 2, -2)
    icon.texture:SetPoint("BOTTOMRIGHT", -2, 2)
    icon.texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon.cooldown = CreateFrame("Cooldown", nil, icon, "CooldownFrameTemplate")
    icon.cooldown:SetAllPoints(icon.texture)
    icon.cooldown:SetReverse(true)
    -- the seconds are written below, the same on every client
    if icon.cooldown.SetHideCountdownNumbers then icon.cooldown:SetHideCountdownNumbers(true) end
    local top = CreateFrame("Frame", nil, icon)
    top:SetAllPoints()
    top:SetFrameLevel(icon.cooldown:GetFrameLevel() + 2)
    icon.rim = UI.Border(top)
    for k, edge in ipairs(icon.rim) do
        if k <= 2 then edge:SetHeight(2) else edge:SetWidth(2) end
    end
    icon.time = UI.Font(top, math.max(9, math.floor(size * 0.5)), "CENTER")
    icon.time:SetPoint("CENTER", 0, 0)
    icon.count = UI.Font(top, 10, "RIGHT")
    icon.count:SetPoint("BOTTOMRIGHT", 0, 0)
    return icon
end

local function iconAt(list, group, i)
    local pool = list.icons[group.key]
    pool[i] = pool[i] or makeIcon(list, group)
    return pool[i]
end

local function dressIcon(icon, group, lit)
    lit = lit and true or false
    -- an icon keeps its group, so only being lit or not changes its rim
    if icon.lit ~= lit then
        icon.lit = lit
        local c = lit and LIT or group.color
        for _, edge in ipairs(icon.rim) do edge:SetColorTexture(c[1], c[2], c[3], 1) end
        icon.glow:SetShown(lit)
    end
    icon:Show()
end

local function fill(icon, unit, aura, group, lit)
    local id = aura.auraInstanceID
    icon.texture:SetTexture(aura.icon)
    local counted, count = pcall(C_UnitAuras.GetAuraApplicationDisplayCount, unit, id, 2)
    -- in combat these values are secret: comparing or testing one is an error, only its type may be asked
    if counted and type(count) ~= "nil" then icon.count:SetText(count) else icon.count:SetText("") end
    local timed, duration = pcall(C_UnitAuras.GetAuraDuration, unit, id)
    -- an effect with no end has no time and no sweep
    local endless = not UI.Secret(aura.duration) and aura.duration == 0
    if timed and not endless and type(duration) ~= "nil" then
        icon.duration = duration
        icon.cooldown:SetCooldownFromDurationObject(duration)
    else
        icon.duration = nil
        icon.cooldown:Clear()
        icon.time:SetText("")
    end
    dressIcon(icon, group, lit)
end

-- puts the shown icons of every group in their places; `counts` is how many each group shows
local function arrange(list, counts)
    local size = list.size
    local buff, big = math.floor(size * 0.75), math.floor(size * 1.4)
    for _, group in ipairs(GROUPS) do
        local pool, shown = list.icons[group.key], counts[group.key]
        for i = shown + 1, #pool do
            pool[i].duration = nil
            pool[i]:Hide()
        end
    end
    local mine, buffs, control = counts.mine, counts.buffs, counts.cc
    local used = list.used
    used.cc, used.mine, used.buffs = control, mine, buffs
    local width = list.width or list:GetParent():GetWidth()
    local hidden = UI.Secret(width)
    -- every aura event comes through here: the icons only move when what places them changed
    local last = list.laid
    if not hidden and last.width == width and last.size == size and last.mine == mine and last.buffs == buffs
        and last.cc == control then
        return
    end
    last.size, last.mine, last.buffs, last.cc, last.width = size, mine, buffs, control, nil
    local need = mine * (size + GAP) + buffs * (buff + GAP) + (mine > 0 and buffs > 0 and APART or 0)
    -- a width the game hides cannot be compared: it goes to the widget as it is, and nothing is remembered
    if hidden then
        list:SetSize(width, size)
    else
        last.width = width
        list:SetSize(math.max(width, need), size)
    end
    for i = 1, mine do
        local icon = list.icons.mine[i]
        icon:ClearAllPoints()
        icon:SetPoint("BOTTOMLEFT", (i - 1) * (size + GAP), 0)
    end
    for i = 1, buffs do
        local icon = list.icons.buffs[i]
        icon:ClearAllPoints()
        icon:SetPoint("BOTTOMRIGHT", -(i - 1) * (buff + GAP), 0)
    end
    local up = (mine > 0 or buffs > 0) and size + 4 or 0
    for i = 1, control do
        local icon = list.icons.cc[i]
        icon:ClearAllPoints()
        icon:SetPoint("BOTTOM", list, "BOTTOM", (i - (control + 1) / 2) * (big + GAP), up)
    end
end

local function tick(list)
    local any = false
    for _, group in ipairs(GROUPS) do
        local pool = list.icons[group.key]
        for i = 1, list.used[group.key] do
            local icon = pool[i]
            if icon.duration and icon:IsShown() then
                local rem = icon.duration:GetRemainingDuration()
                if type(rem) ~= "nil" then
                    any = true
                    icon.time:SetFormattedText("%.0f", rem)
                end
            end
        end
    end
    if not any then list:SetScript("OnUpdate", nil) end
end

-- Prefer C_UnitAuras.GetUnitAuras (what Blizzard uses in WoW Forever 16001) and fall back to GetAuraDataByIndex.
local function readAuras(unit, filter, most, skip)
    local out = {}
    local listAll = C_UnitAuras and C_UnitAuras.GetUnitAuras
    if listAll then
        local ok, data = pcall(listAll, unit, filter)
        if ok and type(data) == "table" then
            for i = 1, #data do
                local aura = data[i]
                if aura and not (skip and skip(aura)) then
                    out[#out + 1] = aura
                    if #out >= most then break end
                end
            end
            return out
        end
    end
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if not get then return out end
    local index = 0
    while #out < most do
        index = index + 1
        local ok, aura = pcall(get, unit, index, filter)
        if not ok or not aura then break end
        if not (skip and skip(aura)) then
            out[#out + 1] = aura
        end
    end
    return out
end

-- show: the switches { cc, debuffs, buffs, dispel }; without it everything is shown
local function refresh(list, unit, show)
    -- nothing to show and nothing shown, as on a friend's plate at each of its aura events
    local used = list.used
    if not unit and list.laid.width and used.cc + used.mine + used.buffs == 0 then return end
    local counts, hasTimed = { cc = 0, mine = 0, buffs = 0 }, false
    local rawExists = unit and UnitExists(unit)
    local exists = unit ~= nil and (UI.Secret(rawExists) or rawExists == true)
    local hostile = exists and UnitCanAttack("player", unit)
    hostile = not UI.Secret(hostile) and hostile == true or false
    local dispel = hostile and (not show or show.dispel)
    for _, group in ipairs(GROUPS) do
        local shown = 0
        if exists and (not show or show[group.set]) then
            local skip = group.skip and (not show or show.cc) and function(aura)
                -- what stands among the crowd control is not said twice, unless that group is switched off
                return Auras.In(unit, aura.auraInstanceID, Auras.CC)
            end or nil
            local found = readAuras(unit, group.filter, group.most, skip)
            for i = 1, #found do
                local aura = found[i]
                shown = shown + 1
                local icon = iconAt(list, group, shown)
                fill(icon, unit, aura, group, group.key == "buffs" and dispel and Auras.In(unit, aura.auraInstanceID, Auras.PURGE))
                if icon.duration then hasTimed = true end
            end
        end
        counts[group.key] = shown
    end
    arrange(list, counts)
    if hasTimed then
        tick(list)
        list:SetScript("OnUpdate", list.onUpdate)
    else
        list:SetScript("OnUpdate", nil)
    end
end

-- made-up effects for the settings preview: { group key = { { picture, seconds, lit }, ... } }
local function sample(list, effects, show)
    local counts = { cc = 0, mine = 0, buffs = 0 }
    for _, group in ipairs(GROUPS) do
        for i, effect in ipairs((not show or show[group.set]) and effects[group.key] or {}) do
            local icon = iconAt(list, group, i)
            icon.texture:SetTexture(effect[1])
            icon.time:SetText(effect[2] or "")
            icon.count:SetText("")
            icon.duration = nil
            icon.cooldown:Clear()
            dressIcon(icon, group, effect[3] and (not show or show.dispel))
            counts[group.key] = i
        end
    end
    arrange(list, counts)
end

-- size: of the player's own debuffs, the others follow from it; width: nil for that of the parent.
-- Anchor it by its bottom; list:Refresh(unit, show) fills it.
function Auras.List(parent, size, width)
    local list = CreateFrame("Frame", nil, parent)
    list:SetSize(width or size, size)
    list.size, list.width = size, width
    list.icons = { cc = {}, mine = {}, buffs = {} }
    -- how many icons of each group are in use, and what they were last placed by
    list.used, list.laid = { cc = 0, mine = 0, buffs = 0 }, {}
    list.Refresh, list.Sample = refresh, sample
    local since = 0
    list.onUpdate = function(self, elapsed)
        since = since + elapsed
        -- whole seconds are written: five looks a second are enough
        if since < 0.2 then return end
        since = 0
        tick(self)
    end
    return list
end

-- new sizes after the player changed them: the icons are made again at the next fill
function Auras.Resize(list, size, width)
    if list.size ~= size then
        for _, pool in pairs(list.icons) do
            for _, icon in ipairs(pool) do icon:Hide() end
            wipe(pool)
        end
        list.used.cc, list.used.mine, list.used.buffs = 0, 0, 0
    end
    -- the next fill places the icons again
    list.laid.width = nil
    list.size, list.width = size, width
    list:SetSize(width or size, size)
end
