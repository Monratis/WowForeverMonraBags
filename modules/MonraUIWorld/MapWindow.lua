-- The map and quest log as one painted window: a header and a footer round it, tabs in the header and our page over
-- the quest log. WorldMapFrame and QuestMapFrame stay as they are, so every call, hook and pin other addons use
-- keeps working; only the close button is moved into the header's corner and made bigger.
-- OpenMap is optional: with it the window gets a switch in its menu and a button for its search. Its controller view
-- covers only the map's picture, so the window is the same with a gamepad as with mouse and keyboard.
local UI = MonraUI.UI
local STYLE, Art, Data, Panel = UI.STYLE, UI.MapArt, UI.MapData, UI.MapPanel

local HEAD_UP, HEAD_DOWN, FOOT = 34, 26, 40 -- the header above and below the window's top, the footer's height
local TAB, TAB_GAP = 34, 4
local CLOSE = 32 -- the close and size buttons, in the header's corner
local CORNER_Y = HEAD_UP - 4 - CLOSE / 2 -- the middle of that row, above the map's top
-- what the tabs leave free at the right end: the two buttons, and OpenMap's search beside them
local BUTTONS_ROOM, SEARCH_ROOM = 2 * CLOSE + 12, 200

local parts -- what we made: chrome (header, footer), tabs, pane

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------

-- the map always opens on the quests; a tab picked by hand lasts until it closes
local START_TAB = "quests"
local tab, overrideTab = START_TAB, nil
local detailQuestID, detailFromBlizz = nil, false

local function page()
    return overrideTab or tab
end

local function panelOn()
    return not UI.DB().mapPanelOff
end

local function openMap()
    return _G.OpenMapAPI
end

-- OpenMap's controller view draws its own picture over the map's
local function padView()
    local api = openMap()
    return api and api.Showing and api.Showing() == "pad" or false
end

---------------------------------------------------------------------------
-- Header and footer
---------------------------------------------------------------------------

