-- How far a player is from a dungeon's door, in zones. The game tells only the name of the zone somebody is in, so the
-- distance is the number of borders crossed on a small map of our own (uiMapIDs, the zones' neighbours, and the zone
-- every dungeon is entered from, by its instance map ID). Ferries and zeppelins are not counted as neighbours.
local UI = MonraUI.UI

local Zones = {}
UI.FinderZones = Zones

local EASTERN = {
    { 1420, 1421 }, { 1420, 1422 }, { 1420, 1458 }, { 1421, 1424 }, { 1424, 1416 }, { 1416, 1422 }, { 1424, 1417 },
    { 1424, 1425 }, { 1422, 1423 }, { 1422, 1425 }, { 1417, 1437 }, { 1437, 1432 }, { 1432, 1426 }, { 1432, 1418 },
    { 1432, 1427 }, { 1418, 1427 }, { 1427, 1428 }, { 1428, 1433 }, { 1426, 1455 }, { 1429, 1453 }, { 1429, 1436 },
    { 1429, 1431 }, { 1429, 1433 }, { 1436, 1431 }, { 1431, 1433 }, { 1431, 1434 }, { 1431, 1430 }, { 1430, 1435 },
    { 1435, 1419 },
}
local KALIMDOR = {
    { 1411, 1454 }, { 1411, 1413 }, { 1413, 1412 }, { 1412, 1456 }, { 1413, 1440 }, { 1413, 1442 }, { 1413, 1445 },
    { 1413, 1441 }, { 1440, 1439 }, { 1440, 1442 }, { 1440, 1448 }, { 1440, 1447 }, { 1442, 1443 }, { 1443, 1444 },
    { 1444, 1441 }, { 1441, 1446 }, { 1446, 1449 }, { 1449, 1451 }, { 1448, 1452 }, { 1448, 1450 }, { 1452, 1450 },
    { 1438, 1457 }, { 1438, 1439 },
}

-- instance map ID -> the zones it is entered from
local ENTRANCES = {
    [389] = { 1454 }, [43] = { 1413 }, [36] = { 1436 }, [33] = { 1421 }, [48] = { 1440 }, [34] = { 1453 },
    [90] = { 1426 }, [47] = { 1413 }, [129] = { 1413 }, [189] = { 1420 }, [70] = { 1418 }, [209] = { 1446 },
    [349] = { 1443 }, [109] = { 1435 }, [230] = { 1427, 1428 }, [229] = { 1427, 1428 }, [429] = { 1444 },
    [289] = { 1422 }, [329] = { 1423 }, [409] = { 1427, 1428 }, [469] = { 1427, 1428 }, [249] = { 1445 },
    [309] = { 1434 }, [509] = { 1451 }, [531] = { 1451 }, [533] = { 1423 },
}

local links, continent = {}, {}
for index, list in ipairs({ EASTERN, KALIMDOR }) do
    for _, pair in ipairs(list) do
        local a, b = pair[1], pair[2]
        links[a], links[b] = links[a] or {}, links[b] or {}
        links[a][b], links[b][a] = true, true
        continent[a], continent[b] = index, index
    end
end

-- zone name (in the client's language) -> uiMapID, asked of the client once
local byName
local function zoneOf(name)
    if not byName then
        byName = {}
        if C_Map and C_Map.GetMapInfo then
            for id in pairs(continent) do
                local info = C_Map.GetMapInfo(id)
                if info and info.name then byName[info.name] = id end
            end
        end
    end
    return byName[name]
end

-- borders between a zone and the nearest of the targets
local function hops(from, targets)
    local wanted = {}
    for _, id in ipairs(targets) do wanted[id] = true end
    local seen, edge, steps = { [from] = true }, { from }, 0
    while #edge > 0 do
        local further = {}
        for _, id in ipairs(edge) do
            if wanted[id] then return steps end
            for next in pairs(links[id] or {}) do
                if not seen[next] then
                    seen[next] = true
                    further[#further + 1] = next
                end
            end
        end
        edge, steps = further, steps + 1
    end
end

-- How far the zone called `area` is from the door of the instance `mapID`: a number of zones (0: the door's own zone),
-- -1 inside the dungeon, 99 on the other continent, nil when it cannot be told.
function Zones.Distance(area, mapID)
    if type(area) ~= "string" or area == "" or not mapID then return nil end
    local inside = GetRealZoneText and GetRealZoneText(mapID)
    if inside and inside == area then return -1 end
    local from, targets = zoneOf(area), ENTRANCES[mapID]
    if not from or not targets then return nil end
    if continent[from] ~= continent[targets[1]] then return 99 end
    return hops(from, targets)
end

function Zones.Words(distance)
    if not distance then return "" end
    if distance < 0 then return "inside" end
    if distance == 0 then return "at the dungeon" end
    if distance == 99 then return "other continent" end
    return distance == 1 and "1 zone away" or (distance .. " zones away")
end

-- With Monra - Quest Buddy on, which knows where the doors are: the time to the door, roughly and at once - the
-- straight line from the middle of the zone (nothing finer is known of somebody else), longer for the roads, on foot.
-- Seconds; false on another continent; nil when it cannot be told. `area` nil: from where the player stands.
local ROADS, RUN = 1.4, 7

function Zones.Walk(area, mapID)
    local api = _G.QuestTrackerProAPI
    if not (api and api.GetDungeonDoor and C_Map.GetWorldPosFromMapPos and CreateVector2D) or not mapID then return nil end
    local zone, at
    if area then
        zone, at = zoneOf(area), CreateVector2D(0.5, 0.5)
    else
        zone = C_Map.GetBestMapForUnit("player")
        at = zone and C_Map.GetPlayerMapPosition(zone, "player")
    end
    if not (zone and at) then return nil end
    local cont, x, y = api.GetDungeonDoor(mapID)
    local here, pos = C_Map.GetWorldPosFromMapPos(zone, at)
    if not (cont and here and pos) then return nil end
    if here ~= cont then return false end
    return math.sqrt((pos.x - x) ^ 2 + (pos.y - y) ^ 2) * ROADS / RUN
end

function Zones.Minutes(seconds)
    return "~" .. math.max(1, math.floor(seconds / 60 + 0.5)) .. " min"
end
