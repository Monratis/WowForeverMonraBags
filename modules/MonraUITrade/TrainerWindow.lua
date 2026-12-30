-- Our own painted window at class and profession trainers (with "New look: trade windows"): the list on the left,
-- the picked skill with its price and what is left after it on the right. The game's window lies invisible under it
-- and does the training (MonraUI/TrainerDock.lua). The pet trainer has its own window (MonraUICharacter).
local UI = MonraUI.UI
local Kit, P, Shell, Dock = UI.Kit, UI.Painted, UI.Shell, UI.TrainerDock

local WIDTH, HEIGHT, BAR = 700, 486, 38
local LEFT, RIGHT, RIGHT_W, PANEL = 334, 362, 324, 348
local INNER, X = RIGHT_W - 32, RIGHT + 16
-- their window's corner inside ours: their list starts 65 below its top, ours 6 below the panel's
local DOCK_X, THEIR_LIST = 14, 65
local SCALE = 0.85
local PAIRS = 5
local GOOD, BAD = { 0.55, 1, 0.55 }, { 1, 0.38, 0.32 }
local window

local function str(value) return (not UI.Secret(value) and type(value) == "string") and value or "" end
local function num(value) return (not UI.Secret(value) and type(value) == "number") and value or 0 end

-- only the coins there are: "1s", not "1s 0c"
local function coins(amount)
    local parts = {}
    local function add(count, coin)
        if count > 0 then parts[#parts + 1] = count .. "|TInterface\\MoneyFrame\\UI-" .. coin .. "Icon:12:12:1:0|t" end
    end
    add(math.floor(amount / 10000), "Gold")
    add(math.floor(amount / 100) % 100, "Silver")
    add(amount % 100, "Copper")
    return parts[1] and table.concat(parts, " ") or "0|TInterface\\MoneyFrame\\UI-CopperIcon:12:12:1:0|t"
end

---------------------------------------------------------------------------
-- What their list says about a skill
---------------------------------------------------------------------------
local function service(index)
    local name, kind, icon, level, subText, category = GetTrainerServiceInfo(index)
    if not name then return end
    return { index = index, name = str(name), kind = str(kind), icon = icon, level = num(level),
        rank = str(subText), category = str(category), cost = num((GetTrainerServiceCost(index))) }
end

-- everything the skill asks for, each with whether the player has it
local function needs(item)
    local list = {}
    if item.level > 1 then
        list[#list + 1] = { words = "Level " .. item.level, met = num(UnitLevel("player")) >= item.level }
    end
    local skill, rank, has = GetTrainerServiceSkillReq(item.index)
    if skill then list[#list + 1] = { words = str(skill) .. " " .. num(rank), met = has and true or false } end
    for i = 1, num(GetTrainerServiceNumAbilityReq(item.index)) do
        local ability, known = GetTrainerServiceAbilityReq(item.index, i)
        if ability then list[#list + 1] = { words = str(ability), met = known and true or false } end
    end
    return list
end

-- the one line under a name: the first thing missing, else the first thing asked
local function under(item)
    if item.kind == "used" then return "Already known", P.MUTED end
    local list = needs(item)
    for _, need in ipairs(list) do
        if not need.met then return "Requires " .. need.words, BAD end
    end
    if list[1] then return "Requires " .. list[1].words, P.MUTED end
    return "", P.MUTED
end

---------------------------------------------------------------------------
-- Rows painted over theirs
---------------------------------------------------------------------------
local function buildRow(parent)
    local row = CreateFrame("Frame", nil, parent)
    row.pick = Shell.picked(row)
    row.light = row:CreateTexture(nil, "BACKGROUND")
    row.light:SetAllPoints()
    P.fade(row.light, "HORIZONTAL", 0.12, 0)
    row.art = Dock.Picture(row, 34, 10, 5)
    row.name = P.words(row, 13, P.TEXT)
    row.name:SetPoint("LEFT", 54, 8)
    row.rank = P.words(row, 10, Shell.DIM)
    row.rank:SetPoint("LEFT", row.name, "RIGHT", 6, 0)
    row.under = P.words(row, 10, P.MUTED)
    row.under:SetPoint("LEFT", 54, -9)
    row.cost = P.words(row, 11, P.TEXT, false, "RIGHT")
    row.cost:SetPoint("RIGHT", -8, 0)
    local rule = Shell.rule(row, 0.25)
    rule:SetPoint("BOTTOMLEFT", 8, 0)
    rule:SetPoint("BOTTOMRIGHT", -8, 0)
    return row
end

-- the game's tooltip would open over our right half: it goes beside the window
local function moveTooltip(their)
    if GameTooltip:IsShown() and GameTooltip:GetOwner() == their then
        GameTooltip:ClearAllPoints()
        GameTooltip:SetPoint("TOPLEFT", window, "TOPRIGHT", 4, 0)
    end
end

local function drawRow(row, their, step)
    local over = their:IsMouseOver()
    if over then moveTooltip(their) end
    row.light:SetShown(over)
    row.pick:SetShown(their.selectedTex and their.selectedTex:IsShown() and true or false)
    -- their row's id is the place of the skill in the trainer's list
    local item = service(their:GetID())
    if not item then
        row.art:Hide()
        row.name:SetText("")
        row.rank:SetText("")
        row.under:SetText("")
        row.cost:SetText("")
        return
    end
    local off = item.kind ~= "available"
    row.art:Set(item.icon, off)
    row.name:SetWidth(0)
    row.name:SetText(item.name)
    P.color(row.name, off and Shell.DIM or P.TEXT)
    local price = item.kind ~= "used" and item.cost > 0 and coins(item.cost) or ""
    row.cost:SetText(price)
    P.color(row.cost, item.cost > num(GetMoney()) and BAD or off and Shell.DIM or P.TEXT)
    row.rank:SetText(item.rank)
    -- a long name is cut before the price, and then the rank has no room left beside it
    local room = 302 - 54 - 18 - (price ~= "" and row.cost:GetStringWidth() or 0)
    local width = row.name:GetStringWidth()
    if width > room then row.name:SetWidth(room) end
    row.rank:SetShown(width + 6 + row.rank:GetStringWidth() <= room)
    local words, color = under(item)
    if step then words = words ~= "" and "Next rank · " .. words or "Next rank" end
    row.under:SetText(words)
    P.color(row.under, color)
end

local function buildHead(parent)
    local row = CreateFrame("Frame", nil, parent)
    row.section = Shell.section(row)
    row.section:Place(2, 3, 286)
    row.open = P.chevron(row, true, P.CREAM)
    row.open:SetPoint("RIGHT", -4, 0)
    row.shut = P.chevron(row, false, P.CREAM)
    row.shut:SetPoint("RIGHT", -4, 0)
    return row
end

local function drawHead(row, their)
    row.section:Set(str(their.Label and their.Label:GetText()))
    local atlas = their.CollapseIcon and their.CollapseIcon.GetAtlas and str(their.CollapseIcon:GetAtlas()) or ""
    local shut = atlas:lower():find("expand", 1, true) ~= nil
    row.open:SetShown(not shut)
    row.shut:SetShown(shut)
end

---------------------------------------------------------------------------
-- The picked skill
---------------------------------------------------------------------------
local function selection()
    return num(GetTrainerSelectionIndex and GetTrainerSelectionIndex())
end

-- the lines at the foot of the panel: what it asks, its price, and what that does to the purse
local function footLines(item)
    local lines = {}
    if item.kind == "used" then return lines end
    for _, need in ipairs(needs(item)) do
        if #lines < PAIRS - 2 then lines[#lines + 1] = { "Requires", need.words, need.met and GOOD or BAD } end
    end
    if item.cost <= 0 then return lines end
    local money = num(GetMoney())
    lines[#lines + 1] = { "Price", coins(item.cost), P.TEXT, rule = true }
    if money >= item.cost then
        lines[#lines + 1] = { "Your money after", coins(money - item.cost), P.GOLD }
    else
        lines[#lines + 1] = { "You are short", coins(item.cost - money), BAD }
    end
    return lines
end

local function drawDetail(page)
    local detail = page.detail
    local index = selection()
    local item = index > 0 and index <= num(GetNumTrainerServices()) and service(index) or nil
    detail:SetShown(item ~= nil)
    if not item then return end
    detail.art:Set(item.icon)
    detail.name:SetText(item.name)
    local sub = {}
    if item.rank ~= "" then sub[#sub + 1] = item.rank end
    if item.category ~= "" then sub[#sub + 1] = item.category end
    if item.kind == "used" then sub[#sub + 1] = "already known" end
    detail.sub:SetText(table.concat(sub, " · "))

    local lines = footLines(item)
    local top = page.top
    local foot = top + PANEL - 10 - #lines * 23
    detail.rule:Hide()
    for i, pair in ipairs(detail.pairs) do
        local line = lines[i]
        pair.label:SetShown(line ~= nil)
        pair.value:SetShown(line ~= nil)
        if line then
            local y = foot + (i - 1) * 23 + (i == #lines and #lines > 1 and 6 or 0)
            P.place(pair.label, detail, X, y)
            pair.value:ClearAllPoints()
            pair.value:SetPoint("TOPRIGHT", detail, "TOPLEFT", X + INNER, -y)
            pair.label:SetText(line[1])
            pair.value:SetText(line[2])
            P.color(pair.value, line[3])
            if line.rule then
                P.place(detail.rule, detail, X, y + 19)
                detail.rule:Show()
            end
        end
    end
    detail.words:SetHeight(math.max(14, foot - (top + 80) - 8))
    detail.words:SetText(str(GetTrainerServiceDescription and GetTrainerServiceDescription(item.index)))
end

local function buildDetail(page)
    local detail = CreateFrame("Frame", nil, page)
    detail:SetAllPoints(page)
    detail.padSkip = true
    detail.art = Dock.Picture(detail, 46, X, 94)
    detail.name = Shell.words(detail, 17, X + 58, 96, P.CREAM, true, INNER - 58)
    detail.sub = Shell.words(detail, 11, X + 58, 122, P.MUTED, false, INNER - 58)
    detail.words = Shell.words(detail, 12, X, 156, P.TEXT, false, INNER)
    detail.words:SetWordWrap(true)
    detail.words:SetSpacing(3)
    detail.words:SetJustifyV("TOP")
    detail.rule = Shell.rule(detail, 0.45)
    detail.rule:SetSize(INNER, 1)
    detail.pairs = {}
    for i = 1, PAIRS do
        detail.pairs[i] = { label = P.words(detail, 12, P.MUTED), value = P.words(detail, 12, P.TEXT, false, "RIGHT") }
    end
    return detail
end

---------------------------------------------------------------------------
-- The header, the rank bar and the purse
---------------------------------------------------------------------------
local function ranks()
    if not GetTrainerTradeskillRankValues then return 0, 0, 0 end
    local rank, most, extra = GetTrainerTradeskillRankValues()
    return num(rank), num(most), num(extra)
end

local function skillName()
    local index = GetTrainerServiceStepIndex and GetTrainerServiceStepIndex() or 1
    if not GetTrainerServiceSkillLine or num(GetNumTrainerServices()) == 0 then return "" end
    return str(GetTrainerServiceSkillLine(index))
end

local function subline()
    local count, cost = 0, 0
    for i = 1, num(GetNumTrainerServices()) do
        local item = service(i)
        if item and item.kind == "available" then count, cost = count + 1, cost + item.cost end
    end
    local words = count == 0 and "Nothing to learn right now" or count .. " to learn now"
    if count > 0 and cost > 0 then words = words .. ", all for " .. coins(cost) end
    local who
    if IsTradeskillTrainer and IsTradeskillTrainer() then
        who = skillName() ~= "" and skillName() .. " trainer" or "Trainer"
    elseif C_Trainer and C_Trainer.GetTrainerType and Enum.TrainerType
        and C_Trainer.GetTrainerType() == Enum.TrainerType.Class then
        who = str((UnitClass("player"))) .. " trainer"
    else
        who = "Trainer"
    end
    return who .. " · " .. words
end

-- where everything lies: a profession's rank bar pushes the two panels down, and their window with them
local function arrange(page)
    local rank, most, extra = ranks()
    local bar = rank > 0 and most > 0
    page.top = bar and 76 + BAR or 76
    local height = bar and HEIGHT + BAR or HEIGHT
    window:SetHeight(height)
    P.place(page.listGround, page, 14, page.top, LEFT, PANEL)
    P.place(page.detailGround, page, RIGHT, page.top, RIGHT_W, PANEL)
    local detail = page.detail
    detail.art:Place(X, page.top + 18)
    P.place(detail.name, detail, X + 58, page.top + 20)
    P.place(detail.sub, detail, X + 58, page.top + 46)
    P.place(detail.words, detail, X, page.top + 80)

    local skill = page.skill
    skill:SetShown(bar)
    if bar then
        skill.name:SetText(skillName())
        skill.fill:SetWidth(math.max(1, (WIDTH - 220) * math.min(1, rank / most)))
        skill.count:SetText((extra > 0 and rank .. " (+" .. extra .. ")" or rank) .. " / " .. most)
    end

    Dock.Under(window, { x = DOCK_X, y = page.top + 6 - THEIR_LIST, scale = SCALE,
        train = { WIDTH - 214, height - 46, 200, 30 }, filter = { WIDTH - 132, 44, 94, 22 } }, true)
end

local function buildSkill(page)
    local skill = CreateFrame("Frame", nil, page)
    skill:SetAllPoints(page)
    skill.padSkip = true
    Shell.ground(skill, 14, 76, WIDTH - 28, 30)
    local back = skill:CreateTexture(nil, "ARTWORK")
    P.place(back, skill, 128, 87, WIDTH - 220, 8)
    back:SetColorTexture(1, 1, 1, 0.08)
    skill.fill = skill:CreateTexture(nil, "ARTWORK", nil, 1)
    P.place(skill.fill, skill, 128, 87, 1, 8)
    P.fade(skill.fill, "HORIZONTAL", 0.4, 1)
    skill.name = Shell.words(skill, 12, 26, 84, P.CREAM, true, 96)
    skill.count = Shell.words(skill, 12, WIDTH - 86, 84, P.TEXT, false, 60, "RIGHT")
    return skill
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local function draw(page)
    -- the window is drawn once at login: no trainer then
    if not (GetNumTrainerServices and Dock.Docked(window)) then return end
    arrange(page)
    window.title:SetText(str(UnitName("npc")))
    window.sub:SetText(subline())
    if SetPortraitTexture then SetPortraitTexture(page.face, "npc") end
    page.money:SetText("You have  " .. coins(num(GetMoney())))
    page.none:SetShown(num(GetNumTrainerServices()) == 0)
    page.seen = selection()
    drawDetail(page)
end

local training = {
    key = "train",
    events = { "TRAINER_UPDATE", "TRAINER_DESCRIPTION_UPDATE", "TRAINER_SERVICE_INFO_NAME_UPDATE", "PLAYER_MONEY" },
    build = function(page)
        page.top = 76
        page.face = page.window:CreateTexture(nil, "BORDER", nil, 2)
        P.place(page.face, page.window, 12, 12, 42, 42)
        page.listGround = Shell.ground(page, 14, 76, LEFT, PANEL)
        page.detailGround = Shell.ground(page, RIGHT, 76, RIGHT_W, PANEL)
        page.skill = buildSkill(page)
        page.detail = buildDetail(page)
        page.none = Shell.words(page, 11, 30, 140, P.MUTED, false, LEFT - 32)
        page.none:SetWordWrap(true)
        page.none:SetText("Nothing to show with these filters.")

        local game = P.button(page, 0, 0, 120, 30, "Game window", { size = 11, click = function() window:Hide() end })
        game:ClearAllPoints()
        game:SetPoint("BOTTOMLEFT", 14, 16)
        page.money = P.words(page, 11, P.MUTED)
        page.money:SetPoint("BOTTOMLEFT", 150, 25)

        page.look = Dock.Look(page, { train = "Train", filter = "Settings", filterMark = "down", step = true,
            build = buildRow, draw = drawRow, head = buildHead, drawHead = drawHead })
        page:SetScript("OnUpdate", function()
            page.look.Sync()
            if Dock.Docked(window) and selection() ~= page.seen then
                page.seen = selection()
                drawDetail(page)
            end
        end)
    end,
    refresh = draw,
    hidden = function(page)
        page.seen = nil
        Dock.Leave(window)
    end,
}

local function petTrainer()
    return C_Trainer and C_Trainer.GetTrainerType and Enum.TrainerType
        and C_Trainer.GetTrainerType() == Enum.TrainerType.Pet
end

local function open()
    -- with a controller the game's window stays alone: it holds the pad's focus
    if petTrainer() or Kit.PadOwnsPanels() then return window:Hide() end
    local theirs = Dock.Theirs()
    if not (theirs and theirs:IsShown()) then return end
    window:Show()
    arrange(window.pages[1])
    window:Refresh()
end

UI.Module("skintrade", function()
    if window then return end
    window = Kit.Window({ name = "MonraTrainerFrame", pages = { training }, alone = true, width = WIDTH,
        height = HEIGHT + BAR, dress = Shell.dress("picture"), title = function() return "", "" end })
    window.sub:SetWidth(500)
    -- theirs must stay on top, and the two move as one: ours hangs on theirs, so it is not dragged or raised
    window:SetFrameStrata("MEDIUM")
    window:SetToplevel(false)
    window:SetMovable(false)
    window:SetClampedToScreen(false)
    window:SetScript("OnDragStart", nil)
    local events = CreateFrame("Frame")
    for _, event in ipairs({ "TRAINER_SHOW", "TRAINER_CLOSED", "GAME_PAD_ACTIVE_CHANGED" }) do
        pcall(events.RegisterEvent, events, event)
    end
    events:SetScript("OnEvent", function(_, event)
        if event == "TRAINER_SHOW" then
            open()
            -- the game loads and shows its window on the same event, maybe after us
            C_Timer.After(0, open)
            return
        end
        if event == "TRAINER_CLOSED" or Kit.PadOwnsPanels() then window:Hide() end
    end)
end)
