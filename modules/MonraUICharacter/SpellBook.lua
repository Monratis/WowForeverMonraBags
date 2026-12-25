-- New look: the SpellBook page of the player spells window (the common dressing is in MonraUI/Skin.lua).
-- Flat rows for the spells, the game's red divider under each heading becomes a thin gold line, the category tabs
-- lose their gold ring and glow. Only art: the game's lists, clicks and controller cursor are left as they are.
local UI = MonraUI.UI
local STYLE = UI.STYLE

local made = setmetatable({}, { __mode = "k" }) -- game region/frame -> what we made for it

local function clear(region)
    if region and region.SetAlpha and not MonraUI.UI.Skin.Ours[region] then region:SetAlpha(0) end
end

-- a spell's row: the game's soft backplate goes, a flat panel shows the row and is a little brighter under the pointer
local function spell(item)
    local ours = made[item]
    if not ours then
        ours = { bg = item:CreateTexture(nil, "BACKGROUND", nil, -7) }
        made[item] = ours
        ours.bg:SetPoint("TOPLEFT", 0, -2)
        ours.bg:SetPoint("BOTTOMRIGHT", 0, 2)
    end
    clear(item.Backplate)
    local pointed = item.Button and item.Button.IsMouseOver and item.Button:IsMouseOver()
    UI.Paint(ours.bg, STYLE.panel, pointed and 1 or 0.6)
    -- the icon's ring is the game's gold: greyed and set in the theme's line colour, the icon itself stays in colour
    local ring = item.Button and item.Button.Border
    if ring then
        ring:SetDesaturated(true)
        UI.Tint(ring, STYLE.trim, 0.8)
    end

    local text = item.TextContainer
    if text then
        -- a spell not yet learned is dim but still readable on the panel
        if text.Name then UI.Color(text.Name, item.isUnlearned and STYLE.dim or STYLE.text) end
        if text.SubName then UI.Color(text.SubName, STYLE.dim) end
        if text.RequiredLevel then UI.Color(text.RequiredLevel, STYLE.dim) end
    end
end

-- a heading (the category's name): the red divider is replaced by a thin gold line under the name
local function heading(header)
    clear(header.Border)
    clear(header.Backplate)
    local ours = made[header]
    if not ours then
        ours = header:CreateTexture(nil, "ARTWORK")
        made[header] = ours
        ours:SetHeight(1)
    end
    ours:ClearAllPoints()
    if header.Text then
        ours:SetPoint("TOPLEFT", header.Text, "BOTTOMLEFT", 8, -6)
    else
        ours:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 0, 0)
    end
    ours:SetWidth(math.max(0, (header:GetWidth() or 0) - 92))
    UI.Paint(ours, STYLE.trim, 0.8)
    if header.Text then
        UI.Color(header.Text, STYLE.heading)
        UI.Skin.Heading(header, header.Text)
    end
end

-- a category tab (an icon): the gold ring and its glow go; the one being read gets the theme's accent line under it
-- (as the friends window does) and is in colour, the others are greyed
local function category(tab)
    for _, region in ipairs({ tab:GetRegions() }) do
        local art = region.GetAtlas and region:GetAtlas()
        if type(art) == "string" and art:lower():find("spellbook-tab-frame", 1, true) then clear(region) end
    end
    local ours = made[tab]
    if not ours then
        ours = tab:CreateTexture(nil, "OVERLAY")
        made[tab] = ours
        ours:SetPoint("BOTTOMLEFT", 4, -3)
        ours:SetPoint("BOTTOMRIGHT", -4, -3)
        ours:SetHeight(2)
    end
    local picked = tab.IsSelected and tab:IsSelected() and true or false
    UI.Paint(ours, STYLE.accent)
    ours:SetShown(picked)
    if tab.Icon then
        tab.Icon:SetDesaturated(not picked)
        tab.Icon:SetAlpha(picked and 1 or 0.7)
    end
end

local function dress(frame)
    local book = frame.SpellBookFrame
    if not (book and book:IsShown()) then return end
    local system = book.CategoryTabSystem
    for _, tab in ipairs(system and { system:GetChildren() } or {}) do
        if not (tab.IsForbidden and tab:IsForbidden()) then category(tab) end
    end
    local paged = book.PagedSpellsFrame
    if paged and paged.EnumerateFrames then
        for _, item in paged:EnumerateFrames() do
            if item:IsShown() then
                if item.spellBookItemInfo then
                    spell(item)
                elseif item.Border and item.Text then
                    heading(item)
                end
            end
        end
    end
end

UI.Module("skinchar", function()
    UI.Skin.Frame("PlayerSpellsFrame", dress)
end)
