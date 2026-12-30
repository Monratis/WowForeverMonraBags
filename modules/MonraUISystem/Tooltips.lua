-- New look: the tooltips (items, spells, units), on top of the common tooltip look in MonraUI/Skin.lua. The layout
-- is after Guild Wars 2: a flat, compact card, the icon beside a larger name, no health bar under a unit. A bar
-- down the left side in the name's colour, as on our tracker's cards.
-- The game (and other addons) still fill the lines, so everything a tooltip can hold stays.
local UI = MonraUI.UI
local STYLE, Skin = UI.STYLE, UI.Skin

local made = setmetatable({}, { __mode = "k" }) -- tooltip -> its bar; pieces already handled
local padded = setmetatable({}, { __mode = "k" }) -- tooltip -> padding already applied for this show
local barColor = setmetatable({}, { __mode = "k" }) -- tooltip -> last color applied to its bar
local WCAG = 4.5 -- the lines must reach this contrast on the tooltip's ground
local bgLum

-- WCAG contrast ratio of two colours (r, g, b)
local function lin(c)
    if c <= 0.03928 then return c / 12.92 end
    return ((c + 0.055) / 1.055) ^ 2.4
end
local function groundLum()
    if not bgLum then
        local g = STYLE.bg
        bgLum = 0.2126 * lin(g[1]) + 0.7152 * lin(g[2]) + 0.0722 * lin(g[3])
    end
    return bgLum
end
local function ratioToGround(r, g, b)
    local la = 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    local lb = groundLum()
    if la < lb then la, lb = lb, la end
    return (la + 0.05) / (lb + 0.05)
end

-- A line too dark for our ground (dim grey, dark blue) is lifted toward white until it reads. Its hue stays, so the
-- quality colours of items and the class colours of units keep their meaning.
local function legible(text)
    local r, g, b = text:GetTextColor()
    if UI.Secret(r) or not r or UI.Secret(g) or UI.Secret(b) then return end
    if ratioToGround(r, g, b) >= WCAG then return end
    for step = 1, 20 do
        local t = step * 0.05
        local nr, ng, nb = r + (1 - r) * t, g + (1 - g) * t, b + (1 - b) * t
        if ratioToGround(nr, ng, nb) >= WCAG then
            text:SetTextColor(nr, ng, nb, 1)
            return
        end
    end
end

local PAD = 2 -- beside the lines, for the bar; above and below the game's own margin is enough

local function usable(value)
    return not UI.Secret(value) and value ~= nil
end

-- A unit's name in its class colour (a player) or how it takes to us (anyone else); a player's guild steps back.
local function unitColors(tooltip, first, unit)
    if not unit then return end
    local player = UnitIsPlayer(unit)
    if not usable(player) then return end
    local color
    if player then
        local _, class = UnitClass(unit)
        color = usable(class) and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    else
        local reaction = UnitReaction(unit, "player")
        color = usable(reaction) and FACTION_BAR_COLORS and FACTION_BAR_COLORS[reaction]
    end
    if color then first:SetTextColor(color.r, color.g, color.b) end
    local name = tooltip:GetName()
    local guild = player and GetGuildInfo and GetGuildInfo(unit)
    local second = name and _G[name .. "TextLeft2"]
    if not (second and usable(guild) and guild ~= "") then return end
    local text = second:GetText()
    if usable(text) and text == guild then UI.Color(second, STYLE.dim) end
end

local function bar(tooltip)
    if not made[tooltip] then
        local t = tooltip:CreateTexture(nil, "BORDER", nil, -6)
        t:SetPoint("TOPLEFT")
        t:SetPoint("BOTTOMLEFT")
        t:SetWidth(3)
        made[tooltip] = t
    end
    return made[tooltip]
end

-- A unit's lines under its name are the small print: grey where the game wrote them plain white.
local function quiet(tooltip, lines)
    local name = tooltip:GetName()
    for i = 2, lines do
        local line = _G[name .. "TextLeft" .. i]
        if line then
            local r, g, b = line:GetTextColor()
            if usable(r) and usable(g) and usable(b) and r > 0.95 and g > 0.95 and b > 0.95 then
                UI.Color(line, STYLE.dim)
            end
        end
    end
