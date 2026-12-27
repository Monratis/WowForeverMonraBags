-- Our own painted pet training window (with "New look: character windows"): what can be taught now, later and after
-- taming, what to spend the points on and where the beasts are. It stands in for the game's trainer window only for
-- the pet: class and profession trainers keep the game's.
local UI = MonraUI.UI
local Kit, P, Shell, Pet = UI.Kit, UI.Painted, UI.Shell, UI.PetTraining

local WIDTH, HEIGHT, ROW = 760, 620, 42
local RIGHT, RIGHT_W = 372, 374
local GOOD, BAD, HUNT = { 0.55, 1, 0.55 }, { 1, 0.38, 0.32 }, { 1, 0.63, 0.47 }
local MOODS = { "unhappy", "content", "happy" }
local window

local function points(n) return n .. " TP" end

local function label(item) return item.rank > 0 and (item.name .. " " .. item.rank) or item.name end

local function sameRow(a, b) return a and b and a.name == b.name and a.rank == b.rank end

-- an ability's picture in a gold rim; an empty square for one the client gives none
local function picture(parent, size, x, y)
    local rim = P.slice(parent, "box4line.tga", 6, "OVERLAY", 0)
    P.place(rim, parent, x - 1, y - 1, size + 2, size + 2)
    rim:SetVertexColor(P.GOLD[1], P.GOLD[2], P.GOLD[3], 0.8)
    local icon = parent:CreateTexture(nil, "ARTWORK")
    P.place(icon, parent, x, y, size, size)
    return { Set = function(_, file, dim)
        icon:SetTexture(file)
        icon:SetShown(file ~= nil)
        icon:SetDesaturated(dim or false)
        icon:SetAlpha(dim and 0.55 or 1)
        rim:SetShown(true)
    end, Hide = function()
        icon:Hide()
        rim:Hide()
    end }
end

---------------------------------------------------------------------------
-- The list
---------------------------------------------------------------------------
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
    row.art = picture(row, 28, 10, 6)
    row.name = P.words(row, 13, P.TEXT)
    row.name:SetPoint("TOPLEFT", 48, -6)
    row.rank = P.words(row, 10, Shell.DIM)
    row.rank:SetPoint("LEFT", row.name, "RIGHT", 6, 0)
    row.under = P.words(row, 10, P.MUTED)
    row.under:SetPoint("TOPLEFT", 48, -23)
    row.under:SetWidth(200)
    row.cost = P.words(row, 11, P.GOLD, false, "RIGHT")
    row.cost:SetPoint("RIGHT", -10, 0)
end

local function under(page, item)
    if item.wild then return "tame a beast that knows it", HUNT end
    if item.kind == "used" then return "on your pet", P.MUTED end
    if item.kind == "unavailable" then
        if item.level > page.data.pet.level then return "needs level " .. item.level, P.MUTED end
        return "not yet", P.MUTED
    end
    if item.cost > page.data.pet.free then return "needs " .. (item.cost - page.data.pet.free) .. " more points", BAD end
    return item.hint or "", P.MUTED
end

local function drawRow(page, row, item)
    local head = item.header
    row.group:SetText(head or "")
    row.stroke:SetShown(head ~= nil)
    row.rule:SetShown(head ~= nil)
    row.band:SetShown(head == nil)
    row:EnableMouse(head == nil)
    row.padSkip = head ~= nil
    row.pick:SetShown(head == nil and sameRow(page.picked, item))
    if head then
        row.art:Hide()
        row.name:SetText("")
        row.rank:SetText("")
        row.under:SetText("")
        row.cost:SetText("")
        return
    end
    local ready = item.group == "now"
    row.art:Set(item.icon, not ready)
    row.name:SetText(item.name)
    P.color(row.name, ready and P.TEXT or Shell.DIM)
    row.rank:SetText(item.rank > 0 and "rank " .. item.rank or "")
    local words, color = under(page, item)
    row.under:SetText(words)
    P.color(row.under, color)
    row.cost:SetText((item.group == "now" or item.group == "later") and item.cost > 0 and points(item.cost) or "")
    P.color(row.cost, ready and P.GOLD or Shell.DIM)
