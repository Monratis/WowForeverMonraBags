-- What the target frame and the nameplates agree on about effects, so the two never tell different things: crowd
-- control from anyone, the player's own debuffs, and what an enemy has on itself.
local UI = MonraUI.UI
local Auras = {}
UI.Auras = Auras

---------------------------------------------------------------------------
-- The effects on a unit. What an effect is shows in where it stands and how big it is, the rim colour only repeats it:
--   crowd control (anyone's)  on top, in the middle, the largest
--   the player's own debuffs  below, from the left
--   the unit's own buffs      after them, small; one that can be taken away is lit up
-- An addon may not read a unit's auras in a fight, so the game's aura containers show them: they are told which to
-- show, and every button is dressed once, when the game makes it. It may not be touched later.
---------------------------------------------------------------------------
local GAP, APART = 2, 10
local MEDIA = "Interface\\AddOns\\MonraUI\\media\\"
local LIT = { 0.85, 0.97, 1 }
local SCALE = { cc = 1.4, mine = 1, buffs = 0.75 }
local COLOR = { cc = { 1, 0.58, 0.08 }, mine = { 0.66, 0.30, 0.95 }, buffs = { 0.22, 0.48, 0.86 } }
local MOST = { cc = 3, mine = 6, buffs = 4 }

-- INCLUDE_NAME_PLATE_ONLY: without it the game leaves out some of the player's own effects
local CC = "HARMFUL|CROWD_CONTROL|INCLUDE_NAME_PLATE_ONLY"
local MINE = "HARMFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY"
local BUFFS = "HELPFUL|INCLUDE_NAME_PLATE_ONLY"

-- An effect of half an hour or more, like the bonus experience one, is nothing to act on: the corner by the map
-- shows it, the unit frames do not. A time the game hides cannot be judged, so what was judged once is remembered.
local LASTING = 1800
local lasting = {}
function Auras.Lasting(aura)
    local id, duration = aura.auraInstanceID, aura.duration
    if not UI.Secret(duration) and type(duration) == "number" then
        local long = duration >= LASTING
        if not UI.Secret(id) and id then lasting[id] = long or nil end
        return long
    end
    return not UI.Secret(id) and id ~= nil and lasting[id] == true
end

local function iconSize(list, kind)
    return math.floor(list.size * SCALE[kind])
end

-- the parts of one icon on a frame of ours or on a button of the game's
local function dress(icon, size, color, lit)
    icon:SetSize(size, size)
    if lit then
        local glow = icon:CreateTexture(nil, "BACKGROUND")
        glow:SetTexture(MEDIA .. "glow.tga")
        glow:SetBlendMode("ADD")
        glow:SetVertexColor(LIT[1], LIT[2], LIT[3], 0.9)
        glow:SetPoint("CENTER")
        glow:SetSize(size * 2, size * 2)
    end
    icon.texture = icon:CreateTexture(nil, "ARTWORK")
    icon.texture:SetPoint("TOPLEFT", 2, -2)
    icon.texture:SetPoint("BOTTOMRIGHT", -2, 2)
    icon.texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon.cooldown = CreateFrame("Cooldown", nil, icon, "CooldownFrameTemplate")
    icon.cooldown:SetAllPoints(icon.texture)
    icon.cooldown:SetReverse(true)
    -- the seconds are our own text, the same on every client
    icon.cooldown:SetHideCountdownNumbers(true)
    local top = CreateFrame("Frame", nil, icon)
    top:SetAllPoints()
    top:SetFrameLevel(icon.cooldown:GetFrameLevel() + 2)
    local c = lit and LIT or color
    for k, edge in ipairs(UI.Border(top)) do
        edge:SetColorTexture(c[1], c[2], c[3], 1)
        if k <= 2 then edge:SetHeight(2) else edge:SetWidth(2) end
    end
    icon.time = UI.Font(top, math.max(12, math.floor(size * 0.65)), "CENTER")
    icon.time:SetPoint("CENTER", 0, 0)
    icon.count = UI.Font(top, 10, "RIGHT")
    icon.count:SetPoint("BOTTOMRIGHT", 0, 0)
end

---------------------------------------------------------------------------
-- Live effects
---------------------------------------------------------------------------
-- Time as on the game's buffs: bare seconds, then "2m" from 90 seconds and "2h" from 90 minutes, rounded up. The
-- game's own formatter for these buttons writes a unit after the seconds too.
local formatter
local function durationText()
    if formatter == nil then
        formatter = false
        if C_StringUtil and C_StringUtil.CreateNumericRuleFormatter then
            local up = Enum.NumericRuleFormatRounding.Up
            local made = C_StringUtil.CreateNumericRuleFormatter()
            local ok = pcall(made.SetBreakpoints, made, {
                { threshold = 0, format = "%d", step = 1, rounding = up },
                { threshold = 90, format = "%dm", step = 60, rounding = up, components = { { div = 60 } } },
                { threshold = 5401, format = "%dh", step = 3600, rounding = up, components = { { div = 3600 } } },
            })
            formatter = ok and made
        end
    end
    return formatter and { textFormatter = formatter } or {}
end
Auras.DurationText = durationText

local function addGroup(container, list, key, kind, filter, options)
    local size = iconSize(list, kind)
    local lit = options and options.lit
    container:AddAuraGroup(key, filter, {
        maxFrameCount = MOST[kind],
        sortMethod = options and options.sortMethod,
        candidateFilters = options and options.candidateFilters,
        layout = { elementSpacing = GAP, groupSpacing = APART },
        initializeFrame = function(button)
            -- a click goes through to the unit underneath
            -- an error here would lose the whole batch of buttons, so what the game may refuse is only tried
            pcall(button.SetMouseClickEnabled, button, false)
            dress(button, size, COLOR[kind], lit)
            button:SetIcon(button.texture)
            button:SetDurationCooldown(button.cooldown)
            if not pcall(button.SetDurationText, button, button.time, durationText()) then
                pcall(button.SetDurationText, button, button.time, {})
            end
            button:SetApplicationCount(button.count, {})
        end,
    })
end

local function container(list, point, y)
    local c = CreateFrame("AuraContainer", nil, list, "CustomAuraContainerTemplate")
    c:SetPoint(point, list, point, 0, y)
    c:SetSize(1, 1)
    c:SetFlowLayoutAnchorPoint("BOTTOMLEFT")
    c:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection.Right, AnchorUtil.FlowDirection.Up)
    return c
