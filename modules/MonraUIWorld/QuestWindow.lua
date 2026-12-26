-- Our own quest log (with "New look: world windows"): the quests on the left, the picked one on the right. With
-- Quest Buddy (QuestTrackerProAPI) it also leads to a quest and shows the route. The quest log key opens it; the
-- world map stays the game's.
-- our own question boxes (Monra - Libraries), never the game's StaticPopup: it taints the game's dialogs
local Popup = MonraPopup or { Dialogs = {}, Show = function()
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("Monra: please update Monra - Libraries.") end
end }
local UI = MonraUI.UI
local Kit = UI.Kit
local text, color, tex = Kit.Text, Kit.Color, Kit.Tex
local GOLD, GOLD_TEXT, TEXT, MUTED = Kit.GOLD, Kit.GOLD_TEXT, Kit.TEXT, Kit.MUTED

local ROWS, ROW_H = 20, 24

-- The question in the game's words; it names the quest items that go with the quest.
local function abandonText(info)
    C_QuestLog.SetSelectedQuest(info.questID)
    C_QuestLog.SetAbandonQuest()
    local names = {}
    for _, item in ipairs(C_QuestLog.GetAbandonQuestItems and C_QuestLog.GetAbandonQuestItems() or {}) do
        local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(item)
        -- (an item not loaded yet is still named as going: never a silent loss)
        names[#names + 1] = name or ("item " .. item)
    end
    if #names > 0 then
        return (ABANDON_QUEST_CONFIRM_WITH_ITEMS or "Abandon \"%s\"?\n%s will be destroyed."):format(info.title,
            table.concat(names, ", "))
    end
    return (ABANDON_QUEST_CONFIRM or "Abandon \"%s\"?"):format(info.title)
end

Popup.Dialogs.MONRAUI_ABANDON_QUEST = {
    text = "%s", button1 = ABANDON_QUEST_ABBREV or "Abandon", button2 = CANCEL or "Cancel",
    OnAccept = function(_, questID)
        if InCombatLockdown() then return MonraUI.UI.Kit.Say(ERR_NOT_IN_COMBAT or "Not in combat.") end
        C_QuestLog.SetSelectedQuest(questID)
        C_QuestLog.SetAbandonQuest()
        C_QuestLog.AbandonQuest()
    end,
}
local DETAIL_X, DETAIL_W = 396, 496

local window

local function buddy()
    local api = _G.QuestTrackerProAPI
    if api and api.GetRouteSteps and api.IsReady and api.IsReady() then return api end
end

local function routeStepsMap()
    local api = buddy()
    local map = {}
    if not api then return map end
    for _, step in ipairs(api.GetRouteSteps(40) or {}) do
        if step.questID ~= nil then map[step.questID] = step end
    end
    return map
end

local cachedSteps
local function routeStep(questID)
    if not questID then return nil end
    if not cachedSteps then cachedSteps = routeStepsMap() end
    return cachedSteps[questID]
end

local function levelColor(level)
    local c = GetQuestDifficultyColor and level and GetQuestDifficultyColor(level)
    if c then return { c.r, c.g, c.b } end
    return TEXT
end

local function entries(closed)
    local out, hide = {}, false
    for i = 1, C_QuestLog.GetNumQuestLogEntries() or 0 do
        local info = C_QuestLog.GetInfo(i)
        if info and info.isHeader then
            local title = (not UI.Secret(info.title) and info.title ~= nil) and info.title or nil
            hide = title ~= nil and closed[title] and true or false
            out[#out + 1] = { header = true, title = info.title, closed = hide }
        elseif info and not info.isHidden and not hide then
            local copy = {}
            for k, v in pairs(info) do copy[k] = v end
            copy.index = i
            out[#out + 1] = copy
        end
    end
    return out
end

local function rewards(lines, questID)
    local list = {}
    local function add(count, read, words)
        for i = 1, count or 0 do
            local name, texture, amount = read(i, questID)
            if name then
                list[#list + 1] = ("|T%s:16:16|t %s%s%s"):format(texture or 134400, name,
                    (amount or 1) > 1 and (" x" .. amount) or "", words or "")
            end
        end
    end
    if GetNumQuestLogChoices then add(GetNumQuestLogChoices(questID, true), GetQuestLogChoiceInfo, "  (one of)") end
    if GetNumQuestLogRewards then add(GetNumQuestLogRewards(questID), GetQuestLogRewardInfo) end
    local money = GetQuestLogRewardMoney and GetQuestLogRewardMoney(questID) or 0
    if money > 0 then
        list[#list + 1] = Kit.Coins(money)
    end
    local xp = GetQuestLogRewardXP and GetQuestLogRewardXP(questID) or 0
    if xp > 0 then list[#list + 1] = xp .. " experience" end
    if #list > 0 then
        lines[#lines + 1] = { "head", "Rewards" }
        for _, entry in ipairs(list) do lines[#lines + 1] = { "goal", entry } end
    end
end

local function detail(info)
    local lines = {}
    if not info then return lines end
    local id = info.questID
    lines[1] = { "title", info.title }
    local tags = "Level " .. (info.level or "?")
    if (info.suggestedGroup or 0) > 1 then tags = tags .. "  ·  group of " .. info.suggestedGroup end
    if C_QuestLog.IsFailed and C_QuestLog.IsFailed(id) then tags = tags .. "  ·  failed" end
    lines[#lines + 1] = { "note", tags }
    local description, summary = "", ""
    if GetQuestLogQuestText then description, summary = GetQuestLogQuestText(info.index) end
    lines[#lines + 1] = { "head", "Objectives" }
    if C_QuestLog.IsComplete(id) then
        lines[#lines + 1] = { "done", GetQuestLogCompletionText and GetQuestLogCompletionText(info.index)
            or "Ready to hand in." }
    else
        lines[#lines + 1] = { "body", summary }
        for _, goal in ipairs(C_QuestLog.GetQuestObjectives(id) or {}) do
            lines[#lines + 1] = { goal.finished and "done" or "goal", "•  " .. (goal.text or "") }
        end
    end
    rewards(lines, id)
    lines[#lines + 1] = { "head", "Description" }
    lines[#lines + 1] = { "body", description }
    return lines
end

---------------------------------------------------------------------------
-- The quest page
---------------------------------------------------------------------------
local function watched(id) return C_QuestLog.GetQuestWatchType(id) ~= nil end

local quests = {
    key = "quests", label = "Quests",
    events = { "QUEST_LOG_UPDATE", "QUEST_WATCH_LIST_CHANGED", "QUEST_ACCEPTED", "QUEST_REMOVED", "GROUP_ROSTER_UPDATE" },
    prompts = { { key = "A", label = "Select" }, { key = "X", label = "Track" }, { key = "B", label = "Close" } },
    build = function(page)
        page.closed = {}
        Kit.Panel(page, 14, -92, 364, 494)
        Kit.Panel(page, 386, -92, 518, 494)
        page.list = Kit.List(page, { x = 22, y = -100, width = 340, rows = ROWS, height = ROW_H,
            build = function(row)
                row.pick = tex(row, "BACKGROUND", 1, GOLD[1], GOLD[2], GOLD[3], 0.2)
                row.pick:SetAllPoints()
                row.name = text(row, 12, TEXT)
                row.mark = text(row, 11, MUTED, "RIGHT")
                row.mark:SetPoint("RIGHT", -8, 0)
            end,
            draw = function(row, info)
                row.name:ClearAllPoints()
                if info.header then
                    row.name:SetPoint("LEFT", 8, 0)
                    row.name:SetWidth(320)
                    row.name:SetText((info.closed and "+  " or "–  ") .. (info.title or ""))
                    color(row.name, GOLD_TEXT)
                    row.mark:SetText("")
                    row.pick:Hide()
                else
                    row.name:SetPoint("LEFT", 16, 0)
                    row.name:SetWidth(250)
                    row.name:SetText(("[%d]  %s"):format(info.level or 0, info.title or ""))
                    color(row.name, page.picked == info.questID and TEXT or levelColor(info.level))
                    row.mark:SetText(C_QuestLog.IsComplete(info.questID) and "|cff73d973done|r"
                        or watched(info.questID) and "tracked" or "")
                    row.pick:SetShown(page.picked == info.questID)
                end
            end,
            click = function(info)
                if info.header then
                    if not UI.Secret(info.title) and info.title ~= nil then
                        page.closed[info.title] = not page.closed[info.title] or nil
                    end
                else
                    if page.picked ~= info.questID then page.sheet.at = 0 end
                    page.picked = info.questID
                end
                window:Refresh()
            end })
        page.lists[1] = page.list
        page.sheet = Kit.Sheet(page, DETAIL_X, -100, DETAIL_W, 428)
        page.empty = text(page, 13, MUTED, "CENTER")
        page.empty:SetPoint("CENTER", page, "TOPLEFT", 190, -260)

        local function action(i, act)
            local button = Kit.Button(page, "", 96, function()
                if page.info then act(page.info) window:Refresh() end
            end)
            button:SetPoint("TOPLEFT", DETAIL_X + (i - 1) * 101, -548)
            return button
        end
        page.track = action(1, function(info)
            if watched(info.questID) then C_QuestLog.RemoveQuestWatch(info.questID)
            else C_QuestLog.AddQuestWatch(info.questID) end
        end)
        page.lead = action(2, function(info)
            local api, step = buddy(), routeStep(info.questID)
            if api and step then api.LeadStep(step.key) end
        end)
        page.share = action(3, function(info)
            if QuestLogPushQuest and info.index then QuestLogPushQuest(info.index) end
        end)
        page.drop = action(4, function(info)
            Popup.Show("MONRAUI_ABANDON_QUEST", abandonText(info), nil, info.questID)
        end)
        page.map = action(5, function(info)
            -- (the game's map is never opened from addon code: its pins and the gamepad get blocked after)
            local map = GetQuestUiMapID and GetQuestUiMapID(info.questID)
            local zone = map and map > 0 and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
            if zone and zone.name then
                window:Hide()
                Kit.Say("Open the world map (M): " .. zone.name .. ".")
            else
                Kit.Say("The map does not know where this quest is.")
            end
        end)
        page.map:SetText("Map")
        page.share:SetText("Share")
        page.drop:SetText("Abandon")
        page.lead:SetText("Lead me")
    end,
    refresh = function(page)
        cachedSteps = nil
        local items, chosen, first = entries(page.closed), nil, nil
        for _, info in ipairs(items) do
            if not info.header then
                first = first or info
                if info.questID == page.picked then chosen = info end
            end
        end
        chosen = chosen or first
        page.info, page.picked = chosen, chosen and chosen.questID
        page.list:Set(items)
        page.empty:SetText(#items == 0 and "Your quest log is empty." or "")
        page.sheet:Write(detail(chosen))
        local id = chosen and chosen.questID
        page.track:SetShown(chosen ~= nil)
        page.map:SetShown(chosen ~= nil)
        page.drop:SetShown(chosen ~= nil and (not C_QuestLog.CanAbandonQuest or C_QuestLog.CanAbandonQuest(id)))
        page.share:SetShown(chosen ~= nil and IsInGroup() and C_QuestLog.IsPushableQuest(id) and true or false)
        page.lead:SetShown(chosen ~= nil and routeStep(id) ~= nil)
        if chosen then page.track:SetText(watched(id) and "Untrack" or "Track") end
    end,
    onPage = function(page, dir) page.sheet:Move(dir * 120) end,
    onX = function(_, widget)
        local info = widget.item
        if info and info.questID then
            if watched(info.questID) then C_QuestLog.RemoveQuestWatch(info.questID)
            else C_QuestLog.AddQuestWatch(info.questID) end
            window:Refresh()
        end
    end,
}

---------------------------------------------------------------------------
-- The route page, only with Quest Buddy
---------------------------------------------------------------------------
local function routeItems(api)
    local items = {}
    local function head(title) items[#items + 1] = { header = true, title = title } end
    local steps = api.GetRouteSteps(10)
    if #steps > 0 then head("Next steps") end
    for i, step in ipairs(steps) do
        items[#items + 1] = { step = step, title = ("%d.  %s %s"):format(i, step.word or "", step.name or ""),
            note = step.detail }
    end
    local turnIns = api.GetTurnIns and api.GetTurnIns() or {}
    if #turnIns > 0 then head("Ready to hand in") end
    for _, quest in ipairs(turnIns) do
        items[#items + 1] = { questID = quest.questID, title = quest.name,
            note = quest.distance and ("%d yd"):format(quest.distance) or "" }
    end
    local party = api.GetPartyQuests and api.GetPartyQuests() or {}
    if #party > 0 then head("Shared with your party") end
    for _, quest in ipairs(party) do
        local who = {}
        for _, member in ipairs(quest.members or {}) do
            who[#who + 1] = ("%s %d/%d"):format(member.name, member.done, member.total)
        end
        items[#items + 1] = { questID = quest.questID, title = quest.name, note = table.concat(who, ", ") }
    end
    return items
end

local route = {
    key = "route", label = "Quest Buddy", events = { "QUEST_LOG_UPDATE" },
    prompts = { { key = "A", label = "Lead me" }, { key = "X", label = "Skip step" }, { key = "B", label = "Close" } },
    build = function(page)
        Kit.Panel(page, 14, -92, 892, 494)
        page.list = Kit.List(page, { x = 30, y = -102, width = 852, rows = ROWS, height = ROW_H,
            build = function(row)
                row.name = text(row, 12, TEXT)
                row.note = text(row, 11, MUTED, "RIGHT")
                row.note:SetPoint("RIGHT", -10, 0)
                row.note:SetWidth(380)
            end,
            draw = function(row, item)
                row.name:ClearAllPoints()
                row.name:SetPoint("LEFT", item.header and 8 or 20, 0)
                row.name:SetWidth(420)
                row.name:SetText(item.title or "")
                color(row.name, (item.header or item.step and item.step.current) and GOLD_TEXT or TEXT)
                row.note:SetText(item.note or "")
            end,
            click = function(item)
                local api = buddy()
                if api and item.step then api.LeadStep(item.step.key) end
                window:Refresh()
            end })
        page.lists[1] = page.list
        page.empty = text(page, 13, MUTED, "CENTER")
        page.empty:SetPoint("CENTER", page, "CENTER", 0, 0)
    end,
    refresh = function(page)
        local api = buddy()
        local items = api and routeItems(api) or {}
        page.list:Set(items)
        page.empty:SetText(#items == 0 and "No route yet. Turn the route on in Quest Buddy." or "")
    end,
    onX = function(_, widget)
        local api, item = buddy(), widget.item
        if api and item and item.step then
            api.SkipStep(item.step.key)
            window:Refresh()
        end
    end,
}

local function title()
    local _, count = C_QuestLog.GetNumQuestLogEntries()
    return "Quest log", ("%d of %d quests"):format(count or 0,
        C_QuestLog.GetMaxNumQuestsCanAccept and C_QuestLog.GetMaxNumQuestsCanAccept() or 25)
end

UI.Module("skinworld", function()
    if window then return end
    local pages = { quests }
    if _G.QuestTrackerProAPI and _G.QuestTrackerProAPI.GetRouteSteps then pages[2] = route end
    window = Kit.Window({ name = "MonraQuestFrame", pages = pages, title = title })
    UI.questWindow = window
    if _G.QuestTrackerProAPI and _G.QuestTrackerProAPI.OnRouteChanged then
        _G.QuestTrackerProAPI.OnRouteChanged(function()
            cachedSteps = nil
            window:Refresh()
        end)
    end
    Kit.Keys({ { "TOGGLEQUESTLOG", "MonraQuestToggle", function() window:Toggle("quests") end } })
end)
