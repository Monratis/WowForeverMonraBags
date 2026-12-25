-- New look: the group finder (Looking For Group, LFGParentFrame) and its three pages: listing, browsing and the who list.
-- The common dressing (MonraUI/Skin.lua) takes the frames' metal and the red buttons; this file takes the rest: the
-- side tabs, the stone header and the inset art of each page, and the rows of the lists.
local UI = MonraUI.UI
local STYLE, Skin = UI.STYLE, UI.Skin

local made = setmetatable({}, { __mode = "k" }) -- the game's region or frame -> what we made for it

local function clear(region)
    if region and region.SetAlpha and not MonraUI.UI.Skin.Ours[region] then region:SetAlpha(0) end
end

local function isType(object, kind)
    return type(object) == "table" and object.GetObjectType and object:GetObjectType() == kind
end

-- ink on the lists: the game's grey (disabled, secondary) is too dark on our panels; it takes the theme's dim colour
local function ink(text)
    if not isType(text, "FontString") then return end
    local r, g, b = text:GetTextColor()
    if not r or UI.Secret(r) then return end
    local grey = math.abs(r - g) < 0.06 and math.abs(g - b) < 0.06
    if grey and r > 0.2 and r < 0.7 then UI.Color(text, STYLE.dim) end
end

-- the lettering of the buttons (Back, List Group, Role Check) in its grey, disabled or not: lifted to the dim colour
local function buttonInk(frame, depth)
    if not frame or depth < 0 then return end
    for _, child in ipairs({ frame:GetChildren() }) do
        if isType(child, "Button") and child.GetFontString then ink(child:GetFontString()) end
        buttonInk(child, depth - 1)
    end
end

---------------------------------------------------------------------------
-- The side tabs down the right edge: a flat plate each, the picked one lit and lined in the trim colour
---------------------------------------------------------------------------
local function sideTab(tab)
    if tab and tab.SelectedTexture and tab.Icon then Skin.SideTab(tab) end
end

---------------------------------------------------------------------------
-- The header and insets of a page: the portrait frame's stone and gold bars go, the list sits on a flat panel
---------------------------------------------------------------------------
local BART = { "NineSlice", "Bg", "BackgroundArt", "TopTileStreaks", "PortraitContainer", "BarTop", "BarMiddle", "Border", "CustomBG" }

local function insetOf(inset)
    if not inset then return end
    for _, key in ipairs({ "CustomBG", "Border", "Bg", "NineSlice" }) do clear(inset[key]) end
    Skin.Plate(inset, STYLE.field, 0.6, nil, STYLE.trim, 0.25)
end

local function page(frame)
    if not frame then return end
    for _, key in ipairs(BART) do clear(frame[key]) end
    clear(frame.DividerFrame and frame.DividerFrame.Divider)
    insetOf(frame.Inset)
    if frame.Inset and frame.Inset.Bg then clear(frame.Inset.Bg) end
    if frame.CloseButton then Skin.Close(frame.CloseButton) end
end

-- a band of our own under a game region (its picture stays off): the header of a page
local function band(region, color)
    if not region or not region.GetParent then return end
    local ours = made[region]
    if not ours then
        ours = { bg = region:GetParent():CreateTexture(nil, "BACKGROUND", nil, -7) }
        made[region] = ours
        ours.bg:SetAllPoints(region)
    end
    UI.Paint(ours.bg, color)
    for _, child in ipairs({ region:GetRegions() }) do clear(child) end
end

-- the activity categories (Dungeons, Quests and zones ...): the picture of each goes, a flat panel with the name on it
local function category(button)
    for _, key in ipairs({ "Icon", "Cover" }) do clear(button[key]) end
    local ours = made[button]
    if not ours then
        ours = { bg = button:CreateTexture(nil, "BACKGROUND", nil, -6) }
        made[button] = ours
        ours.bg:SetPoint("TOPLEFT", 0, -1)
        ours.bg:SetPoint("BOTTOMRIGHT", 0, 1)
    end
    UI.Paint(ours.bg, STYLE.panel)
    local hover = button.HighlightTexture
    if hover and hover.SetColorTexture then UI.Paint(hover, STYLE.panelHi, 0.6) end
    if button.Label then UI.Color(button.Label, STYLE.heading) end
    UI.Skin.Band(button)
end

local function categories(frame, depth)
    if not frame or depth < 0 then return end
    for _, child in ipairs({ frame:GetChildren() }) do
        if child.Cover and child.Label then category(child) end
        categories(child, depth - 1)
    end
end

-- a separator of the game (a glowing scroll line): its picture goes, a 1 px line of the trim colour stays in its place
local function rule(region)
    if not region or not region.GetParent then return end
    clear(region)
    local ours = made[region]
    if not ours then
        ours = region:GetParent():CreateTexture(nil, "ARTWORK")
        made[region] = ours
        ours:SetPoint("LEFT", region, "LEFT")
        ours:SetPoint("RIGHT", region, "RIGHT")
        ours:SetHeight(1)
    end
    UI.Paint(ours, STYLE.trim, 0.5)