end

local function build(list)
    local row = container(list, "BOTTOMLEFT", 0)
    -- on a nameplate only what the game itself counts as the player's own there, as its plates and others do
    addGroup(row, list, "mine", "mine", MINE, {
        sortMethod = AuraContainerSortMethod.ImportantOnly,
        candidateFilters = list.personal and { nameplateShowPersonal = true } or nil,
    })
    addGroup(row, list, "purge", "buffs", BUFFS .. "|RAID_PLAYER_DISPELLABLE", { lit = true })
    addGroup(row, list, "buffs", "buffs", BUFFS)
    local top
    if list.beside then
        -- next to the plate, growing away from it: nothing above it to run into
        top = container(list, "LEFT", 0)
        top:ClearAllPoints()
        top:SetPoint("LEFT", list.beside, "LEFT", 0, 0)
    else
        -- anchored by its bottom middle, it stays centred however many it holds
        top = container(list, "BOTTOM", list.size + 4)
    end
    addGroup(top, list, "cc", "cc", CC)
    row:SetEnabled(false)
    top:SetEnabled(false)
    list.live = { row = row, cc = top, size = list.size }
    return list.live
end

local function watch(c, unit)
    c:SetUnit(unit)
    c:SetEnabled(true)
    -- the same token may stand for another unit now
    c:UpdateAllAuras()
end

-- unit: nil to show nothing; show: the switches { cc, debuffs, buffs, dispel }, without it everything is shown.
-- The containers follow the unit's effects by themselves: this is only for another unit or other switches.
local function refresh(list, unit, show)
    list.unit, list.show = unit, show
    for _, icons in pairs(list.icons) do
        for _, icon in pairs(icons) do icon:Hide() end
    end
    local live = list.live
    if not unit then
        if live then
            live.row:SetEnabled(false)
            live.cc:SetEnabled(false)
        end
        return
    end
    live = live or build(list)
    list:SetSize(list.width or list:GetParent():GetWidth(), list.size)

    local cc = not show or show.cc
    local buffs = not show or show.buffs
    local hostile = UnitCanAttack("player", unit)
    local dispel = not UI.Secret(hostile) and hostile and (not show or show.dispel) and true or false
    local row = live.row
    -- what stands among the crowd control is not said twice, unless that group is switched off
    row:SetAuraGroupFilterString("mine", cc and MINE .. "|!CROWD_CONTROL" or MINE)
    row:SetAuraGroupFilterString("buffs", dispel and BUFFS .. "|!RAID_PLAYER_DISPELLABLE" or BUFFS)
    row:SetAuraGroupEnabled("mine", (not show or show.debuffs) and true or false)
    row:SetAuraGroupEnabled("purge", buffs and dispel and true or false)
    row:SetAuraGroupEnabled("buffs", buffs and true or false)
    live.cc:SetAuraGroupEnabled("cc", cc and true or false)
    watch(row, unit)
    watch(live.cc, unit)
