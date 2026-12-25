-- Quest Buddy beside the map: the next step of its route (lead me there, or skip it), the steps after it, the quests
-- ready to hand in and the party's progress, in our own column at the map's side. Nothing of the game is moved.
-- Without Quest Buddy (QuestTrackerProAPI) there is no column. Its buttons are plain Buttons, so the controller's
-- cursor reaches them; the one under it shows the A button.
local UI = MonraUI.UI
local STYLE = UI.STYLE

local WIDTH, PAD = 250, 8
local column, opener
local pool = { cards = {}, rows = {}, captions = {} }

local function api()
    local a = _G.QuestTrackerProAPI
    if a and a.GetRouteSteps and a.IsReady and a.IsReady() then return a end
end

local function hidden()
    return UI.DB().buddyColumnHidden and true or false
end

local function text(parent, size, color)
    local t = UI.Font(parent, size, "LEFT")
    t:SetFont(STANDARD_TEXT_FONT, size, "")
    t:SetShadowOffset(1, -1)
    UI.Color(t, color)
    return t
end

local function mark(button, on)
    local pad = _G.MonraGamepad
    if pad and pad.MarkButton then
        pad.MarkButton(button, on and pad.IsGamepadStyle() and "PAD1" or nil, { size = 18, point = "RIGHT", x = -9, y = 0 })
    end
end

local function button(parent, label, main)
    local b = CreateFrame("Button", nil, parent)
    b:SetHighlightTexture(UI.WHITE)
    b.label = text(b, 12, STYLE.text)
    b.label:SetPoint("CENTER")
    b.label:SetText(label)
    if main then UI.Skin.Primary[b] = true end
    UI.Skin.PlainButton(b)
    b:SetScript("OnEnter", function(self) mark(self, true) end)
    b:SetScript("OnLeave", function(self) mark(self, false) end)
    b:SetScript("OnHide", function(self) mark(self, false) end)
    return b
end

local draw -- below

local function act(fn, ...)
    if fn then pcall(fn, ...) end
    draw()
end

-- the next step: a card with its two buttons
local function nextCard()
    local c = pool.next
    if c then return c end
    c = CreateFrame("Frame", nil, column.body)
    UI.Skin.Plate(c, STYLE.panelHi, 1, 0, STYLE.edge, 1)
    c:SetHeight(92)
    c.word = text(c, 11, STYLE.accent)
    c.word:SetPoint("TOPLEFT", PAD, -PAD)
    c.name = text(c, 13, STYLE.title)
    c.name:SetPoint("TOPLEFT", c.word, "BOTTOMLEFT", 0, -3)
    c.name:SetPoint("RIGHT", -PAD, 0)
    c.detail = text(c, 12, STYLE.muted or STYLE.dim)
    c.detail:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -3)
    c.detail:SetPoint("RIGHT", -PAD, 0)
    c.lead = button(c, "Lead me", true)
    c.lead:SetSize(130, 24)
    c.lead:SetPoint("BOTTOMLEFT", PAD, PAD)
    c.lead:SetScript("OnClick", function()
        local a = api()
        if a then act(a.LeadStep, c.key) end
    end)
    c.skip = button(c, "Skip")
    c.skip:SetPoint("BOTTOMLEFT", c.lead, "BOTTOMRIGHT", 6, 0)
    c.skip:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    c.skip:SetHeight(24)
    c.skip:SetScript("OnClick", function()
        local a = api()
        if a then act(a.SkipStep, c.key) end
    end)
    pool.next = c
    return c
end

local function row(i)
    local r = pool.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, column.body)
    r:SetHeight(34)
    UI.Skin.Band(r, 0)
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetPoint("TOPLEFT", 0, -1)
    r.bg:SetPoint("BOTTOMRIGHT", 0, 1)
    r:SetHighlightTexture(UI.WHITE)
    r:GetHighlightTexture():SetAlpha(0.08)
    r.bar = r:CreateTexture(nil, "BORDER")
    r.bar:SetPoint("TOPLEFT", r.bg)
    r.bar:SetPoint("BOTTOMLEFT", r.bg)
    r.bar:SetWidth(3)
    r.name = text(r, 12, STYLE.text)
    r.name:SetPoint("TOPLEFT", PAD + 3, -4)
    r.name:SetPoint("RIGHT", -PAD, 0)
    r.detail = text(r, 11, STYLE.dim)
    r.detail:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2)
    r.detail:SetPoint("RIGHT", -PAD, 0)
    r:SetScript("OnEnter", function(self) mark(self, true) end)
    r:SetScript("OnLeave", function(self) mark(self, false) end)
    r:SetScript("OnHide", function(self) mark(self, false) end)
    r:SetScript("OnClick", function(self) if self.run then act(self.run) end end)
    pool.rows[i] = r
    return r
