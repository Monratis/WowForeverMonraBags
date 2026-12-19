local Wow = require("wow")

-- Scenario 39: a bag button the game UI brings back after login, past the Show hooks, is hidden again.

local c = Wow.new({ accountDB = { setupRev = 3 } })
local button = c.env.CreateFrame("Button", "CharacterBag0Slot", c.env.UIParent)
local show = button.Show
c.load(".")
c.advance(0)
assert(not button:IsShown(), "The extra bag button is hidden at login")

c.fire("PLAYER_ENTERING_WORLD")
c.advance(0)
-- The raw method stands for a layout step the hooks never see.
show(button)
c.advance(10)
assert(not button:IsShown(), "A button brought back while the UI settles is hidden again")

print("39 ok")
