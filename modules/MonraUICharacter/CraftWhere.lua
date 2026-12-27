-- Leads the player to where a recipe comes from: a trainer, a vendor, a monster or a quest. The places come from
-- QuestieDB; the game's own waypoint is set, which Quest Buddy's arrow follows too (and TomTom when installed).
local UI = MonraUI.UI
local Where = {}
UI.CraftWhere = Where

local COSMIC = 946
local RANKS = { Apprentice = 1, Journeyman = 2, Expert = 3, Artisan = 4, Master = 4 }

local questie
local function db()
    if questie == nil then
        local lib = LibQuestieDB
        if GetLibQuestieDB then lib = GetLibQuestieDB(6, "MonraUI") end
        questie = lib and lib.Npc and lib or false
    end
    return questie or nil
end

local function field(entity, id, key)
    local lib = db()
    if not (lib and lib[entity]) then return nil end
    local ok, value = pcall(lib[entity].Get, id, key)
    if ok then return value end
end

local function say(words)
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cffe3bf78Monra:|r " .. words) end
end

-- QuestieDB names places by area, the game's waypoint wants a map: they share the zone's name
local byName
local function mapOfArea(area)
    if not byName then
        byName = {}
        for _, map in ipairs(C_Map.GetMapChildrenInfo(COSMIC, Enum.UIMapType.Zone, true) or {}) do
            byName[map.name] = byName[map.name] or map.mapID
        end
    end
    local name = C_Map.GetAreaInfo(area)
    return name and byName[name]
end

-- where an NPC stands: map and x, y in percent; nil for one only inside an instance
local function spot(npcID)
    for area, points in pairs(field("Npc", npcID, "spawns") or {}) do
        local point, map = points[1], mapOfArea(area)
        if map and point and point[1] and point[1] >= 0 and point[2] then return map, point[1], point[2] end
    end
end

local function go(map, x, y, title)
    if TomTom and TomTom.AddWaypoint then TomTom:AddWaypoint(map, x / 100, y / 100, { title = title }) end
    if C_Map.SetUserWaypoint and UiMapPoint and (not C_Map.CanSetUserWaypointOnMap
        or C_Map.CanSetUserWaypointOnMap(map)) then
        C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(map, x / 100, y / 100))
        if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
            C_SuperTrack.SetSuperTrackedUserWaypoint(true)
        end
    end
    local info = C_Map.GetMapInfo(map)
    say(("Leading you to %s - %s %.0f, %.0f"):format(title, info and info.name or "?", x, y))
end

function Where.Npc(npcID, name)
    if not db() then return say("Install QuestieDB to be led there.") end
    local map, x, y = spot(npcID)
    if not map then return say((name or "That one") .. " is not on a zone map (a dungeon, most likely).") end
    go(map, x, y, name or field("Npc", npcID, "name") or "?")
end

function Where.Quest(questID, title)
    local api = QuestTrackerProAPI
    if api and api.PointToQuest and api.PointToQuest(questID) then return end
    local starters = field("Quest", questID, "startedBy")
    local npc = starters and starters[1] and starters[1][1]
    if npc then return Where.Npc(npc) end
    say("No place is known for the quest " .. (title or "?") .. ".")
end

local function worldPoint(map, x, y)
    local continent, point = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(x, y))
    return continent, point
end

local function distance(map, x, y)
    local here = C_Map.GetBestMapForUnit("player")
    local at = here and C_Map.GetPlayerMapPosition(here, "player")
    if not at then return math.huge end
    local mine, me = C_Map.GetWorldPosFromMapPos(here, at)
    local theirs, them = worldPoint(map, x / 100, y / 100)
    if not (me and them) or mine ~= theirs then return math.huge end
    return (me.x - them.x) ^ 2 + (me.y - them.y) ^ 2
end

-- the highest rank a trainer's title names, when it is a trainer of this profession
local function trainerRank(title, stem)
    if type(title) ~= "string" or not title:find(stem, 1, true) then return nil end
    for word, rank in pairs(RANKS) do
        if title:find(word, 1, true) then return rank end
    end
    return title:find("Trainer", 1, true) and 2 or nil
end

-- the trainers of a profession: reading every NPC's title takes a moment, so it is done once
local trainers = {}
local function trainersOf(stem)
    if trainers[stem] then return trainers[stem] end
    local list = {}
    for _, id in ipairs(db().Npc.GetAllIds() or {}) do
        local rank = trainerRank(field("Npc", id, "subName"), stem)
        if rank then list[#list + 1] = { id = id, rank = rank } end
    end
    if #list > 0 then trainers[stem] = list end
    return list
end

-- the nearest of them on the player's side whose rank is at least the one needed
local function nearest(list, needed, side)
    local best, bestAway
    for _, trainer in ipairs(list) do
        local friend = trainer.rank >= needed and field("Npc", trainer.id, "friendlyToFaction")
        if friend == side or friend == "AH" then
            local map, x, y = spot(trainer.id)
            local away = map and distance(map, x, y)
            if map and (not best or away < bestAway) then
                best, bestAway = { map = map, x = x, y = y, name = field("Npc", trainer.id, "name") or "Trainer" }, away
            end
        end
    end
    return best
end

-- the nearest trainer of the player's side who teaches that far into the profession
function Where.Trainer(profession, skill)
    if not db() then return say("Install QuestieDB to be led there.") end
    -- "Leatherworking" and "Expert Leatherworker", "Alchemy" and "Alchemist"
    local stem = profession:gsub("ing$", ""):gsub("y$", "")
    local needed = skill > 225 and 4 or skill > 150 and 3 or skill > 75 and 2 or 1
    local side = UnitFactionGroup("player") == "Horde" and "H" or "A"
    local list = trainersOf(stem)
    local best = nearest(list, needed, side)
    if not best then
        -- many titles name no rank ("Cooking Trainer"): the nearest of the profession, and say so
        best = nearest(list, 0, side)
        if not best then return say("No " .. profession .. " trainer found.") end
        say("No trainer is known to teach skill " .. skill .. "; this is the nearest " .. profession .. " trainer.")
    end
    go(best.map, best.x, best.y, best.name)
end