end

-- Room for the bar beside the lines, and the bar in the name's colour. A tooltip inside another one (no
-- backdrop of its own) is left as the game lays it out.
local function layout(tooltip, first, unit)
    if not (first and tooltip.NumLines) then return end
    local slice = tooltip.NineSlice
    if slice and not slice:IsShown() then
        if made[tooltip] then made[tooltip]:Hide() end
        return
    end
    local lines = tooltip:NumLines()
    if usable(lines) and lines > 1 and unit then quiet(tooltip, lines) end
    -- GetPadding may return fewer than four values depending on the client, so apply padding at most once per show
    -- instead of calling SetPadding repeatedly from the skin polling clock.
    if tooltip.SetPadding and not padded[tooltip] then
        local right, bottom, left, top = 0, 0, 0, 0
        if tooltip.GetPadding then
            local r0, b0, l0, t0 = tooltip:GetPadding()
            if usable(r0) then right = r0 end
            if usable(b0) then bottom = b0 end
            if usable(l0) then left = l0 end
            if usable(t0) then top = t0 end
        end
        padded[tooltip] = true
        if right < PAD or left < PAD then
            tooltip:SetPadding(math.max(right, PAD), bottom, math.max(left, PAD), top)
        end
    end
    local r, g, b = first:GetTextColor()
    -- (a plain white name says nothing: a quiet grey then)
    local plain = not (usable(r) and usable(g) and usable(b)) or (r > 0.95 and g > 0.95 and b > 0.95)
    if plain then
        local edge = STYLE.edge or STYLE.border
        r, g, b = edge[1], edge[2], edge[3]
    end
    local t = bar(tooltip)
    local colorKey = r .. "," .. g .. "," .. b
    if barColor[tooltip] ~= colorKey then
        barColor[tooltip] = colorKey
        t:SetColorTexture(r, g, b, 1)
    end
    if not t:IsShown() then t:Show() end
end

-- the name a size up, for every tooltip
local function fonts()
    for object, size in pairs({ GameTooltipHeaderText = 15 }) do
        local font = _G[object]
        if font then
            local file, _, flags = font:GetFont()
            if file then font:SetFont(file, size, flags) end
        end
    end
end

-- The bar the game hangs under a unit's tooltip. Its alpha, not Hide: the game shows it again for every unit, and
-- its own code stays untouched.
local function noHealthBar(tooltip)
    local name = tooltip:GetName()
    local statusBar = tooltip.StatusBar or (name and _G[name .. "StatusBar"])
    if statusBar and statusBar.SetAlpha then statusBar:SetAlpha(0) end
end

-- "Currently Equipped" over a comparison: our plate instead of the game's label art
local function compareHeader(tooltip)
    local head = tooltip.CompareHeader
    if not head or made[head] then return end
    made[head] = true
    for _, region in ipairs({ head:GetRegions() }) do
        if region:GetObjectType() == "Texture" and not made[region] then
            made[region] = true
            region:SetAlpha(0)
        end
    end
    local plate = Skin.Plate(head, STYLE.bg, 0.97)
    made[plate.bg] = true
    for _, edge in ipairs(plate.edges) do
        made[edge] = true
        edge:SetAlpha(0)
    end
end

local function dress(frame)
    if not (frame and frame.GetRegions) then return end
    local name = frame:GetName()
    local first = name and _G[name .. "TextLeft1"]
    local unit
    if frame.GetUnit then
        local _, u = frame:GetUnit()
        unit = u
    end
    if not (usable(unit) and unit ~= "") then unit = nil end
    if first and frame.NumLines then unitColors(frame, first, unit) end
    for _, region in ipairs({ frame:GetRegions() }) do
        if region:GetObjectType() == "FontString" then legible(region) end
    end
    noHealthBar(frame)
    compareHeader(frame)
    layout(frame, first, unit)
end