end

local function caption(i)
    local c = pool.captions[i]
    if c then return c end
    local Kit = UI.Kit
    c = CreateFrame("Frame", nil, column.body)
    c:SetHeight(23)
    local bar = Kit.Tex(c, "ARTWORK", 0)
    Kit.Fade(bar, "HORIZONTAL", Kit.GOLD[1], Kit.GOLD[2], Kit.GOLD[3], 0.28, 0)
    bar:SetAllPoints()
    local edge = Kit.Tex(c, "ARTWORK", 1, Kit.GOLD[1], Kit.GOLD[2], Kit.GOLD[3], 1)
    edge:SetPoint("TOPLEFT")
    edge:SetPoint("BOTTOMLEFT")
    edge:SetWidth(3)
    c.text = Kit.Text(c, 13, Kit.GOLD_TEXT)
    c.text:SetPoint("LEFT", 10, 0)
    pool.captions[i] = c
    return c
end

local function build(map)
    column = CreateFrame("Frame", "MonraUIQuestColumn", map)
    column:SetWidth(WIDTH)
    column:SetFrameStrata(map:GetFrameStrata())
    column:EnableMouse(true)
    -- the window canvas, narrow
    local Kit = UI.Kit
    Kit.Tex(column, "BACKGROUND", -8, 0.055, 0.062, 0.082, 0.98):SetAllPoints()
    local paint = Kit.Tex(column, "BACKGROUND", -7)
    paint:SetTexture(Kit.MEDIA .. "paint.tga")
    paint:SetVertexColor(0.30, 0.30, 0.31, 0.30)
    paint:SetAllPoints()
    Kit.Lines(column, 1, 1, 1, 0.13)
    column.head = text(column, 16, STYLE.title)
    column.head:SetPoint("TOPLEFT", PAD + 2, -PAD - 2)
    column.head:SetText("Quest Buddy")
    local close = button(column, "<")
    close:SetSize(22, 22)
    close:SetPoint("TOPRIGHT", -PAD, -5)
    close:SetScript("OnClick", function()
        UI.DB().buddyColumnHidden = true
        draw()
    end)
    column.body = CreateFrame("ScrollFrame", nil, column)
    column.body:SetPoint("TOPLEFT", PAD, -32)
    column.body:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    local list = CreateFrame("Frame", nil, column.body)
    list:SetSize(WIDTH - 2 * PAD, 10)
    column.body:SetScrollChild(list)
    column.body:EnableMouseWheel(true)
    column.body:SetScript("OnMouseWheel", function(self, delta)
        local room = math.max(0, (self.total or 0) - self:GetHeight())
        self:SetVerticalScroll(math.min(room, math.max(0, self:GetVerticalScroll() - delta * 34)))
    end)
    column.scroll, column.body = column.body, list
    column.empty = text(list, 12, STYLE.dim)
    column.empty:SetPoint("TOPLEFT", 2, -6)
    column.empty:SetPoint("RIGHT", -2, 0)
    column.empty:SetWordWrap(true)
    column.empty:SetText("No route yet. Take a quest and Quest Buddy plans one.")

    -- hidden: a small tab at the map's edge brings it back
    opener = button(map, "Quest Buddy >")
    opener:SetSize(110, 22)
    opener:SetScript("OnClick", function()
        UI.DB().buddyColumnHidden = nil
        draw()
    end)

    local since = 0
    column:SetScript("OnUpdate", function(_, elapsed)
        since = since + elapsed
        if since > 1 then
            since = 0
            draw()
        end
    end)
end

-- the column at the map's right, at its left when only that side has room, else not at all
local function place(map)
    local left, right = map:GetLeft(), map:GetRight()
    if not (left and right) then return false end
    local scale, screen = map:GetEffectiveScale(), UIParent:GetWidth() * UIParent:GetEffectiveScale()
    column:ClearAllPoints()
    opener:ClearAllPoints()
    if right * scale + (WIDTH + 4) * scale <= screen then
        column:SetPoint("TOPLEFT", map, "TOPRIGHT", 4, 0)
        column:SetPoint("BOTTOMLEFT", map, "BOTTOMRIGHT", 4, 0)
        opener:SetPoint("TOPLEFT", map, "TOPRIGHT", 2, -2)
    elseif left * scale >= (WIDTH + 4) * scale then
        column:SetPoint("TOPRIGHT", map, "TOPLEFT", -4, 0)
        column:SetPoint("BOTTOMRIGHT", map, "BOTTOMLEFT", -4, 0)
        opener:SetPoint("TOPRIGHT", map, "TOPLEFT", -2, -2)
    else
        return false
    end
    return true
