local Wow = require("wow")
local ITEMS = { [9301] = { itemID = 9301, name = "Ware", quality = 2, classID = 0, sellPrice = 10 } }
local c = Wow.new({ items = ITEMS, accountDB = { setupRev = 2 }, bagCap = { [0] = 16, [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0 } })
-- Scenario 44: with a controller the bank is our own window too, walked by the pad with the bags.
c.env.Enum.InputDeviceInterfaceType = { Mkb = 0, Gamepad = 1 }
c.env.C_InputInterfaceStyle = { GetCurrentStyle = function() return 1 end }
c.load(".")
local ns, env = c.ns, c.env
c.setItem(0, 1, 9301)
ns.BankWindow.OnBankOpened()
assert(env.MonraBankFrame and env.MonraBankFrame:IsShown(), "our bank opens with a pad")
ns.Pad.Check()
assert(ns.Pad.IsActive() and ns.BagWindow.IsShown(), "our bags come with it")
ns.BankWindow.OnBankClosed()
ns.Pad.Check()
assert(not ns.Pad.IsActive(), "closing the bank closes the bags")
print("OK bank with pad")
