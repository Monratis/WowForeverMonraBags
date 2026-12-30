-- The painted pieces of the social window (SocialWindow.lua): the game's friends window's shape in our style - a torn
-- canvas, the icon in a ring, ink tabs under the window, a two-line list and a side drawer. Our frames only.
local UI = MonraUI.UI
local P = UI.Painted

local Look = { W = 420, H = 620, FOOT = 38, BNET = { 0.43, 0.78, 0.96 }, DIM = { 0.44, 0.45, 0.50 } }
UI.SocialLook = Look

local MEDIA = "Interface\\AddOns\\MonraUI\\media\\"
local FLAT = "Interface\\Buttons\\WHITE8x8"
local ROUND = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
local GOLD, CREAM, TEXT, MUTED = P.GOLD, P.CREAM, P.TEXT, P.MUTED
local BRUSH = UI.Shell.BRUSH
local ROW_H = 38

local Shell = UI.Shell
local img, rule = Shell.img, Shell.rule
local words = Shell.words
Look.img, Look.words, Look.ground = img, words, Shell.ground

---------------------------------------------------------------------------
-- The window: canvas, icon in a ring, title on a stroke, the pages as ink tabs under it
---------------------------------------------------------------------------
local function bottomTab(window, label, key, x, width, also)
    local tab = CreateFrame("Button", nil, window)
    P.place(tab, window, x, Look.H - 8, width, 40)
    local ink = tab:CreateTexture(nil, "BACKGROUND")
    ink:SetTexture(MEDIA .. "ink.tga")
    ink:SetPoint("TOPLEFT", -6, 0)
    ink:SetPoint("TOPRIGHT", 6, 0)
    local light = img(tab, "stroke.tga", nil, nil, nil, nil, GOLD, 0.95, "ARTWORK")
    light:SetPoint("BOTTOMLEFT", 8, 4)
    light:SetPoint("BOTTOMRIGHT", -8, 4)
    light:SetHeight(9)
    tab.label = P.words(tab, 12, MUTED, false, "CENTER")
    tab.label:SetText(label)
    function tab:SetOn(open)
        self.on = open == key or (also ~= nil and open == also)
        ink:SetHeight(self.on and 40 or 33)
        light:SetShown(self.on)
        self.label:ClearAllPoints()
        self.label:SetPoint("CENTER", self, "TOP", 0, self.on and -21 or -17)
        P.color(self.label, self.on and CREAM or MUTED)
    end
    tab:SetScript("OnEnter", function(self) P.color(self.label, CREAM) end)
    tab:SetScript("OnLeave", function(self) P.color(self.label, self.on and CREAM or MUTED) end)
    tab:SetScript("OnClick", function() window:Go(key) end)
    tab.padSkip = true -- LB / RB step through them
    tab:SetOn(nil)
    return tab
end

