-- New look: Communities, what the common dressing (MonraUI/Skin.lua) does not reach: the community column with its
-- gold filigree, flat rows with the picked one marked, the side tabs, the guild pickers, the portrait and gold insets.
local UI = MonraUI.UI
local STYLE = UI.STYLE

local made = setmetatable({}, { __mode = "k" }) -- the game's region or frame -> what we made for it

local function clear(region)
    if region and region.SetAlpha and not MonraUI.UI.Skin.Ours[region] then region:SetAlpha(0) end
end

-- a community row: flat plate, a thin accent mark on the picked one, the game's selection art gone
local function entry(button)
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
            hover:SetColorTexture(1, 1, 1, 0.07)
            hover:ClearAllPoints()
            hover:SetAllPoints(ours.bg)
        end
    end
    UI.Skin.Band(button)
    local picked = button.Selection and button.Selection:IsShown() and true or false
    clear(button.Background)
    clear(button.Selection)
    clear(button.IconRing)
    UI.Paint(ours.bg, picked and STYLE.panelHi or STYLE.panel)
    UI.Paint(ours.mark, STYLE.accent)
    ours.mark:SetShown(picked)
    for _, region in ipairs({ button:GetRegions() }) do
        if region:GetObjectType() == "FontString" then
            UI.Color(region, picked and STYLE.heading or STYLE.text)
        end
    end
end

-- every texture a frame draws itself (not its children) goes
local function bareFrame(frame)
    if not (frame and frame.GetRegions) then return end
    for _, region in ipairs({ frame:GetRegions() }) do
        if region:GetObjectType() == "Texture" then clear(region) end
    end
end

local COLUMN_ART = { "Bg", "TopFiligree", "BottomFiligree", "TLCorner", "TRCorner", "BRCorner", "BLCorner",
    "LeftBar", "RightBar", "TopBar", "BottomBar" }
local MEMBER_KEYS = { "Level", "Zone", "Rank", "Note", "GuildInfo" }
local MINMAX_KEYS = { "MaximizeButton", "MinimizeButton" }
local SIDE_TABS = { "ChatTab", "RosterTab", "GuildBenefitsTab", "GuildInfoTab", "GuildPreferredPlaySettingsTab" }
local DROPDOWNS = { "StreamDropdown", "GuildMemberListDropdown", "CommunityMemberListDropdown",
    "CommunitiesListDropdown" }
local INSET_BORDERS = { "InsetBorderTopLeft", "InsetBorderTopRight", "InsetBorderBottomLeft",
    "InsetBorderBottomRight", "InsetBorderLeft", "InsetBorderRight", "InsetBorderTop", "InsetBorderBottom" }

