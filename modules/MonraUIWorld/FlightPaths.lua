-- What the flight master can and cannot do for you: every flight point of the continent, whether you can fly there,
-- and if not, why (not unlocked, no connection from here, not enough money).
-- WoW Forever lists every point as discovered whether learned or not, so only the open flight map is believed: what
-- it has ever called current or reachable is remembered as unlocked.
local UI = MonraUI.UI
local Kit = UI.Kit

local Paths = {}
UI.FlightPaths = Paths

local function short(name)
    if UI.Secret(name) or type(name) ~= "string" then return "" end
    return name:match("^([^,]+)") or name
end

local function spot(node)
    local at = node.position
    if not at then return nil end
    if at.GetXY then return at:GetXY() end
    return at.x, at.y
end

local function learned()
    local db = UI.DB()
    db.flightKnown = db.flightKnown or {}
    return db.flightKnown
end

local function stateIs(state, name, fallback)
    return state == (Enum.FlightPathState and Enum.FlightPathState[name] or fallback)
end

-- a point of the flight master's own list
local function fromMaster(node, money)
    local x, y = spot(node)
    local place = { id = node.nodeID, slot = node.slotIndex, name = short(node.name), x = x, y = y }
    local kind = TaxiNodeGetType and place.slot and TaxiNodeGetType(place.slot)
    if stateIs(node.state, "Current", 0) or kind == "CURRENT" then
        place.status = "here"
    elseif stateIs(node.state, "Reachable", 1) and kind ~= "DISTANT" then
        -- the game prices a path with hops only once it has worked the hops out
        if GetNumRoutes then GetNumRoutes(place.slot) end
        local price = TaxiNodeCost(place.slot) or 0
        if price > 0 then
            place.status, place.price, place.short = "open", price, price > money
        end
    end
    -- DISTANT: a point a flight only passes through, not learned
    place.distant = kind == "DISTANT"
    return place
end

-- the points the flight master does not even name: from the continent's map, those a flight really serves
local function addMap(places, byID, mapID)
    if not C_TaxiMap.GetTaxiNodesForMap then return end
    local side = UnitFactionGroup("player")
    local mine = side == "Alliance" and 2 or side == "Horde" and 1 or nil
    local served = {}
    for from, legs in pairs(UI.FlightLegs or {}) do
        served[from] = true
        for to in pairs(legs) do served[to] = true end
    end
    for _, node in ipairs(C_TaxiMap.GetTaxiNodesForMap(mapID) or {}) do
        local id = node.nodeID
        if id and not byID[id] and served[id] and (node.faction == 0 or node.faction == mine) then
            local x, y = spot(node)
            local place = { id = id, name = short(node.name), x = x, y = y }
            places[#places + 1], byID[id] = place, place
        end
    end
end

-- The shortest way the game's flights take from `from` to `to`, over the points of this side: their numbers in order.
local function route(byID, from, to)
    local legs = UI.FlightLegs
    if not (legs and from and to) then return nil end
    local far, back, done = { [from] = 0 }, {}, {}
    while true do
        local at, best
        for id, yards in pairs(far) do
            if not done[id] and (not best or yards < best) then at, best = id, yards end
        end
        if not at then return nil end
        if at == to then break end
        done[at] = true
        for next, yards in pairs(legs[at] or {}) do
            if byID[next] and (not far[next] or best + yards < far[next]) then far[next], back[next] = best + yards, at end
        end
    end
    local way = { to }
    while way[1] ~= from do table.insert(way, 1, back[way[1]]) end
    return way
end

local function explain(place, byID, here)
    place.way = here and route(byID, here.id, place.id)
    local gap -- the first point on the way that is not unlocked yet
    for i = 2, place.way and #place.way - 1 or 0 do
        local stop = byID[place.way[i]]
        if stop.status == "locked" then
            gap = stop
            break
        end
    end
    if place.status == "locked" then
        place.note = "Not unlocked yet"
        place.why = "Not unlocked: talk to the flight master there first."
        if gap then place.why = place.why .. " You also need " .. gap.name .. " on the way." end
    elseif gap then
        place.note = "Unlock " .. gap.name .. " first"
        place.why = "No connection yet: unlock the flight path at " .. gap.name .. ", on the way there."
    elseif here and not place.way then
        place.note = "No route from here"
        place.why = "No flight route leads there from here."
    else
        place.note = "No connection"
        place.why = "You have this flight path, but it is not connected to the one here."
    end
end

local ORDER = { open = 1, cut = 2, locked = 3 }

-- places (all but the one you stand at, in the order of the list), the one you stand at, every place by its number
function Paths.Read(mapID)
    local places, byID, here = {}, {}, nil
    local money = GetMoney() or 0
    for _, node in ipairs(C_TaxiMap.GetAllTaxiNodes(mapID) or {}) do
        local place = fromMaster(node, money)
        if place.id then places[#places + 1], byID[place.id] = place, place end
    end
    addMap(places, byID, mapID)
    local known = learned()
    for _, place in ipairs(places) do
        if place.status == "here" then here = place end
        if place.status then
            known[place.id] = true
        else
            if place.distant then known[place.id] = nil end
            place.status = known[place.id] and "cut" or "locked"
        end
    end
    local list = {}
    for _, place in ipairs(places) do
        if place.status == "open" then
            if place.short then place.why = "Not enough money: it costs " .. Kit.Coins(place.price) .. "." end
        elseif place ~= here then
            explain(place, byID, here)
        end
        if place ~= here then list[#list + 1] = place end
    end
    table.sort(list, function(a, b)
        if a.status ~= b.status then return ORDER[a.status] < ORDER[b.status] end
        return a.name < b.name
    end)
    return list, here, byID
end

-- why nothing at all can be flown to from here: the neighbours that would connect this point
function Paths.Alone(here, byID)
    local near = {}
    for id, yards in pairs(here and UI.FlightLegs and UI.FlightLegs[here.id] or {}) do
        local place = byID[id]
        if place and place.status ~= "open" then near[#near + 1] = { name = place.name, yards = yards } end
    end
    if #near == 0 then return "No flight route leads from here to another point on this continent." end
    table.sort(near, function(a, b) return a.yards < b.yards end)
    local names = {}
    for i = 1, math.min(3, #near) do names[i] = near[i].name end
    local last = table.remove(names)
    local listed = #names > 0 and table.concat(names, ", ") .. " or " .. last or last
    return "No unlocked flight path connects to this one. Talk to the flight master at " .. listed .. "."
end
