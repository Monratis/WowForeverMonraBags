-- The second page of the pet training window: the best beasts to tame at a hunter's level, where each lives and what
-- it takes to get it.
local UI = MonraUI.UI
local Kit, P, Shell, Pet = UI.Kit, UI.Painted, UI.Shell, UI.PetTraining

local WIDTH, HEIGHT, ROW = 760, 620, 42
local RIGHT, RIGHT_W = 372, 374
local GOOD, BAD = { 0.55, 1, 0.55 }, { 1, 0.38, 0.32 }
local STEP, TOP = 5, 60

local function levelWords(beast)
    if beast.low == beast.high then return "level " .. beast.low end
    return "level " .. beast.low .. "–" .. beast.high
end

local function speedWords(beast) return ("%.1f s"):format(beast.speed) end

local function buildRow(row)
    row.pick = Shell.picked(row)
    row.group = P.words(row, 13, P.CREAM, true)
    row.group:SetPoint("LEFT", 8, -2)
    row.stroke = Shell.img(row, "brush.tga", nil, nil, nil, nil, Shell.BRUSH, 0.65, "BORDER")
    row.stroke:SetPoint("LEFT", 0, -3)
    row.stroke:SetSize(150, 15)
    row.rule = Shell.rule(row, 0.6)
    row.rule:SetPoint("LEFT", row.group, "RIGHT", 8, 0)
    row.rule:SetPoint("RIGHT", -8, 0)
    row.tier = P.words(row, 22, P.GOLD, true, "CENTER")
    row.tier:SetPoint("CENTER", row, "LEFT", 24, 0)
    row.name = P.words(row, 13, P.TEXT)
    row.name:SetPoint("TOPLEFT", 48, -6)
    row.name:SetWidth(218)
    row.under = P.words(row, 10, P.MUTED)
    row.under:SetPoint("TOPLEFT", 48, -23)
    row.under:SetWidth(218)
    row.speed = P.words(row, 11, P.GOLD, false, "RIGHT")
    row.speed:SetPoint("RIGHT", -10, 0)
end

local function drawRow(page, row, beast)
    local head = beast.header
    row.group:SetText(head or "")
    row.stroke:SetShown(head ~= nil)
    row.rule:SetShown(head ~= nil)
    row.band:SetShown(head == nil)
    row:EnableMouse(head == nil)
    row.padSkip = head ~= nil
    row.pick:SetShown(head == nil and page.picked and page.picked.name == beast.name or false)
    row.tier:SetText(beast.tier or "")
    row.name:SetText(beast.name or "")
    row.under:SetText(head and "" or beast.family .. " · " .. levelWords(beast) .. " · " .. beast.zone)
    row.speed:SetText(head and "" or speedWords(beast))
    if head then return end
    P.color(row.tier, beast.tier == "S" and P.GOLD or P.CREAM)
    P.color(row.name, beast.ready and P.TEXT or Shell.DIM)
end

-- what the tracker is given to follow
local function tracked(beast, level)
    local lines = Pet.HowTo(beast, level)
    local where = beast.zone
    if beast.map ~= 0 then where = ("%s (%.0f, %.0f)"):format(where, beast.x, beast.y) end
    table.insert(lines, 1, levelWords(beast) .. " " .. beast.family .. ", " .. where)
    return { name = beast.name, lines = lines, map = beast.map, x = beast.x, y = beast.y }
end

-- the beast as the game draws it. A creature not seen yet is asked of the server, so it is set once more shortly.
local function showModel(page, npc)
    local model = page.detail.model
    if model.npc == npc then return end
    model.npc = npc
    model:ClearModel()
    model:SetShown(npc > 0)
    if npc == 0 then return end
    model:SetCreature(npc)
    model:SetFacing(0.5)
    C_Timer.After(0.5, function()
        if model.npc == npc then model:SetCreature(npc) end
    end)
end

local function drawDetail(page)
    local beast, detail = page.picked, page.detail
    detail:SetShown(beast ~= nil)
    page.none:SetShown(beast == nil)
    if not beast then return end
    detail.name:SetText(beast.name)
    detail.tier:SetText(beast.tier)
    detail.kind:SetText(beast.family .. " · " .. levelWords(beast) .. " · " .. beast.zone
        .. (beast.rank ~= "" and " · " .. beast.rank or ""))
    detail.speed:SetText("Attacks every " .. speedWords(beast) .. " (most beasts: 2.0 s)")
    detail.how:SetText("• " .. table.concat(Pet.HowTo(beast, page.level), "\n• "))
    P.color(detail.how, P.TEXT)
    detail.teaches:SetText(beast.teaches ~= "" and "Teaches you: " .. beast.teaches or "Teaches no ability.")
    detail.diet:SetText(beast.diet and "Eats: " .. beast.diet or "")
    detail.state:SetText(beast.ready and "Your level is high enough to tame it" or "Your level is too low yet")
    P.color(detail.state, beast.ready and GOOD or BAD)
    showModel(page, beast.npc)
    detail.show.beast = beast
    detail.show:SetShown(beast.map ~= 0)
    detail.track:SetLabel(Pet.IsTracked(beast.name) and "Stop tracking" or "Track")
