-- Our characters are listed in a game that names no realm, and recorded at login alone.
local sim = require("modules")

local env = sim.environment({
    MonraUI = { UI = { STYLE = {}, Secret = function() return false end } },
    MonraUIMail = {},
    UnitName = function() return "Bony" end,
    UnitClass = function() return "Paladin", "PALADIN" end,
    UnitFactionGroup = function() return "Horde" end,
    GetRealmName = function() return "" end,
})
local onEvent
env.CreateFrame = function()
    return { RegisterEvent = function() end, SetScript = function(_, _, fn) onEvent = fn end }
end
sim.load("modules/MonraUIMail/Roster.lua", env)
sim.load("modules/MonraUIMail/Recipients.lua", env)
local ns = env.MonraUIMail

onEvent(nil, "PLAYER_LOGIN")
env.MonraUIMailDB.alts["Frodo-"] = { name = "Frodo", realm = "", faction = "Horde" }

local list = ns.Recipients.Collect(true)
assert(#list == 1 and list[1].kind == "alt", "the other character is listed, this one is not")
assert(list[1].target == "Frodo", "no realm, so nothing is added to the name")