-- The window's ground and header are painted on the map's own frame, under everything in it. GW2 UI dresses the
-- map itself when its skin is on: then these are left to it.
local function buildGround(map)
    if map.gwHeader then return {} end
    local made = {}
    local function piece(name, sub)
        -- the border layer: over the map plate's own trim line, under everything of the game's
        local t = Art.Tex(map, name, "BORDER", sub)
        made[#made + 1] = t
        return t
    end
    local body = Art.Tex(map, "body", "BACKGROUND", -6)
    made[#made + 1] = body
    body:SetAllPoints()
    local head = piece(nil, -6)
    head:SetColorTexture(0.078, 0.074, 0.078, 0.96)
    head:SetPoint("TOPLEFT", 0, HEAD_UP - 8)
    head:SetPoint("BOTTOMRIGHT", map, "TOPRIGHT", 0, -HEAD_DOWN)
    local left = piece("header", -5)
    left:SetPoint("TOPLEFT", 0, HEAD_UP)
    left:SetPoint("BOTTOMRIGHT", map, "TOPLEFT", 560, -HEAD_DOWN)
    local right = piece("headerRight", -5)
    right:SetPoint("TOPLEFT", map, "TOPRIGHT", -380, HEAD_UP)
    right:SetPoint("BOTTOMRIGHT", map, "TOPRIGHT", 0, -HEAD_DOWN)
    local crumbs = piece("crumbs", -4)
    crumbs:SetPoint("TOPLEFT", 0, -HEAD_DOWN)
    crumbs:SetPoint("BOTTOMRIGHT", map, "TOPRIGHT", 0, -HEAD_DOWN - 42)
    return made
end

local function buildHeader(chrome, map)
    local head = CreateFrame("Frame", nil, chrome)
    head:SetPoint("TOPLEFT", map, "TOPLEFT", 0, HEAD_UP)
    head:SetSize(10, HEAD_UP + HEAD_DOWN)
    local emblem = Art.Tex(head, "emblem", "OVERLAY", 0)
    emblem:SetSize(92, 92)
    emblem:SetPoint("CENTER", head, "LEFT", -4, 0)
    head.title = Art.Text(head, 28, Art.LIGHT, true)
    head.title:SetPoint("LEFT", 46, 0)
    head.key = Art.Text(head, 12, STYLE.muted or STYLE.dim)
    head.key:SetPoint("BOTTOMLEFT", head.title, "BOTTOMRIGHT", 14, 4)
    return head
end

local function footStat(foot, icon, after)
    local label = Art.Text(foot, 13, Art.LIGHT)
    if after then label:SetPoint("RIGHT", after, "LEFT", -40, 0) else label:SetPoint("RIGHT", -14, 0) end
    local art = Art.Tex(foot, icon, "ARTWORK", 0)
    art:SetSize(22, 22)
    art:SetPoint("RIGHT", label, "LEFT", -5, 0)
    return label
end

local function buildFooter(chrome, map)
    local foot = CreateFrame("Frame", nil, chrome)
    foot:SetPoint("TOPLEFT", map, "BOTTOMLEFT", 0, 0)
    foot:SetPoint("TOPRIGHT", map, "BOTTOMRIGHT", 0, 0)
    foot:SetHeight(FOOT)
    local ground = Art.Tex(foot, nil, "BACKGROUND", -8)
    ground:SetAllPoints()
    ground:SetColorTexture(0.07, 0.055, 0.052, 0.98)
    Art.Tex(foot, "footer", "BACKGROUND", -7):SetAllPoints()
    local line = Art.Tex(foot, nil, "BORDER", 0)
    line:SetColorTexture(Art.GOLD[1], Art.GOLD[2], Art.GOLD[3], 0.45)
    line:SetPoint("TOPLEFT")
    line:SetPoint("TOPRIGHT")
    line:SetHeight(1)

    foot.position = footStat(foot, "you")
    foot.ready = footStat(foot, "star", foot.position)
    foot.count = footStat(foot, "quests", foot.ready)

    -- the next step, whatever page is open: the whole line is its button
    local step = CreateFrame("Button", nil, foot)
    step:SetPoint("TOPLEFT", 8, -2)
    step:SetPoint("BOTTOM", 0, 2)
    step:SetPoint("RIGHT", foot.count, "LEFT", -40, 0)
    local wash = step:CreateTexture(nil, "HIGHLIGHT")
    wash:SetColorTexture(1, 1, 1, 0.07)
    wash:SetAllPoints()
    local star = Art.Tex(step, "star", "ARTWORK", 0)
    star:SetSize(26, 26)
    star:SetPoint("LEFT", 2, 0)
    step.star = star
    step.name = Art.Text(step, 15, Art.LIGHT)
    step.name:SetPoint("LEFT", star, "RIGHT", 6, 0)
    step.detail = Art.Text(step, 12, STYLE.muted or STYLE.dim)
    step.detail:SetPoint("LEFT", step.name, "RIGHT", 14, 0)
    step.detail:SetPoint("RIGHT", -4, 0)
    step.tip = Panel.STEP_TIP
    Art.Hover(step)
    Panel.StepClicks(step)
    foot.step = step
    -- on Quest Buddy's own page the card already shows the step, so the footer sums up the route
    foot.route = Art.Text(foot, 12, STYLE.muted or STYLE.dim)
    foot.route:SetPoint("LEFT", 14, 0)
    return foot
end

---------------------------------------------------------------------------
-- Side tabs, the search of OpenMap and the frame round the map
---------------------------------------------------------------------------

local TABS = {
    { page = "buddy", icon = "buddy", label = function() return Data.Buddy() and "Quest Buddy" or "Next steps" end },
    { page = "quests", icon = "quests", label = function() return "Quests" end },
    { page = "party", icon = "party", label = function() return "Party" end },
}

local draw -- below
local watched -- the frame that watches the map (it remembers the tab a quest's page took over from)

local function closeDetails()
    local wasBlizz = detailFromBlizz
    detailQuestID, detailFromBlizz = nil, false
    if wasBlizz and not InCombatLockdown() and type(_G.QuestMapFrame_CloseQuestDetails) == "function" then
        pcall(_G.QuestMapFrame_CloseQuestDetails)
    end
    if watched and watched.before then
        overrideTab, watched.before = nil, nil
    end
    draw()
end

local function buildTabs(chrome)
    local tabs = {}
    for i, info in ipairs(TABS) do
        local b = CreateFrame("Button", nil, chrome)
        b:SetSize(TAB, TAB)
        local ground = Art.Tex(b, nil, "BACKGROUND", -6)
        ground:SetAllPoints()
        ground:SetColorTexture(0.085, 0.08, 0.085, 0.96)
        b.glow = Art.Tex(b, nil, "BACKGROUND", -5)
        b.glow:SetAllPoints()
        Art.Glow(b.glow, Art.GOLD, 0.55)
        b.line = Art.Tex(b, nil, "BORDER", 0)
        b.line:SetColorTexture(Art.LIGHT[1], Art.LIGHT[2], Art.LIGHT[3], 1)
        b.line:SetPoint("BOTTOMLEFT")
        b.line:SetPoint("BOTTOMRIGHT")
        b.line:SetHeight(3)
        b.icon = Art.Tex(b, info.icon, "ARTWORK", 0)
        b.icon:SetPoint("CENTER")
        b.icon:SetSize(24, 24)
        local wash = b:CreateTexture(nil, "HIGHLIGHT")
        wash:SetColorTexture(1, 1, 1, 0.10)
        wash:SetAllPoints()
        b.info = info
        Art.Hover(b)
        b:SetScript("OnClick", function()
            if detailFromBlizz and not InCombatLockdown() and type(_G.QuestMapFrame_CloseQuestDetails) == "function" then
                pcall(_G.QuestMapFrame_CloseQuestDetails)
            end
            detailQuestID, detailFromBlizz = nil, false
            overrideTab = nil
            tab = info.page
            if watched then watched.before = nil end -- a tab picked by hand stays
            draw()
        end)
        tabs[i] = b
    end
    return tabs
end

-- OpenMap has its own search over the whole world; a field in the bar over the map opens it
local function buildSearch(chrome, map)
    local b = CreateFrame("Button", nil, chrome)
    b:SetSize(190, 24)
    -- left of the game's own filter button in that bar, where there is one
    local filter = map.WorldMapTrackingOptionsButton
    if filter then
        b:SetPoint("RIGHT", filter, "LEFT", -8, 0)
    elseif map.ScrollContainer then
        b:SetPoint("TOPRIGHT", map.ScrollContainer, "TOPRIGHT", -4, 36)
    else
        b:SetPoint("TOPRIGHT", map, "TOPRIGHT", -4, -36)
    end
    local ground = Art.Tex(b, nil, "BACKGROUND", -6)
    ground:SetAllPoints()
    ground:SetColorTexture(0, 0, 0, 0.55)
    for _, edge in ipairs(UI.Kit.Lines(b, 1, 1, 1, 0.14)) do UI.Skin.Ours[edge] = true end
    local wash = b:CreateTexture(nil, "HIGHLIGHT")
    wash:SetColorTexture(1, 1, 1, 0.08)
    wash:SetAllPoints()
    local label = Art.Text(b, 12, STYLE.dim)
    label:SetPoint("LEFT", 8, 0)
    label:SetText("Find a place...")
    Art.Hover(b)
    b:SetScript("OnClick", function() _G.OpenMap_Binding("search") end)
    return b
end

-- a dark rim round the map's picture
local function buildRim(chrome, map)
    local rim = CreateFrame("Frame", nil, chrome)
    local target = map.ScrollContainer or map
    rim:SetPoint("TOPLEFT", target, "TOPLEFT", -2, 2)
    rim:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", 2, -2)
    for _, edge in ipairs(UI.Kit.Lines(rim, 0, 0, 0, 1, 2)) do UI.Skin.Ours[edge] = true end
    -- the picture darkens towards its edges, and a thin gold line goes round it
    local function fade(orient, from, to, a, b, wide, high)
        local t = Art.Tex(rim, nil, "ARTWORK", 0)
        t:SetTexture(UI.WHITE)
        t:SetGradient(orient, CreateColor(0, 0, 0, from), CreateColor(0, 0, 0, to))
        t:SetPoint(a)
        t:SetPoint(b)
        if wide then t:SetWidth(wide) else t:SetHeight(high) end
    end
    fade("HORIZONTAL", 0.75, 0, "TOPLEFT", "BOTTOMLEFT", 20)
    fade("HORIZONTAL", 0, 0.75, "TOPRIGHT", "BOTTOMRIGHT", 20)
    fade("VERTICAL", 0, 0.75, "TOPLEFT", "TOPRIGHT", nil, 20)
    fade("VERTICAL", 0.75, 0, "BOTTOMLEFT", "BOTTOMRIGHT", nil, 20)
    local gold = CreateFrame("Frame", nil, rim)
    gold:SetPoint("TOPLEFT", -2, 2)
    gold:SetPoint("BOTTOMRIGHT", 2, -2)
    for _, edge in ipairs(UI.Kit.Lines(gold, Art.GOLD[1], Art.GOLD[2], Art.GOLD[3], 0.45)) do UI.Skin.Ours[edge] = true end
    return rim
end

-- GW2 UI's little square buttons over the game's close and size buttons (a child of each, so it draws above what the
-- dressing put there; the game's button still takes the click). Both get the same plate, which hides whatever the
-- button had of its own, so they look alike.
local function faces(map)
    local border = map.BorderFrame
    if not border then return {} end
    local made = {}
    local function face(button, piece)
        if not button then return end
        local cover = CreateFrame("Frame", nil, button)
        cover:SetAllPoints()
        local ground = Art.Tex(cover, nil, "BACKGROUND", -6)
        ground:SetAllPoints()
        ground:SetColorTexture(0.085, 0.08, 0.085, 1)
        for _, edge in ipairs(UI.Kit.Lines(cover, 1, 1, 1, 0.18)) do UI.Skin.Ours[edge] = true end
        local icon = Art.Tex(cover, piece, "ARTWORK", 0)
        icon:SetPoint("CENTER")
        icon:SetSize(CLOSE - 8, CLOSE - 8)
        local wash = Art.Tex(cover, nil, "OVERLAY", 0)
        wash:SetAllPoints()
        wash:SetColorTexture(1, 1, 1, 0.12)
        wash:Hide()
        button:HookScript("OnEnter", function() wash:Show() end)
        button:HookScript("OnLeave", function() wash:Hide() end)
        made[#made + 1] = cover
    end
    local size = border.MaximizeMinimizeFrame
    face(border.CloseButton, "close")
    face(size and size.MaximizeButton, "expand")
    face(size and size.MinimizeButton, "shrink")
    return made
end

-- The close button goes into the header's corner while the map is a window; the size button is anchored to it and
-- follows. Its own places are put back for the full screen map.
local closeHome
local function placeClose(map, window)
    local button = map.BorderFrame and map.BorderFrame.CloseButton
    if not button or InCombatLockdown() or window == (closeHome ~= nil) then return end
    local size = map.BorderFrame.MaximizeMinimizeFrame
    if window then
        closeHome = { width = button:GetWidth(), height = button:GetHeight() }
        for i = 1, button:GetNumPoints() do closeHome[i] = { button:GetPoint(i) } end
        if size then closeHome.sizeWidth, closeHome.sizeHeight = size:GetSize() end
        button:ClearAllPoints()
        button:SetPoint("TOPRIGHT", map, "TOPRIGHT", -4, HEAD_UP - 4)
        button:SetSize(CLOSE, CLOSE)
        if size then size:SetSize(CLOSE, CLOSE) end
    else
        button:ClearAllPoints()
        for _, point in ipairs(closeHome) do button:SetPoint(unpack(point)) end
        button:SetSize(closeHome.width, closeHome.height)
        if size then size:SetSize(closeHome.sizeWidth, closeHome.sizeHeight) end
        closeHome = nil
    end
end

-- Without OpenMap the game's window has no handle of its own: the title bar drags it (the map picture itself keeps the game's own
-- dragging, which pans a zoomed map). A right click on the bar puts the window back where the game opens it.
local function validPos(at)
    return type(at) == "table" and type(at[1]) == "number" and type(at[2]) == "number"
        and at[1] == at[1] and at[2] == at[2]
end

local function buildDrag(chrome, map)
    local bar = CreateFrame("Button", nil, chrome)
    bar:SetPoint("TOPLEFT", map, "TOPLEFT", 0, HEAD_UP)
    bar:SetPoint("BOTTOMRIGHT", map, "TOPRIGHT", -80, -HEAD_DOWN + 6)
    bar:RegisterForDrag("LeftButton")
    bar:RegisterForClicks("RightButtonUp")
    local dragging
    local function stopDrag()
        if not dragging then return end
        dragging = false
        if InCombatLockdown() then return end
        map:StopMovingOrSizing()
        map:SetUserPlaced(false) -- kept in our settings, not in the game's layout cache
        local left, top = map:GetLeft(), map:GetTop()
        if type(left) == "number" and type(top) == "number" and not UI.Secret(left) and not UI.Secret(top)
            and left == left and top == top then
            UI.DB().mapAt = { left, top }
        end
    end
    bar:SetScript("OnDragStart", function()
        if InCombatLockdown() then return end
        dragging = true
        map:SetMovable(true)
        map:StartMoving()
    end)
    bar:SetScript("OnDragStop", stopDrag)
    bar:SetScript("OnHide", stopDrag)
    bar:SetScript("OnClick", function()
        UI.DB().mapAt = nil
        -- (the game puts it back the next time it opens: reopening it from here would taint it)
    end)
    return bar
end

-- the game places the window anew each time it opens, so the chosen spot is put back
local function keepPlace(map)
    if InCombatLockdown() then return end
    local at = UI.DB().mapAt
    local left, top = map:GetLeft(), map:GetTop()
    if not (validPos(at) and left and top and not UI.Secret(left) and not UI.Secret(top))
        or (math.abs(left - at[1]) < 1 and math.abs(top - at[2]) < 1) then return end
    if IsMouseButtonDown and IsMouseButtonDown("LeftButton") then return end -- being dragged
    map:ClearAllPoints()
    map:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", at[1], at[2])
end

local function build(map)
    local chrome = CreateFrame("Frame", nil, map)
    chrome:SetAllPoints()
    local own = not map.gwHeader
    parts = {
        chrome = chrome,
        ground = buildGround(map),
        head = own and buildHeader(chrome, map) or nil,
        faces = own and faces(map) or {},
        foot = buildFooter(chrome, map),
        tabs = buildTabs(chrome),
        search = buildSearch(chrome, map),
        rim = buildRim(chrome, map),
        -- OpenMap moves the window by a strip of its own under our title, and keeps the place: it is left to it
        drag = own and not openMap() and buildDrag(chrome, map) or nil,
        pane = Panel.Build(chrome),
    }
    Panel.OnAction = function() draw() end
    Panel.OnOpenDetails = function(questID)
        if type(questID) ~= "number" or questID <= 0 then return end
        local log = _G.QuestMapFrame
        local df = log and log.QuestsFrame and log.QuestsFrame.DetailsFrame
        detailQuestID = questID
        detailFromBlizz = (df and df:IsShown()) and true or false
        local b = Data.Buddy()
        if b and type(b.FocusQuest) == "function" then pcall(b.FocusQuest, questID) end
        draw()
    end
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------

local function drawFooter(steps, turnins)
    local foot = parts.foot
    foot.count:SetText(Data.Count())
    foot.ready:SetText(#turnins .. " ready")
    foot.position:SetText(Data.Position())
    local first = steps[1]
    local step = foot.step
    local summed = page() == "buddy"
    foot.route:SetShown(summed)
    foot.route:SetText("Route: " .. #turnins .. " quests ready, " .. #steps .. (#steps == 1 and " step planned" or " steps planned"))
    step:SetShown(first ~= nil and not summed)
    if not first then return end
    step.key = first.key
    step.name:SetText(first.word .. ": " .. first.name)
    step.detail:SetText(first.detail or "")
end

local function placeTabs(map, shown)
    local x = BUTTONS_ROOM + (openMap() and SEARCH_ROOM or 0)
    -- from the right end, so the last tab is placed first
    for i = #parts.tabs, 1, -1 do
        local b = parts.tabs[i]
        local wanted = shown and (b.info.page ~= "party" or Data.Buddy() ~= nil)
        b:SetShown(wanted)
        if wanted then
            local on = page() == b.info.page
            b:ClearAllPoints()
            b:SetPoint("RIGHT", map, "TOPRIGHT", -x, CORNER_Y)
            b.glow:SetShown(on)
            b.line:SetShown(on)
            b.icon:SetAlpha(on and 1 or 0.6)
            b.tip = { b.info.label() }
            x = x + TAB + TAB_GAP
        end
    end
end

function draw()
    local map = _G.WorldMapFrame
    if not (map and map:IsShown()) then return end
    if not parts then build(map) end

    local full = map.IsMaximized and map:IsMaximized() or false
    local window = not full
    for _, t in ipairs(parts.ground) do t:SetShown(window) end
    local border = map.BorderFrame
    local top = (border and border:GetFrameLevel() or map:GetFrameLevel()) + 20
    -- the map and its log can be on a higher strata than the one ours were made on
    local strata = map:GetFrameStrata()
    parts.chrome:SetFrameStrata(strata)
    parts.chrome:SetFrameLevel(map:GetFrameLevel())
    parts.rim:SetShown(window)
    if map.ScrollContainer then parts.rim:SetFrameLevel(map.ScrollContainer:GetFrameLevel() + 1) end

    if parts.head then
        -- our title in the header instead of the game's
        local title = border and border.TitleContainer and border.TitleContainer.TitleText
        if title then
            UI.Skin.ShowTitle(title, not window)
            parts.head.title:SetText(title:GetText() or "")
        end
        local key = GetBindingKey and GetBindingKey("TOGGLEWORLDMAP")
        parts.head.key:SetText(key and ("[" .. key .. "]") or "")
        parts.head:SetShown(window)
        parts.head:SetFrameLevel(top)
    end

    if parts.drag then
        parts.drag:SetShown(window)
        parts.drag:SetFrameLevel(top + 1)
        if window then keepPlace(map) end
    end

    if parts.head then placeClose(map, window) end

    local ours = window and panelOn()
    -- the search is of OpenMap's usual map, which is not there under its controller view
    parts.search:SetShown(window and openMap() ~= nil and _G.OpenMap_Binding ~= nil and not padView())
    parts.search:SetFrameLevel(top)
    parts.foot:SetShown(ours)
    parts.foot:SetFrameLevel(top)

    local log = _G.QuestMapFrame
    if not (log and log:IsShown()) then log = nil end
    placeTabs(map, ours and log ~= nil)
    -- in the header they must be over the game's title bar and over our own drag strip
    for _, b in ipairs(parts.tabs) do
        if border then b:SetFrameStrata(border:GetFrameStrata()) end
        b:SetFrameLevel(top + 2)
    end

    local showDetailsPane = detailQuestID ~= nil and Data.HasDetails()
    local paned = ours and log ~= nil and (showDetailsPane or (page() ~= "quests" and (page() ~= "party" or Data.Buddy() ~= nil)))
    parts.pane:SetShown(paned)
    local steps, turnins
    if paned then
        parts.pane:SetFrameStrata(log:GetFrameStrata())
        parts.pane:ClearAllPoints()
        parts.pane:SetPoint("TOPLEFT", log, "TOPLEFT", 1, 0)
        parts.pane:SetPoint("BOTTOMRIGHT", log, "BOTTOMRIGHT", -2, 0)
        -- above the log's own rows, quest pages and reward boxes
        parts.pane:SetFrameLevel(log:GetFrameLevel() + 600)
        if showDetailsPane then
            Panel.FillDetails(detailQuestID, closeDetails)
        else
            steps, turnins = Panel.Fill(page())
        end
    end
    if ours then
        if not (steps and turnins) then
            local source = Data.Source()
            steps, turnins = source.GetRouteSteps(6), source.GetTurnIns()
        end
        drawFooter(steps, turnins)
    end
end

---------------------------------------------------------------------------
-- Watching the map
---------------------------------------------------------------------------

-- a switch in OpenMap's own menu
local function offerToOpenMap()
    local api = openMap()
    if not (api and api.RegisterMenuToggle) then return end
    api.RegisterMenuToggle("MonraUI", { id = "questpanel", label = "Monra UI quest panel",
        get = panelOn,
        set = function(on)
            UI.DB().mapPanelOff = not on or nil
            draw()
        end })
end

UI.Module("skinworld", function()
    local ready
    local function watch()
        local map = _G.WorldMapFrame
        if not map or ready then return end
        ready = true
        offerToOpenMap()
        -- A child of ours, so it only runs while the map is up. It has no OnShow: a script that runs inside the
        -- game's own opening of the window would taint what follows.
        local clock = CreateFrame("Frame", nil, map)
        watched = clock
        local since = 1
        local lastReading, lastLog, lastWidth, lastPad, lastBlizzQ
        clock:SetScript("OnUpdate", function(_, elapsed)
            since = since + elapsed
            local log = _G.QuestMapFrame
            local details = log and log.QuestsFrame and log.QuestsFrame.DetailsFrame
            local reading = details and details:IsShown() and true or false
            local bq = reading and details.questID
            if UI.Secret(bq) or type(bq) ~= "number" or bq <= 0 then bq = nil end
            -- A quest's page was opened (by a click or another addon): with Quest Buddy we render its rich details
            -- directly inside our pane and sync map focus; without it we give way to Blizzard's styled page.
            if reading and not clock.reading then
                clock.before = page()
                if Data.HasDetails() and bq then
                    detailQuestID, detailFromBlizz = bq, true
                    local b = Data.Buddy()
                    if b and type(b.FocusQuest) == "function" then pcall(b.FocusQuest, bq) end
                else
                    overrideTab = "quests"
                end
            elseif reading and bq ~= lastBlizzQ then
                if Data.HasDetails() and bq then
                    detailQuestID, detailFromBlizz = bq, true
                    local b = Data.Buddy()
                    if b and type(b.FocusQuest) == "function" then pcall(b.FocusQuest, bq) end
                end
            elseif clock.reading and not reading and clock.before then
                if detailFromBlizz then detailQuestID, detailFromBlizz = nil, false end
                overrideTab, clock.before = nil, nil
            end
            clock.reading = reading
            lastBlizzQ = bq
            local logShown = log and log:IsShown() and true or false
            local w = math.floor((map:GetWidth() or 0) + 0.5)
            local padNow = padView()
            if reading ~= lastReading or logShown ~= lastLog or w ~= lastWidth or padNow ~= lastPad or since > 1 then
                since = 0
                lastReading, lastLog, lastWidth, lastPad = reading, logShown, w, padNow
                draw()
            end
        end)
        local events = CreateFrame("Frame")
        for _, event in ipairs({ "QUEST_LOG_UPDATE", "ZONE_CHANGED_NEW_AREA", "GROUP_ROSTER_UPDATE" }) do
            events:RegisterEvent(event)
        end
        events:SetScript("OnEvent", function() since = 1 end)
        -- watched from outside: a script of ours that runs inside the game's closing of the window would taint it
        events:SetScript("OnUpdate", function()
            if map:IsShown() then return end
            tab, overrideTab, detailQuestID, detailFromBlizz, clock.before = START_TAB, nil, nil, false, nil
            since = 1
        end)
        local a = _G.QuestTrackerProAPI
        if a and a.OnRouteChanged then a.OnRouteChanged(function() since = 1 end) end
    end
    UI.Skin.Frame("WorldMapFrame", function() watch() end)
end)
