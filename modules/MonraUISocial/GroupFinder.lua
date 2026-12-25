-- New look: the group finder (Looking For Group, LFGParentFrame) and its three pages: listing, browsing and the who list.
-- A painted window after Guild Wars 2: a header standing above it with the eye in a ring, the side tabs on a strip
-- down its left edge, and the categories as framed paintings. Drawn with our own media and the game's art.
-- The common dressing (MonraUI/Skin.lua) takes the frames' metal and the red buttons; this file takes the rest.
local UI = MonraUI.UI
local STYLE, Skin = UI.STYLE, UI.Skin

local made = setmetatable({}, { __mode = "k" }) -- the game's region or frame -> what we made for it

local MEDIA = "Interface\\AddOns\\MonraUI\\media\\"
local GOLD = { 0.89, 0.75, 0.47 }
local CREAM = { 1, 0.945, 0.82 }
-- how far the strip of tabs stands out to the left, and the header above the window
local STRIP, RISE, HEAD = 48, 38, 64

local function mine(...)
    for i = 1, select("#", ...) do UI.Skin.Ours[select(i, ...)] = true end
end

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
    if not r or UI.Secret(r) or UI.Secret(g) or UI.Secret(b) then return end
    local grey = math.abs(r - g) < 0.06 and math.abs(g - b) < 0.06
    if grey and r > 0.2 and r < 0.7 then UI.Color(text, STYLE.dim) end
end

-- the lettering of the buttons (Back, List Group, Role Check) in its grey, disabled or not: lifted to the dim colour
local function buttonInk(frame, depth)
    if not frame or depth < 0 then return end
    for _, child in ipairs({ frame:GetChildren() }) do
        if not (child.IsForbidden and child:IsForbidden()) then
            if isType(child, "Button") and child.GetFontString then ink(child:GetFontString()) end
            buttonInk(child, depth - 1)
        end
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

-- the activity categories (Dungeons, Quests and zones ...): the game's own painting, framed, the name on it. The
-- button takes its size from the game's art, so that art only turns see-through and nothing of it is moved.
local function category(button)
    local art = button.Icon
    local ours = made[button]
    if not ours then
        ours = { panel = button:CreateTexture(nil, "BACKGROUND", nil, -6), edges = {} }
        made[button] = ours
        ours.panel:SetAllPoints(art)
        ours.hover = button:CreateTexture(nil, "HIGHLIGHT")
        ours.hover:SetTexture(MEDIA .. "stroke.tga")
        ours.hover:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 0.35)
        ours.hover:SetAllPoints(art)
        for i = 1, 4 do
            ours.edges[i] = button:CreateTexture(nil, "OVERLAY")
            ours.edges[i]:SetColorTexture(0.6, 0.6, 0.6, 0.8)
        end
        local top, bottom, left, right = ours.edges[1], ours.edges[2], ours.edges[3], ours.edges[4]
        top:SetPoint("TOPLEFT", art) top:SetPoint("TOPRIGHT", art) top:SetHeight(1)
        bottom:SetPoint("BOTTOMLEFT", art) bottom:SetPoint("BOTTOMRIGHT", art) bottom:SetHeight(1)
        left:SetPoint("TOPLEFT", art) left:SetPoint("BOTTOMLEFT", art) left:SetWidth(1)
        right:SetPoint("TOPRIGHT", art) right:SetPoint("BOTTOMRIGHT", art) right:SetWidth(1)
        mine(ours.panel, ours.hover, top, bottom, left, right)
    end
    UI.Paint(ours.panel, STYLE.panel)
    clear(button.Cover)
    clear(button.HighlightTexture)
    clear(button.GetPushedTexture and button:GetPushedTexture())
    -- a category that cannot be picked now: its painting goes grey
    local on = not button.IsEnabled or button:IsEnabled()
    if art.SetDesaturated then art:SetDesaturated(not on) end
    art:SetAlpha(on and 1 or 0.5)
    if button.Label then UI.Color(button.Label, on and CREAM or STYLE.dim) end
end

local function categories(frame, depth)
    if not frame or depth < 0 then return end
    for _, child in ipairs({ frame:GetChildren() }) do
        if not (child.IsForbidden and child:IsForbidden()) then
            if child.Cover and child.Label and child.Icon then category(child) end
            categories(child, depth - 1)
        end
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
        -- a hairline under the row, no box round it (docs/ART_DIRECTION.md)
        ours.bg:SetPoint("BOTTOMLEFT", 6, 0)
        ours.bg:SetPoint("BOTTOMRIGHT", -6, 0)
        ours.bg:SetHeight(1)
        mine(ours.bg)
    end
    ours.bg:SetColorTexture(1, 1, 1, 0.07)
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
        -- a forbidden row is not ours to touch, not even to ask whether it shows
        if not (child.IsForbidden and child:IsForbidden()) and child:IsShown() then
            row(child)
        end
    end