function Look.dress(window)
    Shell.head(window, Look.W, "people")
    local x = 8
    for _, tab in ipairs({ { "Friends", "friends", 72, "private" }, { "Guild", "guild", 62 },
        { "Communities", "communities", 108 }, { "Who", "who", 54 }, { "Group", "group", 64 } }) do
        window.tabs[#window.tabs + 1] = bottomTab(window, tab[1], tab[2], x, tab[3], tab[4])
        x = x + tab[3] + 11
    end
end

-- "Friends" and "Private" over the list, when the private list is installed
function Look.subtabs(page, y)
    for i, tab in ipairs({ { "Friends", "friends" }, { "Private", "private" } }) do
        local b = CreateFrame("Button", nil, page)
        P.place(b, page, 14 + (i - 1) * 94, y, 92, 32)
        local on = page.def.key == tab[2]
        if on then
            local ink = img(b, "ink.tga", -4, -1, 100, 34)
            ink:SetDrawLayer("BACKGROUND", -2)
            img(b, "stroke.tga", 10, 22, 72, 9, GOLD, 0.9, "ARTWORK")
        end
        local label = P.words(b, 13, on and CREAM or MUTED, false, "CENTER")
        label:SetPoint("CENTER")
        label:SetText(tab[1])
        b:SetScript("OnClick", function() page.window:Go(tab[2]) end)
    end
end

---------------------------------------------------------------------------
-- A small menu of our own: the game's dropdowns taint
---------------------------------------------------------------------------
-- entries: { label, click, on }. The same anchor again closes it.
function Look.menu(page, anchor, entries, wide)
    local menu = page.menu
    if not menu then
        menu = CreateFrame("Frame", nil, page)
        menu:SetFrameLevel(page:GetFrameLevel() + 30)
        menu:EnableMouse(true)
        menu:SetClampedToScreen(true)
        local back = menu:CreateTexture(nil, "BACKGROUND")
        back:SetPoint("TOPLEFT", 2, -2)
        back:SetPoint("BOTTOMRIGHT", -2, 2)
        back:SetColorTexture(0.03, 0.035, 0.05, 1)
        local line = P.slice(menu, "box6line.tga", 9, "BORDER", 0)
        line:SetAllPoints()
        line:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 0.55)
        menu.rows = {}
        menu:Hide()
        page.menu = menu
        page:HookScript("OnHide", function() menu:Hide() end)
    end
    if menu:IsShown() and menu.anchor == anchor then return menu:Hide() end
    menu.anchor = anchor
    local width = wide or math.max(anchor:GetWidth(), 130)
    local lines = math.min(#entries, 16) -- a long list goes on in further columns
    for i, entry in ipairs(entries) do
        local row = menu.rows[i]
        if not row then
            row = CreateFrame("Button", nil, menu)
            local hi = row:CreateTexture(nil, "HIGHLIGHT")
            hi:SetAllPoints()
            hi:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.18)
            row.label = P.words(row, 12, TEXT)
            row.label:SetPoint("LEFT", 10, 0)
            row.label:SetPoint("RIGHT", -6, 0)
            row:SetScript("OnClick", function(self)
                menu:Hide()
                self.click()
            end)
            menu.rows[i] = row
        end
        row:SetSize(width - 8, 24)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 4 + math.floor((i - 1) / 16) * width, -4 - ((i - 1) % 16) * 24)
        row.label:SetText(entry[1])
        P.color(row.label, entry[3] and CREAM or TEXT)
        row.click = entry[2]
        row:Show()
    end
    for i = #entries + 1, #menu.rows do menu.rows[i]:Hide() end
    local height = lines * 24 + 8
    menu:SetSize(width * math.ceil(#entries / 16), height)
    menu:ClearAllPoints()
    -- upward where there is no room under the anchor
    local bottom = anchor:GetBottom()
    if bottom and bottom < height then
        menu:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, 2)
    else
        menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    end
    menu:Show()
end

---------------------------------------------------------------------------
-- The list: a status dot, the name and who beside it, where underneath; section names on a stroke
---------------------------------------------------------------------------
-- draws a row for `who`, or a section name for { header = words }
local function drawRow(page, row, who)
    local header = who.header
    row.section:SetShown(header ~= nil)
    row.head:SetText(header or "")
    row.rule:SetShown(header ~= nil)
    row.stroke:SetShown(header ~= nil)
    row:EnableMouse(header == nil)
    row.padSkip = header ~= nil
    row.band:SetShown(header == nil)
    row.dot:SetShown(header == nil)
    local picked = header == nil and page.picked == who.key
    row.glow:SetShown(picked)
    row.bar:SetShown(picked)
    row.invite:SetShown(header == nil and who.invite == true)
    row.name:SetText(header and "" or who.name)
    row.extra:SetText(header and "" or who.sub or "")
    row.place:SetText(header and "" or who.where or "")
    row.right:SetText(header and "" or who.right or "")
    if header then return end
    if not who.online then
        row.dot:SetVertexColor(0.44, 0.45, 0.50)
    elseif who.away then
        row.dot:SetVertexColor(0.94, 0.82, 0.31)
    else
        row.dot:SetVertexColor(0.35, 0.85, 0.40)
    end
    P.color(row.name, who.online and (who.color or TEXT) or Look.DIM)
    P.color(row.place, who.online and MUTED or Look.DIM)
    -- the name takes what it needs, the character beside it the rest
    local room = who.invite and 290 or 320
    row.name:SetWidth(0)
    local used = math.min(row.name:GetStringWidth(), room)
    row.name:SetWidth(used + 1)
    row.extra:SetWidth(math.max(1, room - used - 8))
end

local function buildRow(page, row, width, click, invite)
    row.glow = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    row.glow:SetAllPoints()
    P.fade(row.glow, "HORIZONTAL", 0.24, 0.02)
    row.bar = img(row, FLAT, 0, 0, 2, ROW_H - 1, CREAM, 1, "BORDER")
    row.dot = img(row, ROUND, 8, 7, 9, 9, nil, 1, "ARTWORK")
    row.name = words(row, 13, 24, 4, TEXT)
    row.extra = P.words(row, 11, MUTED)
    row.extra:SetPoint("BOTTOMLEFT", row.name, "BOTTOMRIGHT", 7, 0)
    row.place = words(row, 11, 24, 21, MUTED, false, width - 70)
    row.right = P.words(row, 11, Look.DIM, false, "RIGHT")
    row.right:SetPoint("TOPRIGHT", -40, -21)
    row.right:SetWidth(150)
    -- section names sit low in their row, close to the names under them
    row.section = CreateFrame("Frame", nil, row)
    row.section:SetAllPoints()
    row.stroke = img(row, "brush.tga", 2, 16, 130, 15, BRUSH, 0.65, "ARTWORK")
    row.head = words(row.section, 13, 10, 17, CREAM, true)
    row.rule = rule(row, 0.6)
    row.rule:SetPoint("LEFT", row.head, "RIGHT", 8, 0)
    row.rule:SetPoint("RIGHT", -6, 0)
    row.invite = P.button(row, width - 30, 6, 24, 26, "+", { size = 15, click = function()
        if row.item then invite(row.item) end
    end })
    row.invite.padSkip = true -- with a pad the drawer's button invites
    row:SetScript("OnClick", function(self)
        if self.item and not self.item.header then click(self.item) end
    end)
end

-- page.list between `top` and `bottom` of the window, on its own dark ground (page.ground)
function Look.list(page, top, bottom, click, invite)
    page.ground = Look.ground(page, 14, top, Look.W - 28, bottom - top)
    local width = Look.W - 52
    local rows = math.floor((bottom - top - 8) / ROW_H)
    page.list = UI.Kit.List(page, { x = 22, y = -top - 4, width = width, rows = rows, height = ROW_H,
        build = function(row) buildRow(page, row, width, click, invite) end,
        start = function() return true end,
        draw = function(row, who) drawRow(page, row, who) end })
    page.lists[1] = page.list
    page.empty = P.words(page, 13, MUTED, false, "CENTER")
    page.empty:SetPoint("CENTER", page, "TOPLEFT", Look.W / 2, -(top + bottom) / 2)
    page.empty:SetWidth(width - 20)
    page.empty:SetWordWrap(true)
end

---------------------------------------------------------------------------
-- The drawer beside the window: what is known of the picked one, and what can be done
---------------------------------------------------------------------------
local DRAWER_W = 214

-- actions: { label, click(who), shown(who) }
function Look.drawer(page, actions)
    local drawer = CreateFrame("Frame", nil, page)
    drawer:SetWidth(DRAWER_W)
    drawer:EnableMouse(true)
    drawer:SetClampedToScreen(true) -- a long one (a raid member) stays on the screen
    drawer:Hide()
    local canvas = img(drawer, "canvas.tga", nil, nil, nil, nil, nil, 1, "BACKGROUND", -8)
    canvas:SetPoint("TOPLEFT", -6, 6)
    canvas:SetPoint("BOTTOMRIGHT", 6, -6)
    img(drawer, "brush.tga", 8, 16, 180, 22, BRUSH, 0.65, "BORDER")
    drawer.name = words(drawer, 15, 18, 17, CREAM, true, DRAWER_W - 30)
    drawer.facts = words(drawer, 12, 18, 52, TEXT, false, DRAWER_W - 32)
    drawer.facts:SetWordWrap(true)
    drawer.facts:SetJustifyV("TOP")
    drawer.facts:SetSpacing(3)
    drawer.buttons = {}
    for i, action in ipairs(actions) do
        local button
        button = P.button(drawer, 14, 0, DRAWER_W - 28, 28, action[1], { size = 12, click = function()
            if page.who then action[2](page.who, button) end
            page.window:Refresh()
        end })
        button.wanted, button.macro = action[3], action.macro
        drawer.buttons[i] = button
    end
    page.drawer = drawer
end

-- who = nil closes it
function Look.showDrawer(page, who)
    local drawer = page.drawer
    drawer:SetShown(who ~= nil)
    if not who then return end
    drawer.name:SetText(who.name)
    local facts = {}
    for _, fact in ipairs(who.facts or {}) do
        if fact[2] and fact[2] ~= "" then facts[#facts + 1] = "|cff70737f" .. fact[1] .. "|r\n" .. fact[2] end
    end
    drawer.facts:SetText(table.concat(facts, "\n\n"))
    local y = 52 + math.min(230, drawer.facts:GetStringHeight()) + 18
    for _, button in ipairs(drawer.buttons) do
        local shown = not button.wanted or button.wanted(who)
        button:SetShown(shown)
        if shown then
            P.place(button, drawer, 14, y)
            y = y + 34
        end
    end
    drawer:SetHeight(y + 10)
    -- on the right of the window, or on its left where the screen ends
    local window = page.window
    local right = (window:GetRight() or 0) + DRAWER_W + 14
    drawer:ClearAllPoints()
    if right * window:GetEffectiveScale() > UIParent:GetRight() * UIParent:GetEffectiveScale() then
        drawer:SetPoint("TOPRIGHT", window, "TOPLEFT", -14, -140)
    else
        drawer:SetPoint("TOPLEFT", window, "TOPRIGHT", 14, -140)
    end
end

---------------------------------------------------------------------------
-- A line to type in, on the same ground
---------------------------------------------------------------------------
function Look.field(page, x, y, width, hint, enter)
    Look.ground(page, x, y, width, 30, 0.85)
    local line = P.slice(page, "box6line.tga", 9, "BORDER", 0)
    P.place(line, page, x, y, width, 30)
    line:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 0.35)
    local box = CreateFrame("EditBox", nil, page)
    box.monraField = true -- the pad keyboard may fill it
    P.place(box, page, x + 1, y + 1, width - 2, 28)
    box:SetAutoFocus(false)
    P.face(box, 12)
    box:SetTextColor(TEXT[1], TEXT[2], TEXT[3])
    box:SetTextInsets(10, 10, 0, 0)
    box:SetMaxLetters(255)
    local ghost = P.words(box, 12, Look.DIM)
    ghost:SetPoint("LEFT", 10, 0)
    ghost:SetText(hint)
    box:SetScript("OnTextChanged", function(self) ghost:SetShown(self:GetText() == "") end)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    box:SetScript("OnEnterPressed", function() enter(box) end)
    box.line = line
    return box
end
