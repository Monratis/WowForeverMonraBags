-- The page over the quest log: Quest Buddy's (the next step, the steps after it, the quests ready to hand in) or the
-- party's. It is our own frame; the game's list stays where it is, under it. A click on a step leads there, a right
-- click skips it.
local UI = MonraUI.UI
local STYLE, Art, Data = UI.STYLE, UI.MapArt, UI.MapData

local Panel = {}
UI.MapPanel = Panel

local PAD = 8
local ICON, TEXT = 18, 38 -- the middle of the icon column, where the words start
local pane
local pool = { rows = {}, captions = {}, zones = {} }

local function act(fn, ...)
    if fn then
        local ok, err = pcall(fn, ...)
        if not ok then geterrorhandler()(err) end
    end
    if Panel.OnAction then Panel.OnAction() end
end

-- left: lead to the step, right: skip it (the step's key is read from the button at the click)
function Panel.StepClicks(b)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(self, click)
        if click == "RightButton" then
            if self.key then act(Data.Source().SkipStep, self.key) end
        elseif self.key then
            act(Data.Source().LeadStep, self.key)
        elseif self.run then
            act(self.run)
        end
    end)
end

Panel.STEP_TIP = { "Click: lead me there", "Right-click: skip" }

function Panel.Build(parent)
    pane = CreateFrame("Frame", nil, parent)
    pane:EnableMouse(true)
    local ground = Art.Tex(pane, nil, "BACKGROUND", -8)
    ground:SetAllPoints()
    ground:SetColorTexture(0.045, 0.047, 0.058, 1)
    -- the dark side of the window's own painting, then the page's brush over it
    local body = Art.Tex(pane, "body", "BACKGROUND", -7)
    body:SetAllPoints()
    if Art.GW2() then body:SetTexCoord(0.5, 0.95, 0.05, 0.95) end
    Art.Tex(pane, "page", "BACKGROUND", -6):SetAllPoints()
    local shade = Art.Tex(pane, nil, "BACKGROUND", -5)
    shade:SetAllPoints()
    shade:SetColorTexture(0, 0, 0, 0.30)
    for _, edge in ipairs(UI.Kit.Lines(pane, 1, 1, 1, 0.07)) do UI.Skin.Ours[edge] = true end

    pane.scroll = CreateFrame("ScrollFrame", nil, pane)
    pane.scroll:SetPoint("TOPLEFT", PAD, -PAD)
    pane.scroll:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    pane.body = CreateFrame("Frame", nil, pane.scroll)
    pane.body:SetSize(10, 10)
    pane.scroll:SetScrollChild(pane.body)
    pane.scroll:EnableMouseWheel(true)
    pane.scroll:SetScript("OnMouseWheel", function(self, delta)
        local room = math.max(0, (self.total or 0) - self:GetHeight())
        self:SetVerticalScroll(math.min(room, math.max(0, self:GetVerticalScroll() - delta * 40)))
    end)
    pane.empty = Art.Text(pane.body, 13, STYLE.dim)
    pane.empty:SetPoint("TOPLEFT", 4, -8)
    pane.empty:SetPoint("RIGHT", -4, 0)
    pane.empty:SetWordWrap(true)
    return pane
end

local function caption(title)
    local c = pool.captions[title]
    if c then return c end
    c = CreateFrame("Frame", nil, pane.body)
    c:SetHeight(28)
    local glow = Art.Tex(c, nil, "BACKGROUND", 0)
    glow:SetAllPoints()
    Art.Glow(glow, Art.GOLD, 0.28)
    local line = Art.Tex(c, "line", "ARTWORK", 0)
    line:SetPoint("BOTTOMLEFT")
    line:SetPoint("BOTTOMRIGHT")
    line:SetHeight(Art.GW2() and 3 or 1)
    c.text = Art.Text(c, 16, Art.LIGHT, true)
    c.text:SetPoint("LEFT", 8, 0)
    c.count = Art.Text(c, 12, Art.GOLD)
    c.count:SetPoint("RIGHT", -8, 0)
    c.text:SetText(title)
    pool.captions[title] = c
    return c
end

