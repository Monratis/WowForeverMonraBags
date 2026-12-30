-- A second nameplate over ours is said in chat once: the game's own pieces, or another addon's bar or name.
local said, timer = {}, {}
local function region(kind, text)
    local r = { alpha = 1, kind = kind, text = text, regions = {}, children = {} }
    function r:GetObjectType() return self.kind end
    function r:IsVisible() return true end
    function r:GetAlpha() return self.alpha end
    function r:IsIgnoringParentAlpha() return self.ignores end
    function r:SetAlpha(a) self.alpha = a end
    function r:GetText() return self.text end
    function r:GetName() return nil end
    function r:GetRegions() return table.unpack(self.regions) end
    function r:GetChildren() return table.unpack(self.children) end
    return r
end
local base, game, ourPlate = region("Frame"), region("Frame"), region("Frame")
local leaked, icon, other = region("FontString", "Azak"), region("Frame"), region("Frame")
-- the game's plate is hidden by its alpha; one of its names ignores that
game.alpha, leaked.ignores = 0, true
game.regions = { leaked }
icon.regions = { region("FontString", "3") }
ourPlate.base, base.UnitFrame = base, game
base.children = { game, ourPlate, icon }

local UI = { Plates = { built = false, Of = function() return ourPlate end }, Secret = function() return false end,
    Say = function(m) said[#said + 1] = m end }
local env = setmetatable({ MonraUI = { UI = UI }, UnitName = function() return "Azak" end,
    C_Timer = { After = function(_, fn) timer[#timer + 1] = fn end }, C_AddOns = false, IsAddOnLoaded = false },
    { __index = _G })
env._G = env
assert(loadfile("modules/MonraUINameplates/Watch.lua", "t", env))()
local function run() UI.Plates.Watch("nameplate1") table.remove(timer)() end

game.regions[2] = region("FontString", "Azak") -- goes with its parent: not in sight
run()
assert(game.regions[2].alpha == 1, "what hides with the plate is left alone")
assert(#said == 1 and leaked.alpha == 0, "the game's name in sight is said and hidden")
UI.Plates.GiveBack(game)
assert(leaked.alpha == 1, "given back with the game's plate")
leaked.alpha = 0

run()
assert(#said == 1, "an icon with a number is no nameplate")
other.regions = { region("FontString", "Azak") }
base.children[#base.children + 1] = other
run()
run()
assert(#said == 2 and said[2]:find("Two nameplates", 1, true), "another addon's name is said once")
print("plate watch: ok")

-- answers that are secret: asking "if" of one is an error in the game, so none may be tested
local secret = setmetatable({}, { __name = "secret" })
UI.Secret = function(v) return v == secret end
other.IsVisible = function() return secret end
leaked.ignores, leaked.alpha = secret, 1
run()
assert(#said == 2, "a frame whose visibility is secret is left alone")
assert(leaked.alpha == 1, "a secret answer is taken as no")
print("plate watch with secrets: ok")