end

local GROUPS = { { "now", "You can teach now" }, { "later", "Later" }, { "wild", "Learn in the wild first" },
    { "known", "Known" } }

local function listRows(data)
    local rows = {}
    for _, group in ipairs(GROUPS) do
        local key, items = group[1], data[group[1]]
        if #items > 0 then
            rows[#rows + 1] = { header = group[2] }
            for _, item in ipairs(items) do
                item.group = key
                rows[#rows + 1] = item
            end
        end
    end
    return rows
end

-- the picked ability, read again; when it is gone or none was picked, the first one advised, else the first listed
local function picked(data, before, role)
    local first
    for _, group in ipairs(GROUPS) do
        for _, item in ipairs(data[group[1]]) do
            item.group = group[1]
            if sameRow(before, item) then return item end
            first = first or item
        end
    end
    return (Pet.Suggest(data, role))[1] or first
end

---------------------------------------------------------------------------
-- The picked ability
---------------------------------------------------------------------------
local function describe(item)
    if item.wild then
        return Pet.Str(C_Spell and C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(item.spell))
    end
    return Pet.Str(GetTrainerServiceDescription and GetTrainerServiceDescription(item.index))
end

local function petRank(data, item)
    for _, known in ipairs(data.known) do
        if known.name == item.name then return "your pet has rank " .. known.rank end
    end
    return "your pet does not know it"
end

-- the words under the description: the price, what is left, and what follows from it
local function verdict(page, item)
    local free = page.data.pet.free
    local cost = item.cost > 0 and ("Costs " .. points(item.cost)) or ""
    if item.group == "now" then
        return cost, (free - item.cost) .. " left afterwards", GOOD,
            "You learned it: every later pet can get it too."
    end
    if item.group == "known" then return "", "", GOOD, "Your pet knows this." end
    if item.group == "wild" then
        return cost, "", GOOD, "Tame a beast that knows it and fight with it until you learn it."
    end
    local short = item.cost > free and ((item.cost - free) .. " points short") or ""
    local why = item.level > page.data.pet.level and ("Your pet needs level " .. item.level .. ".")
        or item.cost > free and "Not enough training points." or "The trainer does not teach it to this pet yet."
    return cost, short, BAD, why
end

local function drawDetail(page)
    local item, detail = page.picked, page.detail
    detail:SetShown(item ~= nil)
    page.teach:SetOff(not (item and item.group == "now"))
    if not item then return end
    detail.art:Set(item.icon)
    detail.name:SetText(item.name)
    local has = item.group == "known" and ("rank " .. item.rank)
        or (item.rank > 0 and "rank " .. item.rank .. " · " or "") .. petRank(page.data, item)
    detail.rank:SetText(has)
    detail.words:SetText(describe(item))
    local cost, after, color, note = verdict(page, item)
    detail.cost:SetText(cost)
    detail.after:SetText(after)
    P.color(detail.after, color)
    detail.note:SetText(note)
end

---------------------------------------------------------------------------
-- Spend your points
---------------------------------------------------------------------------
local SHOWN = 3

local function drawAdvice(page)
    local data = page.data
    local picks, save, left = Pet.Suggest(data, page.role)
    page.advice.section:Set("Spend your " .. data.pet.free .. " points")
    local shown = #picks > SHOWN and SHOWN - 1 or #picks
    for i, row in ipairs(page.advice.rows) do
        local item = i <= shown and picks[i] or nil
        row.item = item
        row:SetShown(item ~= nil)
        if item then
            row.words:SetText(i .. ".  " .. label(item))
            row.cost:SetText(points(item.cost))
        end
    end
    local words
    if save then
        words = (left > 0 and ((#picks > 0 and "then keep " or "Keep ") .. left .. " for ") or "then save for ")
            .. label(save)
    elseif #picks == 0 then
        words = "Nothing to spend them on here."
    end
    if #picks > shown then words = "and " .. (#picks - shown) .. " more" .. (words and ", " .. words or "") end
    page.advice.rest:SetText(words or "")
    page.advice.rest:ClearAllPoints()
    page.advice.rest:SetPoint("TOPLEFT", page, "TOPLEFT", RIGHT + 16, -(314 + shown * 19))
    for _, button in ipairs(page.advice.roles) do button:SetMain(button.role == page.role) end
end

---------------------------------------------------------------------------
-- Where to tame
---------------------------------------------------------------------------
local function levelWords(beast)
    if beast.low == beast.high then return "level " .. beast.low end
    return "level " .. beast.low .. "–" .. beast.high
end

local function wildShown(page)
    if page.picked and page.picked.group == "wild" then return page.picked end
    return page.data.wild[1]
end

local function drawTame(page)
    local tame = page.tame
    local item = wildShown(page)
    local beasts = item and Pet.WhereToTame(item.key, item.rank) or {}
    tame.section:Set(item and "Where to tame " .. label(item) or "Where to tame")
    tame.none:SetText(not item and (page.data.note or "Nothing left to learn from the wild.") or "")
    for i, row in ipairs(tame.rows) do
        local beast = beasts[i]
        row:SetShown(beast ~= nil)
        if beast then
            row.name:SetText(beast.name .. ", " .. levelWords(beast))
            local where = beast.zone ~= "" and beast.zone or "zone unknown"
            if beast.map == 0 then where = where .. " · inside an instance" end
            if beast.nearest then where = where .. " · nearest" end
            if beast.high_level then where = where .. " · too high for you" end
            row.where:SetText(where)
            row.show.beast = beast
            row.show:SetShown(beast.map ~= 0)
            row.track.info = { name = beast.name, map = beast.map, x = beast.x, y = beast.y, lines = {
                "Tame it: " .. levelWords(beast) .. ", " .. where,
                "It teaches " .. label(item),
            } }
            row.track:SetLabel(Pet.IsTracked(beast.name) and "Stop" or "Track")
        end
    end
end

local function showOnMap(button)
    if button.beast then Pet.ShowOnMap(button.beast) end
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local function draw(page)
    if not page.data then return end
    page.list:Set(listRows(page.data))
    drawDetail(page)
    drawAdvice(page)
    drawTame(page)
end

local function choose(page, item)
    page.picked = item
    draw(page)
end

local function header(data)
    local pet = data.pet
    local words = { pet.name, "level " .. pet.level .. (pet.familyName ~= "" and " " .. pet.familyName or "") }
    if pet.loyalty ~= "" then words[#words + 1] = pet.loyalty end
    local mood = pet.happiness and (_G["PET_HAPPINESS" .. pet.happiness] or MOODS[pet.happiness])
    if mood then words[#words + 1] = mood .. ", " .. pet.damage .. "% damage" end
    return table.concat(words, " · ")
end

-- back to the game's own window for the rest of this visit (other addons may have added to it)
local theirs

local function muteTheirs(on)
    local frame = _G.ClassTrainerFrame
    if not frame or (frame.IsForbidden and frame:IsForbidden()) then return end
    -- shrunk and faded, never hidden: hiding it would end the visit (its OnHide calls CloseTrainer)
    if on then
        theirs = theirs or frame:GetScale()
        frame:SetAlpha(0)
        frame:SetScale(0.001)
    elseif theirs then
        frame:SetScale(theirs)
        frame:SetAlpha(1)
        theirs = nil
    end
end

local function away()
    window.ending = true
    window:Hide()
    window.ending = nil
    Pet.RestoreFilters()
    muteTheirs(false)
end

local training = {
    key = "pet", label = "Pet training",
    events = { "TRAINER_UPDATE", "TRAINER_DESCRIPTION_UPDATE", "TRAINER_SERVICE_INFO_NAME_UPDATE" },
    prompts = { { key = "A", label = "Select" }, { key = "B", label = "Close" } },
    build = function(page)
        page.role = "damage"

        page.free = P.words(page, 24, P.GOLD, true, "RIGHT")
        page.free:SetPoint("RIGHT", page, "TOPRIGHT", -54, -32)
        local points_free = P.words(page, 10, P.MUTED, false, "RIGHT")
        points_free:SetPoint("RIGHT", page, "TOPRIGHT", -54, -54)
        points_free:SetText("training points free")

        Shell.ground(page, 14, 76, 344, HEIGHT - 134)
        page.list = Kit.List(page, { x = 20, y = -82, width = 326, rows = 11, height = ROW,
            build = buildRow,
            draw = function(row, item) drawRow(page, row, item) end,
            click = function(item) if not item.header then choose(page, item) end end })
        page.lists[1] = page.list

        Shell.ground(page, RIGHT, 76, RIGHT_W, 190)
        local detail = CreateFrame("Frame", nil, page)
        detail:SetAllPoints(page)
        detail.padSkip = true
        page.detail = detail
        detail.art = picture(detail, 44, RIGHT + 14, 92)
        detail.name = Shell.words(detail, 17, RIGHT + 70, 94, P.CREAM, true, RIGHT_W - 84)
        detail.rank = Shell.words(detail, 11, RIGHT + 70, 119, P.MUTED, false, RIGHT_W - 84)
        detail.words = Shell.words(detail, 11, RIGHT + 14, 146, P.TEXT, false, RIGHT_W - 28)
        detail.words:SetWordWrap(true)
        detail.words:SetSpacing(2)
        detail.words:SetJustifyV("TOP")
        detail.words:SetHeight(58)
        detail.cost = Shell.words(detail, 12, RIGHT + 14, 212, P.TEXT)
        detail.after = P.words(detail, 12, GOOD, false, "RIGHT")
        detail.after:SetPoint("TOPRIGHT", page, "TOPLEFT", RIGHT + RIGHT_W - 14, -212)
        local line = Shell.rule(detail, 0.45)
        P.place(line, detail, RIGHT + 14, 234)
        line:SetWidth(RIGHT_W - 28)
        detail.note = Shell.words(detail, 10, RIGHT + 14, 243, P.MUTED, false, RIGHT_W - 28)

        Shell.ground(page, RIGHT, 278, RIGHT_W, 150)
        local advice = { rows = {}, roles = {} }
        page.advice = advice
        advice.section = Shell.section(page)
        advice.section:Place(RIGHT + 8, 288, RIGHT_W - 16)
        for i = 1, SHOWN do
            local row = CreateFrame("Button", nil, page)
            P.place(row, page, RIGHT + 8, 312 + (i - 1) * 19, RIGHT_W - 16, 18)
            row.words = P.words(row, 12, P.TEXT)
            row.words:SetPoint("LEFT", 8, 0)
            row.cost = P.words(row, 11, P.GOLD, false, "RIGHT")
            row.cost:SetPoint("RIGHT", -8, 0)
            local light = row:CreateTexture(nil, "HIGHLIGHT")
            light:SetAllPoints()
            P.fade(light, "HORIZONTAL", 0.2, 0)
            row:SetScript("OnClick", function(self) if self.item then choose(page, self.item) end end)
            advice.rows[i] = row
        end
        advice.rest = P.words(page, 11, P.MUTED)
        advice.rest:SetWidth(RIGHT_W - 32)
        for i, role in ipairs(Pet.ROLES) do
            local button = P.button(page, RIGHT + 14 + (i - 1) * 76, 394, 70, 24, role.label, { size = 11,
                click = function()
                    page.role = role.key
                    draw(page)
                end })
            button.role = role.key
            advice.roles[i] = button
        end

        Shell.ground(page, RIGHT, 440, RIGHT_W, 122)
        local tame = { rows = {} }
        page.tame = tame
        tame.section = Shell.section(page)
        tame.section:Place(RIGHT + 8, 450, RIGHT_W - 16)
        tame.none = Shell.words(page, 11, RIGHT + 16, 480, P.MUTED, false, RIGHT_W - 32)
        tame.none:SetWordWrap(true)
        for i = 1, 2 do
            local row = CreateFrame("Frame", nil, page)
            P.place(row, page, RIGHT + 8, 476 + (i - 1) * 40, RIGHT_W - 16, 36)
            row.padSkip = true
            row.name = Shell.words(row, 12, 8, 4, P.TEXT, false, RIGHT_W - 196)
            row.where = Shell.words(row, 10, 8, 21, P.MUTED, false, RIGHT_W - 196)
            row.track = P.button(row, RIGHT_W - 178, 6, 56, 24, "Track", { size = 11, click = function()
                Pet.Track(row.track.info)
                drawTame(page)
            end })
            row.show = P.button(row, RIGHT_W - 116, 6, 92, 24, "Set waypoint", { size = 11 })
            row.show:SetScript("OnClick", showOnMap)
            tame.rows[i] = row
        end

        page.teach = P.button(page, WIDTH - 214, HEIGHT - 46, 200, 30, "Teach",
            { main = true, click = function() if page.picked then Pet.Train(page.picked) end end })
        P.button(page, 14, HEIGHT - 46, 120, 30, "Game window", { size = 11, click = away })
        P.button(page, 142, HEIGHT - 46, 120, 30, "Best beasts",
            { size = 11, click = function() window:Go("beasts") end })
    end,
    refresh = function(page)
        -- the window is drawn once at login: no trainer then
        if not (GetNumTrainerServices and UnitExists("pet")) then return end
        page.data = Pet.Read(UnitExists("npc") and true or false)
        page.picked = picked(page.data, page.picked, page.role)
        page.free:SetText(page.data.pet.free)
        page.window.sub:SetText(header(page.data))
        draw(page)
    end,
    hidden = function(page)
        page.picked = nil
        if window.ending then return end
        Pet.RestoreFilters()
        CloseTrainer()
        muteTheirs(false)
    end,
}

local function petTrainer()
    return C_Trainer and C_Trainer.GetTrainerType and Enum.TrainerType
        and C_Trainer.GetTrainerType() == Enum.TrainerType.Pet
end

local function open()
    -- with a controller the game's window stays: it holds the pad's focus, and hiding it would end the visit
    -- without a pet out there is nothing to draw: the game's window stays
    if not petTrainer() or not UnitExists("pet") or Kit.PadOwnsPanels() then
        if window:IsShown() then away() else muteTheirs(false) end
        return
    end
    Pet.ShowAll()
    muteTheirs(true)
    window:Go("pet")
    window:Show()
    window:Refresh()
    -- the game loads and shows its window on the same event, maybe after us
    C_Timer.After(0, function() if window:IsShown() then muteTheirs(true) end end)
end

UI.Module("skinchar", function()
    if window then return end
    window = Kit.Window({ name = "MonraPetTrainingFrame", pages = { training, UI.PetBeastsPage }, alone = true, width = WIDTH,
        height = HEIGHT, dress = Shell.dress("paw"), title = function() return "Pet training", "" end })
    window.sub:SetWidth(540)
    local events = CreateFrame("Frame")
    for _, event in ipairs({ "TRAINER_SHOW", "TRAINER_CLOSED", "UNIT_PET", "UNIT_PET_TRAINING_POINTS" }) do
        pcall(events.RegisterEvent, events, event)
    end
    events:SetScript("OnEvent", function(_, event)
        if event == "TRAINER_SHOW" then return open() end
        if event == "TRAINER_CLOSED" then return away() end
        window:Refresh()
    end)
end)
