-- Enemy plates that are off come on for a fight and go off again after it; a player who has them on is left alone.
local src = io.open("modules/MonraUINameplates/Plates.lua"):read("*a")
local body = assert(src:match('(local ENEMIES = "nameplateShowEnemies".-)\nlocal function onEvent'), "the part")

local db, cvars, combat, on = {}, { nameplateShowEnemies = "0", nameplateShowAll = "0" }, false, true
local Plates = { Settings = function() return { combatShow = on } end }
local env = setmetatable({ Plates = Plates, UI = { DB = function() return db end },
    GetCVar = function(n) return cvars[n] end, SetCVar = function(n, v) cvars[n] = v end,
    Enum = { InputDeviceInterfaceType = { Gamepad = 2 } },
    C_InputInterfaceStyle = { GetCurrentStyle = function() return 2 end },
    InCombatLockdown = function() return combat end }, { __index = _G })
assert(load(body, "plates", "t", env))()
local function both(v) return cvars.nameplateShowEnemies == v and cvars.nameplateShowAll == v end

Plates.ShowForFight(true)
assert(both("1"), "on for the fight")
combat = true
Plates.ShowForFight(false)
assert(both("1"), "never switched while the fight is on (a reload in it)")
combat = false
Plates.ShowForFight(false)
assert(both("0") and db.platesWereOff == nil, "off again after it")

cvars.nameplateShowEnemies, cvars.nameplateShowAll = "1", "1"
Plates.ShowForFight(true)
Plates.ShowForFight(false)
assert(both("1"), "plates the player keeps on stay on")

cvars.nameplateShowEnemies, cvars.nameplateShowAll, on = "0", "0", false
Plates.ShowForFight(true)
assert(both("0"), "switched off in the settings")

Plates.PadDefault()
assert(both("1"), "on by default with a pad")
cvars.nameplateShowEnemies = "0"
Plates.PadDefault()
assert(cvars.nameplateShowEnemies == "0", "once only")
print("PASS plates in combat")
