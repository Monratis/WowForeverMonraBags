local Wow = require("wow")

local c = Wow.new({
    items = {
        [10001] = { itemID = 10001, name = "Copper Bar", quality = 1, classID = 7, subClassID = 7, sellPrice = 10 },
    },
})

c.load(".")
local ns = c.ns

-- Verify Blizzard Settings category registered cleanly & NO minimap library exists
assert(#c.settingsCats == 1, "Expected 1 native Settings category")
assert(c.settingsCats[1]._registered == true)
assert(c.env.LibStub == nil, "No LibDBIcon/LibStub dependency allowed")

-- Test slash commands
c.slash("") -- open bags
assert(ns.BagWindow.IsShown() == true, "/mbs should toggle bags open")
c.slash("") -- close bags
assert(ns.BagWindow.IsShown() == false, "/mbs should toggle bags closed")

c.slash("options")
assert(c.lastOpenedSettingsID == c.settingsCats[1]:GetID(), "/mbs options should open WoW Settings")

c.slash("sell")
assert(#c.chatLog >= 1, "/mbs sell outside merchant should print warning")

ns.db.bagPos = { point = "CENTER", x = 10, y = 20 }
ns.db.bagColumns = 16
c.slash("reset")
assert(ns.db.bagPos == nil and ns.db.bagColumns == ns.DEFAULTS.bagColumns, "/mbs reset should restore position & columns")

c.slash("help")
assert(#c.chatLog >= 7, "/mbs help should print commands")

-- Test Logout saves charTemplate WITHOUT copying single-char snapshot / pins / positions
c.setItem(101, 1, 10001, { stackCount = 5 })
c.atBank = true
c.fire("BANKFRAME_OPENED")
c.atBank = false
c.fire("BANKFRAME_CLOSED")

ns.db.bagScale = 1.15
ns.db.pinsPerCharacter = true
ns.Data.TogglePin(nil, 10001)
ns.db.bagPos = { point = "TOPLEFT", x = 50, y = -50 }

c.fire("PLAYER_LOGOUT")
local tmpl = c.env.MonraBagSystemDB.charTemplate
assert(tmpl ~= nil and tmpl.bagScale == 1.15, "charTemplate should preserve shared preferences")
assert(tmpl.bankSnapshot == nil, "charTemplate must NEVER store per-character bankSnapshot")
assert(tmpl.pinnedItems == nil, "charTemplate must NEVER store per-character pinnedItems")
assert(tmpl.bagPos == nil, "charTemplate must NEVER store per-character bagPos")
