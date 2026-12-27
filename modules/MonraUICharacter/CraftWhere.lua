-- Leads the player to where a recipe comes from: a trainer, a vendor, a monster or a quest. The places are our own
-- (CraftSources.lua); the game's own waypoint is set, which Quest Buddy's arrow follows too (and TomTom when
-- installed).
local UI = MonraUI.UI
local Where = {}
UI.CraftWhere = Where

local function say(words)
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cffe3bf78Monra:|r " .. words) end
end

local function friendly(side)
    return side == "" or side == (UnitFactionGroup("player") == "Horde" and "H" or "A")
end

-- the name and zone of an NPC of ours who does not serve the other side
function Where.Known(npcID)
    local npc = UI.CraftNPCs and UI.CraftNPCs[npcID]
    if not (npc and friendly(npc[2])) then return nil end
    local info = npc[3] > 0 and C_Map.GetMapInfo(npc[3])
    return npc[1], info and info.name or "in a dungeon"
end

-- x, y in percent of that map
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

Where.Go = go

function Where.Npc(npcID)
    local npc = UI.CraftNPCs and UI.CraftNPCs[npcID]
    if not npc then return say("No place is known for that one.") end
    if npc[3] == 0 then return say(npc[1] .. " is inside an instance, not on a zone map.") end
    go(npc[3], npc[4], npc[5], npc[1])
end

function Where.Quest(questID, title, starter)
    local api = QuestTrackerProAPI
    if api and api.PointToQuest and api.PointToQuest(questID) then return end
    if starter and starter > 0 then return Where.Npc(starter) end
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

-- the nearest anvil, forge, moonwell or other place a craft asks for
function Where.Place(focus, name)
    local best, bestAway
    for _, spot in ipairs(UI.CraftPlaces and UI.CraftPlaces[focus] or {}) do
        local away = distance(spot[1], spot[2], spot[3])
        if not best or away < bestAway then best, bestAway = spot, away end
    end
    if not best then return say("No place is known for " .. name .. ".") end
    go(best[1], best[2], best[3], name)
end

-- the nearest vendor of a tool on the player's side
function Where.Vendor(itemID)
    local best, bestAway
    for _, id in ipairs(UI.CraftToolVendors and UI.CraftToolVendors[itemID] or {}) do
        local npc = UI.CraftNPCs[id]
        if npc and npc[3] > 0 and friendly(npc[2]) then
            local away = distance(npc[3], npc[4], npc[5])
            if not best or away < bestAway then best, bestAway = id, away end
        end
    end
    if not best then return say("No vendor is known for it.") end
    Where.Npc(best)
end

-- the nearest trainer on the player's side who teaches at least as far as the rank needed
local function nearest(list, needed)
    local best, bestAway
    for _, trainer in ipairs(list) do
        local npc = UI.CraftNPCs[trainer[1]]
        if npc and trainer[2] >= needed and npc[3] > 0 and friendly(npc[2]) then
            local away = distance(npc[3], npc[4], npc[5])
            if not best or away < bestAway then best, bestAway = trainer[1], away end
        end
    end
    return best
end

-- the nearest trainer of the profession who teaches that far into it
function Where.Trainer(line, skill)
    local needed = skill > 225 and 4 or skill > 150 and 3 or skill > 75 and 2 or 1
    local list = UI.CraftTrainers and UI.CraftTrainers[line] or {}
    local best = nearest(list, needed)
    if not best then
        best = nearest(list, 0)
        if not best then return say("No trainer is known for this profession.") end
        say("No trainer is known to teach skill " .. skill .. "; this is the nearest of the profession.")
    end
    Where.Npc(best)
end
