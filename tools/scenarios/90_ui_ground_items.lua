-- Items that ask where to put them down are used with a macro from a pad button: at your feet or at the crosshair.
local function check(cond, msg) if not cond then error("ASSERT FAILED: " .. msg, 2) end end

local names = { [211527] = "Cozy Sleeping Bag", [279981] = "Basic Campfire Kit", [6948] = "Hearthstone" }
local UI = { Secret = function(v) return v == "SECRET" end }
local env = setmetatable({
    MonraUI = { UI = UI },
    C_Item = { GetItemNameByID = function(id) return names[id] end },
}, { __index = _G })
assert(loadfile("modules/MonraUI/GroundItems.lua", "t", env))()
local Ground = UI.GroundItems

check(Ground.Kind(211527) == "player", "the sleeping bag goes down at your feet")
check(Ground.Command(211527) == "/use [@player] item:211527", "its macro targets the player")
check(Ground.Kind(279981) == "cursor", "a campfire kit goes where the crosshair points")
check(Ground.Command("item:279981") == "/use [@cursor] item:279981", "its macro targets the crosshair")
check(Ground.Kind(15993) == "cursor" and Ground.Command("Thorium Grenade") == "/use [@cursor] Thorium Grenade",
    "a grenade is thrown at the crosshair")
check(Ground.Kind("Cozy Sleeping Bag") == "player", "known by name when there is no ID")
check(Ground.Kind(6948) == nil and Ground.Command(6948) == nil, "an ordinary item is left alone")
check(Ground.Command("SECRET") == nil, "a secret value is not touched")
print("PASS ground items")