end

---------------------------------------------------------------------------
-- Where it stands. The game docks it at the side of the screen and again whenever another window opens: it goes to the
-- middle instead, or where it was last dragged by its header (right click there: back to the middle).
---------------------------------------------------------------------------
local dragging, placing

local function validPos(at)
    return type(at) == "table" and type(at[1]) == "number" and type(at[2]) == "number"
        and at[1] == at[1] and at[2] == at[2]
end

local function place(frame, force)
    if dragging or placing or (InCombatLockdown() and frame:IsProtected()) then return end
    local at = UI.DB().lfgAt
    if validPos(at) then
        local left, top = frame:GetLeft(), frame:GetTop()
        if not force and left and top and not UI.Secret(left) and not UI.Secret(top)
            and math.abs(left - at[1]) < 1 and math.abs(top - at[2]) < 1 then
            return
        end
        placing = true
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", at[1], at[2])
    else
        local point = frame:GetPoint(1)
        if not force and point == "CENTER" then return end
        placing = true
        frame:ClearAllPoints()
        frame:SetPoint("CENTER", UIParent, "CENTER")
    end
    placing = false
end

local function drop(frame)
    if not dragging then return end
    dragging = false
    if InCombatLockdown() then return end
    frame:StopMovingOrSizing()
    frame:SetUserPlaced(false) -- the place is kept by us, not by the game's layout file
    local left, top = frame:GetLeft(), frame:GetTop()
    if type(left) == "number" and type(top) == "number" and not UI.Secret(left) and not UI.Secret(top)
        and left == left and top == top then
        UI.DB().lfgAt = { left, top }
    end
end

local function handle(frame)
    local bar = CreateFrame("Button", nil, frame)
    bar:SetPoint("TOPLEFT", -STRIP, RISE)
    bar:SetPoint("TOPRIGHT", -44, RISE) -- the close button stays free
    bar:SetHeight(HEAD - 6)
    bar:SetFrameLevel(frame:GetFrameLevel() + 1) -- under the eye and whatever sits on the header
    bar:RegisterForDrag("LeftButton")
    bar:RegisterForClicks("RightButtonUp")
    bar:SetScript("OnDragStart", function()
        if InCombatLockdown() then return end
        dragging = true
        frame:SetMovable(true)
        frame:StartMoving()
    end)
    bar:SetScript("OnDragStop", function() drop(frame) end)
    bar:SetScript("OnHide", function() drop(frame) end)
    bar:SetScript("OnClick", function()
        UI.DB().lfgAt = nil
        place(frame, true)
    end)
end

---------------------------------------------------------------------------
-- The window's ground, the header above it and the strip of the side tabs
---------------------------------------------------------------------------
local function piece(frame, layer, sub, file, r, g, b, a)
    local t = frame:CreateTexture(nil, layer, nil, sub)
    if file then
        t:SetTexture(MEDIA .. file)
        t:SetVertexColor(r, g, b, a)
    else
        t:SetColorTexture(r, g, b, a)
    end
    mine(t)
    return t
end

local function chrome(frame)
    local ours = made[frame]
    if ours then return ours end
    ours = {}
    made[frame] = ours

    local ground = piece(frame, "BACKGROUND", -5, nil, 0.05, 0.05, 0.06, 0.98)
    ground:SetAllPoints()
    piece(frame, "BACKGROUND", -4, "paint.tga", 0.45, 0.36, 0.25, 0.22):SetAllPoints(ground)

    local strip = piece(frame, "BACKGROUND", -4, nil, 0.04, 0.04, 0.045, 0.97)
    strip:SetWidth(STRIP)
    strip:SetPoint("TOPRIGHT", frame, "TOPLEFT", 0, RISE - HEAD)
    strip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMLEFT")

    local head = piece(frame, "ARTWORK", -3, nil, 0.07, 0.06, 0.06, 1)
    head:SetPoint("TOPLEFT", -STRIP, RISE)
    head:SetPoint("TOPRIGHT", 0, RISE)
    head:SetHeight(HEAD)
    piece(frame, "ARTWORK", -2, "paint.tga", 0.6, 0.45, 0.25, 0.7):SetAllPoints(head)
    local line = piece(frame, "ARTWORK", -1, nil, GOLD[1], GOLD[2], GOLD[3], 0.6)
    line:SetPoint("BOTTOMLEFT", head)
    line:SetPoint("BOTTOMRIGHT", head)
    line:SetHeight(1)

    local ring = frame:CreateTexture(nil, "ARTWORK", nil, 2)
    ring:SetTexture(MEDIA .. "ring.tga")
    ring:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 1)
    ring:SetSize(84, 84)
    ring:SetPoint("CENTER", head, "LEFT", 21, 0)
    ours.ring = ring
    -- the game draws the resting eye as one picture with its corner frame, which is off: an eye of the game's own here,
    -- under the animation that plays while the group is listed
    local eye = frame:CreateTexture(nil, "ARTWORK", nil, 1)
    eye:SetAtlas("groupfinder-eye-single")
    eye:SetSize(46, 46)
    eye:SetPoint("CENTER", ring)
    mine(eye)

    local title = frame:CreateFontString(nil, "OVERLAY")
    title:SetFont(STANDARD_TEXT_FONT, 22, "")
    title:SetShadowOffset(1, -1)
    title:SetTextColor(CREAM[1], CREAM[2], CREAM[3])
    title:SetPoint("LEFT", head, "LEFT", 70, 0)
    title:SetText(_G.LFG_TITLE or _G.LOOKING_FOR_GROUP or "Looking For Group")
    mine(ring, title)

    -- the strip and the header stand outside the window: keep them on the screen
    frame:SetClampedToScreen(true)
    frame:SetClampRectInsets(-STRIP, 0, RISE, 0)
    handle(frame)
    return ours
