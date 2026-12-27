-- The Esc menu, "ink" look (accepted from a mockup): no frame and no boxes. A torn canvas, the title on a gold wash,
-- every entry as words on a stroke of ink, and a gold stroke under the one pointed at. All textures are our own.
-- Sizes and places below are the mockup's, in the game's units.
local UI = MonraUI.UI

local MEDIA = "Interface\\AddOns\\MonraUI\\media\\"
local GW2_FONTS = "Interface\\AddOns\\GW2_UI\\Fonts\\"
local LIGHT, TEXT, DIM, GOLD = { 1, 0.93, 0.73 }, { 0.89, 0.86, 0.80 }, { 0.55, 0.52, 0.46 }, { 0.83, 0.66, 0.33 }

local WIDTH = 244
local TOP, BOTTOM = 89, 19 -- from the canvas's edge to the first and from the last button
local TALL, STEP, BREAK = 35, 36, 15 -- a button, from one to the next, the extra between groups

local frameArt
local made = setmetatable({}, { __mode = "k" }) -- the game's (and other addons') button -> our pieces on it

local function mine(t)
    UI.Skin.Ours[t] = true
    return t
end

local function texture(frame, layer, sub, file)
    local t = mine(frame:CreateTexture(nil, layer, nil, sub))
    if file then t:SetTexture(MEDIA .. file .. ".tga") end
    return t
end

-- GW2 UI's faces when it is installed (referenced, never shipped), else the game's own
local function setFont(object, file, size)
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("GW2_UI")
    if not loaded or not pcall(object.SetFont, object, GW2_FONTS .. file, size, "") or not object:GetFont() then
        object:SetFont(STANDARD_TEXT_FONT, size, "")
    end
    object:SetShadowColor(0, 0, 0, 0.9)
    object:SetShadowOffset(1, -1)
end

-- the buttons take font objects: a font set on their words is lost again when the game changes their state
local faces
local function buttonFaces()
    if faces then return faces end
    faces = {}
    for key, color in pairs({ normal = TEXT, hover = LIGHT, off = DIM }) do
        local face = CreateFont("MonraUIMenu_" .. key)
        setFont(face, "menomonia.ttf", 14.5)
        face:SetTextColor(color[1], color[2], color[3])
        face:SetJustifyH("CENTER")
        faces[key] = face
    end
    return faces
end

-- a thin gold line, brightest in the middle
local function rule(frame, y, width)
    for side = -1, 1, 2 do
        local t = texture(frame, "ARTWORK", 0)
        t:SetTexture(UI.WHITE)
        t:SetSize(width / 2, 1)
        t:SetPoint(side < 0 and "TOPRIGHT" or "TOPLEFT", frame, "TOP", 0, -y)
        local faint, full = CreateColor(GOLD[1], GOLD[2], GOLD[3], 0), CreateColor(GOLD[1], GOLD[2], GOLD[3], 0.9)
        t:SetGradient("HORIZONTAL", side < 0 and faint or full, side < 0 and full or faint)
    end
end

local function canvas(frame)
    if frameArt then return frameArt end
    -- the torn edge twice over: once alone it lets too much of the game through
    for sub = -8, -7 do
        local torn = texture(frame, "BACKGROUND", sub, "popup")
        torn:SetPoint("TOP")
        torn:SetPoint("BOTTOM")
        torn:SetWidth(WIDTH)
    end
    local paint = texture(frame, "BACKGROUND", -6, "paint")
    paint:SetPoint("TOP", 0, -14.5)
    paint:SetPoint("BOTTOM", 0, 14.5)
    paint:SetWidth(WIDTH - 29)
    paint:SetVertexColor(0.47, 0.43, 0.39, 0.16)
    local wash = texture(frame, "BACKGROUND", -5, "wash")
    wash:SetSize(232, 49)
    wash:SetPoint("TOP", 0, -19)
    wash:SetVertexColor(1, 0.86, 0.59)
    local title = frame:CreateFontString(nil, "OVERLAY")
    setFont(title, "headlines.ttf", 26.5)
    title:SetTextColor(LIGHT[1], LIGHT[2], LIGHT[3])
    title:SetPoint("CENTER", frame, "TOP", 0, -42)
    rule(frame, 67, 186)
    frameArt = { title = title }
    return frameArt
end

-- the words in the face that fits the button's state (a font set on them by another file is put back to ours)
local function face(button, pointed)
    local words = button:GetFontString()
    if not words then return end
    local f = buttonFaces()
    words:SetFontObject(not button:IsEnabled() and f.off or pointed and f.hover or f.normal)
end

local function point(button, on)
    local p = made[button]
    p.stroke:SetShown(on)
    p.ink:SetAlpha(on and 0.55 or 0.95)
    face(button, on)
end

-- The game empties OnEnter and OnLeave of its own buttons every time it builds the menu, our hooks with them: they are
-- put on again then (see InitButtons below). Another addon's button keeps them, so it is hooked only once.
local function listen(button)
    local p = made[button]
    if p.heard then return end
    p.heard = true
    local f = buttonFaces()
    button:SetNormalFontObject(f.normal)
    button:SetHighlightFontObject(f.hover)
    button:SetDisabledFontObject(f.off)
    button:HookScript("OnEnter", function(self) point(self, self:IsEnabled() and true or false) end)
    button:HookScript("OnLeave", function(self) point(self, false) end)
    point(button, false)
end