end

---------------------------------------------------------------------------
-- The settings preview
---------------------------------------------------------------------------
local function sampleIcon(list, kind, i, lit)
    local pool = list.icons[kind]
    -- a lit icon is dressed differently, so it is one of its own
    local key = lit and -i or i
    local icon = pool[key]
    if not icon then
        icon = CreateFrame("Frame", nil, list)
        dress(icon, iconSize(list, kind), COLOR[kind], lit)
        pool[key] = icon
    end
    return icon
end

-- made-up effects: { group = { { picture, seconds, lit }, ... } }, placed as the live ones stand
local function sample(list, effects, show)
    refresh(list, nil)
    list:SetSize(list.width or list:GetParent():GetWidth(), list.size)
    local x, up = 0, 0
    for _, kind in ipairs({ "mine", "buffs" }) do
        local switch = kind == "mine" and "debuffs" or kind
        local size = iconSize(list, kind)
        local shown = (not show or show[switch]) and effects[kind] or {}
        if x > 0 and #shown > 0 then x = x + APART - GAP end
        for i, effect in ipairs(shown) do
            local icon = sampleIcon(list, kind, i, effect[3] and (not show or show.dispel))
            icon.texture:SetTexture(effect[1])
            icon.time:SetText(effect[2] or "")
            icon:ClearAllPoints()
            icon:SetPoint("BOTTOMLEFT", x, 0)
            icon:Show()
            x = x + size + GAP
            up = list.size + 4
        end
    end
    local control = (not show or show.cc) and effects.cc or {}
    local big = iconSize(list, "cc")
    for i, effect in ipairs(control) do
        local icon = sampleIcon(list, "cc", i)
        icon.texture:SetTexture(effect[1])
        icon.time:SetText(effect[2] or "")
        icon:ClearAllPoints()
        if list.beside then
            icon:SetPoint("LEFT", list.beside, "LEFT", (i - 1) * (big + GAP), 0)
        else
            icon:SetPoint("BOTTOM", list, "BOTTOM", (i - (#control + 1) / 2) * (big + GAP), up)
        end
        icon:Show()
    end
end

-- makes the containers ahead of their first unit, so a pull does not start with building them
function Auras.Prepare(list)
    if not list.live then build(list) end
end

-- size: of the player's own debuffs, the others follow from it; width: nil for that of the parent.
-- Anchor it by its bottom; list:Refresh(unit, show) fills it. list.beside, set before the first fill, is a point the
-- crowd control starts from instead of standing on top.
function Auras.List(parent, size, width)
    local list = CreateFrame("Frame", nil, parent)
    list:SetSize(width or size, size)
    list.size, list.width = size, width
    list.icons = { cc = {}, mine = {}, buffs = {} }
    list.Refresh, list.Sample = refresh, sample
    return list
end

-- New sizes after the player changed them: a dressed button keeps its size, so everything is made again. The game
-- never frees the buttons, so the live ones wait until the size rests (a slider reports every step on its way).
local resized, turn = {}, 0

local function remake()
    for list in pairs(resized) do
        local live = list.live
        if live and live.size ~= list.size then
            local unit, show = list.unit, list.show
            refresh(list, nil)
            list.live = nil
            if unit then refresh(list, unit, show) else build(list) end
        end
    end
    wipe(resized)
end

function Auras.Resize(list, size, width)
    local changed = list.size ~= size
    list.size, list.width = size, width
    list:SetSize(width or size, size)
    if not changed then return end
    for _, pool in pairs(list.icons) do
        for _, icon in pairs(pool) do icon:Hide() end
        wipe(pool)
    end
    if not list.live then return end
    resized[list] = true
    turn = turn + 1
    local mine = turn
    C_Timer.After(0.3, function()
        if mine == turn then UI.Try(remake) end
    end)
end
