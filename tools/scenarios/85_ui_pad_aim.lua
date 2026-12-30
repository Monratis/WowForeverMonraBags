-- Aiming with the pad: how far the soft target looks, by class and form, and giving it back.
local function check(cond, msg)
    if not cond then error("ASSERT FAILED: " .. msg, 2) end
end

local cvars = { SoftTargetEnemyRange = "45", enableMouseoverCast = "0" }
local base = { SoftTargetEnemyRange = "45", enableMouseoverCast = "0" }
local style, class, form, refuse = 1, "ROGUE", 0, false
local saved = {}
for _, k in ipairs({ "C_CVar", "GetModifiedClick", "SetModifiedClick", "InCombatLockdown", "C_InputInterfaceStyle", "Enum", "UnitClass", "GetShapeshiftFormID", "MonraUI" }) do
    saved[k] = _G[k]
end
_G.C_CVar = {
    GetCVar = function(n) return cvars[n] end,
    SetTempCVar = function(n, v) if not refuse then cvars[n] = tostring(v) end end,
    RemoveTempCVar = function(n) cvars[n] = base[n] end,
}
_G.InCombatLockdown = function() return false end
_G.C_InputInterfaceStyle = { GetCurrentStyle = function() return style end }
_G.Enum = { InputDeviceInterfaceType = { Mkb = 0, Gamepad = 1 } }
_G.UnitClass = function() return class, class end
_G.GetShapeshiftFormID = function() return form end
local db = {}
_G.MonraUI = { UI = { DB = function() return db end, Module = function() end, Secret = function() return false end } }

assert(loadfile("modules/MonraUIController/Aim.lua"))()
local A = _G.MonraUI.UI.Aim

A.Apply()
check(cvars.SoftTargetEnemyRange == "10", "a rogue looks 10 yards")
A.Set("aimMelee", false)
check(cvars.SoftTargetEnemyRange == "45", "switched off, the own distance is back")
A.Set("aimMelee", true)
class, form = "DRUID", 0
A.Apply()
check(cvars.SoftTargetEnemyRange == "45", "a druid out of form keeps the game's distance")
form = 1
A.Apply()
check(cvars.SoftTargetEnemyRange == "25", "a cat looks 25 yards")
class, refuse = "PALADIN", true
A.Apply()
check(cvars.SoftTargetEnemyRange == "25", "a refused change stays for the next try")
style, refuse = 0, false
A.Apply()
check(cvars.SoftTargetEnemyRange == "45", "keyboard and mouse gets its own distance back")

local key = "ALT"
_G.GetModifiedClick = function() return key end
_G.SetModifiedClick = function(_, v) key = v end
_G.InCombatLockdown = function() return false end
style = 1
A.Apply()
check(cvars.enableMouseoverCast == "1" and key == "NONE", "with the pad spells go under the crosshair, no key needed")
style = 0
A.Apply()
check(cvars.enableMouseoverCast == "0" and key == "ALT", "keyboard and mouse gets its setting and key back")

-- a reload: the temporary values and the NONE key are still there, the addon's memory is not
style = 1
A.Apply()
assert(loadfile("modules/MonraUIController/Aim.lua"))()
A = _G.MonraUI.UI.Aim
A.Apply()
style = 0
A.Apply()
check(cvars.enableMouseoverCast == "0" and key == "ALT", "after a reload both still come back")

-- in a fight the range is not touched at all, after it the change is made
style, class = 1, "ROGUE"
_G.InCombatLockdown = function() return true end
A.Apply()
check(cvars.SoftTargetEnemyRange == "45", "no change of the range in a fight")
_G.InCombatLockdown = function() return false end
A.Apply()
check(cvars.SoftTargetEnemyRange == "10", "made after the fight")

for k, v in pairs(saved) do _G[k] = v end
