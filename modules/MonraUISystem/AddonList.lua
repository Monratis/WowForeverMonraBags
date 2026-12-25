-- New look: AddonList, what the common dressing (MonraUI/Skin.lua) does not reach.
local UI = MonraUI.UI
local STYLE, Skin = UI.STYLE, UI.Skin

-- The list is the game's and so is its cursor: only the art changes. The game colours each row's name by its state
-- (gold loadable, red faulty, grey off) and writes it again on every update, so each look maps those three colours to
-- the theme's own and keeps the rest.
local made = setmetatable({}, { __mode = "k" }) -- the game's region or frame -> what we made for it

local function clear(region)
    if region and region.SetAlpha and not MonraUI.UI.Skin.Ours[region] then region:SetAlpha(0) end
end

-- the state a name is in, from the colour the game gave it (nil: already ours, or not one of the three)
local function stateOf(text)
    local r, g, b = text:GetTextColor()
    if UI.Secret(r) or not r or UI.Secret(g) or UI.Secret(b) then return nil end
    if r > 0.98 and g > 0.7 and g < 0.88 and b < 0.03 then return "loadable" end
    if r > 0.98 and g < 0.2 and b < 0.2 then return "faulty" end
    if math.abs(r - 0.5) < 0.02 and math.abs(g - r) < 0.02 and math.abs(b - r) < 0.02 then return "off" end
    return nil
end

local NAME = {
    loadable = function() return STYLE.text end,
    faulty = function() return STYLE.bad end,
    off = function() return STYLE.dim end,
}

-- a row's own highlight (the game's hover and the controller's focus): flat, in the accent, still clearly there
local function highlight(row)
    local ours = made[row] or {}
    made[row] = ours
    if ours.hover then return end
    ours.hover = true
    local light = row.GetHighlightTexture and row:GetHighlightTexture()
    if light then
        light:ClearAllPoints()
        light:SetAllPoints(row)
        UI.Paint(light, STYLE.accent, 0.2)
    end
end

local ARROW_GETTERS = { "GetNormalTexture", "GetPushedTexture" }

-- a category: a band of the panel colour behind its gold heading, its arrow in the heading colour
local function category(row)
    highlight(row)
    local ours = made[row]
    if not ours.band then
        ours.band = row:CreateTexture(nil, "BACKGROUND", nil, -6)
        ours.band:SetPoint("TOPLEFT", 0, -1)
        ours.band:SetPoint("BOTTOMRIGHT", 0, 1)
        UI.Paint(ours.band, STYLE.panel)
    end
    local arrow = row.CollapseExpand
    if arrow then
        for _, get in ipairs(ARROW_GETTERS) do
            local tex = arrow[get] and arrow[get](arrow)
            if tex then
                tex:SetDesaturated(true)
                UI.Tint(tex, STYLE.heading)
            end
        end
    end
    if row.Title then
        UI.Color(row.Title, STYLE.heading)
        Skin.Heading(row, row.Title)
    end
end

-- an addon row: its name in the theme's colour for its state, the status in the dim colour, the reload note in the
-- bad colour
local function entry(row)
    highlight(row)
    Skin.Band(row)
    local title = row.Title
    if title then
        local state = stateOf(title)
        if state then UI.Color(title, NAME[state]()) end
    end
    if row.Status then UI.Color(row.Status, STYLE.dim) end
    if row.Reload then UI.Color(row.Reload, STYLE.bad) end
end

-- a check box, drawn like everywhere else
local function box(check)
    if check and check.GetCheckedTexture then Skin.Check(check) end
end

-- the thin metal line under the usage figures: ours, one pixel in the border colour
local function divider(performance)
    local old = performance and performance.Divider
    if not old then return end
    clear(old)
    local ours = made[old]
    if not ours then
        ours = performance:CreateTexture(nil, "BACKGROUND", nil, -6)
        made[old] = ours
        ours:SetPoint("LEFT", performance, "LEFT", 0, 0)
        ours:SetPoint("RIGHT", performance, "RIGHT", 0, 0)
        ours:SetPoint("BOTTOM", performance, "BOTTOM", 0, 5)
        ours:SetHeight(1)
        UI.Paint(ours, STYLE.border)
    end
end

local function rows(list)
    for _, child in ipairs({ list:GetChildren() }) do
        if not (child.IsForbidden and child:IsForbidden()) then
            if child.CollapseExpand then
                category(child)
            elseif child.Enabled and child.Title then
                box(child.Enabled)
                entry(child)
            end
        end
    end
end

local function dress(frame)
    divider(frame.Performance)
    box(frame.ForceLoad)
    local search = frame.SearchBox
    if search and search.Instructions then UI.Color(search.Instructions, STYLE.dim) end
    local target = frame.ScrollBox and frame.ScrollBox.ScrollTarget
    if target then rows(target) end
end

UI.Module("skinsystem", function()
    UI.Skin.Frame("AddonList", dress)
end)
