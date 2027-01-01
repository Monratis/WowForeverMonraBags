-- Our painted window at class and profession trainers (with "New look: trade windows"): the game's own window on the
-- left, where skills are picked and trained, and the picked skill on the right with its price and what is left
-- after it. Theirs lies inside ours (MonraUI/TrainerDock.lua). The pet trainer has its own window
-- (MonraUICharacter).
local UI = MonraUI.UI
local Kit, P, Shell, Dock = UI.Kit, UI.Painted, UI.Shell, UI.TrainerDock

-- their window is 338x424; with its title faded, its empty top slides up under our header
local WIDTH, HEIGHT, TOP, PANEL = 700, 486, 76, 396
local DOCK_X, THEIR_Y, RIGHT, RIGHT_W = 14, TOP - 28, 362, 324
local INNER, X = RIGHT_W - 32, RIGHT + 16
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

-- the game's tooltip for a row would open over our right half: it goes beside the window
local function moveTooltip()
    local owner = GameTooltip:IsShown() and GameTooltip:GetOwner()
    if owner and owner.buttonContext == "ButtonContext_TrainerUISkill" then
        GameTooltip:ClearAllPoints()
        GameTooltip:SetPoint("TOPLEFT", window, "TOPRIGHT", 4, 0)
    end
end

---------------------------------------------------------------------------
-- The picked skill
---------------------------------------------------------------------------
-- TODO(pad): Verify in-game that GetTrainerServiceDescription(item.index) matches when pickedRowIndex()
-- overrides a stale GetTrainerSelectionIndex() after buying a skill, and revisit window.sub / THEIR_Y overlap.
local function pickedRowIndex()
    local theirs = Dock.Theirs()
    local target = theirs and theirs.ScrollBox and theirs.ScrollBox.ScrollTarget
    if not (target and not (target.IsForbidden and target:IsForbidden()) and target.GetChildren) then return 0 end
    for _, child in ipairs({ target:GetChildren() }) do
        if not (child.IsForbidden and child:IsForbidden()) and child:IsShown()
            and child.buttonContext == "ButtonContext_TrainerUISkill"
            and child.selectedTex and child.selectedTex:IsShown() then
            local id = num(child.GetID and child:GetID())
            if id > 0 then return id end
        end
    end
    return 0
end

local function selection()
    local row = pickedRowIndex()
    if row > 0 then return row end
    return num(GetTrainerSelectionIndex and GetTrainerSelectionIndex())
end

local function selectionKey(index)
    if index <= 0 or index > num(GetNumTrainerServices()) then return "0" end
    local name, kind = GetTrainerServiceInfo(index)
    if not name then return tostring(index) end
    return index .. ":" .. str(name) .. ":" .. str(kind)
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
    local foot = TOP + PANEL - 10 - #lines * 23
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
    detail.words:SetHeight(math.max(14, foot - (TOP + 80) - 8))
    detail.words:SetText(str(GetTrainerServiceDescription and GetTrainerServiceDescription(item.index)))
end

local function buildDetail(page)
    local detail = CreateFrame("Frame", nil, page)
    detail:SetAllPoints(page)
    detail.padSkip = true
    detail.art = Dock.Picture(detail, 46, X, TOP + 18)
    detail.name = Shell.words(detail, 17, X + 58, TOP + 20, P.CREAM, true, INNER - 58)
    detail.sub = Shell.words(detail, 11, X + 58, TOP + 46, P.MUTED, false, INNER - 58)
    detail.words = Shell.words(detail, 12, X, TOP + 80, P.TEXT, false, INNER)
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
-- The header
---------------------------------------------------------------------------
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

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local function draw(page)
    -- the window is drawn once at login: no trainer then
    if not GetNumTrainerServices then return end
    Dock.Beside(window, DOCK_X, -THEIR_Y)
    if not Dock.Docked(window) then return end
    window.title:SetText(str(UnitName("npc")))
    window.sub:SetText(subline())
    if SetPortraitTexture then SetPortraitTexture(page.face, "npc") end
    page.seen = selectionKey(selection())
    Dock.Bare(window)
    drawDetail(page)
end

local training = {
    key = "train",
    events = { "TRAINER_UPDATE", "TRAINER_DESCRIPTION_UPDATE", "TRAINER_SERVICE_INFO_NAME_UPDATE", "PLAYER_MONEY" },
    build = function(page)
        page.face = page.window:CreateTexture(nil, "BORDER", nil, 2)
        P.place(page.face, page.window, 12, 12, 42, 42)
        Shell.ground(page, DOCK_X, TOP, RIGHT - DOCK_X - 10, PANEL)
        Shell.ground(page, RIGHT, TOP, RIGHT_W, PANEL)
        page.detail = buildDetail(page)
        page:SetScript("OnUpdate", function()
            if not Dock.Docked(window) then return end
            Dock.Bare(window)
            moveTooltip()
            local key = selectionKey(selection())
            if key ~= page.seen then
                page.seen = key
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
    if petTrainer() then return window:Hide() end
    local theirs = Dock.Theirs()
    if not (theirs and theirs:IsShown()) then return end
    window:Show()
    window:Refresh()
end

UI.Module("skintrade", function()
    if window then return end
    -- beside: with a controller the pad stays on their window, inside ours, whose buttons do the learning
    window = Kit.Window({ name = "MonraTrainerFrame", pages = { training }, alone = true, beside = true, width = WIDTH,
        height = HEIGHT, dress = Shell.dress("picture"), title = function() return "", "" end })
    window.sub:SetWidth(500)
    -- theirs must stay on top, and the two move as one: ours hangs on theirs, so it is not dragged or raised
    window:SetFrameStrata("MEDIUM")
    window:SetToplevel(false)
    window:SetMovable(false)
    window:SetClampedToScreen(false)
    window:SetScript("OnDragStart", nil)
    local events = CreateFrame("Frame")
    for _, event in ipairs({ "TRAINER_SHOW", "TRAINER_CLOSED" }) do
        pcall(events.RegisterEvent, events, event)
    end
    events:SetScript("OnEvent", function(_, event)
        if event == "TRAINER_SHOW" then
            open()
            -- the game loads and shows its window on the same event, maybe after us
            C_Timer.After(0, open)
            return
        end
        window:Hide()
    end)
end)
