local Wow = require("wow")

-- A new player: the guide appears a few seconds after login, with the bag window open beside it.
local c = Wow.new({ items = {}, money = 0 })
c.load(".")
local ns = c.ns
assert(ns.Setup.IsDue(), "a new player has not seen the guide")
c.advance(5)
local guide = c.env.MonraBagSetup
assert(guide and guide:IsShown(), "the guide opens by itself for a new player")
assert(ns.BagWindow.IsShown(), "the real bag window opens beside the guide")

-- Choices are written straight to the settings; closing the guide keeps them and counts as seen.
ns.db.theme = "dark"
ns.db.defaultBagView = "onebag"
guide:Hide()
assert(not ns.Setup.IsDue(), "closing the guide counts as seen")
assert(ns.db.theme == "dark" and ns.db.defaultBagView == "onebag", "closing the guide keeps the choices")

-- Reopening shows the saved choices.
c.slash("setup")
assert(guide:IsShown(), "/eb setup reopens the guide")

-- A player who finished the old five-step guide gets the new one once; after that, never by itself.
local seenOld = Wow.new({ items = {}, accountDB = { setupDone = true } })
seenOld.load(".")
seenOld.advance(5)
assert(seenOld.env.MonraBagSetup and seenOld.env.MonraBagSetup:IsShown(), "the new guide opens once for old players")
seenOld.env.MonraBagSetup:Hide()
local seenNew = Wow.new({ items = {}, accountDB = { setupRev = seenOld.ns.accountDB.setupRev } })
seenNew.load(".")
seenNew.advance(5)
assert(not seenNew.env.MonraBagSetup, "the guide does not open again")

-- With Monra UI the last step offers the experimental modules: a switch reloads, and each chosen page opens after.
local mui = Wow.new({ items = {}, accountDB = { setupRev = seenOld.ns.accountDB.setupRev } })
mui.load(".")
local switched, opened = {}, {}
mui.env.MonraUI = { UI = {
    MODULES = { { key = "bars", label = "Action bars", flag = true } },
    ModuleOn = function(key) return switched[key] == true end,
    SwitchModule = function(key, value) switched[key] = value end,
    OpenSettings = function(title) opened[#opened + 1] = title end,
} }
mui.env.MonraHub = { OpenAt = function() end }
local ask = mui.ns.Setup.ShowExperimental()
ask.checks[1]:GetScript("OnClick")(ask.checks[1])
ask.done:GetScript("OnClick")(ask.done)
assert(mui.reloaded == 1 and mui.ns.db.setupTour[1] == "bars", "a switched module reloads and is remembered")
mui.ns.Setup.ContinueTour()
assert(opened[1] == "Action bars", "the chosen module's page opens after the reload")

-- A theme that no longer exists still gets pictures.
local oldTheme = Wow.new({ items = {}, charDB = { theme = "midnight", settingsRev = 10 }, accountDB = { setupDone = true } })
oldTheme.load(".")
oldTheme.advance(5)
assert(oldTheme.env.MonraBagSetup:IsShown(), "the guide opens with a removed theme saved")

-- The pictures are drawn from the player's own bags once there is enough in them.
assert(ns.SetupPreview.Collect().own == false, "empty bags show sample items")
local rich = Wow.new({ accountDB = { setupDone = true } })
rich.load(".")
for slot = 1, 12 do rich.setItem(0, slot, 1000 + slot, { stackCount = 2 }) end
rich.advance(5)
assert(rich.env.MonraBagSetup:IsShown(), "the guide draws with a filled bag")
local data = rich.ns.SetupPreview.Collect()
assert(data.own and #data.items == 12, "the pictures use the player's items")
rich.ns.db.theme = "dark"
rich.ns.Theme.SetTheme("dark")

-- Settings that were removed are cleaned out of old profiles; any hidden bag-bar button now hides the bar.
local old = Wow.new({
    items = {},
    charDB = { settingsRev = 6, hideReagentSlot = true, barOpacity = 0.5, junkDesaturation = 0.3, pinnedInOneBag = false,
        slotCountFormat = "free", showBagsIcon = false },
    accountDB = { setupRev = 3, charTemplate = { barOpacity = 0.5, bagScale = 1.2 } },
})
old.load(".")
local odb = old.ns.db
assert(odb.settingsRev == 11, "profile moved to the current revision")
for _, key in ipairs({ "hideReagentSlot", "barOpacity", "junkDesaturation", "pinnedInOneBag", "slotCountFormat", "showBagsIcon" }) do
    assert(odb[key] == nil, key .. " is gone from the profile")
end
assert(odb.hideBagSlots == true, "a hidden reagent button became a hidden bag bar")
assert(old.ns.accountDB.charTemplate.barOpacity == nil and old.ns.accountDB.charTemplate.bagScale == 1.2,
    "the character template loses only the removed keys")
print("28 ok")
