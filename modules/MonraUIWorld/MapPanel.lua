-- The page over the quest log: Quest Buddy's (the next step, the steps after it, the quests ready to hand in), the
-- party's, or full quest details straight from Quest Buddy. It is our own frame; the game's list stays where it is,
-- under it. Left-click on a step leads & focuses it on the map, Shift-click opens its details, right-click skips it.
local UI = MonraUI.UI
local STYLE, Art, Data = UI.STYLE, UI.MapArt, UI.MapData

local Panel = {}
UI.MapPanel = Panel

local PAD = 8
local FOOT_H = 44
local ICON, TEXT = 18, 38 -- the middle of the icon column, where the words start
local pane
local pool = { rows = {}, captions = {}, zones = {} }
local dpool = { texts = {}, cards = {}, targets = {}, where = {}, rewards = {}, chain = {}, chips = {} }
local lastDetailID

local function act(fn, ...)
    if fn then
        local ok, err = pcall(fn, ...)
        if not ok then geterrorhandler()(err) end
    end
    if Panel.OnAction then Panel.OnAction() end
end

local function openDetails(questID)
    if type(questID) ~= "number" or questID <= 0 then return end
    if Panel.OnOpenDetails and Data.HasDetails() then
        Panel.OnOpenDetails(questID)
        return
    end
    local source = Data.Source()
    if source.OpenQuestDetails then act(source.OpenQuestDetails, questID) end
end

-- left: lead & focus on map, Shift: quest details, right: skip
function Panel.StepClicks(b)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(self, click)
        if click == "RightButton" then
            if self.key then act(Data.Source().SkipStep, self.key) end
            return
        end
        if IsShiftKeyDown and IsShiftKeyDown() and self.shiftRun then
            self.shiftRun()
            return
        end
        if IsShiftKeyDown and IsShiftKeyDown() and self.questID and Data.HasDetails() then
            openDetails(self.questID)
            return
        end
        if self.key then
            local src = Data.Source()
            act(src.LeadStep, self.key)
            if self.questID and src.FocusQuest and not src.LeadStep then act(src.FocusQuest, self.questID) end
        elseif self.run then
            act(self.run)
        end
    end)
end

Panel.STEP_TIP = { "Click: lead me there", "Shift-click: details  ·  Right-click: skip" }
Panel.QUEST_TIP = { "Click: lead & focus on map", "Shift-click: quest details" }
Panel.PARTY_TIP = { "Click: quest details", "Shift-click: lead & focus on map" }

local function safeNum(v)
    return (not UI.Secret(v) and type(v) == "number") and v or nil
end

local function setPlate(b, label, primary, danger)
    b.bg:SetColorTexture(primary and 0.24 or (danger and 0.20 or 0.11),
        primary and 0.19 or (danger and 0.08 or 0.105),
        primary and 0.10 or (danger and 0.08 or 0.11), 1)
    local edge = primary and Art.GOLD or (danger and { 0.88, 0.30, 0.26 } or Art.GOLD)
    b.edge:SetColorTexture(edge[1], edge[2], edge[3], primary and 0.90 or (danger and 0.60 or 0.50))
    b.text:SetText(label or "")
    b.text:SetTextColor(primary and Art.LIGHT[1] or (danger and 0.96 or STYLE.text[1]),
        primary and Art.LIGHT[2] or (danger and 0.62 or STYLE.text[2]),
        primary and Art.LIGHT[3] or (danger and 0.58 or STYLE.text[3]))
end