end

-- The game hangs each side tab under the one before it (another addon's tab too), so moving the first moves them all.
-- The eye, which the game keeps in the corner and which answers clicks, goes into the header's ring.
local function arrange(frame, ours)
    if InCombatLockdown() then return end
    place(frame)
    local first = frame.ListingTab
    if first and ours.listingTab ~= first then
        ours.listingTab = first
        first:ClearAllPoints()
        first:SetPoint("TOPRIGHT", frame, "TOPLEFT", -1, -48)
    end
    local eye = _G.LFGParentFramePortrait
    if eye and ours.eyeFrame ~= eye then
        ours.eyeFrame = eye
        eye:ClearAllPoints()
        eye:SetPoint("CENTER", ours.ring, "CENTER")
    end
end

-- the group's comment: the game's input box border goes, a flat sunken field in its place
local function comment(box)
    if not box then return end
    for _, region in ipairs({ box:GetRegions() }) do
        if isType(region, "Texture") then clear(region) end
    end
    Skin.Plate(box, STYLE.field, 0.9, -5, STYLE.trim, 0.35)
end

---------------------------------------------------------------------------
-- The window itself
---------------------------------------------------------------------------
local PAGE_NAMES = { "LFGListingFrame", "LFGBrowseFrame", "LFGWhoListFrame" }

local function dress(frame)
    if not frame then return end
    Skin.Close(frame.CloseButton or _G.LFGParentFrameCloseButton)
    arrange(frame, chrome(frame))
    -- the header names the window: the pages' own titles go
    for _, name in ipairs(PAGE_NAMES) do
        local p = _G[name]
        if p then
            clear(p.TitleContainer)
            clear(p.TitleText)
        end
    end
    sideTab(frame.ListingTab)
    sideTab(frame.BrowsingTab)
    sideTab(frame.WhoListingTab)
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
        comment(activities.Comment)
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
        clear(who.headerBackground)
        if who.WhoSearch then Skin.PlainButton(who.WhoSearch) end
        if who.FilterDropdown then Skin.Plate(who.FilterDropdown, STYLE.field) end
        rows(who.ScrollBox)
        for _, child in ipairs(who.ScrollBox and who.ScrollBox.ScrollTarget and { who.ScrollBox.ScrollTarget:GetChildren() } or {}) do
            if not (child.IsForbidden and child:IsForbidden()) and child.InviteButton then
                Skin.PlainButton(child.InviteButton)
            end
        end
    end
    buttonInk(frame, 4)
end

-- Moved in the same instant the game docks it: waiting for the dressing's clock showed it at the side first, then
-- jumping to its place.
local function keepPlace(frame)
    hooksecurefunc(frame, "SetPoint", function() place(frame, true) end)
    frame:HookScript("OnShow", function() place(frame, true) end)
    place(frame, true)
end

UI.Module("skinsocial", function()
    Skin.When("LFGParentFrame", function() keepPlace(LFGParentFrame) end)
    UI.Skin.Window("LFGParentFrame", { tabs = true,
        primary = { "LFGListingFrame.PostButton", "LFGBrowseFrame.SendMessageButton" },
        hide = { "groupfinder-background", "groupfinder-stat-stonebg", "groupfinder-scrollline", "common-insideframe", "374155" } })
    UI.Skin.Frame("LFGParentFrame", dress)
end)