-- the community column: the gold filigree and border go, a flat field behind the rows
local function column(list)
    for _, key in ipairs(COLUMN_ART) do
        clear(list[key])
    end
    -- the frames inside the column (its inset, the bars and the ornaments of the list's header and footer): no art
    for _, child in ipairs({ list:GetChildren() }) do
        if child ~= list.ScrollBox and not (child.IsForbidden and child:IsForbidden()) then bareFrame(child) end
    end
    bareFrame(list)
    UI.Skin.Plate(list, STYLE.field, 0.6, nil, STYLE.trim, 0.25)
    local target = list.ScrollBox and list.ScrollBox.ScrollTarget
    for _, child in ipairs(target and { target:GetChildren() } or {}) do
        if not (child.IsForbidden and child:IsForbidden()) and child:IsShown()
            and child.Selection and child.GetHighlightTexture then
            entry(child)
        end
    end
end

-- a tab on the right edge: a flat plate, a thin line in the accent colour when it is the one being read
local function sideTab(tab)
    local plated = UI.Skin.Plate(tab, STYLE.panel, nil, 2, STYLE.border, 1)
    clear(tab.GetCheckedTexture and tab:GetCheckedTexture())
    for _, region in ipairs({ tab:GetRegions() }) do
        if region:GetObjectType() == "Texture" and region ~= tab.Icon and region ~= tab.IconOverlay then
            clear(region)
        end
    end
    local hover = tab:GetHighlightTexture()
    if hover and not made[tab] then
        made[tab] = true
        hover:SetColorTexture(1, 1, 1, 0.08)
        hover:ClearAllPoints()
        hover:SetAllPoints(plated.bg)
    end
    local picked = tab:GetChecked() and true or false
    for _, edge in ipairs(plated.edges) do UI.Paint(edge, picked and STYLE.trim or STYLE.border) end
    if tab.Icon then UI.Tint(tab.Icon, picked and STYLE.heading or STYLE.text) end
end

-- the guild and community pickers: a flat field, the arrow and the words in the theme's colours
local function picker(dropdown)
    clear(dropdown.Background)
    UI.Skin.Plate(dropdown, STYLE.field, nil, nil, STYLE.border, 1)
    if dropdown.Arrow then UI.Tint(dropdown.Arrow, STYLE.text) end
    if dropdown.Text then UI.Color(dropdown.Text, STYLE.text) end
end

-- grey lettering (an offline member, a label the game greys out) read on the dark panels: lifted to the dim colour
local function lift(text)
    if not (text and text.GetTextColor) then return end
    local r, g, b = text:GetTextColor()
    if not UI.Secret(r) and r and not UI.Secret(g) and not UI.Secret(b)
        and math.max(r, g, b) < 0.7 and math.abs(r - b) < 0.05 then
        UI.Color(text, STYLE.dim)
    end
end

-- the member rows: the offline ones are written grey by the game, their names and facts lifted
local function members(list)
    local target = list and list.ScrollBox and list.ScrollBox.ScrollTarget
    for _, row in ipairs(target and { target:GetChildren() } or {}) do
        if not (row.IsForbidden and row:IsForbidden()) and row:IsShown() then
            local name = row.NameFrame
            if name then lift(name.Name) end
            for _, key in ipairs(MEMBER_KEYS) do lift(row[key]) end
        end
    end
end

-- a button the game has turned off: its wording is lifted too (the flat plate and the game's dim state stay)
local function offButton(b)
    if b and b.IsEnabled and not b:IsEnabled() and b.GetFontString then lift(b:GetFontString()) end
end

-- the window's top-right buttons: flat, the game's arrow kept in the theme's colour
local function minMax(holder)
    for _, key in ipairs(MINMAX_KEYS) do
        local b = holder and holder[key]
        if b and b.GetNormalTexture then
            clear(b.GetPushedTexture and b:GetPushedTexture())
            clear(b.GetDisabledTexture and b:GetDisabledTexture())
            clear(b.GetHighlightTexture and b:GetHighlightTexture())
            local glyph = b:GetNormalTexture()
            UI.Skin.Plate(b, STYLE.panel, nil, 3, STYLE.border, 1)
            if glyph then
                glyph:SetDesaturated(true)
                UI.Tint(glyph, STYLE.text)
            end
        end
    end
end

local function communities(frame)
    clear(frame.PortraitOverlay) -- the round guild picture at the top left
    for _, key in ipairs(INSET_BORDERS) do
        clear(frame[key])
    end
    if frame.CommunitiesList then column(frame.CommunitiesList) end
    for _, key in ipairs(SIDE_TABS) do
        local tab = frame[key]
        if tab and tab:IsShown() then sideTab(tab) end
    end
    for _, key in ipairs(DROPDOWNS) do
        local dropdown = frame[key]
        if dropdown and dropdown:IsShown() then picker(dropdown) end
    end
    local corner = frame.MaximizeMinimizeFrame
    minMax(corner)
    minMax(corner and corner.MaxMinButtonFrame)
    if frame.ChatEditBox then clear(frame.ChatEditBox.Mid) end -- the input box's middle piece, drawn as two lines
    members(frame.MemberList)
    local controls = frame.CommunitiesControlFrame
    if controls then
        offButton(controls.GuildRecruitmentButton)
        offButton(controls.GuildControlButton)
    end
end

UI.Module("skinsocial", function()
    UI.Skin.Frame("CommunitiesFrame", communities)
end)
