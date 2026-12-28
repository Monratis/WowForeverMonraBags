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
-- the game's windows too: with a pad, hiding one from here taints what the game keeps about its windows
local closed, fight = 0, false
env.InCombatLockdown = function() return fight end
-- HideUIPanel from an addon gets Exit Game blocked: the window is hidden by the game's restricted code instead
env.HideUIPanel = function() error("HideUIPanel taints the game menu") end
local ref
env.SecureHandlerSetFrameRef = function(_, _, frame) ref = frame end
env.SecureHandlerExecute = function(_, body)
    assert(body:find("Hide", 1, true) and ref, "the handler hides what it was given")
    closed = closed + 1
end
local theirs = { IsShown = function() return true end, IsProtected = function() return false end,
    Hide = function() closed = closed + 1 end }
assert(Kit.Dismiss(theirs) == false and closed == 0, "with a pad: the game's window stays")
fight = true
assert(Kit.Dismiss(theirs) == false and closed == 0, "with a pad in a fight too")
fight, gamepad = false, false
assert(Kit.Dismiss(theirs) == true and closed == 1, "without a pad: closed")
-- the pad's radial menu clicks the game's micro button itself, under our cover: with a pad that click is ours
local opened = function() end
local micro
env.CreateFrame = function()
    return { SetAllPoints = function() end, SetFrameLevel = function() end, SetScript = function() end }
end
env.MicroTest = { GetFrameLevel = function() return 1 end, SetScript = function(_, _, fn) micro = fn end }
Kit.Cover("MicroTest", opened)
assert(micro == nil, "without a pad the game's button keeps its own click")
gamepad = true
Kit.Cover("MicroTest", opened)
assert(micro == opened, "with a pad the game's button opens ours")
print("PASS game popups")
