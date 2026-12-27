-- The minimap's look is run again every second, in a fight as well: it must call the game's frames as methods
-- there and finish its pass.
local sim = require("modules")
local widget = sim.widgets()

local combat, dress = false, nil
local UI = sim.blank({
    STYLE = sim.blank(), Painted = sim.blank(), Skin = sim.blank({ Ours = {} }),
    Secret = function() return false end,
    Module = function(_, start) start() end,
    Clock = function() return "24" end,
})
UI.Skin.Frame = function(_, fn) dress = fn end
UI.Painted.words = function() return widget() end
UI.Painted.slice = function() return widget() end

local mail = widget()
mail.protectedCalls = 0
function mail:IsProtected()
    assert(self == mail, "IsProtected is a method: it needs its frame")
    self.protectedCalls = self.protectedCalls + 1
    return false
end
function mail:IsForbidden() return false end
function mail:GetFrameStrata() return "LOW" end
function mail:GetFrameLevel() return 1 end
local coords = widget()
function coords:GetAlpha() return self.alpha or 1 end
function coords:SetAlpha(a) self.alpha = a end

local env
env = sim.environment({
    MonraUI = { UI = UI },
    CreateFrame = function() return widget() end,
    CreateColor = function() return {} end,
    InCombatLockdown = function() return combat end,
    GetMinimapZoneText = function() return "Elwynn" end,
    GetMinimapShape = function() return "SQUARE" end,
    date = os.date,
    C_AddOns = { IsAddOnLoaded = function() return false end },
    C_PvP = false, C_Map = false, GameTimeFrame = false, MiniMapTracking = false,
    AddonCompartmentFrame = false, Minimap = false,
    MinimapCluster = {
        IndicatorFrame = mail,
        MinimapContainer = { PlayerCoords = coords },
        GetChildren = function() end,
    },
})
sim.load("modules/MonraUIHUD/Minimap.lua", env)
assert(dress, "the minimap registers its look")

local map = widget()
function map:GetRegions() end
function map:GetChildren() end

combat = true
dress(map)
assert(mail.protectedCalls > 0, "the fight path was taken")
assert(coords.alpha == 0, "the pass went on after the mail icon")

print("PASS minimap in combat")
