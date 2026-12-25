-- New look: friends, guild and communities, group finder, tabard and guild papers (the work is in MonraUI/Skin.lua).
local UI = MonraUI.UI
local STYLE = UI.STYLE

-- The friends window has more of its own than the common dressing reaches: flat rows with a mark in the colour of
-- the name, tabs with a line under the one being read, a flat menu button.
local made = setmetatable({}, { __mode = "k" }) -- the game's region or frame -> what we made for it

local function clear(region)
    if region and region.SetAlpha and not MonraUI.UI.Skin.Ours[region] then region:SetAlpha(0) end
end

local function isTexture(region)
    return type(region) == "table" and region.GetObjectType and region:GetObjectType() == "Texture"
end

-- the buttons at the end of a row (travel pass, summon): the game's grey box goes; a flat square with a mark in its
-- place, dim when the button is off, lighter under the pointer
local MARKS = { travelPassButton = ">", summonButton = "+" }
local BTN_TEX_GETTERS = { "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture", "GetHighlightTexture" }
local function travel(button, ours, key)
    ours.buttons = ours.buttons or {}
    local mine = ours.buttons[key]
    if not mine then
        mine = { plate = UI.Skin.Plate(button, STYLE.panel, nil, 3), glyph = UI.Font(button, 14, "CENTER") }
        mine.glyph:SetPoint("CENTER", button, "CENTER", 0, 0)
        mine.glyph:SetText(MARKS[key])
        ours.buttons[key] = mine
    end
    for _, get in ipairs(BTN_TEX_GETTERS) do
        clear(button[get] and button[get](button))
    end
    local on = button:IsEnabled() and true or false
    local pointed = button:IsMouseOver() and true or false
    UI.Paint(mine.plate.bg, pointed and STYLE.panelHi or STYLE.panel)
    UI.Color(mine.glyph, on and STYLE.text or STYLE.dim)
end

-- a row: a flat panel, a mark in the name's colour. The game's highlight (the picked row, the hovered one) is drawn in
-- the theme's gold instead of blue; it stays the game's, so the picked row still reads at a glance.
local function row(button)
    local ours = made[button]
    if not ours then
        ours = { bg = button:CreateTexture(nil, "BACKGROUND", nil, -6), mark = button:CreateTexture(nil, "BORDER") }
        made[button] = ours
        ours.bg:SetPoint("TOPLEFT", 0, -1)
        ours.bg:SetPoint("BOTTOMRIGHT", 0, 1)
        ours.mark:SetPoint("TOPLEFT", 0, -1)
        ours.mark:SetPoint("BOTTOMLEFT", 0, 1)
        ours.mark:SetWidth(2)
        local hover = button:GetHighlightTexture()
        if hover then
            hover:ClearAllPoints()
            hover:SetAllPoints(ours.bg)
        end
    end
    clear(button.background)
    UI.Paint(ours.bg, STYLE.panel)
    UI.Skin.Band(button)
    local hover = button:GetHighlightTexture()
    if hover then
        hover:SetDesaturated(true)
        UI.Tint(hover, STYLE.accent, 0.2)
    end
    local r, g, b = button.name:GetTextColor()
    if r and not UI.Secret(r) and not UI.Secret(g) and not UI.Secret(b) then ours.mark:SetColorTexture(r, g, b, 1) end
    for key in pairs(MARKS) do
        if button[key] then travel(button[key], ours, key) end
    end
end

local function rows(list)
    for _, child in ipairs({ list:GetChildren() }) do
        if not (child.IsForbidden and child:IsForbidden()) and child:IsShown() then
            if child.background and child.name and child.GetHighlightTexture then
                row(child)
            else
                -- the lines between online and offline
                for _, region in ipairs({ child:GetRegions() }) do clear(region) end
            end
        end
    end
end

-- a tab: no box. The picked one has a gold line and light lettering; the one under the pointer a lighter panel.
local function tab(button)
    if not (button and button.LeftActive) then return end
    local common = UI.Skin.Plate(button, STYLE.panel, nil, 2)
    local line = made[button]
    if not line then
        line = button:CreateTexture(nil, "OVERLAY")
        line:SetPoint("BOTTOMLEFT", 10, 3)
        line:SetPoint("BOTTOMRIGHT", -10, 3)
        line:SetHeight(2)
        made[button] = line
    end
    -- the game's own tab art (its lit slices, its hover slices, the pink line) goes; ours is drawn instead
    local keep = { [line] = true }
    common:Each(function(t) keep[t] = true end)
    common:SetAlpha(0)
    for _, region in ipairs({ button:GetRegions() }) do
        if isTexture(region) and not keep[region] and not MonraUI.UI.Skin.Ours[region] then clear(region) end
    end
    local picked = button.LeftActive:IsShown() and true or false
    local pointed = button:IsMouseOver() and true or false
    UI.Paint(common.bg, STYLE.panelHi)
    common.bg:SetAlpha(pointed and not picked and 1 or 0)
    UI.Paint(line, STYLE.accent)
    line:SetShown(picked)
    if button.Text then UI.Color(button.Text, picked and STYLE.heading or STYLE.dim) end
end

local function friends(frame)
    for i = 1, 4 do tab(_G["FriendsFrameTab" .. i]) end
    local header = frame.FriendsTabHeader or _G.FriendsTabHeader
    if header then
        local system = header.tabSystem or header.TabSystem
        for _, child in ipairs(system and { system:GetChildren() } or {}) do
            if not (child.IsForbidden and child:IsForbidden()) then tab(child) end
        end
        local menu = header.BattlenetFrame and header.BattlenetFrame.ContactsMenuButton
        if menu then
            clear(menu:GetNormalTexture())
            clear(menu:GetPushedTexture())
            UI.Skin.Plate(menu, STYLE.panel, nil, 4)
            if menu.Icon then UI.Tint(menu.Icon, STYLE.text) end
        end
        local status = header.StatusDropdown
        if status and status.Background then
            clear(status.Background)
            UI.Skin.Plate(status, STYLE.field)
        end
    end
    local list = _G.FriendsListFrame and FriendsListFrame.ScrollBox
    local target = list and list.ScrollTarget
    if target then rows(target) end
end

UI.Module("skinsocial", function()
    UI.Skin.Window("FriendsFrame", { tabs = true, hide = { "632259" } })
    UI.Skin.Frame("FriendsFrame", friends)
    UI.Skin.Window("CommunitiesFrame", {})
    UI.Skin.Window("PVEFrame", { tabs = true })
    UI.Skin.Window("TabardFrame", {})
    UI.Skin.Window("GuildRegistrarFrame", { ink = true, hide = { "questbg" } })
    UI.Skin.Window("PetitionFrame", { ink = true, hide = { "questbg" } })
end)