end

---------------------------------------------------------------------------
-- The rows of a list (activities to pick, search results): a flat row, the selection in the trim colour
---------------------------------------------------------------------------
local function rowBackground(row)
    local ours = made[row]
    if not ours then
        ours = { bg = row:CreateTexture(nil, "BACKGROUND", nil, -6) }
        made[row] = ours
        ours.bg:SetPoint("TOPLEFT", 0, -1)
        ours.bg:SetPoint("BOTTOMRIGHT", 0, 1)
    end
    UI.Paint(ours.bg, STYLE.panel)
    return ours
end

local function row(child)
    if not isType(child, "Frame") and not isType(child, "Button") then return end
    local ours = rowBackground(child)
    clear(child.ResultBG)
    clear(child.Background)
    local hover = child.Highlight or (child.GetHighlightTexture and child:GetHighlightTexture())
    if hover and hover.SetColorTexture then UI.Paint(hover, STYLE.panelHi, 0.6) end
    local selected = child.Selected
    if selected and selected.SetVertexColor then UI.Tint(selected, STYLE.trim, 1) end
    -- the group's heading (its font is the header of the list) is gold; the activities under it are body text
    local name = child.NameButton and child.NameButton.Name
    if name and name.SetTextColor then
        local font = name.GetFontObject and name:GetFontObject()
        if font and font == _G.LFGActivityHeader then
            UI.Color(name, STYLE.heading)
            UI.Skin.Heading(child, name)
        elseif font and font == _G.LFGActivityEntryTrivial then
            UI.Color(name, STYLE.dim)
        else
            UI.Color(name, STYLE.text)
        end
    elseif child.Name then
        ink(child.Name)
    end
    if child.Level then ink(child.Level) end
    UI.Skin.Band(child)
    if ours then ours.bg:SetShown(child:IsShown() and true or false) end
end

local function rows(box)
    if not (box and box.ScrollTarget) then return end
    for _, child in ipairs({ box.ScrollTarget:GetChildren() }) do
        if child.IsForbidden and child:IsForbidden() then
            -- not ours to touch
        elseif child:IsShown() then
            row(child)
        end
    end
end

---------------------------------------------------------------------------
-- The window itself
---------------------------------------------------------------------------
local function dress(frame)
    if not frame then return end
    Skin.Close(frame.CloseButton or _G.LFGParentFrameCloseButton)
    local selected = frame.selectedTab
    sideTab(frame.ListingTab, selected == 1)
    sideTab(frame.BrowsingTab, selected == 2)
    sideTab(frame.WhoListingTab, selected == 3)
    -- the eye of the portrait: its gold ring (groupfinder-eye-frame) off, the eye stays
    local eye = _G.LFGParentFramePortrait
    if eye then clear(eye.texture) end
    -- the header band over the role buttons: our own flat panel, the game's picture off
    band(_G.LFGListingFrame and _G.LFGListingFrame.RolesSection, STYLE.bar)
    page(_G.LFGListingFrame)
    page(_G.LFGBrowseFrame)
    page(_G.LFGWhoListFrame)
    categories(_G.LFGListingFrame, 3)
    local activities = _G.LFGListingFrame and _G.LFGListingFrame.ActivityView
    if activities then
        rule(activities.BarTop)
        rule(activities.BarMiddle)
    end
    rows(activities and activities.ScrollBox)
    rows(_G.LFGBrowseFrame and _G.LFGBrowseFrame.ScrollBox)
    -- the who list: the stone header, the gold corners of its inset and the list art off; its buttons flat
    local who = _G.LFGWhoListFrame
    if who then
        clear(who.BackgroundArt)
        clear(who.insideFrame)
        clear(who.BarTop)
        clear(who.BarMiddle)
        band(who.headerBackground, STYLE.bar)
        if who.WhoSearch then Skin.PlainButton(who.WhoSearch) end
        if who.FilterDropdown then Skin.Plate(who.FilterDropdown, STYLE.field) end
        rows(who.ScrollBox)
        for _, child in ipairs(who.ScrollBox and who.ScrollBox.ScrollTarget and { who.ScrollBox.ScrollTarget:GetChildren() } or {}) do
            if child.InviteButton then Skin.PlainButton(child.InviteButton) end
        end
    end
    buttonInk(frame, 4)
end

UI.Module("skinsocial", function()
    UI.Skin.Window("LFGParentFrame", { tabs = true,
        hide = { "groupfinder-background", "groupfinder-stat-stonebg", "groupfinder-scrollline", "common-insideframe", "374155" } })
    UI.Skin.Frame("LFGParentFrame", dress)
end)