end

function draw()
    local map = _G.WorldMapFrame
    local a = api()
    if not (map and map:IsShown() and a) then
        if column then
            column:Hide()
            opener:Hide()
        end
        return
    end
    if not column then build(map) end
    if not place(map) then
        column:Hide()
        opener:Hide()
        return
    end
    column:SetShown(not hidden())
    opener:SetShown(hidden())
    if hidden() then return end

    local y, rows, captions = 0, 0, 0
    local function put(frame, height, gap)
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", column.body, "TOPLEFT", 0, -y)
        frame:SetPoint("RIGHT", column.body, "RIGHT", 0, 0)
        frame:Show()
        y = y + height + (gap or 2)
    end
    local function section(title)
        captions = captions + 1
        if y > 0 then y = y + 6 end
        local c = caption(captions)
        c.text:SetText(title)
        put(c, 23, 4)
    end
    local function line(name, detail, strip, run)
        rows = rows + 1
        local r = row(rows)
        r.name:SetText(name)
        r.detail:SetText(detail or "")
        r.run = run
        UI.Paint(r.bg, STYLE.panelHi, rows % 2 == 0 and 0.35 or 0.6)
        UI.Paint(r.bar, strip or STYLE.border, strip and 1 or 0)
        put(r, 34, 1)
    end

    local steps = a.GetRouteSteps(5)
    local turnins = a.GetTurnIns()
    local party = a.GetPartyQuests()

    local first = steps[1]
    if first then
        local c = nextCard()
        c.key = first.key
        c.word:SetText(first.word)
        c.name:SetText(first.name)
        c.detail:SetText(first.detail or "")
        put(c, 92, 6)
    elseif pool.next then
        pool.next:Hide()
    end
    if #steps > 1 then
        section("Then")
        for i = 2, #steps do
            local s = steps[i]
            line(i .. ". " .. s.name, s.word .. "  " .. (s.detail or ""), s.current and STYLE.accent,
                function() a.LeadStep(s.key) end)
        end
    end
    if #turnins > 0 then
        section("Ready to hand in (" .. #turnins .. ")")
        for i = 1, math.min(4, #turnins) do
            local q = turnins[i]
            line(q.name, q.distance and (math.floor(q.distance + 0.5) .. " yd") or "Show the way",
                STYLE.heading, function() a.PointToQuest(q.questID) end)
        end
    end
    if #party > 0 then
        section("Party")
        for i = 1, math.min(4, #party) do
            local q = party[i]
            local who = {}
            for _, m in ipairs(q.members) do who[#who + 1] = m.name .. " " .. m.done .. "/" .. m.total end
            line(q.name, table.concat(who, ", "), nil, function() a.OpenQuestDetails(q.questID) end)
        end
    end

    for i = rows + 1, #pool.rows do pool.rows[i]:Hide() end
    for i = captions + 1, #pool.captions do pool.captions[i]:Hide() end
    column.empty:SetShown(y == 0)
    column.body:SetHeight(math.max(10, y))
    column.scroll.total = y
end

UI.Module("skinworld", function()
    local hooked
    local function ready()
        local map = _G.WorldMapFrame
        if not map or hooked then return end
        hooked = true
        -- a child of ours shows with the map and tells us; no script of the map is touched
        local watch = CreateFrame("Frame", nil, map)
        watch:SetScript("OnShow", draw)
        local events = CreateFrame("Frame")
        for _, event in ipairs({ "QUEST_LOG_UPDATE", "ZONE_CHANGED_NEW_AREA", "GROUP_ROSTER_UPDATE" }) do
            events:RegisterEvent(event)
        end
        events:SetScript("OnEvent", function() if map:IsShown() then draw() end end)
        local a = _G.QuestTrackerProAPI
        if a and a.OnRouteChanged then a.OnRouteChanged(function() if map:IsShown() then draw() end end) end
        if map:IsShown() then draw() end
    end
    UI.Skin.Frame("WorldMapFrame", function()
        ready()
    end)
end)
