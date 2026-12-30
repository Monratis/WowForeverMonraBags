-- Our own painted pet training window (with "New look: character windows"): what can be taught now, later and after
-- taming, what to spend the points on and where the beasts are. The game's trainer window lies invisible under it and
-- does the learning (PetGameWindow.lua). At the pet only.
local UI = MonraUI.UI
local Kit, P, Shell, Pet, Game = UI.Kit, UI.Painted, UI.Shell, UI.PetTraining, UI.PetGameWindow

local WIDTH, HEIGHT, ROW = 760, 620, 34
local RIGHT, RIGHT_W = 372, 374
local GOOD, BAD, HUNT = { 0.55, 1, 0.55 }, { 1, 0.38, 0.32 }, { 1, 0.63, 0.47 }
local MOODS = { "unhappy", "content", "happy" }
local window

local function points(n) return n .. " TP" end

local function label(item) return item.rank > 0 and (item.name .. " " .. item.rank) or item.name end

local function sameRow(a, b) return a and b and a.name == b.name and a.rank == b.rank end

---------------------------------------------------------------------------
-- Learn in the wild: what the trainer's list cannot show
---------------------------------------------------------------------------
local function buildRow(row)
    row.pick = Shell.picked(row)
    row.art = Game.Picture(row, 24, 8, 5)
    row.name = P.words(row, 12, P.TEXT)
    row.name:SetPoint("LEFT", 40, 0)
    row.rank = P.words(row, 10, Shell.DIM)
    row.rank:SetPoint("LEFT", row.name, "RIGHT", 6, 0)
    row.cost = P.words(row, 11, P.GOLD, false, "RIGHT")
    row.cost:SetPoint("RIGHT", -10, 0)
end

local function drawRow(page, row, item)
    row.pick:SetShown(page.wild and sameRow(page.picked, item) or false)
    row.art:Set(item.icon)
    row.name:SetText(item.name)
    row.rank:SetText("rank " .. item.rank)
    row.cost:SetText(item.cost > 0 and points(item.cost) or "")
end

-- the picked rank, read again; when it is gone or none was picked, the first one
local function picked(data, before)
    for _, item in ipairs(data.wild) do
        if sameRow(before, item) then return item end
    end
    return data.wild[1]
end

---------------------------------------------------------------------------
-- A row of the trainer's list, painted over theirs
---------------------------------------------------------------------------
local function under(page, item)
    if item.kind == "used" then return "on your pet", P.MUTED end
    if item.kind == "unavailable" then
        if item.level > page.data.pet.level then return "needs level " .. item.level, P.MUTED end
        return "not yet", P.MUTED
    end
    if item.cost > page.data.pet.free then return "needs " .. (item.cost - page.data.pet.free) .. " more points", BAD end
    return item.hint or "", P.MUTED
end

local function drawSkill(page, row, index)
    local item = page.data and page.byIndex[index]
    if not item then
        row.art:Hide()
        row.name:SetText("")
        row.rank:SetText("")
        row.under:SetText("")
        row.cost:SetText("")
        return
    end
    local group = Pet.Group(item, page.data.pet.free)
    local ready = group == "now"
    row.art:Set(item.icon, not ready)
    row.name:SetText(item.name)
    P.color(row.name, ready and P.TEXT or Shell.DIM)
    row.rank:SetText(item.rank > 0 and "rank " .. item.rank or "")
    local words, color = under(page, item)
    row.under:SetText(words)
    P.color(row.under, color)
    row.cost:SetText(group ~= "known" and item.cost > 0 and points(item.cost) or "")
    P.color(row.cost, ready and P.GOLD or Shell.DIM)
end

---------------------------------------------------------------------------
-- The picked ability: the one picked in their list, or the wild rank picked under it
---------------------------------------------------------------------------
local function selection()
    return Pet.Num(GetTrainerSelectionIndex and GetTrainerSelectionIndex())
end

local function shownItem(page)
    local item = not page.wild and page.byIndex[selection()]
    if item then
        item.group = Pet.Group(item, page.data.pet.free)
        return item
    end
    if page.picked then page.picked.group = "wild" end
    return page.picked
end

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
    return not data.knownHidden and "your pet does not know it" or nil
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
        return cost, "", HUNT, "Tame a beast that knows it and fight with it until you learn it."
    end
    local short = item.cost > free and ((item.cost - free) .. " points short") or ""
    local why = item.level > page.data.pet.level and ("Your pet needs level " .. item.level .. ".")
        or item.cost > free and "Not enough training points." or "The trainer does not teach it to this pet yet."
    return cost, short, BAD, why
end

