-- Login attaches the saved settings when ADDON_LOADED did not.
local Wow = require("wow")
local c = Wow.new({ items = {} })
c.load(".")
local ns = c.ns
ns.db = nil
ns.eventFrame:GetScript("OnEvent")(ns.eventFrame, "PLAYER_LOGIN")
assert(ns.db == c.env.MonraBagSystemCharDB and type(ns.db.pinnedItems) == "table", "login must attach the saved settings")
print("PASS late settings")
