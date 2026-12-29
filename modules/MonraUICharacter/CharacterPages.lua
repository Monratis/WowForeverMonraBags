-- The other pages of our character window: reputation, skills, PvP rank, currency and statistics.
-- our own question boxes (Monra - Libraries), never the game's StaticPopup: it taints the game's dialogs
local Popup = MonraPopup or { Dialogs = {}, Show = function()
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("Monra: please update Monra - Libraries.") end
end }
local UI = MonraUI.UI
local Kit = UI.Kit
local text, color, tex = Kit.Text, Kit.Color, Kit.Tex
local GOLD_TEXT, TEXT, MUTED = Kit.GOLD_TEXT, Kit.TEXT, Kit.MUTED

local function safeNum(val, fallback)
    if UI.Secret(val) or val == nil or type(val) ~= "number" then return fallback or 0 end
    return val
end

local function safeStr(val, fallback)
    if UI.Secret(val) or val == nil or type(val) ~= "string" then return fallback or "" end
    return val
end

local LIST_X, LIST_Y, LIST_W, ROWS, ROW_H = 22, -100, 560, 20, 24
local SIDE_X, SIDE_W = 622, 274

local function selected(row, on)
    row.pick:SetShown(on and true or false)
end

-- a row: name, optional icon, a bar or a number at the right
local function buildRow(row)
    row.pick = tex(row, "BACKGROUND", 1, Kit.GOLD[1], Kit.GOLD[2], Kit.GOLD[3], 0.2)
    row.pick:SetAllPoints()
    row.icon = tex(row, "ARTWORK", 0)
    row.icon:SetSize(18, 18)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.name = text(row, 12, TEXT)
    row.value = text(row, 12, TEXT, "RIGHT")
    row.value:SetPoint("RIGHT", -10, 0)
    row.bar = Kit.Bar(row, 190, 14)
    row.bar:SetPoint("RIGHT", -8, 0)
end

local function paintRow(row, name, header, indent, collapsed, icon)
    local x = 10 + (indent or 0)
    row.icon:SetShown(icon ~= nil)
    if icon then
        row.icon:SetTexture(icon)
        row.icon:ClearAllPoints()
        row.icon:SetPoint("LEFT", x, 0)
        x = x + 24
    end
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", x, 0)
    row.name:SetWidth(LIST_W - x - 210)
    if header then
        row.name:SetText((collapsed and "+  " or "–  ") .. (name or ""))
        color(row.name, GOLD_TEXT)
    else
        row.name:SetText(name or "")
        color(row.name, TEXT)
    end
end

local function sidebar(page)
    Kit.Panel(page, LIST_X - 8, LIST_Y + 8, LIST_W + 24, ROWS * ROW_H + 14)
    Kit.Panel(page, SIDE_X - 12, LIST_Y + 8, SIDE_W + 20, ROWS * ROW_H + 14)
    page.head = Kit.Heading(page, SIDE_X - 4, LIST_Y, SIDE_W + 4, "")
    page.head:SetWidth(SIDE_W - 20)
    page.body = Kit.Paragraph(page, 12, SIDE_W - 8)
    page.body:SetPoint("TOPLEFT", SIDE_X, LIST_Y - 34)
    page.body:SetHeight(300)
    page.empty = text(page, 13, MUTED, "CENTER")
    page.empty:SetPoint("CENTER", page, "TOPLEFT", LIST_X + LIST_W / 2, -260)
end

