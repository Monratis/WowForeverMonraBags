-- What the map window's quest part shows. With Quest Buddy (QuestTrackerProAPI) it is its route; without it the
-- steps come from the game's own quest log, so the window works the same either way.
local UI = MonraUI.UI

local Data = {}
UI.MapData = Data

local skipped = {} -- quests skipped this session (the game's log has no route to skip a step in)

local function yards(questID)
    local squared = C_QuestLog.GetDistanceSqToQuest and C_QuestLog.GetDistanceSqToQuest(questID)
    if squared and not UI.Secret(squared) and squared > 0 then return math.sqrt(squared) end
end

function Data.Distance(yd)
    return yd and (math.floor(yd + 0.5) .. " yd")
end

-- the zone each quest is listed under in the game's log: what to say of a quest nobody knows the place of
function Data.Zones()
    local out, zone = {}, nil
    for i = 1, C_QuestLog.GetNumQuestLogEntries() or 0 do
        local info = C_QuestLog.GetInfo(i)
        if info and info.isHeader then zone = info.title
        elseif info then out[info.questID] = zone end
    end
    return out
end

-- yards to a quest by the game's own reckoning
function Data.Yards(questID)
    return yards(questID)
end

-- finished quests first, then the nearest
local function logQuests()
    local out = {}
    for i = 1, C_QuestLog.GetNumQuestLogEntries() or 0 do
        local info = C_QuestLog.GetInfo(i)
        if info and not info.isHeader and not info.isHidden then
            local id = info.questID
            out[#out + 1] = { questID = id, name = info.title, distance = yards(id),
                done = C_QuestLog.IsComplete(id) and true or false }
        end
    end
    table.sort(out, function(a, b)
        if a.done ~= b.done then return a.done end
        if a.distance ~= b.distance then return (a.distance or math.huge) < (b.distance or math.huge) end
        local an = (not UI.Secret(a.name) and type(a.name) == "string") and a.name or ""
        local bn = (not UI.Secret(b.name) and type(b.name) == "string") and b.name or ""
        return an < bn
    end)
    return out
end

local function openObjective(questID)
    for _, objective in ipairs(C_QuestLog.GetQuestObjectives(questID) or {}) do
        if not objective.finished then return objective.text end
    end
end

local function track(questID)
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID then C_SuperTrack.SetSuperTrackedQuestID(questID) end
end

local GAME_LOG = {
    GetRouteSteps = function(count)
        local out = {}
        for _, q in ipairs(logQuests()) do
            if not skipped[q.questID] then
                out[#out + 1] = { key = q.questID, name = q.name, word = q.done and "Hand in" or "Next",
                    detail = not q.done and openObjective(q.questID) or Data.Distance(q.distance) }
                if #out == count then break end
            end
        end
        return out
    end,
    GetTurnIns = function()
        local out = {}
        for _, q in ipairs(logQuests()) do
            if q.done then out[#out + 1] = q end
        end
        return out
    end,
    GetPartyQuests = function() return {} end,
    LeadStep = track,
    SkipStep = function(questID) skipped[questID] = true end,
    PointToQuest = track,
}

function Data.Buddy()
    local a = _G.QuestTrackerProAPI
    if a and a.GetRouteSteps and a.IsReady and a.IsReady() then return a end
end

function Data.Source()
    return Data.Buddy() or GAME_LOG
end

-- quests in the log and how many it holds
function Data.Count()
    local _, quests = C_QuestLog.GetNumQuestLogEntries()
    local max = C_QuestLog.GetMaxNumQuestsCanAccept and C_QuestLog.GetMaxNumQuestsCanAccept()
    if quests and max then return quests .. "/" .. max end
    return quests and tostring(quests) or ""
end

-- where the player stands on their own map ("53.8, 72.1"), nothing where the game gives no position
function Data.Position()
    local map = C_Map.GetBestMapForUnit("player")
    local position = map and C_Map.GetPlayerMapPosition(map, "player")
    if not position then return "" end
    local x, y = position:GetXY()
    if not (x and y) or UI.Secret(x) or UI.Secret(y) then return "" end
    return ("%.1f, %.1f"):format(x * 100, y * 100)
end