local function makePlateButton(parent, h, primary, danger)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(h or 26)
    b.bg = Art.Tex(b, nil, "BACKGROUND", 0)
    b.bg:SetAllPoints()
    b.edge = Art.Tex(b, nil, "BORDER", 0)
    b.edge:SetPoint("TOPLEFT")
    b.edge:SetPoint("TOPRIGHT")
    b.edge:SetHeight(1)
    for _, ln in ipairs(UI.Kit.Lines(b, 1, 1, 1, 0.12)) do UI.Skin.Ours[ln] = true end
    local wash = b:CreateTexture(nil, "HIGHLIGHT")
    wash:SetColorTexture(1, 1, 1, 0.10)
    wash:SetAllPoints()
    b.text = Art.Text(b, 12, STYLE.text)
    b.text:SetJustifyH("CENTER")
    b.text:SetPoint("LEFT", 4, 0)
    b.text:SetPoint("RIGHT", -4, 0)
    setPlate(b, "", primary, danger)
    b:SetScript("OnDisable", function(self) self:SetAlpha(0.45) end)
    b:SetScript("OnEnable", function(self) self:SetAlpha(1) end)
    return b
end

local function buildDetailBar(parent)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetPoint("BOTTOMLEFT", 0, 0)
    bar:SetPoint("BOTTOMRIGHT", 0, 0)
    bar:SetHeight(FOOT_H)
    local bg = Art.Tex(bar, nil, "BACKGROUND", -4)
    bg:SetAllPoints()
    bg:SetColorTexture(0.055, 0.052, 0.060, 0.98)
    local line = Art.Tex(bar, nil, "BORDER", 0)
    line:SetPoint("TOPLEFT")
    line:SetPoint("TOPRIGHT")
    line:SetHeight(1)
    line:SetColorTexture(Art.GOLD[1], Art.GOLD[2], Art.GOLD[3], 0.40)

    bar.go = makePlateButton(bar, 26, true)
    bar.track = makePlateButton(bar, 26)
    bar.link = makePlateButton(bar, 26)
    bar.share = makePlateButton(bar, 26)
    bar.abandon = makePlateButton(bar, 26, false, true)
    bar:Hide()
    return bar
end

function Panel.Build(parent)
    pane = CreateFrame("Frame", nil, parent)
    pane:EnableMouse(true)
    local ground = Art.Tex(pane, nil, "BACKGROUND", -8)
    ground:SetAllPoints()
    ground:SetColorTexture(0.045, 0.047, 0.058, 1)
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
    pane.detailBar = buildDetailBar(pane)
    return pane
end

local function hideListPool()
    for _, r in ipairs(pool.rows) do r:Hide() end
    for _, c in pairs(pool.captions) do c:Hide() end
    for _, z in ipairs(pool.zones) do z:Hide() end
    if pool.next then pool.next:Hide() end
    pane.empty:Hide()
end

