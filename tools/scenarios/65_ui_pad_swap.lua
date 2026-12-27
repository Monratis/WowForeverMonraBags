-- With a pad, a secure child of the game's window hides it as it is shown and ours opens; without one nothing is added.
local sim = require("modules")

local gamepad, fight, made, events = false, false, {}, nil
local theirs = { hooks = {} }
function theirs:HookScript(name, fn) self.hooks[name] = fn end
local function frame(_, _, parent, template)
    local f = { attr = {}, parent = parent, template = template }
    function f:SetAttribute(k, v) assert(not fight, "protected: not in a fight") self.attr[k] = v end
    function f:RegisterEvent() end
    function f:SetScript(_, fn) events = fn end
    made[#made + 1] = f
    return f
end
local env = sim.environment({
    MonraUI = { UI = sim.blank() },
    MonraGamepad = { IsGamepadStyle = function() return gamepad end },
    CreateFrame = frame,
    InCombatLockdown = function() return fight end,
    CharacterFrame = theirs,
})
sim.load("modules/MonraUI/Kit.lua", env)
local Kit = env.MonraUI.UI.Kit

local opened = 0
Kit.PadSwap("CharacterFrame", function() opened = opened + 1 end)
assert(#made == 1, "without a pad only the watcher: nothing is added to the game's window")
gamepad = true
events()
local handler = made[2]
assert(handler and handler.parent == theirs and handler.template == "SecureHandlerShowHideTemplate", "secure child")
assert(handler.attr.take == true and handler.attr._onshow:find("Hide", 1, true), "takes over")
handler.Open()
assert(opened == 1, "ours opens")

assert(Kit.PadLetThrough(theirs) and handler.attr.take == false, "the game's window asked for: it stays")
theirs.hooks.OnHide()
assert(handler.attr.take == true, "closed: ours again")

gamepad = false
events()
assert(handler.attr.take == false, "pad put down: the usual way")
fight, gamepad = true, true
events()
assert(Kit.PadLetThrough(theirs) == false, "nothing is changed in a fight")
print("PASS pad swap")
