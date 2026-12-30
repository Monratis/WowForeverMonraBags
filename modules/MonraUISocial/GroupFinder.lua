-- New look: the group finder (Looking For Group, LFGParentFrame) and its three pages: listing, browsing and the who list.
-- Painted like the game menu: a torn canvas, the title on a stroke of gold with the eye in a ring, the three pages as
-- strokes under it, categories as paintings on ink and every group on a stroke of its own. The game's frames stay the
-- game's: they are only moved, resized and dressed. The common dressing (MonraUI/Skin.lua) takes the small controls.
local UI = MonraUI.UI
local STYLE, Skin = UI.STYLE, UI.Skin

local made = setmetatable({}, { __mode = "k" }) -- the game's region or frame -> what we made for it

local MEDIA = "Interface\\AddOns\\MonraUI\\media\\"
local GOLD = { 0.89, 0.75, 0.47 }
local CREAM = { 1, 0.945, 0.82 }
local MUTED = { 0.63, 0.6, 0.53 }
-- how far the canvas stands above the window (the compact title + icon tabs), and the ring of the eye to its left
local RISE, SIDE = 54, 16
-- GW2 UI's lettering when it is installed (never shipped with us), else the game's
local HEADLINE = { "Interface\\AddOns\\GW2_UI\\fonts\\headlines.ttf", "Fonts\\MORPHEUS.TTF" }
local BODY = { "Interface\\AddOns\\GW2_UI\\fonts\\menomonia.ttf" }
local OTHER_SCRIPTS = { ruRU = true, koKR = true, zhCN = true, zhTW = true }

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
    if UI.Secret(r) or not r or UI.Secret(g) or UI.Secret(b) then return end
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
-- The header and insets of a page: the portrait frame's stone and gold bars go, the list sits on a flat panel
---------------------------------------------------------------------------
local BART = { "NineSlice", "Bg", "BackgroundArt", "TopTileStreaks", "PortraitContainer", "BarTop", "BarMiddle", "Border", "CustomBG" }

local function insetOf(inset)
    if not inset then return end
    for _, key in ipairs({ "CustomBG", "Border", "Bg", "NineSlice" }) do clear(inset[key]) end
end

local function page(frame)
    if not frame then return end
    for _, key in ipairs(BART) do clear(frame[key]) end
    clear(frame.DividerFrame and frame.DividerFrame.Divider)
    insetOf(frame.Inset)
    if frame.Inset and frame.Inset.Bg then clear(frame.Inset.Bg) end
    if frame.CloseButton then Skin.Close(frame.CloseButton) end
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
    if InCombatLockdown() and frame:IsProtected() then return end
    frame:StopMovingOrSizing()
    frame:SetUserPlaced(false) -- the place is kept by us, not by the game's layout file
    local left, top = frame:GetLeft(), frame:GetTop()
    if type(left) == "number" and type(top) == "number" and not UI.Secret(left) and not UI.Secret(top)
        and left == left and top == top then
        UI.DB().lfgAt = { left, top }
    end
end



local function locked(f)
    return InCombatLockdown() and f:IsProtected()
end

local function face(text, size, list, color)
    if not text or not text.SetFont then return end
    local set = false
    if not OTHER_SCRIPTS[GetLocale()] then
        for _, file in ipairs(list) do
            local ok, done = pcall(text.SetFont, text, file, size, "")
            if ok and done ~= false then set = true break end
        end
    end
    if not set then text:SetFont(STANDARD_TEXT_FONT, size, "") end
    text:SetShadowColor(0, 0, 0, 0.9)
    text:SetShadowOffset(1, -1)
    if color then text:SetTextColor(color[1], color[2], color[3]) end
end

local function piece(frame, layer, sub, file, r, g, b, a)
    local t = frame:CreateTexture(nil, layer, nil, sub)
    if file then
        t:SetTexture(MEDIA .. file)
        t:SetVertexColor(r or 1, g or 1, b or 1, a or 1)
    else
        t:SetColorTexture(r, g, b, a)
    end
    mine(t)
    return t
end

local function words(parent, size, list, color, justify)
    local text = parent:CreateFontString(nil, "OVERLAY")
    face(text, size, list, color)
    text:SetJustifyH(justify or "CENTER")
    text:SetWordWrap(false)
    mine(text)
    return text
end

local function at(region, point, to, x, y)
    region:ClearAllPoints()
    region:SetPoint(point, to, point, x, y)
end

-- from the window's top left corner to the middle of the region
local function centre(region, to, x, y)
    region:ClearAllPoints()
    region:SetPoint("CENTER", to, "TOPLEFT", x, y)
end

