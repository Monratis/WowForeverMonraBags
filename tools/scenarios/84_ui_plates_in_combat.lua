-- Enemy plates that are off come on for a fight and go off again after it; a player who has them on is left alone.
local src = io.open("modules/MonraUINameplates/Plates.lua"):read("*a")
local body = assert(src:match('(local ENEMIES = "nameplateShowEnemies".-)\nlocal function onEvent'), "the part")

local db, cvar, combat, on = {}, "0", false, true
local Plates = { Settings = function() return { combatShow = on } end }
local env = setmetatable({ Plates = Plates, UI = { DB = function() return db end },
    GetCVar = function() return cvar end, SetCVar = function(_, v) cvar = v end,
    InCombatLockdown = function() return combat end }, { __index = _G })
assert(load(body, "plates", "t", env))()

Plates.ShowForFight(true)
assert(cvar == "1", "on for the fight")
combat = true
Plates.ShowForFight(false)
assert(cvar == "1", "never switched while the fight is on (a reload in it)")
combat = false
Plates.ShowForFight(false)
assert(cvar == "0" and db.platesWereOff == nil, "off again after it")

cvar = "1"
Plates.ShowForFight(true)
Plates.ShowForFight(false)
assert(cvar == "1", "plates the player keeps on stay on")

cvar, on = "0", false
Plates.ShowForFight(true)
assert(cvar == "0", "switched off in the settings")
print("PASS plates in combat")