local function list(page, draw, click, enter)
    local made = Kit.List(page, { x = LIST_X, y = LIST_Y, width = LIST_W, rows = ROWS, height = ROW_H,
        build = buildRow, draw = draw, click = click, enter = enter, start = function() return true end })
    page.lists[#page.lists + 1] = made
    return made
end

local function detailButtons(page, count)
    page.buttons = {}
    for i = 1, count do
        local button = Kit.Button(page, "", SIDE_W, function(self) if self.act then self.act() page.window:Refresh() end end)
        button:SetPoint("TOPLEFT", SIDE_X - 2, -440 - (i - 1) * 32)
        button:Hide()
        page.buttons[i] = button
    end
end

local function setButton(button, label, act)
    button.act = act
    button:SetShown(label ~= nil)
    if label then button:SetText(label) end
end

---------------------------------------------------------------------------
-- The pet: its figure, what it is, and the game's own numbers for it
---------------------------------------------------------------------------
local pet = {
    key = "Pet", label = "Pet",
    events = { "UNIT_PET", "PET_UI_UPDATE", "PET_BAR_UPDATE", "PET_UI_CLOSE", "UNIT_PET_EXPERIENCE",
        "UNIT_HAPPINESS", "PET_STATS_UPDATE", "UNIT_PET_TRAINING_POINTS" },
    build = function(page)
        Kit.Panel(page, 14, -92, 612, 494)
        Kit.Panel(page, 632, -92, 272, 494)
        page.head = text(page, 20, GOLD_TEXT, "CENTER")
        page.head:SetPoint("TOP", page, "TOPLEFT", 320, -104)
        page.line = text(page, 12, TEXT, "CENTER")
        page.line:SetPoint("TOP", page, "TOPLEFT", 320, -134)
        page.model = CreateFrame("PlayerModel", nil, page)
        page.model:SetPoint("TOPLEFT", 120, -156)
        page.model:SetSize(400, 360)
        page.experience = Kit.Bar(page, 440, 16)
        page.experience:SetPoint("TOP", page, "TOPLEFT", 320, -530)
        page.stats = UI.statList(page, 638, -94, 266, 23)
        page.lists[1] = page.stats
        page.empty = text(page, 13, MUTED, "CENTER")
        page.empty:SetPoint("CENTER", page, "TOPLEFT", 320, -320)
        -- a hidden model can lose its figure: it is set again when the page comes back
        page:HookScript("OnHide", function() page.modelFor = nil end)
    end,
    refresh = function(page)
        local here = UnitExists("pet") and (not HasPetUI or HasPetUI())
        page.model:SetShown(here and true or false)
        page.empty:SetText(here and "" or "No pet at your side.")
        if not here then
            page.head:SetText("")
            page.line:SetText("")
            page.experience:Hide()
            page.stats:Set({})
            return
        end
        -- set again only for another pet: the events that only move numbers would restart its animation
        local who = UnitGUID("pet")
        if UI.Secret(who) or who ~= page.modelFor then
            page.model:SetUnit("pet")
            page.modelFor = not UI.Secret(who) and who or nil
        end
        page.head:SetText(safeStr(UnitName("pet")))
        local parts = { ("Level %d %s"):format(safeNum(UnitLevel("pet")), safeStr(UnitCreatureFamily("pet"))) }
        local loyalty = C_PetInfo and C_PetInfo.GetPetLoyalty and safeStr(C_PetInfo.GetPetLoyalty())
        if loyalty and loyalty ~= "" then parts[#parts + 1] = loyalty end
        local mood = C_PetInfo and C_PetInfo.GetPetHappiness and safeNum((C_PetInfo.GetPetHappiness()))
        if mood and mood > 0 then parts[#parts + 1] = safeStr(_G["PET_HAPPINESS" .. mood]) end
        if C_PetInfo and C_PetInfo.GetPetTrainingPoints then
            local total, spent = C_PetInfo.GetPetTrainingPoints()
            total, spent = safeNum(total), safeNum(spent)
            if total > 0 then parts[#parts + 1] = ("%d training points free"):format(total - spent) end
        end
        page.line:SetText(table.concat(parts, "  \194\183  "))
        local now, most = 0, 0
        if GetPetExperience then now, most = GetPetExperience() end
        now, most = safeNum(now), safeNum(most)
        page.experience:SetShown(most > 0)
        if most > 0 then
            page.experience:Set(now, most, ("%d / %d experience"):format(now, most), 0.35, 0.18, 0.5)
        end
        page.stats:Set(UI.statLines("pet"))
    end,
}

---------------------------------------------------------------------------
-- Reputation
---------------------------------------------------------------------------
local function standing(data)
    return _G["FACTION_STANDING_LABEL" .. (data.reaction or 4)] or ""
end

local reputation = {
    key = "ReputationFrame", label = "Reputation", events = { "UPDATE_FACTION" },
    build = function(page)
        sidebar(page)
        detailButtons(page, 3)
        if C_Reputation and C_Reputation.SetReputationSortType and Enum.ReputationSortType then
            page.sort = Kit.Button(page, "", SIDE_W, function()
                local types = Enum.ReputationSortType
                local now = C_Reputation.GetReputationSortType()
                C_Reputation.SetReputationSortType(now == types.None and types.Character or types.None)
                page.window:Refresh()
            end)
            page.sort:SetPoint("TOPLEFT", SIDE_X - 2, -538)
        end
        page.list = list(page, function(row, data, index)
            local header = data.isHeader
            paintRow(row, data.name, header, data.isChild and 14 or 0, data.isCollapsed)
            local bar = not header or data.isHeaderWithRep
            row.bar:SetShown(bar)
            row.value:SetText("")
            if bar then
                local low = safeNum(data.currentReactionThreshold, 0)
                local high = safeNum(data.nextReactionThreshold, 0)
                local cur = safeNum(data.currentStanding, 0)
                local c = FACTION_BAR_COLORS and FACTION_BAR_COLORS[data.reaction]
                local max, value = high - low, cur - low
                if max <= 0 then max, value = 1, 1 end
                row.bar:Set(value, max, standing(data), c and c.r * 0.8, c and c.g * 0.8, c and c.b * 0.8)
            end
            selected(row, page.picked == data.factionID and (not header or data.isHeaderWithRep))
        end, function(data)
            if not C_Reputation then return end
            local index = data.index
            if data.isHeader then
                if data.isCollapsed then
                    if C_Reputation.ExpandFactionHeader then C_Reputation.ExpandFactionHeader(index) end
                else
                    if C_Reputation.CollapseFactionHeader then C_Reputation.CollapseFactionHeader(index) end
                end
            end
            if not data.isHeader or data.isHeaderWithRep then page.picked = data.factionID end
            page.window:Refresh()
        end)
    end,
    refresh = function(page)
        local items, chosen = {}, nil
        local count = (C_Reputation and C_Reputation.GetNumFactions and safeNum(C_Reputation.GetNumFactions(), 0)) or 0
        for i = 1, count do
            local data = C_Reputation.GetFactionDataByIndex and C_Reputation.GetFactionDataByIndex(i)
            if data then
                data.index = i
                items[#items + 1] = data
                if data.factionID == page.picked and (not data.isHeader or data.isHeaderWithRep) then chosen = data end
            end
        end
        if not chosen then
            for _, data in ipairs(items) do
                if not data.isHeader or data.isHeaderWithRep then chosen, page.picked = data, data.factionID break end
            end
        end
        page.list:Set(items)
        if page.sort then
            local none = C_Reputation.GetReputationSortType() == Enum.ReputationSortType.None
            page.sort:SetText(none and "Order: by group" or "Order: own standing first")
        end
        page.empty:SetText(#items == 0 and "No factions yet." or "")
        page.head:SetText(chosen and safeStr(chosen.name) or "")
        local body = ""
        if chosen then
            local low = safeNum(chosen.currentReactionThreshold, 0)
            local high = safeNum(chosen.nextReactionThreshold, 0)
            local cur = safeNum(chosen.currentStanding, 0)
            body = standing(chosen)
            if high > low then
                body = body .. ("  %d / %d"):format(math.floor(cur - low), math.floor(high - low))
            end
            body = body .. "\n\n" .. safeStr(chosen.description)
        end
        page.body:SetText(body)
        local war, watch, idle = page.buttons[1], page.buttons[2], page.buttons[3]
        if not (chosen and C_Reputation) then
            setButton(war) setButton(watch) setButton(idle)
            return
        end
        local index = chosen.index
        setButton(watch, C_Reputation.SetWatchedFactionByIndex
            and (chosen.isWatched and "Stop watching" or "Show as experience bar") or nil, function()
            C_Reputation.SetWatchedFactionByIndex(chosen.isWatched and 0 or index)
        end)
        setButton(war, (chosen.canToggleAtWar and C_Reputation.ToggleFactionAtWar)
            and (chosen.atWarWith and "Make peace" or "Declare war") or nil,
            function() C_Reputation.ToggleFactionAtWar(index) end)
        local active = not C_Reputation.IsFactionActive or C_Reputation.IsFactionActive(index)
        setButton(idle, (chosen.canSetInactive and C_Reputation.SetFactionActive)
            and (active and "Move to inactive" or "Move to active") or nil,
            function() C_Reputation.SetFactionActive(index, not active) end)
    end,
}

---------------------------------------------------------------------------
-- Skills
---------------------------------------------------------------------------
-- unlearning a profession asks for the same typed word the game does
local UNLEARN_WORD = UNLEARN_SKILL_CONFIRMATION or "UNLEARN"

local function unlearn(box, id)
    local typed = box and (box:GetText() or ""):upper()
    if id and typed == UNLEARN_WORD:upper() then
        C_SkillInfo.AbandonSkill(id)
        return true
    end
end

Popup.Dialogs.MONRAUI_UNLEARN_SKILL = {
    text = "Unlearn %s? Everything learned in it is lost. Type " .. UNLEARN_WORD .. " to confirm.",
    button1 = UNLEARN or "Unlearn", button2 = CANCEL or "Cancel", hasEditBox = true, maxLetters = 20,
    OnAccept = function(self, id)
        unlearn(self.GetEditBox and self:GetEditBox() or self.editBox, id)
    end,
    EditBoxOnEnterPressed = function(self, id)
        if unlearn(self, id) then self:GetParent():Hide() end
    end,
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}
local skills = {
    key = "SkillsFrame", label = "Skills", events = { "SKILL_LINES_CHANGED" },
    build = function(page)
        sidebar(page)
        page.list = list(page, function(row, data)
            paintRow(row, data.name, data.isHeader, data.isHeader and 0 or 8, data.isCollapsed)
            row.value:SetText("")
            local maxRank = safeNum(data.maxRank, 0)
            local rank = safeNum(data.rank, 0)
            local ranked = not data.isHeader and maxRank > 1
            row.bar:SetShown(ranked)
            if ranked then
                local bonus = safeNum(data.modifier, 0) + safeNum(data.tempPoints, 0)
                local words = ("%d / %d"):format(math.floor(rank), math.floor(maxRank))
                if bonus ~= 0 then
                    words = ("%d (%+d) / %d"):format(math.floor(rank), math.floor(bonus), math.floor(maxRank))
                end
                row.bar:Set(rank, maxRank, words, 0.22, 0.42, 0.78)
            end
            selected(row, page.picked == data.skillID and not data.isHeader)
        end, function(data)
            if data.isHeader then
                if C_SkillInfo then
                    if data.isCollapsed then
                        if C_SkillInfo.ExpandSkillHeader then C_SkillInfo.ExpandSkillHeader(data.index) end
                    else
                        if C_SkillInfo.CollapseSkillHeader then C_SkillInfo.CollapseSkillHeader(data.index) end
                    end
                end
            else
                page.picked = data.skillID
            end
            page.window:Refresh()
        end)
        detailButtons(page, 1)
    end,
    refresh = function(page)
        local items, chosen = {}, nil
        local count = (C_SkillInfo and C_SkillInfo.GetNumSkillLines and safeNum(C_SkillInfo.GetNumSkillLines(), 0)) or 0
        for i = 1, count do
            local data = C_SkillInfo.GetSkillLineInfo and C_SkillInfo.GetSkillLineInfo(i)
            if data then
                data.index = i
                items[#items + 1] = data
                if not data.isHeader and data.skillID == page.picked then chosen = data end
            end
        end
        if not chosen then
            for _, data in ipairs(items) do
                if not data.isHeader then chosen, page.picked = data, data.skillID break end
            end
        end
        page.list:Set(items)
        page.empty:SetText(#items == 0 and "No skills yet." or "")
        page.head:SetText(chosen and chosen.name or "")
        page.body:SetText(chosen and chosen.description or "")
        local can = chosen and C_SkillInfo and C_SkillInfo.AbandonSkill and not UI.Secret(chosen.isAbandonable) and chosen.isAbandonable
        setButton(page.buttons[1], can and "Unlearn" or nil, function()
            Popup.Show("MONRAUI_UNLEARN_SKILL", safeStr(chosen.name, "?"), nil, chosen.skillID)
        end)
    end,
}

---------------------------------------------------------------------------
-- PvP rank: one progression, not a list
---------------------------------------------------------------------------
local RANKS = 2800 -- the faction the game keeps PvP rank points in

local pvp = {
    key = "PVPRankFrame", label = "PvP", events = { "UPDATE_FACTION", "MAJOR_FACTION_RENOWN_LEVEL_CHANGED" },
    build = function(page)
        Kit.Panel(page, 130, -108, 660, 400)
        page.rank = text(page, 30, GOLD_TEXT, "CENTER")
        page.rank:SetPoint("TOP", page, "TOP", 0, -130)
        page.level = text(page, 13, MUTED, "CENTER")
        page.level:SetPoint("TOP", page, "TOP", 0, -172)
        page.progress = Kit.Bar(page, 520, 22)
        page.progress:SetPoint("TOP", page, "TOP", 0, -200)
        page.kills = text(page, 13, TEXT, "CENTER")
        page.kills:SetPoint("TOP", page, "TOP", 0, -238)
        Kit.Heading(page, 200, -280, 520, "Next rank")
        page.body = Kit.Paragraph(page, 12, 500)
        page.body:SetPoint("TOPLEFT", 210, -314)
        page.body:SetHeight(170)
    end,
    refresh = function(page)
        local info = C_MajorFactions and C_MajorFactions.GetMajorFactionProgressionInfo
            and C_MajorFactions.GetMajorFactionProgressionInfo(RANKS)
        local rank = info and safeNum(info.renownLevel, 0) or 0
        local maxLevel = info and safeNum(info.maxLevel, rank) or rank
        local side = UnitFactionGroup("player") == "Horde" and 0 or 1
        local name = info and rank > 0 and GetText("PVP_RANK_" .. (rank + 4) .. "_" .. side, UnitSex("player"))
        page.rank:SetText(name or "No rank yet")
        page.level:SetText(info and ("Rank %d of %d"):format(math.floor(rank), math.floor(maxLevel)) or "")
        page.progress:SetShown(info ~= nil)
        if info then
            local earned = safeNum(info.renownReputationEarned, 0)
            local max = safeNum(info.renownLevelThreshold, 0)
            page.progress:Set(earned, max,
                ("%d / %d rank points"):format(math.floor(earned), math.floor(max)), 0.62, 0.22, 0.18)
        end
        local kills = GetPVPLifetimeStats and GetPVPLifetimeStats()
        if not UI.Secret(kills) and kills and type(kills) == "number" then
            page.kills:SetText(("Honorable kills: %d"):format(math.floor(kills)))
        else
            page.kills:SetText("")
        end
        local rewards = {}
        local nextRewards = info and C_MajorFactions.GetRenownRewardsForLevel
            and C_MajorFactions.GetRenownRewardsForLevel(RANKS, rank + 1)
        for _, reward in ipairs(nextRewards or {}) do
            rewards[#rewards + 1] = safeStr(reward.name) .. (reward.description and ("\n" .. safeStr(reward.description)) or "")
        end
        page.body:SetText(#rewards > 0 and table.concat(rewards, "\n\n") or "Nothing listed for the next rank.")
    end,
}

---------------------------------------------------------------------------
-- Currency
---------------------------------------------------------------------------
local currency = {
    key = "TokenFrame", label = "Currency", events = { "CURRENCY_DISPLAY_UPDATE" },
    build = function(page)
        sidebar(page)
        detailButtons(page, 2)
        page.list = list(page, function(row, data)
            paintRow(row, data.name, data.isHeader, (data.currencyListDepth or 0) * 14, not data.isHeaderExpanded,
                not data.isHeader and data.iconFileID or nil)
            row.bar:Hide()
            local qty = safeNum(data.quantity, 0)
            row.value:SetText(data.isHeader and "" or (BreakUpLargeNumbers or tostring)(qty))
            selected(row, not data.isHeader and page.picked ~= nil and data.currencyID == page.picked)
        end, function(data)
            if data.isHeader then C_CurrencyInfo.ExpandCurrencyList(data.index, not data.isHeaderExpanded)
            elseif not UI.Secret(data.currencyID) and data.currencyID then page.picked = data.currencyID end
            page.window:Refresh()
        end)
    end,
    refresh = function(page)
        local items, chosen = {}, nil
        local count = (C_CurrencyInfo and C_CurrencyInfo.GetCurrencyListSize and safeNum(C_CurrencyInfo.GetCurrencyListSize(), 0)) or 0
        for i = 1, count do
            local data = C_CurrencyInfo.GetCurrencyListInfo(i)
            if data then
                data.index = i
                items[#items + 1] = data
                if not data.isHeader and not UI.Secret(data.currencyID) and data.currencyID
                    and data.currencyID == page.picked then
                    chosen = data
                end
            end
        end
        if not chosen then
            for _, data in ipairs(items) do
                if not data.isHeader and not UI.Secret(data.currencyID) and data.currencyID then
                    chosen, page.picked = data, data.currencyID
                    break
                end
            end
        end
        page.list:Set(items)
        page.empty:SetText(#items == 0 and "No currencies yet." or "")
        page.head:SetText(chosen and safeStr(chosen.name) or "")
        local body = ""
        if chosen then
            local info = chosen.currencyID and C_CurrencyInfo.GetCurrencyInfo
                and C_CurrencyInfo.GetCurrencyInfo(chosen.currencyID)
            local qty = safeNum(chosen.quantity, 0)
            local maxQty = safeNum(chosen.maxQuantity, 0)
            body = "You have " .. qty
            if maxQty > 0 then body = body .. " of " .. maxQty end
            body = body .. "\n\n" .. (info and safeStr(info.description) or "")
        end
        page.body:SetText(body)
        setButton(page.buttons[1], chosen and (chosen.isShowInBackpack and "Remove from backpack" or "Show on backpack"),
            function() C_CurrencyInfo.SetCurrencyBackpack(chosen.index, not chosen.isShowInBackpack) end)
        setButton(page.buttons[2], chosen and C_CurrencyInfo.SetCurrencyUnused
            and (chosen.isTypeUnused and "Move back from unused" or "Move to unused") or nil,
            function() C_CurrencyInfo.SetCurrencyUnused(chosen.index, not chosen.isTypeUnused) end)
    end,
}

---------------------------------------------------------------------------
-- Statistics: categories on the left, their numbers on the right
---------------------------------------------------------------------------
local statistics = {
    key = "StatisticsFrame", label = "Statistics", events = { "CRITERIA_UPDATE" },
    build = function(page)
        Kit.Panel(page, 14, -92, 276, 494)
        Kit.Panel(page, 298, -92, 606, 494)
        page.categories = Kit.List(page, { x = 22, y = -100, width = 254, rows = ROWS, height = ROW_H,
            build = function(row)
                buildRow(row)
                row.bar:Hide()
            end,
            draw = function(row, data)
                paintRow(row, data.name, false, data.child and 14 or 0)
                row.name:SetWidth(230)
                color(row.name, data.child and TEXT or GOLD_TEXT)
                selected(row, page.picked == data.id)
            end,
            click = function(data)
                page.picked = data.id
                page.values.offset = 0
                page.window:Refresh()
            end })
        page.values = Kit.List(page, { x = 308, y = -100, width = 578, rows = ROWS, height = ROW_H,
            build = function(row)
                buildRow(row)
                row.bar:Hide()
                row.padSkip = true
            end,
            draw = function(row, data)
                paintRow(row, data.name)
                row.name:SetWidth(420)
                row.value:SetText(data.value)
                selected(row, false)
            end })
        page.lists[1], page.lists[2] = page.categories, page.values
        page.empty = text(page, 13, MUTED, "CENTER")
        page.empty:SetPoint("CENTER", page, "TOPLEFT", 600, -260)
    end,
    -- LT / RT scroll the numbers, the d-pad walks the categories
    onPage = function(page, dir) page.values:Scroll(dir * 8) end,
    refresh = function(page)
        local tops, children = {}, {}
        for _, id in ipairs(GetStatisticsCategoryList and GetStatisticsCategoryList() or {}) do
            local name, parent = GetCategoryInfo(id)
            local entry = { id = id, name = name }
            if parent and parent > 0 then
                entry.child = true
                children[parent] = children[parent] or {}
                table.insert(children[parent], entry)
            else
                tops[#tops + 1] = entry
            end
        end
        local items = {}
        for _, top in ipairs(tops) do
            items[#items + 1] = top
            for _, child in ipairs(children[top.id] or {}) do items[#items + 1] = child end
        end
        page.picked = page.picked or items[1] and items[1].id
        page.categories:Set(items)
        local values = {}
        for i = 1, page.picked and GetCategoryNumAchievements(page.picked) or 0 do
            local quantity, skip, id = GetStatistic(page.picked, i)
            if not skip and id then
                local value
                if UI.Secret(quantity) or quantity == nil then
                    value = "--"
                elseif quantity == 0 or quantity == "0" then
                    value = "--"
                else
                    value = tostring(quantity)
                end
                values[#values + 1] = { name = select(2, GetAchievementInfo(id)), value = value }
            end
        end
        page.values:Set(values)
        page.empty:SetText(#values == 0 and "Nothing counted here yet." or "")
    end,
}

for _, def in ipairs({ pet, reputation, skills, pvp, currency, statistics }) do
    def.prompts = def.prompts or { { key = "A", label = "Select / open" }, { key = "B", label = "Close" } }
    table.insert(UI.CharacterPages, def)
end
