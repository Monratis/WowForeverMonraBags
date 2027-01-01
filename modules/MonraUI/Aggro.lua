-- What the parts of Monra UI share about aggro: who is a tank, the light's colour, and the controller's buzz when
-- an enemy turns on the player.
local F = MonraUI
local UI = F.UI
local Aggro = {}
UI.Aggro = Aggro

local RED = { 1, 0.02, 0.02 }
local BUZZ, REST = 0.2, 8 -- seconds: how long it shakes, and how soon it may shake again

local function known(value)
    if UI.Secret(value) then return nil end
    return value
end

-- picked on the nameplates' page; party and raid frames light in the same one
function Aggro.Colour()
    local plates = UI.DB().nameplates
    return plates and plates.aggroColour or RED
end

-- a tank is meant to have aggro: by the group's role, mark or healer pick, else by what is on them or the player's own stance
function Aggro.IsTank(unit)
    local role = UnitGroupRolesAssigned and known(UnitGroupRolesAssigned(unit))
    if role == "TANK" then return true end
    if GetPartyAssignment and known(GetPartyAssignment("MAINTANK", unit)) then return true end
    local db = UI.DB and UI.DB()
    local pick = db and db.heal and db.heal.tank
    if type(pick) == "string" and pick ~= "" and UnitName and known(UnitName(unit)) == pick
        and (not UnitIsPlayer or known(UnitIsPlayer(unit))) then
        return true
    end
    -- an explicit DPS or healer role is not overridden by a tank aura or stance
    if role == "DAMAGER" or role == "HEALER" then return false end
    if UnitHasEffectivelyTankAura and known(UnitHasEffectivelyTankAura(unit)) then return true end
    if unit ~= "player" then return false end
    local _, class = UnitClass("player")
    -- a warrior in Defensive Stance, a druid as a bear
    if class == "WARRIOR" then return GetShapeshiftForm ~= nil and known(GetShapeshiftForm()) == 2 end
    return class == "DRUID" and UnitPowerType ~= nil and known(select(2, UnitPowerType("player"))) == "RAGE"
end

---------------------------------------------------------------------------
-- The buzz: off until asked for, and only while the game is played with its Gamepad UI
---------------------------------------------------------------------------
function Aggro.BuzzOn() return UI.DB().aggroBuzz == true end
function Aggro.BuzzStrength() return UI.DB().aggroBuzzStrength or 60 end

local function onPad()
    if UI.PadOff() then return false end
    return C_InputInterfaceStyle ~= nil and Enum.InputDeviceInterfaceType ~= nil
        and C_InputInterfaceStyle.GetCurrentStyle() == Enum.InputDeviceInterfaceType.Gamepad
end

function Aggro.Buzz()
    if not (onPad() and C_GamePad and C_GamePad.SetVibration) then return end
    C_GamePad.SetVibration("High", Aggro.BuzzStrength() / 100)
    C_Timer.After(BUZZ, function() C_GamePad.StopVibration() end)
end

local had, buzzedAt = false, -REST
local function onThreat()
    local status = UnitThreatSituation and known(UnitThreatSituation("player"))
    local has = status ~= nil and status >= 2
    -- only the moment it starts: a second enemy on the player says nothing new
    if has and not had and Aggro.BuzzOn() and IsInGroup() and not Aggro.IsTank("player")
        and GetTime() - buzzedAt >= REST then
        buzzedAt = GetTime()
        Aggro.Buzz()
    end
    had = has
end

local events = CreateFrame("Frame")
pcall(events.RegisterUnitEvent, events, "UNIT_THREAT_SITUATION_UPDATE", "player")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" then had = false else onThreat() end
end)