end

local function draw(page)
    local now, soon = Pet.Best(page.level)
    local rows, found = {}, nil
    for _, group in ipairs({ { "You can tame", now }, { "In the next 5 levels", soon } }) do
        if #group[2] > 0 then
            rows[#rows + 1] = { header = group[1] }
            for _, beast in ipairs(group[2]) do
                rows[#rows + 1] = beast
                if page.picked and page.picked.name == beast.name then found = beast end
            end
        end
    end
    page.picked = found or now[1] or soon[1]
    page.title:SetText("Level " .. page.level)
    page.list:Set(rows)
    drawDetail(page)
end

local function step(page, by)
    page.level = math.max(1, math.min(TOP, page.level + by))
    page.picked = nil
    page.list.offset = 0
    draw(page)
end

local function build(page)
    Shell.ground(page, 14, 76, 344, HEIGHT - 134)
    page.title = P.words(page, 15, P.CREAM, true, "CENTER")
    page.title:SetPoint("CENTER", page, "TOPLEFT", 186, -94)
    page.lower = P.button(page, 22, 82, 70, 24, "- 5", { size = 11, click = function() step(page, -STEP) end })
    page.higher = P.button(page, 280, 82, 70, 24, "+ 5", { size = 11, click = function() step(page, STEP) end })
    page.list = Kit.List(page, { x = 20, y = -112, width = 326, rows = 10, height = ROW,
        build = buildRow,
        start = function() return true end,
        draw = function(row, beast) drawRow(page, row, beast) end,
        click = function(beast)
            if beast.header then return end
            page.picked = beast
            draw(page)
        end })
    page.lists[1] = page.list

    Shell.ground(page, RIGHT, 76, RIGHT_W, HEIGHT - 134)
    page.none = Shell.words(page, 12, RIGHT + 16, 96, P.MUTED, false, RIGHT_W - 32)
    page.none:SetWordWrap(true)
    page.none:SetText("No fast beast is known for this level. Try five levels up.")
    local detail = CreateFrame("Frame", nil, page)
    detail:SetAllPoints(page)
    detail.padSkip = true
    page.detail = detail
    detail.name = Shell.words(detail, 18, RIGHT + 16, 92, P.CREAM, true, RIGHT_W - 70)
    detail.tier = P.words(detail, 28, P.GOLD, true, "RIGHT")
    detail.tier:SetPoint("TOPRIGHT", page, "TOPLEFT", RIGHT + RIGHT_W - 16, -88)
    detail.kind = Shell.words(detail, 11, RIGHT + 16, 114, P.MUTED, false, RIGHT_W - 32)
    detail.speed = Shell.words(detail, 12, RIGHT + 16, 132, P.GOLD, false, RIGHT_W - 32)
    detail.state = Shell.words(detail, 12, RIGHT + 16, 150, GOOD, false, RIGHT_W - 32)
    detail.model = CreateFrame("PlayerModel", nil, detail)
    detail.model:SetPoint("TOPLEFT", page, "TOPLEFT", RIGHT + 16, -168)
    detail.model:SetSize(RIGHT_W - 32, 128)
    local section = Shell.section(detail)
    section:Place(RIGHT + 8, 300, RIGHT_W - 16)
    section:Set("How to get it")
    detail.how = Shell.words(detail, 11, RIGHT + 16, 326, P.TEXT, false, RIGHT_W - 32)
    detail.how:SetWordWrap(true)
    detail.how:SetSpacing(4)
    detail.how:SetJustifyV("TOP")
    detail.how:SetHeight(150)
    detail.teaches = Shell.words(detail, 12, RIGHT + 16, 482, P.TEXT, false, RIGHT_W - 32)
    detail.diet = Shell.words(detail, 12, RIGHT + 16, 502, P.MUTED, false, RIGHT_W - 32)
    detail.show = P.button(detail, RIGHT + 16, 524, 120, 28, "Set waypoint", { size = 12, main = true })
    detail.show:SetScript("OnClick", function(self) if self.beast then Pet.ShowOnMap(self.beast) end end)
    detail.track = P.button(detail, RIGHT + 144, 524, 120, 28, "Track", { size = 12, click = function()
        Pet.Track(tracked(page.picked, page.level))
        drawDetail(page)
    end })
    local source = Shell.words(page, 10, RIGHT + 16, HEIGHT - 38, P.MUTED, false, RIGHT_W - 32)
    source:SetText("Ranked by attack speed. Classic data and player guides: may be wrong.")

    P.button(page, 14, HEIGHT - 46, 120, 30, "Training",
        { size = 11, click = function() page.window:Go("pet") end })
end

UI.PetBeastsPage = {
    key = "beasts", label = "Best beasts",
    prompts = { { key = "A", label = "Select" }, { key = "B", label = "Close" } },
    build = build,
    refresh = function(page)
        if not page.level then page.level = math.max(1, math.min(TOP, Pet.Num(UnitLevel("player")))) end
        page.window.sub:SetText("The fastest beasts for your level, and how to get them")
        draw(page)
    end,
    hidden = function(page) page.level, page.picked = nil, nil end,
}