local function pieces(button)
    local p = made[button]
    if p then return p end
    p = {}
    made[button] = p
    p.stroke = texture(button, "BACKGROUND", -5, "stroke")
    p.stroke:SetSize(226, 44)
    p.stroke:SetPoint("CENTER")
    p.stroke:SetVertexColor(0.87, 0.63, 0.24, 0.82)
    p.ink = texture(button, "BACKGROUND", -4, "ink")
    p.ink:SetSize(203, 31)
    p.ink:SetPoint("CENTER")
    p.stroke:Hide()
    button:HookScript("OnHide", function(self) point(self, false) end)
    return p
end

local function dressButton(button)
    local p = pieces(button)
    listen(button)
    -- the game's red art, and what another skin (or our own library's fallback) drew on it
    for _, region in ipairs({ button:GetRegions() }) do
        if region:GetObjectType() == "Texture" and not UI.Skin.Ours[region] then region:SetAlpha(0) end
    end
    face(button, p.stroke:IsShown())
end

local placed = setmetatable({}, { __mode = "k" }) -- button -> how far down we last put it
local homes = setmetatable({}, { __mode = "k" }) -- another addon's button -> the game entry it stands after

-- is it still where we left it?
local function stands(button, frame)
    local at, to, _, _, y = button:GetPoint(1)
    return at == "TOP" and to == frame and placed[button] ~= nil and math.abs((y or 0) + placed[button]) < 0.5
end

local function higher(a, b) return a:GetTop() > b:GetTop() end

-- The game's buttons in its own order, with those other addons hung on the menu between them. An addon that placed its
-- button only once leaves it where we moved it, so which entry it follows is remembered; one that placed it anew is
-- read from where it put it.
local function entries(frame)
    local game, others, list = {}, {}, {}
    for _, child in ipairs({ frame:GetChildren() }) do
        if child:GetObjectType() == "Button" and not (child.IsForbidden and child:IsForbidden()) and child:IsShown()
            and child.GetText and child:GetText() and child:GetTop() then
            local side = child.layoutIndex and game or others
            side[#side + 1] = child
            list[#list + 1] = child
        end
    end
    table.sort(game, function(a, b) return a.layoutIndex < b.layoutIndex end)
    table.sort(others, higher)
    local order, index = {}, {}
    for _, button in ipairs(game) do
        order[button] = button.layoutIndex
        index[button:GetText()] = button.layoutIndex
    end
    for i, button in ipairs(others) do
        local home = homes[button]
        if not (home and stands(button, frame)) then
            local at, to, toPoint = button:GetPoint(1)
            local under = at == "TOP" and toPoint == "BOTTOM" and order[to] and to
            if under and homes[under] then
                home = { after = homes[under].after, at = homes[under].at, step = homes[under].step + 0.0001 }
            else
                if not under then
                    for _, entry in ipairs(game) do
                        if entry:GetTop() >= button:GetTop() then under = entry end
                    end
                end
                home = { after = under and under:GetText(), at = under and under.layoutIndex, step = 0.5 + i / 1000 }
            end
            homes[button] = home
        end
        -- the game leaves some entries out at times: then the ones after it have moved up into its place
        order[button] = (home.after and (index[home.after] or home.at - 1) or 0) + home.step
    end
    table.sort(list, function(a, b) return order[a] < order[b] end)
    return list
end

-- one even column, a wider gap before the addon list, before logging out and before going back
local function arrange(frame)
    local list = entries(frame)
    if #list == 0 then return end
    local starts = {}
    for _, words in ipairs({ ADDONS, LOG_OUT, RETURN_TO_GAME }) do starts[words] = true end
    -- in a fight the menu is painted only: moving or sizing its parts from addon code is blocked and blamed on us
    local fight = InCombatLockdown()
    local y = TOP
    for i, button in ipairs(list) do
        dressButton(button)
        if i > 1 then y = y + STEP + (starts[button:GetText()] and BREAK or 0) end
        if not fight then
            button:ClearAllPoints()
            button:SetSize(200, TALL)
            button:SetPoint("TOP", frame, "TOP", 0, -y)
            placed[button] = y
        end
    end
    if not fight then frame:SetHeight(y + TALL + BOTTOM) end
end

local function dress(frame)
    for _, part in ipairs({ frame.Border or false, frame.NineSlice or false, frame.Bg or false }) do
        if part then part:SetAlpha(0) end
    end
    local art = canvas(frame)
    local header = frame.Header
    if header then
        for _, key in ipairs({ "LeftBG", "CenterBG", "RightBG" }) do
            if header[key] then header[key]:SetAlpha(0) end
        end
        if header.Text then header.Text:SetAlpha(0) end
    end
    art.title:SetText(header and header.Text and header.Text:GetText() or MAINMENU_BUTTON)
    arrange(frame)
end

local function dressShown(frame)
    if frame:IsShown() then UI.Try(dress, frame) end
end

-- Dressed inside the game's own calls, so the stock menu is never on screen. Layout runs at every opening and rebuild.
-- OnShow ends after every hook on Layout, so buttons other addons hang there are in too; one that comes later still is
-- picked up a frame after.
local function follow(frame)
    hooksecurefunc(frame, "Layout", function(self)
        dressShown(self)
        C_Timer.After(0, function() dressShown(self) end)
    end)
    frame:HookScript("OnShow", dressShown)
    if frame.InitButtons then
        hooksecurefunc(frame, "InitButtons", function(self)
            if not self.buttonPool then return end
            for button in self.buttonPool:EnumerateActive() do
                if made[button] then made[button].heard = false end
            end
        end)
    end
end

UI.Module("skinsystem", function()
    -- hooked before the first opening: the windows' clock would only notice the menu a moment after it is up
    UI.Skin.When("GameMenuFrame", function()
        if GameMenuFrame.Layout then follow(GameMenuFrame) end
        UI.Skin.Frame("GameMenuFrame", dress)
    end)
end)
