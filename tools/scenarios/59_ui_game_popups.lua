-- Closing the game's popups: only alone and without a pad, since either other way taints what the game reads later.
local sim = require("modules")

local hidden, shown, gamepad = {}, 1, false
local env = sim.environment({
    MonraUI = { UI = sim.blank() },
    MonraGamepad = { IsGamepadStyle = function() return gamepad end },
    CreateFrame = function() return sim.blank() end,
    StaticPopup_Hide = function(which) hidden[#hidden + 1] = which end,
    StaticPopup_ForEachShownDialog = function(fn) for _ = 1, shown do fn() end end,
})
sim.load("modules/MonraUI/Kit.lua", env)
local Kit = env.MonraUI.UI.Kit

Kit.HidePopup("LOOT_BIND")
assert(#hidden == 1 and hidden[1] == "LOOT_BIND", "alone: closed")
shown = 2
Kit.HidePopup("LOOT_BIND")
assert(#hidden == 1, "another popup up: left to the player")
shown, gamepad = 1, true
Kit.HidePopup("LOOT_BIND")
assert(#hidden == 1, "with a pad: left to the player")
print("PASS game popups")
