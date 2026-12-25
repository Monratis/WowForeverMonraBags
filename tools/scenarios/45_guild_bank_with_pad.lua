local Wow = require("wow")

-- Scenario 45: with a controller the guild bank is our own window too, and closing it takes the bags along.

local c = Wow.new({
    items = {},
    accountDB = { setupRev = 2 },
    bagCap = { [0] = 16, [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0 },
})
c.env.Enum.InputDeviceInterfaceType = { Mkb = 0, Gamepad = 1 }
c.env.C_InputInterfaceStyle = { GetCurrentStyle = function() return 1 end }
c.load(".")
local ns, env = c.ns, c.env

ns.GuildBankWindow.OnGuildBankOpened()
ns.Integrations.OnGuildBankShow()
assert(env.MonraGuildBankFrame and env.MonraGuildBankFrame:IsShown(), "our guild bank opens with a pad")
ns.Pad.Check()
assert(ns.Pad.IsActive() and ns.BagWindow.IsShown(), "our bags come with it")
ns.GuildBankWindow.OnGuildBankClosed()
ns.Integrations.OnGuildBankClosed()
ns.Pad.Check()
assert(not ns.Pad.IsActive(), "closing the guild bank closes the bags")