local function row(i)
    local r = pool.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, pane.body)
    r:SetHeight(40)
    r.line = Art.Tex(r, nil, "BACKGROUND", -6)
    r.line:SetColorTexture(1, 1, 1, 0.07)
    r.line:SetPoint("BOTTOMLEFT", TEXT, 0)
    r.line:SetPoint("BOTTOMRIGHT", -4, 0)
    r.line:SetHeight(1)
    r.lit = Art.Tex(r, nil, "BACKGROUND", -5)
    r.lit:SetAllPoints()
    Art.Glow(r.lit, Art.GOLD, 0.26)
    r.bar = Art.Tex(r, nil, "BORDER", 0)
    r.bar:SetColorTexture(Art.LIGHT[1], Art.LIGHT[2], Art.LIGHT[3], 1)
    r.bar:SetPoint("TOPLEFT")
    r.bar:SetPoint("BOTTOMLEFT")
    r.bar:SetWidth(2)
    local wash = r:CreateTexture(nil, "HIGHLIGHT")
    wash:SetColorTexture(1, 1, 1, 0.08)
    wash:SetAllPoints()
    r.mark = Art.Badge(r, 22)
    r.mark:SetPoint("CENTER", r, "LEFT", ICON, 0)
    r.side = Art.Text(r, 12, STYLE.dim)
    r.side:SetJustifyH("RIGHT")
    r.name = Art.Text(r, 14, STYLE.text)
    r.detail = Art.Text(r, 12, STYLE.dim)
    r.detail:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -5)
    r.detail:SetPoint("RIGHT", -8, 0)
    Art.Hover(r)
    Panel.StepClicks(r)
    pool.rows[i] = r
    return r
end

-- the next step: a gold-lined row, a little taller than the others
local function nextCard()
    local c = pool.next
    if c then return c end
    c = CreateFrame("Button", nil, pane.body)
    c:SetHeight(54)
    local ground = Art.Tex(c, nil, "BACKGROUND", -6)
    ground:SetAllPoints()
    ground:SetColorTexture(0, 0, 0, 0.55)
    local glow = Art.Tex(c, nil, "BACKGROUND", -5)
    glow:SetAllPoints()
    Art.Glow(glow, Art.GOLD, 0.26)
    for _, edge in ipairs(UI.Kit.Lines(c, Art.GOLD[1], Art.GOLD[2], Art.GOLD[3], 0.45)) do UI.Skin.Ours[edge] = true end
    local wash = c:CreateTexture(nil, "HIGHLIGHT")
    wash:SetColorTexture(1, 1, 1, 0.07)
    wash:SetAllPoints()
    local star = Art.Tex(c, "star", "ARTWORK", 0)
    star:SetSize(28, 28)
    star:SetPoint("CENTER", c, "LEFT", ICON, 0)
    c.side = Art.Text(c, 12, STYLE.muted or STYLE.dim)
    c.side:SetPoint("TOPRIGHT", -8, -9)
    c.name = Art.Text(c, 15, Art.LIGHT)
    c.name:SetPoint("TOPLEFT", TEXT, -8)
    c.name:SetPoint("RIGHT", c.side, "LEFT", -6, 0)
    c.detail = Art.Text(c, 12, STYLE.muted or STYLE.dim)
    c.detail:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -6)
    c.detail:SetPoint("RIGHT", -6, 0)
    c.tip = Panel.STEP_TIP
    Art.Hover(c)
    Panel.StepClicks(c)
    pool.next = c
    return c
end

-- lays the page out from the top: captions, rows and the card
local function writer()
    local y, rows, zones, used = 0, 0, 0, {}
    local w = {}
    function w.put(frame, height, gap)
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", pane.body, "TOPLEFT", 0, -y)
        frame:SetPoint("RIGHT", pane.body, "RIGHT", 0, 0)
        frame:Show()
        y = y + height + (gap or 2)
    end
    function w.section(title, count)
        if y > 0 then y = y + 6 end
        local c = caption(title)
        used[title] = true
        c.count:SetText(count or "")
        w.put(c, 28, 4)
    end
    -- a zone's name over its quests
    function w.zone(name)
        zones = zones + 1
        local z = pool.zones[zones]
        if not z then
            z = CreateFrame("Frame", nil, pane.body)
            z:SetHeight(26)
            z.text = Art.Text(z, 12, Art.GOLD)
            z.text:SetPoint("BOTTOMLEFT", 8, 4)
            local rule = Art.Tex(z, nil, "ARTWORK", 0)
            rule:SetColorTexture(Art.GOLD[1], Art.GOLD[2], Art.GOLD[3], 0.30)
            rule:SetPoint("LEFT", z.text, "RIGHT", 8, 0)
            rule:SetPoint("RIGHT", -4, 0)
            rule:SetHeight(1)
            pool.zones[zones] = z
        end
        z.text:SetText(name)
        w.put(z, 26, 0)
    end
    function w.line(o)
        rows = rows + 1
        local r = row(rows)
        r.mark:Set(o.mark, o.mark == "?" and Art.LIGHT or STYLE.muted or STYLE.dim)
        r.name:SetText(o.name)
        r.detail:SetText(o.detail or "")
        r.side:SetText(o.side or "")
        r.key, r.run, r.tip = o.key, o.run, o.key and Panel.STEP_TIP or nil
        r.lit:SetShown(o.lit and true or false)
        r.bar:SetShown(o.lit and true or false)
        -- without a second line the row is lower and the name sits in its middle
        local slim = o.detail == nil
        local height = slim and 32 or 46
        r:SetHeight(height)
        r.name:ClearAllPoints()
        r.side:ClearAllPoints()
        if slim then
            r.name:SetPoint("LEFT", TEXT, 0)
            r.side:SetPoint("RIGHT", -8, 0)
        else
            r.name:SetPoint("TOPLEFT", TEXT, -7)
            r.side:SetPoint("TOPRIGHT", -8, -8)
        end
        r.name:SetPoint("RIGHT", r.side, "LEFT", -8, 0)
        w.put(r, height, 0)
    end
    function w.finish()
        for i = rows + 1, #pool.rows do pool.rows[i]:Hide() end
        for title, c in pairs(pool.captions) do
            if not used[title] then c:Hide() end
        end
        for i = zones + 1, #pool.zones do pool.zones[i]:Hide() end
        pane.empty:SetShown(y == 0)
        pane.body:SetHeight(math.max(10, y))
        pane.scroll.total = y
    end
    return w
