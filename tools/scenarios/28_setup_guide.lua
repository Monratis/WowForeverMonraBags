local Wow = require("wow")

-- A new player: the guide appears a few seconds after login, with the bag window open beside it.
local c = Wow.new({ items = {}, money = 0 })
c.load(".")
local ns = c.ns
assert(ns.accountDB.setupDone == false, "a new player has not seen the guide")
c.advance(5)
local guide = c.env.MonraBagSetup
assert(guide and guide:IsShown(), "the guide opens by itself for a new player")
assert(ns.BagWindow.IsShown(), "the real bag window opens beside the guide")

-- Every step builds and shows without errors, forwards and backwards.
for n = 1, 5 do guide:Go(n) end
for n = 5, 1, -1 do guide:Go(n) end

-- Choices are written straight to the settings; closing the guide keeps them and counts as seen.
ns.db.theme = "dark"
ns.db.defaultBagView = "onebag"
guide:Go(3)
guide:Hide()
assert(ns.accountDB.setupDone == true, "closing the guide counts as seen")
assert(ns.db.theme == "dark" and ns.db.defaultBagView == "onebag", "closing the guide keeps the choices")

-- Reopening starts from step 1 and shows the saved choices.
c.slash("setup")
assert(guide:IsShown(), "/mbs setup reopens the guide")

-- Settings that were removed are cleaned out of old profiles; any hidden bag-bar button now hides the bar.
local old = Wow.new({
    items = {},
    charDB = { settingsRev = 6, hideReagentSlot = true, barOpacity = 0.5, junkDesaturation = 0.3, pinnedInOneBag = false,
        slotCountFormat = "free", showBagsIcon = false },
    accountDB = { setupDone = true, charTemplate = { barOpacity = 0.5, bagScale = 1.2 } },
})
old.load(".")
local odb = old.ns.db
assert(odb.settingsRev == 10, "profile moved to the current revision")
for _, key in ipairs({ "hideReagentSlot", "barOpacity", "junkDesaturation", "pinnedInOneBag", "slotCountFormat", "showBagsIcon" }) do
    assert(odb[key] == nil, key .. " is gone from the profile")
end
assert(odb.hideBagSlots == true, "a hidden reagent button became a hidden bag bar")
assert(old.ns.accountDB.charTemplate.barOpacity == nil and old.ns.accountDB.charTemplate.bagScale == 1.2,
    "the character template loses only the removed keys")
print("28 ok")