local function hideDetailPool()
    for _, list in pairs(dpool) do
        for _, f in ipairs(list) do f:Hide() end
    end
    if pane.detailBar then pane.detailBar:Hide() end
    if pane.backBtn then pane.backBtn:Hide() end
    if pane.pill then pane.pill:Hide() end
    if pane.worthPill then pane.worthPill:Hide() end
    if pane.chainHead then pane.chainHead:Hide() end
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
    c.bar = Art.Tex(c, nil, "BORDER", 0)
    c.bar:SetColorTexture(Art.LIGHT[1], Art.LIGHT[2], Art.LIGHT[3], 1)
    c.bar:SetPoint("TOPLEFT")
    c.bar:SetPoint("BOTTOMLEFT")
    c.bar:SetWidth(2)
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
        r.key, r.run, r.questID, r.shiftRun = o.key, o.run, o.questID, o.shiftRun
        r.tip = o.tip or (o.key and Panel.STEP_TIP or nil)
        r.lit:SetShown(o.lit and true or false)
        r.bar:SetShown(o.lit and true or false)
        local slim = o.detail == nil or o.detail == ""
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
    local selected = Data.SelectedQuest and Data.SelectedQuest()
    local first = steps[1]
    local away, zones = {}, Data.Zones()
    for _, q in ipairs(turnins) do
        q.distance = q.distance or Data.Yards(q.questID)
        local key = safeKey(q)
        if key ~= nil then away[key] = Data.Distance(q.distance) end
    end
    local function stepDist(step)
        if step.distance then return Data.Distance(step.distance) end
        local key = safeKey(step)
        if key ~= nil and away[key] then return away[key] end
        if step.questID then return Data.Distance(Data.Yards(step.questID)) end
    end
    if first then
        w.section("Next step")
        local c = nextCard()
        c.key = first.key
        c.questID = first.questID
        c.shiftRun = nil
        c.name:SetText(first.name)
        local detail = first.detail
        if detail == first.name then detail = nil end
        c.detail:SetText(detail and (first.word .. "  " .. detail) or first.word)
        c.side:SetText(stepDist(first) or "")
        c.bar:SetShown(first.current or (selected ~= nil and first.questID == selected) or false)
        w.put(c, 54, 4)
    elseif pool.next then
        pool.next:Hide()
    end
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
            if detail == step.name then detail = nil end
            local lit = step.current or (selected ~= nil and step.questID == selected) or false
            w.line({ mark = tostring(i), name = step.name, key = step.key, questID = step.questID, lit = lit,
                side = stepDist(step), tip = Panel.STEP_TIP,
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
                local qid = q.questID
                w.line({ mark = "?", name = q.name, questID = qid, side = Data.Distance(q.distance),
                    lit = selected ~= nil and qid == selected, tip = Panel.QUEST_TIP,
                    run = function() source.PointToQuest(qid) end })
            end
        end
    end
    pane.empty:SetText("No quests to plan. Take a quest and the next step shows here.")
    return steps, turnins
end

local function partyPage(w)
    if pool.next then pool.next:Hide() end
    local source = Data.Source()
    local selected = Data.SelectedQuest and Data.SelectedQuest()
    local party = source.GetPartyQuests()
    if #party > 0 then
        w.section("Party", tostring(#party))
        for _, q in ipairs(party) do
            local qid = q.questID
            local who = {}
            for _, m in ipairs(q.members or {}) do who[#who + 1] = m.name .. " " .. m.done .. "/" .. m.total end
            w.line({ mark = "!", name = q.name, questID = qid, side = Data.Distance(q.distance),
                lit = selected ~= nil and qid == selected, tip = Panel.PARTY_TIP,
                detail = table.concat(who, ", "),
                run = function() openDetails(qid) end,
                shiftRun = function() act(source.PointToQuest, qid) end })
        end
    end
    pane.empty:SetText("No party progress. It shows when your group has quests in common.")
end

function Panel.Fill(page)
    hideDetailPool()
    lastDetailID = nil
    pane.scroll:ClearAllPoints()
    pane.scroll:SetPoint("TOPLEFT", PAD, -PAD)
    pane.scroll:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    pane.body:SetWidth(math.max(10, pane:GetWidth() - 2 * PAD))
    local w = writer()
    local steps, turnins
    if page == "party" then partyPage(w) else steps, turnins = buddyPage(w) end
    w.finish()
    return steps, turnins
end

---------------------------------------------------------------------------
-- Quest Buddy details page inside the map window
---------------------------------------------------------------------------

local function dText(idx, text, size, color, headline, width, wrap)
    local fs = dpool.texts[idx]
    if not fs then
        fs = Art.Text(pane.body, size, color, headline)
        dpool.texts[idx] = fs
    end
    local file = headline and "headlines.ttf" or "menomonia.ttf"
    local ok, set = false, false
    if Art.GW2() then ok, set = pcall(fs.SetFont, fs, "Interface\\AddOns\\GW2_UI\\Fonts\\" .. file, size, "") end
    if not (ok and set ~= false) then fs:SetFont(STANDARD_TEXT_FONT, size, "") end
    fs:SetWordWrap(wrap ~= false)
    fs:SetJustifyH("LEFT")
    fs:SetJustifyV("TOP")
    fs:SetSpacing(wrap ~= false and 2 or 0)
    fs:SetWidth(math.max(20, width))
    fs:SetText(text or "")
    local c = color or STYLE.text
    fs:SetTextColor(c[1], c[2], c[3])
    fs:Show()
    local h = safeNum(fs:GetStringHeight()) or size
    return fs, math.max(size, math.ceil(h))
end

local function dCard(idx)
    local f = dpool.cards[idx]
    if not f then
        f = CreateFrame("Button", nil, pane.body)
        f.bg = Art.Tex(f, nil, "BACKGROUND", -5)
        f.bg:SetAllPoints()
        f.bar = Art.Tex(f, nil, "BORDER", 0)
        f.bar:SetPoint("TOPLEFT")
        f.bar:SetPoint("BOTTOMLEFT")
        f.bar:SetWidth(2)
        f.hl = f:CreateTexture(nil, "HIGHLIGHT")
        f.hl:SetAllPoints()
        f.hl:SetColorTexture(1, 1, 1, 0.07)
        f.fs = Art.Text(f, 12, STYLE.text)
        f.fs:SetWordWrap(true)
        f.fs:SetJustifyH("LEFT")
        f.fs:SetJustifyV("TOP")
        f.fs:SetSpacing(2)
        f:SetScript("OnClick", function(self) if self.run then act(self.run) end end)
        Art.Hover(f)
        dpool.cards[idx] = f
    end
    return f
end

local function dChip(idx)
    local b = dpool.chips[idx]
    if not b then
        b = makePlateButton(pane.body, 20)
        b.text:SetFont(STANDARD_TEXT_FONT, 11, "")
        b:SetScript("OnClick", function(self) if self.run then act(self.run) end end)
        Art.Hover(b)
        dpool.chips[idx] = b
    end
    return b
end

local function makePill(parent)
    local f = CreateFrame("Button", nil, parent)
    f:SetHeight(18)
    f.bg = Art.Tex(f, nil, "BACKGROUND", 0)
    f.bg:SetAllPoints()
    f.text = Art.Text(f, 11, Art.LIGHT)
    f.text:SetPoint("CENTER", 0, 0)
    f:SetScript("OnEnter", function(self)
        if not self.lines or #self.lines == 0 then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        for _, line in ipairs(self.lines) do
            local c = line[2] or { 1, 1, 1 }
            GameTooltip:AddLine(line[1], c[1], c[2], c[3], true)
        end
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return f
end

local function setPill(f, text, col, lines)
    if not text or not col then
        f:Hide()
        return 0
    end
    f.text:SetText(text)
    f.text:SetTextColor(col[1], col[2], col[3])
    f.bg:SetColorTexture(col[1], col[2], col[3], 0.16)
    f.lines = lines
    local tw = safeNum(f.text:GetStringWidth()) or 40
    local w = math.max(36, math.ceil(tw) + 12)
    f:SetWidth(w)
    f:Show()
    return w
end

local function dRewardRow(idx)
    local b = dpool.rewards[idx]
    if not b then
        b = CreateFrame("Button", nil, pane.body)
        b:SetHeight(34)
        b.bg = Art.Tex(b, nil, "BACKGROUND", -5)
        b.bg:SetAllPoints()
        b.bg:SetColorTexture(1, 1, 1, 0.05)
        b.hl = b:CreateTexture(nil, "HIGHLIGHT")
        b.hl:SetAllPoints()
        b.hl:SetColorTexture(1, 1, 1, 0.09)
        b.icon = Art.Tex(b, nil, "ARTWORK", 0)
        b.icon:SetSize(28, 28)
        b.icon:SetPoint("LEFT", 4, 0)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.tag = Art.Text(b, 11, Art.GOLD)
        b.tag:SetJustifyH("RIGHT")
        b.tag:SetPoint("RIGHT", -6, 0)
        b.name = Art.Text(b, 12, STYLE.text)
        b.name:SetPoint("LEFT", b.icon, "RIGHT", 7, 0)
        b.name:SetPoint("RIGHT", b.tag, "LEFT", -6, 0)
        b:SetScript("OnEnter", function(self)
            if not self.itemID then return end
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetItemByID(self.itemID)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:SetScript("OnClick", function(self)
            if self.itemID and IsModifiedClick and IsModifiedClick("CHATLINK") then
                local link = select(2, C_Item.GetItemInfo(self.itemID))
                local insert = (ChatFrameUtil and ChatFrameUtil.InsertLink) or ChatEdit_InsertLink
                if link and insert then insert(link) end
            end
        end)
        dpool.rewards[idx] = b
    end
    return b
end

local function dChainRow(idx)
    local b = dpool.chain[idx]
    if not b then
        b = CreateFrame("Button", nil, pane.body)
        b:SetHeight(24)
        b.bg = Art.Tex(b, nil, "BACKGROUND", -5)
        b.bg:SetAllPoints()
        b.hl = b:CreateTexture(nil, "HIGHLIGHT")
        b.hl:SetAllPoints()
        b.hl:SetColorTexture(1, 1, 1, 0.08)
        b.mark = Art.Text(b, 11, STYLE.dim)
        b.mark:SetPoint("LEFT", 6, 0)
        b.tag = Art.Text(b, 10, Art.GOLD)
        b.tag:SetPoint("RIGHT", -6, 0)
        b.name = Art.Text(b, 12, STYLE.text)
        b.name:SetPoint("LEFT", 22, 0)
        b.name:SetPoint("RIGHT", b.tag, "LEFT", -4, 0)
        b:SetScript("OnClick", function(self)
            if self.questID then openDetails(self.questID) end
        end)
        dpool.chain[idx] = b
    end
    return b
end

function Panel.FillDetails(questID, onBack)
    hideListPool()
    hideDetailPool()
    local source = Data.Buddy()
    local d = source and source.GetQuestDetails and source.GetQuestDetails(questID)
    if not d then
        pane.empty:SetText("Quest details unavailable.")
        pane.empty:Show()
        return
    end
    local cw = math.max(120, pane:GetWidth() - 2 * PAD - 4)
    pane.scroll:ClearAllPoints()
    pane.scroll:SetPoint("TOPLEFT", PAD, -PAD)
    pane.scroll:SetPoint("BOTTOMRIGHT", -PAD, PAD + FOOT_H)
    pane.body:SetWidth(cw)
    -- Reset scroll & keep details frame clean
    if lastDetailID ~= questID then
        lastDetailID = questID
        pane.scroll:SetVerticalScroll(0)
    end

    local y, ti, ci, chi, ri, chni = 0, 0, 0, 0, 0, 0
    local function addText(txt, sz, col, head, w, wrap, gap)
        ti = ti + 1
        local fs, h = dText(ti, txt, sz, col, head, w or cw, wrap)
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", pane.body, "TOPLEFT", 0, -y)
        y = y + h + (gap or 4)
        return fs, h
    end
    local function addBand(label, count)
        if y > 4 then y = y + 8 end
        local c = caption(label)
        c.count:SetText(count or "")
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", pane.body, "TOPLEFT", 0, -y)
        c:SetPoint("RIGHT", pane.body, "RIGHT", 0, 0)
        c:Show()
        y = y + 30
    end
    local function addCard(txt, opts)
        ci = ci + 1
        local f = dCard(ci)
        local padX, padY = opts.padX or 8, opts.padY or 6
        f.fs:SetWidth(math.max(20, cw - padX * 2 - 4))
        f.fs:SetText(txt or "")
        local tc = opts.color or STYLE.text
        f.fs:SetTextColor(tc[1], tc[2], tc[3])
        f.fs:ClearAllPoints()
        f.fs:SetPoint("TOPLEFT", f, "TOPLEFT", padX + (opts.bar and 2 or 0), -padY)
        local th = safeNum(f.fs:GetStringHeight()) or 12
        local h = math.max(22, math.ceil(th) + padY * 2)
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", pane.body, "TOPLEFT", 0, -y)
        f:SetSize(cw, h)
        local bg = opts.bg or { 0.08, 0.08, 0.09, 0.85 }
        f.bg:SetColorTexture(bg[1], bg[2], bg[3], bg[4] or 0.85)
        if opts.bar then
            f.bar:SetColorTexture(opts.bar[1], opts.bar[2], opts.bar[3], 0.90)
            f.bar:Show()
        else
            f.bar:Hide()
        end
        f.run = opts.run
        f.tip = opts.tip
        f.hl:SetShown(opts.run ~= nil)
        f:EnableMouse(opts.run ~= nil)
        f:Show()
        y = y + h + (opts.gap or 4)
    end

    -- Back button
    if not pane.backBtn then
        pane.backBtn = makePlateButton(pane.body, 22)
        pane.backBtn:SetWidth(72)
    end
    setPlate(pane.backBtn, "Back")
    pane.backBtn:ClearAllPoints()
    pane.backBtn:SetPoint("TOPLEFT", pane.body, "TOPLEFT", 0, -y)
    pane.backBtn:SetScript("OnClick", function() if onBack then onBack() end end)
    pane.backBtn:Show()
    y = y + 28

    -- Title, meta, pills
    addText(d.title, 16, d.titleColor or Art.LIGHT, true, cw, true, 3)
    addText(d.meta, 11, STYLE.dim, false, cw, true, 5)
    if not pane.pill then pane.pill = makePill(pane.body) end
    if not pane.worthPill then pane.worthPill = makePill(pane.body) end
    local pw = setPill(pane.pill, d.statusText, d.statusColor)
    if pw > 0 then
        pane.pill:ClearAllPoints()
        pane.pill:SetPoint("TOPLEFT", pane.body, "TOPLEFT", 0, -y)
        local ww = setPill(pane.worthPill, d.worthTag, d.worthColor, d.worthLines)
        if ww > 0 then
            pane.worthPill:ClearAllPoints()
            pane.worthPill:SetPoint("LEFT", pane.pill, "RIGHT", 6, 0)
        end
        y = y + 24
    else
        pane.worthPill:Hide()
    end

    if d.alreadyDoneNote then
        addCard(d.alreadyDoneNote, { bg = { 0.08, 0.22, 0.12, 0.7 }, bar = { 0.42, 0.88, 0.5 }, color = { 0.55, 0.92, 0.6 } })
    end

    -- Objectives
    addBand("Objectives")
    for _, o in ipairs(d.objectives or {}) do
        if o.finished then
            addCard(o.text, { bg = { 0.07, 0.16, 0.10, 0.65 }, bar = { 0.42, 0.88, 0.5 }, color = { 0.55, 0.78, 0.62 } })
        else
            addCard(o.text, { bar = Art.GOLD, color = STYLE.text, tip = { "Click: lead me there" },
                run = function() source.GoToQuest(d.id, d.mode) end })
        end
    end
    if d.objectivesText then
        addCard(d.objectivesText, { bg = { 0.03, 0.03, 0.04, 0.75 }, color = STYLE.muted or STYLE.dim })
    end
    if d.journal then
        if d.journal.objective then
            addCard(d.journal.objective, { bg = { 0.06, 0.13, 0.20, 0.75 }, bar = { 0.35, 0.72, 1 }, color = { 0.80, 0.90, 1 } })
        end
        if d.journal.warning then
            addCard(d.journal.warning, { bg = { 0.20, 0.08, 0.07, 0.75 }, bar = { 0.95, 0.40, 0.35 }, color = { 1, 0.75, 0.72 } })
        end
    end

    -- Where to look (NPCs, objects, drops, clickable places)
    if d.targets and #d.targets > 0 then
        addBand("Where to look")
        for _, t in ipairs(d.targets) do
            local head = (t.rare and "|cffb899ff" or (t.rank == 1 or t.rank == 3) and "|cffffa040" or "|cffffedba")
                .. (t.name or "?") .. "|r"
            local body = { head }
            for _, ln in ipairs(t.infoLines or {}) do body[#body + 1] = ln end
            for _, nt in ipairs(t.notes or {}) do body[#body + 1] = "|cff8fd0ff" .. nt .. "|r" end
            addCard(table.concat(body, "\n"), { bg = { 0.07, 0.07, 0.085, 0.85 },
                bar = t.rare and { 0.72, 0.52, 1 } or nil, gap = 2 })
            if t.dungeon and source.GoToDungeon then
                chi = chi + 1
                local db = dChip(chi)
                setPlate(db, "Dungeon: " .. t.dungeon)
                db:SetWidth(cw)
                db:ClearAllPoints()
                db:SetPoint("TOPLEFT", pane.body, "TOPLEFT", 0, -y)
                db.tip = { "Click: show dungeon entrance on map" }
                db.run = function() source.GoToDungeon(t.dungeon, t.name) end
                db:Show()
                y = y + 23
            end
            for _, z in ipairs(t.zones or {}) do
                addText(z.name, 11, Art.GOLD, false, cw, false, 2)
                local px = 0
                for _, p in ipairs(z.places or {}) do
                    chi = chi + 1
                    local cb = dChip(chi)
                    local bw = 54
                    if px + bw > cw and px > 0 then px = 0; y = y + 22 end
                    setPlate(cb, ("%d, %d"):format(p.x + 0.5, p.y + 0.5))
                    cb:SetWidth(bw)
                    cb:ClearAllPoints()
                    cb:SetPoint("TOPLEFT", pane.body, "TOPLEFT", px, -y)
                    cb.tip = { "Click: set waypoint here" }
                    local area, lx, ly, nm = z.area, p.x, p.y, (t.name or "") .. " - " .. (d.title or "")
                    cb.run = function() source.GoToPlace(d.id, area, lx, ly, nm) end
                    cb:Show()
                    px = px + bw + 4
                end
                y = y + 24
            end
            y = y + 3
        end
    end

    -- Start / Turn-in
    if (d.whereLinks and #d.whereLinks > 0) or (d.whereLines and #d.whereLines > 0) then
        addBand("Where")
        for _, link in ipairs(d.whereLinks or {}) do
            local txt = (link.prefix or "") .. "|cff66b8ff" .. (link.name or "?") .. "|r"
            local ek, eid = link.entKind, link.id
            addCard(txt, { bg = { 0.06, 0.09, 0.13, 0.8 }, bar = { 0.35, 0.72, 1 }, tip = { "Click: mark on map" },
                run = function() source.GoToEntity(d.id, ek, eid, d.title) end })
        end
        if d.whereLines and #d.whereLines > 0 then
            addCard(table.concat(d.whereLines, "\n"), { bg = { 0.06, 0.08, 0.11, 0.75 }, color = STYLE.dim })
        end
    end

    -- Rewards
    local rw = d.rewards
    if rw and (rw.xpText or rw.moneyText or (rw.items and #rw.items > 0)) then
        addBand("Rewards")
        local top = {}
        if rw.xpText then top[#top + 1] = rw.xpText end
        if rw.moneyText then top[#top + 1] = rw.moneyText end
        if #top > 0 then
            addCard(table.concat(top, "   ·   "), { bg = { 0.14, 0.11, 0.06, 0.75 }, bar = Art.GOLD, color = Art.LIGHT })
        end
        for _, item in ipairs(rw.items or {}) do
            ri = ri + 1
            local rb = dRewardRow(ri)
            rb.itemID = item.itemID
            rb.icon:SetTexture(item.tex or 134400)
            local q = item.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[item.quality]
            local label = (item.name or "?") .. ((item.count or 1) > 1 and (" x" .. item.count) or "")
            rb.name:SetText(label)
            if q then rb.name:SetTextColor(q.r, q.g, q.b) else rb.name:SetTextColor(STYLE.text[1], STYLE.text[2], STYLE.text[3]) end
            local tag = item.upgradeText or ""
            if tag == "" and item.valueText then
                tag = (item.bestChoice and "* " or "") .. item.valueText
            end
            rb.tag:SetText(tag)
            rb.tag:SetTextColor(item.upgradeBig and 0.42 or Art.GOLD[1],
                item.upgradeBig and 0.88 or Art.GOLD[2],
                item.upgradeBig and 0.50 or Art.GOLD[3])
            rb:ClearAllPoints()
            rb:SetPoint("TOPLEFT", pane.body, "TOPLEFT", 0, -y)
            rb:SetWidth(cw)
            rb:Show()
            y = y + 37
        end
    end

    -- Quest chain
    if d.chain and d.chain.steps and #d.chain.steps > 0 then
        addBand("Chain", ("%d/%d"):format(d.chain.done or 0, d.chain.total or 0))
        for _, st in ipairs(d.chain.steps) do
            chni = chni + 1
            local cb = dChainRow(chni)
            cb.questID = st.id
            local indent = math.min(st.depth or 0, 3) * 8
            cb:ClearAllPoints()
            cb:SetPoint("TOPLEFT", pane.body, "TOPLEFT", indent, -y)
            cb:SetWidth(math.max(80, cw - indent))
            cb.bg:SetColorTexture(st.current and 0.24 or 0, st.current and 0.19 or 0, st.current and 0.10 or 0, st.current and 0.65 or 0)
            cb.mark:SetText(st.current and ">" or (st.done and "+" or (st.inLog and "*" or "·")))
            cb.mark:SetTextColor(st.done and 0.42 or (st.inLog and 0.40 or Art.GOLD[1]),
                st.done and 0.88 or (st.inLog and 0.75 or Art.GOLD[2]),
                st.done and 0.50 or (st.inLog and 1 or Art.GOLD[3]))
            cb.name:SetText(("[%s] %s"):format(st.level and st.level > 0 and st.level or "?", st.name or "?"))
            local c = st.current and Art.LIGHT or (st.done and STYLE.dim or (st.inLog and { 0.45, 0.78, 1 } or (st.color or STYLE.text)))
            cb.name:SetTextColor(c[1], c[2], c[3])
            cb.tag:SetText(st.isNext and "next" or (st.alt or ""))
            cb:Show()
            y = y + 25
        end
    end

    -- Description
    if d.description then
        addBand("Description")
        addCard(d.description, { bg = { 0.03, 0.03, 0.04, 0.80 }, padX = 10, padY = 8, color = STYLE.text })
    end

    pane.body:SetHeight(math.max(10, y + 6))
    pane.scroll.total = y + 6

    -- Action bar
    local bar = pane.detailBar
    local gap = 4
    local bw = math.floor((pane:GetWidth() - 12 - gap * 4) / 5)
    local x = 6
    local function placeBtn(b, label, w, enabled, fn)
        b:SetWidth(w)
        b:ClearAllPoints()
        b:SetPoint("LEFT", bar, "LEFT", x, 0)
        b.text:SetText(label)
        b:SetEnabled(enabled)
        b:SetScript("OnClick", function() if fn then act(fn) end end)
        b:Show()
        x = x + w + gap
    end
    local goW = pane:GetWidth() - 12 - gap * 4 - bw * 4
    placeBtn(bar.go, d.goLabel or "Go", math.max(54, goW), d.canGo and true or false, function()
        source.GoToQuest(d.id, d.mode)
    end)
    placeBtn(bar.track, d.tracked and "Untrack" or "Track", bw, d.inLog and true or false, function()
        source.ToggleTrackQuest(d.id)
    end)
    placeBtn(bar.link, "Link", bw, true, function()
        source.LinkQuest(d.id, d.title)
    end)
    placeBtn(bar.share, "Share", bw, d.canShare and true or false, function()
        source.ShareQuest(d.id)
    end)
    placeBtn(bar.abandon, "Abandon", bw, d.canAbandon and true or false, function()
        source.AbandonQuest(d.id)
    end)
    bar:Show()
end