local function drawDetail(page)
    local item, detail = shownItem(page), page.detail
    detail:SetShown(item ~= nil)
    if not item then return end
    detail.art:Set(item.icon)
    detail.name:SetText(item.name)
    local has = item.rank > 0 and { "rank " .. item.rank } or {}
    if item.group ~= "known" then has[#has + 1] = petRank(page.data, item) end
    detail.rank:SetText(table.concat(has, " · "))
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

local function drawTame(page)
    local tame = page.tame
    local item = page.picked
    local beasts = item and Pet.WhereToTame(item.key, item.rank) or {}
    tame.section:Set(item and "Where to tame " .. label(item) or "Where to tame")
    tame.none:SetText(not item and "No beast to look for." or "")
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

local function draw(page)
    if not page.data then return end
    page.list:Set(page.data.wild)
    page.none:SetText(#page.data.wild == 0 and (page.data.note or "Nothing left to learn from the wild.") or "")
    drawDetail(page)
    drawAdvice(page)
    drawTame(page)
    page.hint:SetText(page.data.knownHidden and "Tick Used in Filters to count your pet's ranks." or "")
end

local function header(data)
    local pet = data.pet
    local words = { pet.name, "level " .. pet.level .. (pet.familyName ~= "" and " " .. pet.familyName or "") }
    if pet.loyalty ~= "" then words[#words + 1] = pet.loyalty end
    local mood = pet.happiness and (_G["PET_HAPPINESS" .. pet.happiness] or MOODS[pet.happiness])
    if mood then words[#words + 1] = mood .. ", " .. pet.damage .. "% damage" end
    return table.concat(words, " · ")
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

        Shell.ground(page, 14, 76, 344, 344)
        page.byIndex = {}
        page.look = Game.Look(page, function(row, index) drawSkill(page, row, index) end)
        page:SetScript("OnUpdate", function()
            page.look.Sync()
            if page.data and selection() ~= page.seen then
                page.seen, page.wild = selection(), false
                draw(page)
            end
        end)
        -- another page of ours: theirs goes behind the window
        page:SetScript("OnHide", function() if window:IsShown() then Game.Dock(window, false) end end)

        Shell.ground(page, 14, 426, 344, HEIGHT - 484)
        local wild = Shell.section(page)
        wild:Place(20, 434, 332)
        wild:Set("Learn in the wild first")
        page.list = Kit.List(page, { x = 20, y = -456, width = 326, rows = 3, height = ROW,
            build = buildRow,
            start = function() return true end,
            draw = function(row, item) drawRow(page, row, item) end,
            click = function(item)
                page.picked, page.wild = item, true
                draw(page)
            end })
        page.lists[1] = page.list
        page.none = Shell.words(page, 11, 26, 462, P.MUTED, false, 310)
        page.none:SetWordWrap(true)
        page.hint = Shell.words(page, 11, 274, HEIGHT - 37, P.MUTED, false, 262)

        Shell.ground(page, RIGHT, 76, RIGHT_W, 190)
        local detail = CreateFrame("Frame", nil, page)
        detail:SetAllPoints(page)
        detail.padSkip = true
        page.detail = detail
        detail.art = Game.Picture(detail, 44, RIGHT + 14, 92)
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
            local row = CreateFrame("Frame", nil, page)
            row.padSkip = true
            P.place(row, page, RIGHT + 8, 312 + (i - 1) * 19, RIGHT_W - 16, 18)
            row.words = P.words(row, 12, P.TEXT)
            row.words:SetPoint("LEFT", 8, 0)
            row.cost = P.words(row, 11, P.GOLD, false, "RIGHT")
            row.cost:SetPoint("RIGHT", -8, 0)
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

        P.button(page, 14, HEIGHT - 46, 120, 30, "Game window", { size = 11, click = function() window:Hide() end })
        P.button(page, 142, HEIGHT - 46, 120, 30, "Best beasts",
            { size = 11, click = function() window:Go("beasts") end })
    end,
    refresh = function(page)
        Game.Dock(window, true)
        -- the window is drawn once at login: no trainer then
        if not (GetNumTrainerServices and UnitExists("pet")) then return end
        page.data = Pet.Read(UnitExists("npc") and true or false)
        page.byIndex = {}
        for _, item in ipairs(page.data.services) do page.byIndex[item.index] = item end
        page.picked = picked(page.data, page.picked)
        page.free:SetText(page.data.pet.free)
        page.window.sub:SetText(header(page.data))
        draw(page)
    end,
    hidden = function(page)
        page.picked, page.wild, page.seen = nil, nil, nil
        Game.Undock(window)
    end,
}

local function petTrainer()
    return C_Trainer and C_Trainer.GetTrainerType and Enum.TrainerType
        and C_Trainer.GetTrainerType() == Enum.TrainerType.Pet
end

local function open()
    -- without a pet out there is nothing to draw
    if not petTrainer() or not UnitExists("pet") then return window:Hide() end
    window:Go("pet")
    window:Show()
    window:Refresh()
    -- the game loads and shows its window on the same event, maybe after us
    C_Timer.After(0, function() window:Refresh() end)
end

UI.Module("skinchar", function()
    if window then return end
    -- beside: with a controller the pad stays on their window, under ours, whose buttons do the teaching
    window = Kit.Window({ name = "MonraPetTrainingFrame", pages = { training, UI.PetBeastsPage }, alone = true,
        beside = true, width = WIDTH,
        height = HEIGHT, dress = Shell.dress("paw"), title = function() return "Pet training", "" end })
    window.sub:SetWidth(540)
    -- theirs must stay on top, and the two move as one: ours hangs on theirs, so it is not dragged or raised
    window:SetFrameStrata("MEDIUM")
    window:SetToplevel(false)
    window:SetMovable(false)
    window:SetClampedToScreen(false)
    window:SetScript("OnDragStart", nil)
    local events = CreateFrame("Frame")
    for _, event in ipairs({ "TRAINER_SHOW", "TRAINER_CLOSED", "UNIT_PET", "UNIT_PET_TRAINING_POINTS" }) do
        pcall(events.RegisterEvent, events, event)
    end
    events:SetScript("OnEvent", function(_, event)
        if event == "TRAINER_SHOW" then return open() end
        if event == "TRAINER_CLOSED" then return window:Hide() end
        window:Refresh()
    end)
end)
