-- What the flight master says about every point: open, not unlocked, not connected, too dear.
local sim = require("modules")

local db, nodes, money, kinds = {}, {}, 1000, {}
-- 1 - 2 - 3 - 4 along one line, 5 on its own
local legs = { [1] = { [2] = 100 }, [2] = { [1] = 100, [3] = 100 }, [3] = { [2] = 100, [4] = 100 }, [4] = { [3] = 100 },
    [5] = { [6] = 100 } }
local UI = { DB = function() return db end, Secret = function() return false end, FlightLegs = legs,
    Kit = { Coins = function(n) return n .. "c" end } }
local all = {}
for i, name in ipairs({ "Here", "Near", "Middle", "Far", "Island" }) do
    all[i] = { nodeID = i, name = name .. ", Land", faction = 0, position = { x = i / 10, y = 0.5 } }
end
local env = sim.environment({
    MonraUI = { UI = UI },
    GetMoney = function() return money end,
    UnitFactionGroup = function() return "Horde" end,
    Enum = { FlightPathState = { Current = 0, Reachable = 1, Unreachable = 2 } },
    TaxiNodeGetType = function(slot) return kinds[slot] end,
    TaxiNodeCost = function(slot) return slot * 100 end,
    C_TaxiMap = { GetAllTaxiNodes = function() return nodes end, GetTaxiNodesForMap = function() return all end },
})
sim.load("modules/MonraUIWorld/FlightPaths.lua", env)
local Paths = UI.FlightPaths

local function master(states)
    nodes = {}
    for id, state in pairs(states) do
        nodes[#nodes + 1] = { nodeID = id, slotIndex = id, name = all[id].name, state = state,
            position = all[id].position }
    end
end
local function read()
    local list, here, byID = Paths.Read(1)
    local by = {}
    for _, place in ipairs(list) do by[place.name] = place end
    return by, here, byID, list
end

-- a new character: only the point they stand at
master({ [1] = 0 })
local by, here, byID, list = read()
assert(here.name == "Here" and #list == 4, "every point of the continent is listed, the one you stand at apart")
assert(by.Near.status == "locked" and by.Far.status == "locked", "never seen: not unlocked")
assert(by.Far.why:find("You also need Near"), "the first point missing on the way is named")
assert(Paths.Alone(here, byID):find("flight master at Near%."), "nothing to fly to: the neighbour to unlock is named")

-- one neighbour unlocked, one past a gap
db.flightKnown = { [4] = true }
master({ [1] = 0, [2] = 1 })
by = read()
assert(by.Near.status == "open" and by.Near.price == 200, "a reachable point is open, with its price")
assert(by.Far.status == "cut" and by.Far.why:find("unlock the flight path at Middle"), "unlocked before, the gap named")
assert(by.Middle.status == "locked", "the gap itself is not unlocked")

-- no route in the game at all, and a point only passed through
db.flightKnown = { [5] = true, [3] = true }
kinds[3] = "DISTANT"
master({ [1] = 0, [3] = 2 })
by = read()
assert(by.Island.status == "cut" and by.Island.why:find("No flight route leads there"), "no flight serves it from here")
assert(by.Middle.status == "locked" and not db.flightKnown[3], "a DISTANT point is not learned and is forgotten")

-- too little money
kinds, money = {}, 50
master({ [1] = 0, [2] = 1 })
by = read()
assert(by.Near.status == "open" and by.Near.short and by.Near.why:find("Not enough money"), "open but too dear")
print("flight paths")
