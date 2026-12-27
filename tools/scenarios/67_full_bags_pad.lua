local Wow = require("wow")

-- Scenario 67: the "bags are full" prompt under a controller: it takes X, B and left / right at once, X destroys on
-- the second press, and A is left to the loot window. X is "Loot All" there too, so quick repeats never destroy.

local ITEMS = {
    [9401] = { itemID = 9401, name = "Cheap", quality = 1, classID = 0, sellPrice = 1 },
    [9402] = { itemID = 9402, name = "Dear", quality = 1, classID = 0, sellPrice = 50 },
}
local c = Wow.new({
    items = ITEMS,
    accountDB = { setupRev = 2 },
    bagCap = { [0] = 2, [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0 },
})
local env = c.env
local destroyed, holding = {}, nil
-- (the addon keeps its own reference to this one: it has to be in place before loading)
env.C_Container.PickupContainerItem = function(bag, slot) holding = env.C_Container.GetContainerItemID(bag, slot) end
c.env.Enum.InputDeviceInterfaceType = { Mkb = 0, Gamepad = 1 }
c.env.C_InputInterfaceStyle = { GetCurrentStyle = function() return 1 end }
assert(loadfile("../MonraLibraries/Libs/MonraGamepad.lua", "t", c.env))()
c.load(".")
c.setItem(0, 1, 9401)
c.setItem(0, 2, 9402)

env.CursorHasItem = function() return holding ~= nil end
env.ClearCursor = function() holding = nil end
env.GetCursorInfo = function() if holding then return "item", holding end end
env.DeleteCursorItem = function() destroyed[#destroyed + 1], holding = holding, nil end

local function Full() c.fire("UI_ERROR_MESSAGE", 1, env.ERR_INV_FULL) end
env.ERR_INV_FULL = "Inventory is full."
Full()
local f = env.MonraBagFullPrompt
assert(f and f:IsShown() and f.gamepadNav, "the prompt shows and listens to the pad")
local function Press(button) return f.gamepadNav.HandleButton(button) end
-- a press after a pause, as a player answering the question does
local function Later(button)
    c.advance(1.1)
    return Press(button)
end

for _ = 1, 8 do
    assert(Press("PAD3"), "X is swallowed while the prompt settles")
    c.advance(0.2)
end
assert(#destroyed == 0 and f.yes:GetText() ~= "fb_pad_sure", "a run of X presses does nothing")

assert(not Press("PAD1") and not Press("PADDUP"), "A and up stay with the loot window")
assert(Later("PAD3") and #destroyed == 0, "the first X only asks")
assert(Press("PADDRIGHT") and f.name:GetText() == "Dear", "right shows the next item")
assert(Later("PAD3") and #destroyed == 0, "another item asks anew")
assert(Press("PADDLEFT") and Later("PAD3") and #destroyed == 0, "back again: still asks")
c.advance(5)
assert(Press("PAD3") and #destroyed == 0, "the question lapses: asks again")
assert(Later("PAD3") and destroyed[1] == 9401 and not f:IsShown(), "the second X destroys what is shown")

Full()
assert(f:IsShown(), "shown again")
assert(Later("PAD3") and #destroyed == 1, "asks")
c.fire("PLAYER_REGEN_ENABLED")
assert(Press("PAD3") and #destroyed == 1, "presses left over from a fight do not answer")
assert(Press("PAD2") and not f:IsShown() and #destroyed == 1, "B keeps everything")