---------------------------------------------------------------------------
-- The canvas, the title with its eye, and the handle it is dragged by
---------------------------------------------------------------------------
local function handle(frame)
    local bar = CreateFrame("Button", nil, frame)
    bar:SetPoint("TOPLEFT", 0, RISE)
    bar:SetPoint("TOPRIGHT", -48, RISE) -- the close button stays free
    bar:SetHeight(RISE - 12)
    bar:SetFrameLevel(frame:GetFrameLevel() + 1) -- under the eye
    bar:RegisterForDrag("LeftButton")
    bar:RegisterForClicks("RightButtonUp")
    bar:SetScript("OnDragStart", function()
        if locked(frame) then return end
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
    return bar
end

local function chrome(frame)
    local ours = made[frame]
    if ours then return ours end
    ours = {}
    made[frame] = ours

    local canvas = piece(frame, "BACKGROUND", -8, "canvas.tga")
    canvas:SetPoint("TOPLEFT", 0, RISE)
    canvas:SetPoint("BOTTOMRIGHT")
    local warm = piece(frame, "BACKGROUND", -5, "paint.tga", 0.67, 0.55, 0.37, 0.12)
    warm:SetPoint("TOPLEFT", 0, RISE)
    warm:SetPoint("BOTTOMRIGHT")
    local wash = piece(frame, "BACKGROUND", -4, "wash.tga", 1, 0.84, 0.59, 0.95)
    wash:SetPoint("TOPLEFT", 5, 50)
    wash:SetPoint("TOPRIGHT", -32, 50)
    wash:SetHeight(48)
    local line = piece(frame, "BACKGROUND", -3, nil, GOLD[1], GOLD[2], GOLD[3], 0.6)
    line:SetPoint("TOPLEFT", 20, 4)
    line:SetPoint("TOPRIGHT", -20, 4)
    line:SetHeight(1)

    local ring = piece(frame, "ARTWORK", 2, "ring.tga")
    ring:SetSize(56, 56)
    ring:SetPoint("CENTER", frame, "TOPLEFT", 28, 30)
    ours.ring = ring
    -- the game draws the resting eye as one picture with its corner frame, which is off: an eye of the game's own
    -- here, under the animation that plays while the group is listed
    local eye = frame:CreateTexture(nil, "ARTWORK", nil, 1)
    eye:SetAtlas("groupfinder-eye-single")
    eye:SetSize(35, 35)
    eye:SetPoint("CENTER", ring)
    mine(eye)

    local title = words(frame, 21, HEADLINE, CREAM, "LEFT")
    title:SetPoint("LEFT", frame, "TOPLEFT", 64, 28)
    local english = GetLocale() == "enUS" or GetLocale() == "enGB"
    title:SetText(not english and _G.LFG_TITLE or "Group Finder")

    frame:SetClampedToScreen(true)
    frame:SetClampRectInsets(-SIDE, 0, RISE, 0)
    ours.handle = handle(frame)
    return ours
end

---------------------------------------------------------------------------
-- Compact icon tabs right in the header beside the title (List Group, Browse, Who, plus addon tabs like Mastercraft)
---------------------------------------------------------------------------
local TABS = {
    { key = "ListingTab", icon = "Interface\\Icons\\INV_SideTab_GroupFinder_c60" },
    { key = "BrowsingTab", icon = "Interface\\Icons\\INV_Misc_Spyglass_03" },
    { key = "WhoListingTab", icon = "Interface\\Icons\\INV_Misc_GroupLooking" },
}

local function isGameTab(frame, child)
    for _, info in ipairs(TABS) do
        if frame[info.key] == child then return true end
    end
    return false
end

local function isAnchoredTo(child, target)
    if not (child and target and child.GetNumPoints) then return false end
    for i = 1, child:GetNumPoints() do
        local _, rel = child:GetPoint(i)
        if rel == target then return true end
    end
    return false
end

-- Extra side tabs added by other addons (for example Mastercraft's Looking For Crafter tab anchored under Who).
local function extraTabs(frame)
    local found, seen = {}, {}
    local function add(child)
        if child and not seen[child] and not (child.IsForbidden and child:IsForbidden())
            and not isGameTab(frame, child) and child.Icon and child.SelectedTexture then
            seen[child] = true
            found[#found + 1] = child
        end
    end
    add(_G.MastercraftLFGSideTab)
    local who = frame and frame.WhoListingTab
    if who then
        for _, child in ipairs({ frame:GetChildren() }) do
            if isAnchoredTo(child, who) then add(child) end
        end
    end
    return found
end

local function paintTab(tab, active)
    local ours = made[tab]
    if not ours then return end
    local picked
    if active ~= nil then
        picked = active
    else
        picked = tab.SelectedTexture and tab.SelectedTexture:IsShown() and true or false
    end
    ours.glow:SetShown(picked)
    ours.bar:SetShown(picked)
    ours.ring:SetAlpha(picked and 0.95 or 0.35)
    if tab.SelectedTexture and tab.SelectedTexture.SetAlpha then tab.SelectedTexture:SetAlpha(0) end
    if tab.TabGlowAnimation and tab.TabGlowAnimation.Stop then tab.TabGlowAnimation:Stop() end
    if tab.TabGlow and tab.TabGlow.Hide then tab.TabGlow:Hide() end
    if ours.icon then
        ours.icon:SetDesaturated(not picked)
        ours.icon:SetAlpha(picked and 1 or 0.72)
    end
end

local function paintAllTabs(frame)
    local extras = extraTabs(frame)
    local extraOpen = false
    for _, tab in ipairs(extras) do
        if tab:IsShown() and tab.SelectedTexture and tab.SelectedTexture:IsShown() then
            extraOpen = true
            break
        end
    end
    for _, info in ipairs(TABS) do
        local tab = frame[info.key]
        if tab then
            local picked = not extraOpen and tab.SelectedTexture and tab.SelectedTexture:IsShown() and true or false
            paintTab(tab, picked)
        end
    end
    for _, tab in ipairs(extras) do
        local picked = tab:IsShown() and tab.SelectedTexture and tab.SelectedTexture:IsShown() and true or false
        paintTab(tab, picked)
    end
end

local function clearSideTabChrome(tab)
    -- the game's picture of a side tab goes; whether a page is the open one is still told by its SelectedTexture
    for _, key in ipairs({ "Background", "Icon", "TabGlow", "SelectedTexture", "Mask" }) do
        local region = tab[key]
        if region and region.SetAlpha and key ~= "Mask" then region:SetAlpha(0) end
    end
    if tab.TabGlowAnimation and tab.TabGlowAnimation.Stop then tab.TabGlowAnimation:Stop() end
    if tab.TabGlow and tab.TabGlow.Hide then tab.TabGlow:Hide() end
    local hover = tab.HighlightTexture
    if hover then
        hover:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.14)
        hover:ClearAllPoints()
        hover:SetPoint("TOPLEFT", 2, -2)
        hover:SetPoint("BOTTOMRIGHT", -2, 2)
    end
    if tab.GetRegions then
        for _, region in ipairs({ tab:GetRegions() }) do
            if not UI.Skin.Ours[region] and region ~= hover and isType(region, "Texture") then
                region:SetAlpha(0)
            end
        end
    end
end

local function headerIconTab(frame, tab, x, fallbackIcon)
    if not tab or not tab.SelectedTexture then return end
    mine(tab)
    local ours = made[tab]
    if not ours then
        ours = {}
        made[tab] = ours
        ours.glow = piece(tab, "BACKGROUND", -6, "glow.tga", 0.96, 0.71, 0.24, 0.55)
        ours.glow:SetPoint("TOPLEFT", -8, 8)
        ours.glow:SetPoint("BOTTOMRIGHT", 8, -8)
        ours.glow:Hide()
        ours.bg = piece(tab, "BACKGROUND", -5, nil, 0.06, 0.055, 0.05, 0.78)
        ours.bg:SetPoint("TOPLEFT", 2, -2)
        ours.bg:SetPoint("BOTTOMRIGHT", -2, 2)
        ours.icon = tab:CreateTexture(nil, "ARTWORK", nil, 1)
        ours.icon:SetPoint("TOPLEFT", 4, -4)
        ours.icon:SetPoint("BOTTOMRIGHT", -4, 4)
        ours.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        mine(ours.icon)
        ours.ring = piece(tab, "BORDER", 2, "box4line.tga", GOLD[1], GOLD[2], GOLD[3], 0.4)
        ours.ring:SetPoint("TOPLEFT", 1, -1)
        ours.ring:SetPoint("BOTTOMRIGHT", -1, 1)
        ours.bar = piece(tab, "OVERLAY", 3, nil, GOLD[1], GOLD[2], GOLD[3], 0.95)
        ours.bar:SetPoint("BOTTOMLEFT", 4, -3)
        ours.bar:SetPoint("BOTTOMRIGHT", -4, -3)
        ours.bar:SetHeight(2)
        ours.bar:Hide()
        for _, key in ipairs({ "Show", "Hide", "SetShown" }) do
            hooksecurefunc(tab.SelectedTexture, key, function() paintAllTabs(frame) end)
        end
        if tab.SetChecked then
            hooksecurefunc(tab, "SetChecked", function() paintAllTabs(frame) end)
        end
    end
    local tex
    if tab.Icon and tab.Icon.GetTexture then
        local t = tab.Icon:GetTexture()
        if not UI.Secret(t) and t then tex = t end
    end
    if tex or fallbackIcon then ours.icon:SetTexture(tex or fallbackIcon) end
    clearSideTabChrome(tab)
    ours.x = x
    if not ours.stand then
        local busy
        function ours.stand()
            if busy or locked(tab) then return end
            busy = true
            tab:SetSize(30, 30)
            tab:SetFrameLevel(frame:GetFrameLevel() + 4) -- above the drag handle
            centre(tab, frame, ours.x, 28)
            busy = false
        end
        hooksecurefunc(tab, "SetPoint", ours.stand)
    end
    ours.stand()
end

local function layoutTabs(frame)
    local all = {}
    for _, info in ipairs(TABS) do
        local tab = frame[info.key]
        if tab and tab.SelectedTexture then
            all[#all + 1] = { tab = tab, fallback = info.icon }
        end
    end
    for _, tab in ipairs(extraTabs(frame)) do
        if tab:IsShown() then
            all[#all + 1] = { tab = tab }
        end
    end
    local n = #all
    local step = n > 5 and 30 or 34
    -- pack the icon buttons neatly on the right side of the header, left of the close button
    local rightX = 392
    for i, item in ipairs(all) do
        local x = rightX - (n - i) * step
        headerIconTab(frame, item.tab, x, item.fallback)
    end
    paintAllTabs(frame)
end

---------------------------------------------------------------------------
-- Our button art on one of the game's buttons
---------------------------------------------------------------------------
local buttonFonts = {}
local function buttonFont(name, color)
    local font = buttonFonts[name]
    if not font then
        font = CreateFont("MonraUIGroupFinder" .. name)
        face(font, 16, BODY, color)
        buttonFonts[name] = font
    end
    return font
end

local function button(b, x, y, width, height, point, main)
    if not b then return end
    local ours = made[b]
    if not ours then
        ours = { art = piece(b, "ARTWORK", -8, "button.tga") }
        ours.art:SetAllPoints()
        ours.hover = piece(b, "HIGHLIGHT", 0, nil, GOLD[1], GOLD[2], GOLD[3], 0.1)
        ours.hover:SetPoint("TOPLEFT", 3, -3)
        ours.hover:SetPoint("BOTTOMRIGHT", -3, 3)
        made[b] = ours
    end
    -- what else would show on it: the game's three slices and our common box
    for _, key in ipairs({ "Left", "Middle", "Right", "Center" }) do clear(b[key]) end
    local on = not b.IsEnabled or b:IsEnabled()
    ours.art:SetTexture(MEDIA .. (on and (main and "buttonmain" or "button") or "buttonoff") .. ".tga")
    local text = b.GetFontString and b:GetFontString()
    if text then
        local normal = buttonFont(main and "Main" or "Plain", main and CREAM or GOLD)
        b:SetNormalFontObject(normal)
        b:SetHighlightFontObject(normal)
        b:SetDisabledFontObject(buttonFont("Off", MUTED))
        local c = on and (main and CREAM or GOLD) or MUTED
        text:SetTextColor(c[1], c[2], c[3])
        text:SetWidth(0) -- the game sizes it for its own letters: ours would be cut
    end
    if point and not locked(b) then
        b:SetSize(width, height)
        at(b, point, b:GetParent(), x, y)
    end
end

---------------------------------------------------------------------------
-- The categories: the game's painting with a torn edge on a stroke of ink, gold behind the one pointed at
---------------------------------------------------------------------------
local function category(button, index, frame, top, step, height)
    local art = button.Icon
    local ours = made[button]
    if not ours then
        ours = {}
        made[button] = ours
        ours.glow = piece(button, "BACKGROUND", -8, "stroke.tga", 0.96, 0.71, 0.24, 0.38)
        ours.glow:SetPoint("TOPLEFT", art, -44, 17)
        ours.glow:SetPoint("BOTTOMRIGHT", art, 44, -18)
        ours.glow:Hide()
        ours.ink = piece(button, "BACKGROUND", -7, "ink.tga", 1, 1, 1, 0.95)
        ours.ink:SetPoint("TOPLEFT", art, -26, 9)
        ours.ink:SetPoint("BOTTOMRIGHT", art, 27, -11)
        if button.CreateMaskTexture and art.AddMaskTexture then
            local mask = button:CreateMaskTexture()
            mask:SetTexture(MEDIA .. "ink.tga", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            mask:SetPoint("TOPLEFT", art, -14, 7)
            mask:SetPoint("BOTTOMRIGHT", art, 14, -7)
            art:AddMaskTexture(mask)
            mine(mask)
        end
        ours.under = piece(button, "HIGHLIGHT", 0, "stroke.tga", GOLD[1], GOLD[2], GOLD[3], 0.55)
        ours.under:SetPoint("BOTTOMLEFT", art, 6, -3)
        ours.under:SetPoint("BOTTOMRIGHT", art, -6, -3)
        ours.under:SetHeight(10)
        button:HookScript("OnEnter", function() ours.glow:SetShown(button:IsEnabled() and true or false) end)
        button:HookScript("OnLeave", function() ours.glow:Hide() end)
        button:HookScript("OnHide", function() ours.glow:Hide() end)
    end
    clear(button.Cover)
    clear(button.HighlightTexture)
    clear(button.GetPushedTexture and button:GetPushedTexture())
    ours.index = index
    ours.top = top
    ours.step = step
    ours.height = height
    if not ours.stand then
        -- the game anchors the buttons again as it lays the page out: back in the same instant
        local busy
        function ours.stand()
            if busy or locked(button) then return end
            busy = true
            local h = ours.height or 55
            button:SetSize(362, h)
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", frame, "TOPLEFT", 48, (ours.top or -126) - (ours.index - 1) * (ours.step or 74))
            art:ClearAllPoints()
            art:SetPoint("TOPLEFT", button, "TOPLEFT")
            art:SetSize(362, h)
            busy = false
        end
        hooksecurefunc(button, "SetPoint", ours.stand)
        -- the game may lay the button out larger than its art: only the painting answers the pointer
        button:HookScript("OnSizeChanged", function(self, w, h)
            if locked(self) or UI.Secret(w) or UI.Secret(h) or not (w and h) then return end
            self:SetHitRectInsets(0, math.max(0, w - 362), 0, math.max(0, h - (ours.height or 55)))
        end)
    end
    ours.stand()
    -- a category that cannot be picked now: its painting goes grey
    local on = not button.IsEnabled or button:IsEnabled()
    if art.SetDesaturated then art:SetDesaturated(not on) end
    art:SetAlpha(on and 0.85 or 0.4)
    local label = button.Label
    if label then
        local hasSub = button.by and isType(button.by, "FontString")
        face(label, hasSub and 20 or 22, HEADLINE, on and CREAM or MUTED)
        label:SetWidth(0)
        label:ClearAllPoints()
        label:SetPoint("LEFT", art, "LEFT", 27, hasSub and 7 or 0)
        if hasSub then
            face(button.by, 10, BODY, GOLD)
            button.by:ClearAllPoints()
            button.by:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -2)
        end
    end
end

local function categories(view, frame)
    if not view then return end
    local list, seen = {}, {}
    local function add(child)
        if child and not seen[child] and not (child.IsForbidden and child:IsForbidden())
            and child.Cover and child.Label and child.Icon and child:IsShown() then
            seen[child] = true
            list[#list + 1] = child
        end
    end
    -- Keep Blizzard's own categories in their exact display order first (Dungeons, Quests & Zones, Battlegrounds, Custom).
    if type(view.CategoryButtons) == "table" then
        for _, child in ipairs(view.CategoryButtons) do add(child) end
    end
    -- Then append any extra banner added by another addon (e.g. Mastercraft's Looking For Crafter) below Custom.
    local function find(parent, depth)
        for _, child in ipairs({ parent:GetChildren() }) do
            if not (child.IsForbidden and child:IsForbidden()) then
                if child.Cover and child.Label and child.Icon then
                    add(child)
                elseif depth > 0 then
                    find(child, depth - 1)
                end
            end
        end
    end
    find(view, 2)
    local count = #list
    local top, step, height
    if count <= 4 then
        top, step, height = -98, 80, 58
    elseif count == 5 then
        top, step, height = -92, 70, 54
    else
        top = -86
        step = math.floor(372 / count)
        height = math.max(36, step - 10)
    end
    for i, b in ipairs(list) do category(b, i, frame, top, step, height) end
end

---------------------------------------------------------------------------
-- The roles: the icon alone, lit when it is picked, its name under it. The check box under it stays where the game has
-- it, only unseen: a click on it or on the icon picks the role as before.
---------------------------------------------------------------------------
local ROLES = { { "Tank", "TANK", "Tank", "tank" }, { "Healer", "HEALER", "Healer", "heal" },
    { "DPS", "DAMAGER", "Damage", "dps" } }

-- our own painted role icons: tank, heal, dps
local function roleArt(texture, kind)
    texture:SetTexture(MEDIA .. "role_" .. kind .. ".tga")
    texture:SetTexCoord(0, 1, 0, 1)
end

local function paintRole(b)
    local ours = made[b]
    if not ours then return end
    local picked = b.CheckButton and b.CheckButton:GetChecked() and true or false
    local icon = b.GetNormalTexture and b:GetNormalTexture()
    if icon then icon:SetAlpha(0) end
    if ours.icon then
        roleArt(ours.icon, ours.art)
        ours.icon:SetDesaturated(not picked)
        ours.icon:SetAlpha(picked and 1 or 0.45)
    end
    -- our icon carries its own rim: the game's plate under it goes
    if b.Background then b.Background:SetAlpha(0) end
    ours.glow:SetShown(picked)
    local c = picked and CREAM or MUTED
    ours.text:SetTextColor(c[1], c[2], c[3])
end

local ROLE_KINDS = { TANK = "tank", HEALER = "heal", DAMAGER = "dps" }

local function paintNewcomer(b)
    local ours = made[b]
    if not ours then return end
    local check = b.CheckButton
    local picked = check and check:GetChecked() and true or false
    local enabled = not check or not check.IsEnabled or check:IsEnabled()
    ours.glow:SetShown(picked and enabled)
    ours.icon:SetDesaturated(not picked or not enabled)
    ours.icon:SetAlpha(not enabled and 0.35 or (picked and 1 or 0.45))
    local c = not enabled and MUTED or (picked and CREAM or MUTED)
    ours.text:SetTextColor(c[1], c[2], c[3])
end

local function newcomerButton(b, frame, inGroup)
    if not b then return end
    local check = b.CheckButton
    local ours = made[b]
    if not ours then
        ours = {}
        made[b] = ours
        ours.glow = piece(b, "BACKGROUND", -8, "glow.tga", 0.94, 0.7, 0.27, 0.8)
        ours.glow:SetPoint("TOPLEFT", -12, 12)
        ours.glow:SetPoint("BOTTOMRIGHT", 12, -12)
        ours.glow:Hide()
        ours.icon = b:CreateTexture(nil, "ARTWORK", nil, 1)
        ours.icon:SetAllPoints(b)
        roleArt(ours.icon, "guide")
        mine(ours.icon)
        ours.text = words(b, 12, BODY, MUTED)
        ours.text:SetPoint("TOP", b, "BOTTOM", 0, -3)
        ours.text:SetText("Guide")
        if check then
            hooksecurefunc(check, "SetChecked", function() paintNewcomer(b) end)
            check:HookScript("OnClick", function() paintNewcomer(b) end)
            if check.SetEnabled then hooksecurefunc(check, "SetEnabled", function() paintNewcomer(b) end) end
            if check.Enable then hooksecurefunc(check, "Enable", function() paintNewcomer(b) end) end
            if check.Disable then hooksecurefunc(check, "Disable", function() paintNewcomer(b) end) end
        end
    end
    -- hide the game's large flag, murloc corner badge and square checkbox art
    for _, region in ipairs({ b:GetRegions() }) do
        if not UI.Skin.Ours[region] and isType(region, "Texture") then region:SetAlpha(0) end
    end
    clear(b.cover)
    clear(b.GetNormalTexture and b:GetNormalTexture())
    if check then
        check:SetAlpha(0)
        if not locked(check) then
            check:ClearAllPoints()
            check:SetSize(20, 20)
            check:SetPoint("CENTER", b, "CENTER")
        end
    end
    if not locked(b) then
        b:SetScale(1)
        b:SetSize(40, 40)
        b:ClearAllPoints()
        if inGroup then
            b:SetPoint("TOPLEFT", frame, "TOPLEFT", 48, -16)
        else
            b:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -48, -16)
        end
    end
    paintNewcomer(b)
end

local function roles(listing, frame)
    local solo = listing.SoloRoleButtons
    if solo then
        for i, info in ipairs(ROLES) do
            local b = solo[info[1]]
            if b and b.CheckButton then
                local ours = made[b]
                if not ours then
                    ours = { glow = piece(b, "BACKGROUND", -8, "glow.tga", 0.94, 0.7, 0.27, 0.8), art = info[4] }
                    made[b] = ours
                    ours.glow:SetPoint("TOPLEFT", -12, 12)
                    ours.glow:SetPoint("BOTTOMRIGHT", 12, -12)
                    ours.icon = b:CreateTexture(nil, "ARTWORK", nil, 1)
                    ours.icon:SetAllPoints(b)
                    mine(ours.icon)
                    ours.text = words(b, 12, BODY, MUTED)
                    ours.text:SetPoint("TOP", b, "BOTTOM", 0, -3)
                    ours.text:SetText(_G[info[2]] or info[3])
                    hooksecurefunc(b.CheckButton, "SetChecked", function() paintRole(b) end)
                    b.CheckButton:HookScript("OnClick", function() paintRole(b) end)
                    b:HookScript("OnClick", function() paintRole(b) end)
                end
                b.CheckButton:SetAlpha(0)
                if not locked(b) then
                    b:SetSize(40, 40)
                    b:ClearAllPoints()
                    b:SetPoint("TOPLEFT", frame, "TOPLEFT", 48 + (i - 1) * 56, -16)
                end
                paintRole(b)
            end
        end
    end
    local group = listing.GroupRoleButtons
    local inGroup = group and group:IsShown() and true or false
    if group and not locked(group) then
        group:SetSize(166, 54)
        group:ClearAllPoints()
        group:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -48, -14)
        -- align Role Check to the right edge so the role icon never touches the newcomer toggle
        local icon, poll, drop = group.RoleIcon, group.RolePollButton, group.RoleDropdown
        if poll then
            poll:ClearAllPoints()
            poll:SetPoint("TOPRIGHT", group, "TOPRIGHT", 0, -2)
        end
        if drop and poll then
            drop:ClearAllPoints()
            drop:SetPoint("TOPRIGHT", poll, "BOTTOMRIGHT", 0, -6)
        end
        if icon and poll then
            if icon.Background then icon.Background:SetAlpha(0) end
            clear(icon.cover)
            icon:SetScale(1)
            icon:SetSize(38, 38)
            local kind = icon.roleID and ROLE_KINDS[icon.roleID]
            local tex = icon.GetNormalTexture and icon:GetNormalTexture()
            local gOurs = made[icon]
            if not gOurs then
                gOurs = { icon = icon:CreateTexture(nil, "ARTWORK", nil, 1) }
                gOurs.icon:SetAllPoints(icon)
                mine(gOurs.icon)
                made[icon] = gOurs
            end
            if kind then
                if tex then tex:SetAlpha(0) end
                roleArt(gOurs.icon, kind)
                gOurs.icon:SetDesaturated(false)
                gOurs.icon:SetAlpha(1)
                gOurs.icon:Show()
            else
                gOurs.icon:Hide()
                if tex then tex:SetAlpha(1) end
            end
            icon:ClearAllPoints()
            icon:SetPoint("RIGHT", poll, "LEFT", -8, -8)
        end
    end
    newcomerButton(listing.NewPlayerFriendlyButton, frame, inGroup)
end

---------------------------------------------------------------------------
-- A group found: the place in large letters, who leads it under it, and how many of each role it has
---------------------------------------------------------------------------
local ROLE_ICONS = { { "TANK", "tank", "tank", -114 }, { "HEALER", "heal", "healer", -72 },
    { "DAMAGER", "dps", "dps", -30 } } -- key of the counts, atlas, key of a lone player's roles, place from the right

local function call(fn, ...)
    if not fn then return nil end
    local result = fn(...)
    if UI.Secret(result) then return nil end
    return result
end

-- What our three icons say: the numbers of a group, or the roles a lone player offers. Only in place of the game's own
-- display of the same, and only when the game lets it be read; else the game's stays.
local function roleData(row, id)
    local data = row.DataDisplay
    if UI.Secret(id) or not id or not C_LFGList then return end
    if data.RoleCount and data.RoleCount:IsShown() then
        local counts = call(C_LFGList.GetSearchResultMemberCounts, id)
        if not counts then return end
        local values = {}
        for i, info in ipairs(ROLE_ICONS) do
            local n = counts[info[1]]
            if UI.Secret(n) or type(n) ~= "number" then return end
            values[i] = n
        end
        return values, true, data.RoleCount
    end
    if data.Solo and data.Solo:IsShown() then
        local player = call(C_LFGList.GetSearchResultPlayerInfo, id, 1)
        local roles = player and player.lfgRoles
        if UI.Secret(roles) or type(roles) ~= "table" then return end
        local values = {}
        for i, info in ipairs(ROLE_ICONS) do
            local on = roles[info[3]]
            if UI.Secret(on) then return end
            local class = player.classFilename
            if UI.Secret(class) then class = nil end
            values[i] = on and (not UI.Finder or UI.Finder.can(class, info[1])) and 1 or 0
        end
        return values, false, data.Solo
    end
end

local function tally(row, ours, id, picked, gone)
    local data = row.DataDisplay
    local values, numbered, replaced = roleData(row, id)
    -- the display itself stays: the delist button, the comment and the class pictures are its children
    data:SetAlpha(1)
    if data.RoleCount then data.RoleCount:SetAlpha(replaced == data.RoleCount and 0 or 1) end
    if data.Solo then data.Solo:SetAlpha(replaced == data.Solo and 0 or 1) end
    if data.Comment then face(data.Comment, 12, BODY, MUTED) end
    if values and not ours.counts then
        ours.counts = {}
        for i, info in ipairs(ROLE_ICONS) do
            local icon = row:CreateTexture(nil, "ARTWORK")
            roleArt(icon, info[2])
            icon:SetSize(22, 22)
            mine(icon)
            ours.counts[i] = { icon = icon, number = words(row, 14, BODY, CREAM, "LEFT") }
            ours.counts[i].number:SetPoint("LEFT", icon, "RIGHT", 3, 0)
        end
    end
    if not ours.counts then return end
    -- on the player's own listing the delist button stands at the right end: the icons make room
    local shift = data.DelistButton and data.DelistButton:IsShown() and -30 or 0
    for i, info in ipairs(ROLE_ICONS) do
        local c = ours.counts[i]
        c.icon:SetShown(values ~= nil)
        c.number:SetShown(values ~= nil and numbered)
        if values then
            local none = values[i] == 0
            c.icon:ClearAllPoints()
            c.icon:SetPoint("CENTER", row, "RIGHT", info[4] + shift, 0)
            c.icon:SetDesaturated(none or gone)
            c.icon:SetAlpha((none or gone) and 0.4 or 1)
            c.number:SetText(values[i])
            local colour = (gone or (none and not picked)) and MUTED or CREAM
            c.number:SetTextColor(colour[1], colour[2], colour[3])
        end
    end
end

-- gold under the picked row and the one pointed at, under the words and the icons
local function glow(region, alpha)
    if not region then return end
    region:SetTexture(MEDIA .. "stroke.tga")
    region:SetTexCoord(0, 1, 0, 1)
    region:SetBlendMode("BLEND")
    -- a highlight of the HIGHLIGHT layer shows by being there: it keeps its layer and only turns faint
    if region:GetDrawLayer() ~= "HIGHLIGHT" then region:SetDrawLayer("BACKGROUND", -5) else alpha = alpha / 2 end
    region:SetVertexColor(0.86, 0.61, 0.2, alpha)
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", -10, 4)
    region:SetPoint("BOTTOMRIGHT", 10, -4)
end

---------------------------------------------------------------------------
-- Who has been written to or invited, by whatever button: the rows of those listings are marked
---------------------------------------------------------------------------
local Asked = { at = {}, listeners = {}, GREEN = { 0.45, 0.85, 0.45 } }
UI.Asked = Asked

local function person(name)
    if UI.Secret(name) or type(name) ~= "string" or name == "" then return nil end
    local who, realm = name:match("^([^-]+)-(.+)$")
    if who and GetNormalizedRealmName and realm == GetNormalizedRealmName() then return who end
    return name
end

function Asked.Note(name)
    name = person(name)
    if not name then return end
    Asked.at[name] = GetTime()
    for _, fn in ipairs(Asked.listeners) do UI.Try(fn) end
end

-- seconds since, or nil
function Asked.Since(name)
    name = person(name)
    local at = name and Asked.at[name]
    return at and GetTime() - at or nil
end

function Asked.Words(seconds)
    local T = UI.FinderText or function(text) return text end
    return seconds < 60 and T("asked just now") or T("asked %d m ago"):format(math.floor(seconds / 60))
end

if hooksecurefunc and C_ChatInfo and C_ChatInfo.SendChatMessage then
    hooksecurefunc(C_ChatInfo, "SendChatMessage", function(_, kind, _, target)
        if not UI.Secret(kind) and kind == "WHISPER" then Asked.Note(target) end
    end)
end
if hooksecurefunc and C_PartyInfo and C_PartyInfo.InviteUnit then
    hooksecurefunc(C_PartyInfo, "InviteUnit", Asked.Note)
end

-- the clicked row only tells what the buttons act on: barely there
local PICKED = 0.05
local function bar(row, x, inset)
    local line = piece(row, "BACKGROUND", -3, nil, Asked.GREEN[1], Asked.GREEN[2], Asked.GREEN[3], 0.9)
    line:SetPoint("TOPLEFT", x, -inset)
    line:SetPoint("BOTTOMLEFT", x, inset)
    line:SetWidth(2)
    return line
end

local function entry(row)
    if not row or (row.IsForbidden and row:IsForbidden()) then return end
    local activity, name = row.ActivityName, row.Name
    if not (activity and name and row.DataDisplay) then return end
    Skin.NoBand(row)
    local ours = made[row]
    if not ours then
        ours = {}
        made[row] = ours
        ours.ink = piece(row, "BACKGROUND", -7, "ink.tga", 1, 1, 1, 0.92)
        ours.ink:SetPoint("TOPLEFT", 0, -3)
        ours.ink:SetPoint("BOTTOMRIGHT", 0, 3)
        ours.bar = bar(row, 14, 12)
        ours.title = words(row, 18, HEADLINE, CREAM, "LEFT")
        ours.title:SetWidth(240)
        ours.leader = words(row, 13, BODY, CREAM, "LEFT")
        ours.level = words(row, 13, BODY, MUTED, "LEFT")
        ours.level:SetPoint("LEFT", ours.leader, "RIGHT", 8, 0)
    end
    -- the player's own listing has a lower row than a found group
    local height = row:GetHeight()
    local low = not UI.Secret(height) and height and height < 60
    ours.title:ClearAllPoints()
    ours.title:SetPoint("LEFT", row, "TOPLEFT", 28, low and -17 or -24)
    ours.leader:ClearAllPoints()
    ours.leader:SetPoint("LEFT", row, "TOPLEFT", 28, low and -37 or -48)
    -- the game's own lettering and pictures stay where they are, unseen: it goes on writing into them
    for _, key in ipairs({ "ResultBG", "ActivityName", "Name", "Level", "ClassIcon", "PartyIcon",
        "NewPlayerFriendlyIcon", "PlaystyleLabel" }) do
        clear(row[key])
    end
    glow(row.Selected, PICKED)
    glow(row.Highlight, 0.2)
    local picked = row.Selected and row.Selected:IsShown() and true or false
    local gone = not UI.Secret(row.isDelisted) and row.isDelisted and true or false

    ours.title:SetText(activity:GetText())
    local colour = gone and MUTED or CREAM
    -- a group that matches the player's own listing: the game writes its place in blue
    local r, g, b = activity:GetTextColor()
    if not gone and not (UI.Secret(r) or UI.Secret(g) or UI.Secret(b)) and r and b > r + 0.2 then
        ours.title:SetTextColor(r, g, b)
    else
        ours.title:SetTextColor(colour[1], colour[2], colour[3])
    end
    ours.leader:SetText(name:GetText())
    ours.leader:SetTextColor(colour[1], colour[2], colour[3])

    local line = ""
    local id = row.resultID
    local info = not UI.Secret(id) and id and C_LFGList and call(C_LFGList.GetSearchResultLeaderInfo, id)
    if info then
        local class = info.classFilename
        local tint = not gone and not UI.Secret(class) and class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if tint then ours.leader:SetTextColor(tint.r, tint.g, tint.b) end
        local level, className = info.level, info.className
        if not (UI.Secret(level) or UI.Secret(className)) and level and className then
            line = level .. " " .. className
        end
    end
    local style = row.PlaystyleLabel and row.PlaystyleLabel:GetText()
    if not UI.Secret(style) and style and style ~= "" then
        line = line == "" and style or line .. "  " .. style
    end
    local since = info and Asked.Since(info.name)
    ours.bar:SetShown(since ~= nil)
    if since then line = line .. "  |cff73d973" .. Asked.Words(since) .. "|r" end
    ours.level:SetText(line)
    local lit = picked and CREAM or MUTED
    ours.level:SetTextColor(lit[1], lit[2], lit[3])
    if row.DiscordIcon then
        row.DiscordIcon:ClearAllPoints()
        row.DiscordIcon:SetPoint("LEFT", ours.level, "RIGHT", 6, 0)
    end
    tally(row, ours, id, picked, gone)
end

local function entries(box)
    if not (box and box.ScrollTarget) then return end
    for _, child in ipairs({ box.ScrollTarget:GetChildren() }) do
        if not (child.IsForbidden and child:IsForbidden()) and child:IsShown() then
            if child.CategoryLabel then
                Skin.NoBand(child)
                clear(child.ResultBG)
                clear(child.Highlight)
                face(child.CategoryLabel, 14, BODY, GOLD)
            else
                UI.Try(entry, child)
            end
        end
    end
end

-- a dropdown on a stroke of ink
local function dropdown(b, x, width, y)
    if not b then return end
    local ours = made[b]
    if not ours then
        ours = piece(b, "BACKGROUND", 1, "ink.tga", 1, 1, 1, 0.95)
        ours:SetPoint("TOPLEFT", -12, 8)
        ours:SetPoint("BOTTOMRIGHT", 8, -8)
        made[b] = ours
    end
    clear(b.Background)
    face(b.Text, 14, BODY, CREAM)
    if not locked(b) then
        b:SetWidth(width)
        if y then at(b, "TOPLEFT", b:GetParent(), x, y) end
    end
end

---------------------------------------------------------------------------
-- Who: searched on a stroke of ink, every player on their own, the name in the class colour
---------------------------------------------------------------------------
local function player(row)
    Skin.NoBand(row)
    local ours = made[row]
    if not ours then
        ours = {}
        made[row] = ours
        ours.ink = piece(row, "BACKGROUND", -6, "ink.tga", 1, 1, 1, 1)
        ours.ink:SetPoint("TOPLEFT", -8, -4)
        ours.ink:SetPoint("BOTTOMRIGHT", 4, 3)
        ours.picked = piece(row, "BACKGROUND", -5, "stroke.tga", 0.9, 0.65, 0.24, PICKED)
        ours.picked:SetPoint("TOPLEFT", -10, 4)
        ours.picked:SetPoint("BOTTOMRIGHT", 0, -4)
        ours.hover = piece(row, "HIGHLIGHT", 0, "stroke.tga", GOLD[1], GOLD[2], GOLD[3], 0.12)
        ours.hover:SetAllPoints()
        -- a gold hairline parts one player from the next: the ink alone runs together
        ours.line = piece(row, "BACKGROUND", -4, nil, GOLD[1], GOLD[2], GOLD[3], 0.28)
        ours.line:SetPoint("BOTTOMLEFT", 6, 1)
        ours.line:SetPoint("BOTTOMRIGHT", -10, 1)
        ours.line:SetHeight(1)
    end
    clear(row.Background)
    local own = row.GetHighlightTexture and row:GetHighlightTexture()
    if own and own ~= ours.hover then own:SetAlpha(0) end
    local picked = row.Selected and row.Selected:IsShown() and true or false
    if row.Selected then row.Selected:SetAlpha(0) end
    ours.picked:SetShown(picked)
    if row.Name then
        face(row.Name, 17, HEADLINE, CREAM)
        -- the class text carries the class colour already: the name takes it
        if row.Class and row.Class.GetTextColor then
            local r, g, b = row.Class:GetTextColor()
            if not UI.Secret(r) and r then row.Name:SetTextColor(r, g, b) end
        end
    end
    if row.Level then face(row.Level, 13, BODY, CREAM) end
    if row.Race then face(row.Race, 13, BODY, CREAM) end
    if row.Class then face(row.Class, 13, BODY) end
    if row.Variable then face(row.Variable, 12, BODY, picked and CREAM or MUTED) end
    if row.GuildName then face(row.GuildName, 12, BODY, picked and CREAM or GOLD) end
    -- three lines inside the row's own height: the game's chain hangs them lower with these letters
    if not locked(row) then
        if row.Name then
            at(row.Name, "TOPLEFT", row, 10, -8)
            row.Name:SetWidth(0) -- sized for the game's letters, ours would be cut
        end
        if row.Level then at(row.Level, "TOPLEFT", row, 10, -29) end
        if row.Variable then at(row.Variable, "TOPLEFT", row, 10, -46) end
    end
    local invite = row.InviteButton
    if invite then
        for _, key in ipairs({ "Icon" }) do clear(invite[key]) end
        for _, get in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetDisabledTexture" }) do
            local t = invite[get] and invite[get](invite)
            if t then t:SetAlpha(0) end
        end
        invite:SetNormalFontObject(buttonFont("Main", CREAM))
        if not (invite.GetText and invite:GetText()) then invite:SetText(_G.INVITE or "Invite") end
        button(invite, nil, nil, nil, nil, nil, true)
        if not locked(invite) then invite:SetSize(66, 30) end
    end
end

local function whoPage(who, frame)
    if not who then return end
    for _, key in ipairs({ "BackgroundArt", "insideFrame", "BarTop", "BarMiddle", "headerBackground" }) do clear(who[key]) end
    local search = who.EditBox
    if search then
        local ours = made[search]
        if not ours then
            ours = piece(search, "BACKGROUND", -6, "popup.tga")
            ours:SetPoint("TOPLEFT", -12, -2)
            ours:SetPoint("BOTTOMRIGHT", 4, 2)
            made[search] = ours
        end
        for _, key in ipairs({ "Left", "Middle", "Right" }) do clear(search[key]) end
        if search.Instructions then face(search.Instructions, 12, BODY, MUTED) end
    end
    local go = who.WhoSearch
    if go then
        local ours = made[go]
        if not ours then
            ours = piece(go, "ARTWORK", -8, "buttonmain.tga")
            ours:SetAllPoints()
            made[go] = ours
        end
        for _, get in ipairs({ "GetNormalTexture", "GetPushedTexture" }) do
            local t = go[get] and go[get](go)
            if t then t:SetAlpha(0) end
        end
        if go.Icon then go.Icon:SetVertexColor(1, 0.86, 0.5) end
    end
    local filter = who.FilterDropdown
    if filter then
        local ours = made[filter]
        if not ours then
            ours = piece(filter, "BACKGROUND", 1, "button.tga")
            ours:SetPoint("TOPLEFT", -4, 6)
            ours:SetPoint("BOTTOMRIGHT", 4, -6)
            made[filter] = ours
        end
        -- the common box round it goes too: the button art is its box
        for _, region in ipairs({ filter:GetRegions() }) do
            if region ~= ours and isType(region, "Texture") then region:SetAlpha(0) end
        end
        if filter.Text then face(filter.Text, 14, BODY, GOLD) end
    end
    local box = who.ScrollBox
    if box and box.ScrollTarget then
        for _, child in ipairs({ box.ScrollTarget:GetChildren() }) do
            if not (child.IsForbidden and child:IsForbidden()) and child:IsShown() then UI.Try(player, child) end
        end
    end
end

local function browse(frame)
    if not frame then return end
    for _, key in ipairs({ "BarTop", "BarMiddle", "Bg", "BackgroundArt" }) do clear(frame[key]) end
    dropdown(frame.CategoryDropdown, 32, 130, -20)
    local activity = frame.ActivityDropdown
    if activity then
        dropdown(activity, 0, 152)
        if not locked(activity) then
            activity:ClearAllPoints()
            activity:SetPoint("LEFT", frame.CategoryDropdown, "RIGHT", 20, 0)
        end
    end
    local refresh = frame.RefreshButton
    if refresh then
        for _, get in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture", "GetHighlightTexture" }) do
            clear(refresh[get] and refresh[get](refresh))
        end
        button(refresh)
        if not locked(refresh) then
            refresh:SetSize(55, 36)
            at(refresh, "TOPRIGHT", frame, -28, -15)
        end
    end
    if frame.OptionsButton and not locked(frame.OptionsButton) then
        frame.OptionsButton:ClearAllPoints()
        if refresh then
            frame.OptionsButton:SetPoint("RIGHT", refresh, "LEFT", -8, 0)
        else
            at(frame.OptionsButton, "TOPRIGHT", frame, -28, -15)
        end
    end
    if frame.ScrollBox and not locked(frame.ScrollBox) then
        at(frame.ScrollBox, "TOPLEFT", frame, 14, -62)
        frame.ScrollBox:SetSize(429, 412)
    end
    button(frame.GroupInviteButton, 31, 25, 130, 36, "BOTTOMLEFT", false)
    button(frame.SendMessageButton, -31, 25, 140, 36, "BOTTOMRIGHT", true)
    entries(frame.ScrollBox)
end

---------------------------------------------------------------------------
-- Picking the places (after a category): each on a stroke of ink, the group's name on gold, round marks to tick
---------------------------------------------------------------------------
-- a check box as a gold ring with the game's own tick in it
local function mark(check, size)
    if not check or not check.GetRegions then return end
    local ring = made[check]
    if not ring then
        ring = piece(check, "BACKGROUND", -5, "ring.tga", GOLD[1], GOLD[2], GOLD[3], 0.85)
        ring:SetPoint("CENTER")
        ring:SetSize(size, size)
        made[check] = ring
    end
    local tick = check.GetCheckedTexture and check:GetCheckedTexture()
    local partly = check.GetDisabledCheckedTexture and check:GetDisabledCheckedTexture()
    -- the game's box and the common one go, the common tick with them; the game's ticks stay
    for _, region in ipairs({ check:GetRegions() }) do
        if region ~= ring and region ~= tick and region ~= partly and isType(region, "Texture") then region:SetAlpha(0) end
    end
    if tick then
        tick:SetAlpha(1)
        tick:SetVertexColor(1, 0.86, 0.5)
    end
    if partly then partly:SetAlpha(1) end
end

local HARD = { 1, 0.5, 0.25 }

local function choice(row)
    if not row or (row.IsForbidden and row:IsForbidden()) then return end
    local check, button = row.CheckButton, row.NameButton
    if not (check and button and button.Name) then return end
    Skin.NoBand(row)
    local ours = made[row]
    if not ours then
        ours = {}
        made[row] = ours
        ours.ink = piece(row, "BACKGROUND", -6, "ink.tga", 1, 1, 1, 1)
        ours.ink:SetPoint("TOPLEFT", -4, 1)
        ours.ink:SetPoint("BOTTOMRIGHT", 4, -1)
        ours.head = piece(row, "BACKGROUND", -5, "stroke.tga", 0.9, 0.65, 0.24, 0.4)
        ours.head:SetPoint("TOPLEFT", 26, 3)
        ours.head:SetPoint("BOTTOMRIGHT", -150, -3)
        ours.hover = piece(row, "BACKGROUND", -4, "stroke.tga", GOLD[1], GOLD[2], GOLD[3], 0.14)
        ours.hover:SetAllPoints()
        ours.hover:Hide()
        for _, part in ipairs({ button, check }) do
            part:HookScript("OnEnter", function() ours.hover:Show() end)
            part:HookScript("OnLeave", function() ours.hover:Hide() end)
            part:HookScript("OnHide", function() ours.hover:Hide() end)
        end
    end
    -- a group of places (its own font in the game) heads the ones under it
    local name = button.Name
    local font = name.GetFontObject and name:GetFontObject()
    -- the game's font says what a row is; ours replaces it, so what it was is kept until the game sets one again
    if font and font == _G.LFGActivityHeader then ours.kind = "heading"
    elseif font and font == _G.LFGActivityEntryTrivial then ours.kind = "trivial"
    elseif font and font == _G.LFGActivityEntryDifficult then ours.kind = "difficult"
    elseif font then ours.kind = nil end
    local heading = ours.kind == "heading"
    ours.head:SetShown(heading)
    local hard = ours.kind == "difficult" and HARD
    local color = hard or ours.kind == "trivial" and MUTED or CREAM
    face(name, heading and 16 or 14, heading and HEADLINE or BODY, color)
    name:SetWidth(0)
    local wide = name:GetWidth()
    if not UI.Secret(wide) and wide and wide > 0 then button:SetWidth(wide) end
    if row.Level then face(row.Level, 13, BODY, hard or MUTED) end
    mark(check, 18)
end

local function choices(box)
    if not (box and box.ScrollTarget) then return end
    for _, child in ipairs({ box.ScrollTarget:GetChildren() }) do
        if not (child.IsForbidden and child:IsForbidden()) and child:IsShown() then UI.Try(choice, child) end
    end
end

-- the page from top to bottom: how you play and which levels, the places, the comment, voice chat
local function activityPage(view, frame)
    if not view or not view:IsShown() then return end
    clear(view.BarTop)
    clear(view.BarMiddle)
    local style = view.PlayStyleDropdown
    if style then
        dropdown(style, 34, 214)
        if not locked(style) then
            style:ClearAllPoints()
            style:SetPoint("TOPLEFT", frame, "TOPLEFT", 34, -90)
        end
    end
    local levels = view.LevelRangesCheckbox
    if levels then
        if not locked(levels) then
            levels:ClearAllPoints()
            levels:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -30, -90)
        end
        if levels.Text then
            face(levels.Text, 13, BODY, GOLD)
            levels.Text:SetWordWrap(false)
            levels.Text:SetWidth(0)
        end
        mark(levels.Checkbox, 18)
    end
    local box = view.ScrollBox
    if box then
        if not locked(box) then
            box:ClearAllPoints()
            box:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -124)
            box:SetSize(view.ScrollBar and view.ScrollBar:IsShown() and 400 or 430, 266)
        end
        choices(box)
    end
    local field = view.Comment
    if field then
        local ours = made[field]
        if not ours then
            ours = piece(field, "BACKGROUND", -6, "popup.tga")
            ours:SetPoint("TOPLEFT", -12, 8)
            ours:SetPoint("BOTTOMRIGHT", 12, -8)
            made[field] = ours
        end
        for _, region in ipairs({ field:GetRegions() }) do
            if region ~= ours and isType(region, "Texture") then region:SetAlpha(0) end
        end
        local alone = box and not box:IsShown()
        if not locked(field) then
            field:ClearAllPoints()
            field:SetPoint("TOPLEFT", frame, "TOPLEFT", 34, alone and -196 or -402)
            field:SetSize(390, alone and 150 or 42)
        end
        local hint = field.EditBox and field.EditBox.Instructions
        if hint then face(hint, 12, BODY, MUTED) end
    end
    local voice = view.VoiceChatDropdown
    if voice then
        dropdown(voice, 190, 200)
        if not locked(voice) then
            voice:ClearAllPoints()
            voice:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -40, -456)
        end
    end
    if view.VoiceChatLabel and voice then
        face(view.VoiceChatLabel, 13, BODY, GOLD)
        view.VoiceChatLabel:SetWidth(0)
        view.VoiceChatLabel:ClearAllPoints()
        view.VoiceChatLabel:SetPoint("RIGHT", voice, "LEFT", -16, 0)
    end
end

---------------------------------------------------------------------------
-- The window itself
---------------------------------------------------------------------------
-- the close button's letter: a thin gold cross in place of the common grey one
local function cross(b)
    if made[b] then return end
    for _, region in ipairs({ b:GetRegions() }) do
        if isType(region, "FontString") then region:SetAlpha(0) end
    end
    made[b] = words(b, 26, BODY, GOLD)
    made[b]:SetPoint("CENTER")
    made[b]:SetText("\195\151")
end

local PAGE_NAMES = { "LFGListingFrame", "LFGBrowseFrame", "LFGWhoListFrame" }

local function dress(frame)
    if not frame then return end
    local ours = chrome(frame)
    place(frame)
    ours.handle:SetShown(not (MonraGamepad and MonraGamepad.IsGamepadStyle()))
    local close = frame.CloseButton or _G.LFGParentFrameCloseButton
    if close then
        Skin.Close(close)
        cross(close)
        if not locked(close) then
            close:SetFrameLevel(frame:GetFrameLevel() + 5)
            centre(close, frame, 434, 28)
        end
    end
    local eye = _G.LFGParentFramePortrait
    if eye then
        clear(eye.texture) -- the gold ring of the portrait off, the eye stays
        if not locked(eye) then
            eye:SetScale(0.62)
            eye:ClearAllPoints()
            eye:SetPoint("CENTER", ours.ring, "CENTER")
        end
    end
    layoutTabs(frame)
    -- the header names the window: the pages' own titles go
    for _, name in ipairs(PAGE_NAMES) do
        local p = _G[name]
        if p then
            clear(p.TitleContainer)
            clear(p.TitleText)
        end
        page(p)
    end
    local listing = _G.LFGListingFrame
    if listing then
        if listing.RolesSection then
            for _, region in ipairs({ listing.RolesSection:GetRegions() }) do clear(region) end
        end
        roles(listing, frame)
        categories(listing.CategoryView, frame)
        -- with the activities open the game's voice chat line stands just above: the buttons go lower
        local low = listing.ActivityView and listing.ActivityView:IsShown() and 12 or 25
        button(listing.BackButton, 31, low, 133, 36, "BOTTOMLEFT", false)
        button(listing.PostButton, -31, low, 133, 36, "BOTTOMRIGHT", true)
        local poll = listing.GroupRoleButtons and listing.GroupRoleButtons.RolePollButton
        button(poll)
        activityPage(listing.ActivityView, frame)
    end
    browse(_G.LFGBrowseFrame)
    whoPage(_G.LFGWhoListFrame, frame)
    buttonInk(frame, 4)
end

-- Moved in the same instant the game docks it: waiting for the dressing's clock showed it at the side first, then
-- jumping to its place.
local function keepPlace(frame)
    hooksecurefunc(frame, "SetPoint", function() place(frame, true) end)
    frame:HookScript("OnShow", function() place(frame, true) end)
    place(frame, true)
end

-- the painted pieces, for our own large window (Finder.lua)
UI.FinderArt = { piece = piece, face = face, MEDIA = MEDIA, HEADLINE = HEADLINE, BODY = BODY, GOLD = GOLD,
    CREAM = CREAM, MUTED = MUTED, roleArt = roleArt }

UI.Module("skinsocial", function()
    Skin.When("LFGParentFrame", function() keepPlace(LFGParentFrame) end)
    -- the game redraws a row whenever its group changes: dressed again in the same instant
    Skin.When("LFGBrowseFrame", function()
        if _G.LFGBrowseSearchEntry_Update then
            hooksecurefunc("LFGBrowseSearchEntry_Update", function(row) UI.Try(entry, row) end)
            Asked.listeners[#Asked.listeners + 1] = function()
                if _G.LFGBrowseFrame and _G.LFGBrowseFrame:IsShown() then entries(_G.LFGBrowseFrame.ScrollBox) end
            end
        end
        if _G.LFGBrowseSearchEntry_SetSelection then
            hooksecurefunc("LFGBrowseSearchEntry_SetSelection", function(row) UI.Try(entry, row) end)
        end
    end)
    Skin.When("LFGListingFrame", function()
        for _, name in ipairs({ "LFGListingActivityView_InitActivityButton",
            "LFGListingActivityView_InitActivityGroupButton" }) do
            if _G[name] then hooksecurefunc(name, function(row) UI.Try(choice, row) end) end
        end
    end)
    -- pane: no box or title of the common kind, this file draws the window; the tabs (including addon tabs) are ours to dress
    UI.Skin.Window("LFGParentFrame", { pane = true, skipSideTabs = true,
        shared = { "ListingTab", "BrowsingTab", "WhoListingTab" },
        primary = { "LFGListingFrame.PostButton", "LFGBrowseFrame.SendMessageButton" },
        hide = { "groupfinder-background", "groupfinder-stat-stonebg", "groupfinder-scrollline", "common-insideframe", "374155",
            "common-dropdown-textholder" } })
    UI.Skin.Frame("LFGParentFrame", dress)
end)