end

local function safeKey(item)
    if not item then return nil end
    if not UI.Secret(item.questID) and item.questID ~= nil then return item.questID end
    if not UI.Secret(item.name) and item.name ~= nil then return item.name end
    return nil
end

local function buddyPage(w)
    local source = Data.Source()
    local steps = source.GetRouteSteps(6)
    local turnins = source.GetTurnIns()
    local first = steps[1]
    local away, zones = {}, Data.Zones()
    for _, q in ipairs(turnins) do
        -- the game may know the way where Quest Buddy has no place for the hand-in
        q.distance = q.distance or Data.Yards(q.questID)
        local key = safeKey(q)
        if key ~= nil then away[key] = Data.Distance(q.distance) end
    end
    if first then
        w.section("Next step")
        local c = nextCard()
        c.key = first.key
        c.name:SetText(first.name)
        c.detail:SetText(first.detail and (first.word .. "  " .. first.detail) or first.word)
        local firstKey = safeKey(first)
        c.side:SetText(firstKey ~= nil and away[firstKey] or "")
        w.put(c, 54, 4)
    elseif pool.next then
        pool.next:Hide()
    end
    -- a step that hands a quest in is not listed a second time below
    local planned = {}
    for _, step in ipairs(steps) do
        local key = safeKey(step)
        if key ~= nil then planned[key] = true end
    end
    if #steps > 1 then
        w.section("Then")
        for i = 2, #steps do
            local step = steps[i]
            local detail = step.detail
            if detail == step.name then detail = nil end -- a hand-in named after who takes it
            local stepKey = safeKey(step)
            w.line({ mark = tostring(i), name = step.name, key = step.key, lit = step.current,
                side = stepKey ~= nil and away[stepKey] or nil,
                detail = detail and (step.word .. "  " .. detail) or step.word })
        end
    end
    local order, byZone, rest = {}, {}, 0
    for _, q in ipairs(turnins) do
        local key = safeKey(q)
        if key == nil or not planned[key] then
            local zone = zones[q.questID] or "Elsewhere"
            if not byZone[zone] then
                byZone[zone] = {}
                order[#order + 1] = zone
            end
            table.insert(byZone[zone], q)
            rest = rest + 1
        end
    end
    if rest > 0 then
        w.section("Also ready to hand in", tostring(rest))
        for _, zone in ipairs(order) do
            w.zone(zone)
            for _, q in ipairs(byZone[zone]) do
                w.line({ mark = "?", name = q.name, side = Data.Distance(q.distance),
                    run = function() source.PointToQuest(q.questID) end })
            end
        end
    end
    pane.empty:SetText("No quests to plan. Take a quest and the next step shows here.")
    return steps, turnins
end

local function partyPage(w)
    if pool.next then pool.next:Hide() end
    local source = Data.Source()
    local party = source.GetPartyQuests()
    if #party > 0 then
        w.section("Party", tostring(#party))
        for _, q in ipairs(party) do
            local who = {}
            for _, m in ipairs(q.members or {}) do who[#who + 1] = m.name .. " " .. m.done .. "/" .. m.total end
            w.line({ mark = "!", name = q.name, detail = table.concat(who, ", "),
                run = function() source.OpenQuestDetails(q.questID) end })
        end
    end
    pane.empty:SetText("No party progress. It shows when your group has quests in common.")
end

function Panel.Fill(page)
    pane.body:SetWidth(math.max(10, pane:GetWidth() - 2 * PAD))
    local w = writer()
    local steps, turnins
    if page == "party" then partyPage(w) else steps, turnins = buddyPage(w) end
    w.finish()
    return steps, turnins
end