-- the tooltips and the comparison tooltips beside them: each gets the same dressing
local TOOLTIPS = { "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2",
    "ItemRefShoppingTooltip1", "ItemRefShoppingTooltip2" }

local ours = {}

local function itemIcon(id)
    if C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(id) end
end

local function spellIcon(id)
    if C_Spell and C_Spell.GetSpellTexture then return (C_Spell.GetSpellTexture(id)) end
end

-- what has an icon to put beside its name, by the kind of tooltip
local ICONS = { Item = itemIcon, Toy = itemIcon, Spell = spellIcon, UnitAura = spellIcon }

-- The icon goes into the name's own text, so the game lays the tooltip out round it and no line has to be moved.
local function addIcon(tooltip, data, find)
    local name = tooltip:GetName()
    if not name then return end
    local first = _G[name .. "TextLeft1"]
    local id = data and data.id
    if not (first and id) or UI.Secret(id) then return end
    local text = first:GetText()
    if UI.Secret(text) or not text or text:find("|T", 1, true) or text:find("|A", 1, true) then return end
    local icon = find(id)
    if UI.Secret(icon) or not icon then return end
    first:SetText("|T" .. icon .. ":20:20:0:0:64:64:5:59:5:59|t " .. text)
end

-- told by the game as soon as a tooltip is filled, so the card never lags behind what it shows
local function watch()
    local processor, types = TooltipDataProcessor, Enum and Enum.TooltipDataType
    if not (processor and processor.AddTooltipPostCall) then return end
    local iconByType = {}
    if types then
        for kind, find in pairs(ICONS) do
            local key = types[kind]
            if key ~= nil then iconByType[key] = find end
        end
    end
    processor.AddTooltipPostCall(processor.AllTypes, function(tooltip, data)
        if not ours[tooltip] then return end
        local dtype = data and data.type
        if not UI.Secret(dtype) and dtype ~= nil then
            local find = iconByType[dtype]
            if find then addIcon(tooltip, data, find) end
        end
        dress(tooltip)
    end)
end

-- GearQuest Forever 1.6.0, with its rank lines switched off, does not know its own recommended enchant on a
-- comparison tooltip and writes it again after the game has sized the card: the copy hangs under it, and comes and
-- goes each time the tooltip is rebuilt. We answer for the lines it has already written.
local function enchantShown(tooltip, label)
    local name = tooltip:GetName()
    local lines = tooltip:NumLines()
    if not (name and label and usable(lines)) then return false end
    for i = 1, lines do
        local line = _G[name .. "TextLeft" .. i]
        local text = line and line:GetText()
        if usable(text) and text:find(label, 1, true) then return true end
    end
    return false
end

local mended = setmetatable({}, { __mode = "k" }) -- GearQuest's data tables already answered for

local function mendGearQuest()
    local quest = GearQuest
    local data = quest and quest.Data
    local shows = data and data.TooltipShowsGearQuest
    if type(shows) ~= "function" or mended[data] then return end
    mended[data] = true
    data.TooltipShowsGearQuest = function(self, tooltip, ...)
        if shows(self, tooltip, ...) then return true end
        if not (tooltip and tooltip.gqEnchantAdded) then return false end
        return enchantShown(tooltip, quest.L and quest.L["Recommended enchantment:"])
    end
end

UI.Module("skinsystem", function()
    mendGearQuest()
    bgLum = nil
    for _, name in ipairs(TOOLTIPS) do
        local tip = _G[name]
        if tip then
            ours[tip] = true
            if tip.HookScript then
                tip:HookScript("OnTooltipCleared", function(self) padded[self] = nil end)
                tip:HookScript("OnHide", function(self) padded[self] = nil end)
            end
        end
        UI.Skin.Frame(name, function(frame)
            if not ours[frame] then
                ours[frame] = true
                if frame.HookScript then
                    frame:HookScript("OnTooltipCleared", function(self) padded[self] = nil end)
                    frame:HookScript("OnHide", function(self) padded[self] = nil end)
                end
            end
            dress(frame)
        end)
    end
    fonts()
    watch()
end)
