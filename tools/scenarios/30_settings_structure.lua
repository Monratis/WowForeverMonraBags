local Wow = require("wow")

-- The native settings: one short top page with the few things players change in their first week, plus the
-- Categories and Custom colors subpages; every control backed by a real default, no dead keys.

-- Saved settings that are not controls: window state, the sort menu's switches and values only code changes.
local STATE_KEYS = {
    useClientSorter = true, -- switched from the sort button's menu
    bagHeight = true, bankHeight = true, bankColumns = true, guildColumns = true, guildHeight = true,
    guildGroupByCategory = true, sidebarCollapsed = true, bankSidebarCollapsed = true,
    bagColumns = true,          -- saved when the player resizes the bag window
    sortToBottom = true, useClientSorter = true, bankSnapshotEnabled = true, autoSize = true, bgCustom = true,
    oneBagPlain = true,         -- half of the default view choice ("Plain bag")
    bankGroupByCategory = true, -- the snapshot window's remembered view
}

-- Settings that were removed or merged; none may linger in the defaults or be read anywhere.
local GONE_KEYS = {
    "qualityBorder", "qualityBorderMin", "questBorder", "setBorder", "materialBorder", "unusableTint", "colorEmptySlots",
    "flashFind", "desaturateJunk", "showJunkCoin", "autoSellReport", "autoRepairReport", "autoOpenMerchant", "autoOpenMail",
    "autoOpenAH", "autoOpenGuildBank", "autoOpenSocketing", "autoOpenCrafting", "autoOpenCharacter", "autoCloseCombat",
    "autoCloseVehicle", "autoCloseMap", "textureStrength", "windowVignette", "ornateTitles", "slotSpacing",
    "hidePinnedInCategories", "pinsPerCharacter", "tooltipExtraCounts", "junkLook", "vendorReport",
    "holdLayout", "showUncollected", "showNewItemGlow", "separateFifthSlot", "showJunkIcon", "autoSortFirstOpen",
    "routeToSpecialBags", "showPinnedItems", "showRecentItems", "hideEmptyCategories", "mergeDuplicates",
    "autoRepairGuild", "bankAutoBags", "bankTooltipCount", "qtpQuestBadges", "qtpQuestCategory", "qtpBankGlow",
    "qtpCleanup", "wwtBagValue", "wwtSuggestJunk", "wwtJunkThreshold",
}

-- Revision 10: choices fixed to one value; the accent always follows the theme.
local REV10_KEYS = { "accent", "accentCustom", "windowTexture", "showEmblems", "slotSize", "bgOpacity", "itemBorders",
    "showItemLevel", "showBindType", "splitSetGear", "fullBagPrompt", "autoCloseBags" }
for _, key in ipairs(REV10_KEYS) do GONE_KEYS[#GONE_KEYS + 1] = key end

local c = Wow.new({ items = {} })
c.env.QuestTrackerProAPI = {}
c.env.WhoWonThatAPI = {}
c.load(".")
local ns = c.ns
local L = ns.L

-- 1. Pages and controls.
local names = { L("cats_page_title"), L("colors_page_title"), L("gear_page_title") }
for i, name in ipairs(names) do
    local sub = c.settingsSubCats[i]
    assert(sub and sub._name == name and sub._parent == c.settingsCats[1], "subpage " .. i .. " is " .. name)
end
assert(#c.settingsSubCats == #names, "no stray subpages")

local perPage, hasControl = {}, {}
for var, s in pairs(c.settingsList) do
    local key = var:match("^MONRABAG_(.+)$")
    assert(key, var .. " is namespaced")
    if not var:find("^MONRABAG_cat_") then
        assert(ns.DEFAULTS[key] ~= nil, "control " .. key .. " has a default")
        assert(s.def ~= nil and s._ui and s._tip, key .. " is a complete control")
        assert(not s.name:find("^[%l%d_]+$") and not s._tip:find("^[%l%d_]+$"), key .. " has translated texts")
        local page = s.page == c.settingsCats[1] and "Top" or s.page._name
        perPage[page] = (perPage[page] or 0) + 1
        hasControl[key] = true
    end
end
local function Buttons(page)
    local n = 0
    for _, init in ipairs(page._inits or {}) do
        if init.kind == "button" then n = n + 1 end
    end
    return n
end
assert(perPage.Top == 12 and Buttons(c.settingsCats[1]) == 2, "the top page holds twelve settings, window positions and the setup guide")
assert(perPage[names[1]] == nil and Buttons(c.settingsSubCats[1]) == 0, "Categories: only the per-category switches")
assert(perPage[names[2]] == nil and Buttons(c.settingsSubCats[2]) == 6 + 1, "Custom colors: one button per part and the reset")
assert(perPage[names[3]] == 6 and Buttons(c.settingsSubCats[3]) == 0, "Selling gear: two switches, two margins, the scan age and bound gear")
for _, key in ipairs({ "sellGreenGear", "sellBlueGear" }) do
    assert(ns.DEFAULTS[key] == false, key .. " is off by default")
end

assert(ns.DEFAULTS.sellBoundGear == false, "soulbound gear is kept by default")
assert(ns.DEFAULTS.greenSellMargin == 30 and ns.DEFAULTS.blueSellMargin == 30, "gear is kept from 30 s of auction gain")

-- The top page lists, in order, what players look for first; the Blizzard bag bar switch is on it.
local TOP_ORDER = { "defaultBagView", "theme", "bagScale", "showFactionCrest",
    "showGuildCrest", "hideBagSlots", "padWindow", "autoOpen", "sortToBottom", "autoSellJunk", "autoRepair",
    "language" }
local topInits = c.settingsCats[1]._inits
local controlsSeen = 0
for _, init in ipairs(topInits) do
    assert(init.kind ~= "header", "no section headers on the top page")
end
for _, key in ipairs(TOP_ORDER) do
    assert(c.settingsList["MONRABAG_" .. key] and c.settingsList["MONRABAG_" .. key].page == c.settingsCats[1], key .. " is on the top page")
    controlsSeen = controlsSeen + 1
end
assert(controlsSeen == perPage.Top, "the order list covers the whole top page")
local hide = c.settingsList.MONRABAG_hideBagSlots
assert(hide.def == true and ns.DEFAULTS.hideBagSlots == true, "the Blizzard bag bar is hidden by default")
assert(hide.name:lower():find("blizzard") and hide.name:lower():find("bag"), "its label says what it hides")

-- Companion options are gone: nothing page-specific is left.
local plain = Wow.new({ items = {} })
plain.load(".")
assert(#plain.settingsSubCats == #names, "no page appears or disappears with the companion addons")

-- The count stays small: the top page and the Custom colors page (the category switches are one list).
local total = Buttons(c.settingsCats[1]) + perPage.Top + Buttons(c.settingsSubCats[2])
assert(total >= 16 and total <= 20, "about eighteen controls (got " .. total .. ")")

-- Every default is a control or a deliberate piece of state; nothing removed is left behind.
for key in pairs(ns.DEFAULTS) do
    assert(hasControl[key] or STATE_KEYS[key], "default " .. key .. " has neither a control nor a reason to exist")
end
for key in pairs(STATE_KEYS) do
    assert(not hasControl[key], key .. " is state, not a control")
end
for _, key in ipairs(GONE_KEYS) do
    assert(ns.DEFAULTS[key] == nil, key .. " is gone from the defaults")
end

-- 2. No source file reads a removed setting (the migration in Main.lua is the one place that names them).
local toc = io.open("MonraBagSystem.toc"):read("a")
for file in toc:gmatch("(src/[%w_/]+%.lua)") do
    if file ~= "src/Main.lua" and not file:find("src/locales/", 1, true) then
        local text = io.open(file):read("a")
        for _, key in ipairs(GONE_KEYS) do
            -- "accent" is also a theme role name, so only reads of the saved setting count for it.
            local quoted = key ~= "accent" and text:find('"' .. key .. '"', 1, true)
            assert(not quoted and not text:find("db%." .. key .. "%f[%W]"), file .. " still mentions " .. key)
        end
    end
end

-- The setup guide only asks about settings that still exist.
local guide = io.open("src/Setup.lua"):read("a")
local asked = 0
for key in guide:gmatch('{ "(%w+)", "[%w_]+", "[%w_]+_tip"') do
    asked = asked + 1
    assert(ns.DEFAULTS[key] ~= nil, "the setup guide asks about " .. key .. ", which is gone")
end
assert(asked == 3, "the setup guide asks about auto-sell, auto-repair and auto-open only")

-- 3. Merged settings drive the real behavior.
assert(ns.Data.AutoOpenEnabled("merchant") and not ns.Data.AutoOpenEnabled("crafting"), "common opens the everyday panels")
ns.db.autoOpen = "all"
assert(ns.Data.AutoOpenEnabled("crafting") and ns.Data.AutoOpenEnabled("character"), "all adds crafting and the character panel")
ns.db.autoOpen = "off"
assert(not ns.Data.AutoOpenEnabled("merchant") and not ns.Data.AutoOpenEnabled("mail"), "off opens nothing")
local dd = c.settingsList.MONRABAG_theme
assert(#dd._opts() == 2 and dd.def == "rustic" and dd.get() == "rustic", "theme: two choices, default Rustic")
dd.set("dark")
assert(ns.db.theme == "dark", "the dropdown writes the setting")
assert(ns.Theme.Accent and select("#", ns.Theme.Accent()) == 3, "the accent is the theme accent")

-- 4. Saved settings from the previous revision map onto the merged settings and the old keys are dropped.
local function Migrate(charDB, accountDB, rev)
    charDB.settingsRev = rev or 7
    local old = Wow.new({ items = {}, charDB = charDB, accountDB = accountDB or { setupRev = 3 } })
    old.load(".")
    return old.ns.db, old.ns.accountDB
end

local db = Migrate({ qualityBorder = true, questBorder = false, setBorder = true, materialBorder = true,
    desaturateJunk = false, showJunkCoin = true, autoOpenMerchant = false, autoOpenMail = true, autoOpenCrafting = true,
    autoCloseMap = true, autoSellReport = true, autoRepairReport = false, slotSpacing = 8, textureStrength = 30,
    windowVignette = false, ornateTitles = false, pinsPerCharacter = false, flashFind = false, tooltipExtraCounts = false,
    qualityBorderMin = "3", windowTexture = "marble" })
assert(db.settingsRev == 11, "profile reaches the latest revision")
assert(db.autoOpen == "all", "crafting on means the wide auto-open level")
for _, key in ipairs(GONE_KEYS) do assert(db[key] == nil, key .. " is dropped from the profile") end

db = Migrate({ qualityBorder = false, questBorder = true, setBorder = true, materialBorder = true, desaturateJunk = true,
    showJunkCoin = true, autoOpenMerchant = false, autoOpenMail = false, autoOpenAH = false, autoOpenGuildBank = false,
    autoOpenSocketing = false, textureStrength = 0, windowTexture = "rock" })
assert(db.autoOpen == "off", "auto-open off")

db = Migrate({})
assert(db.autoOpen == "common", "an untouched profile lands on the defaults")

local _, acct = Migrate({ desaturateJunk = false },
    { setupRev = 3, charTemplate = { slotSpacing = 5, autoCloseVehicle = true, slotSize = 40 } })
assert(acct.charTemplate.slotSpacing == nil and acct.charTemplate.autoCloseVehicle == nil, "the character template is cleaned too")
assert(acct.charTemplate.slotSize == nil, "the template drops the fixed choices as well")
-- 5. Revision 9: the hard-wired settings are dropped, Recent Items becomes a category switch, the Blizzard bag bar
-- stays as it was for existing profiles and is hidden for new ones.
local REV9_KEYS = { "holdLayout", "showUncollected", "showNewItemGlow", "separateFifthSlot", "showJunkIcon",
    "autoSortFirstOpen", "routeToSpecialBags", "showPinnedItems", "showRecentItems", "hideEmptyCategories", "mergeDuplicates",
    "junkLook", "autoRepairGuild", "vendorReport", "bankAutoBags", "bankTooltipCount", "qtpQuestBadges", "qtpQuestCategory",
    "qtpBankGlow", "qtpCleanup", "wwtBagValue", "wwtSuggestJunk", "wwtJunkThreshold" }
local loud = { hideBagSlots = false, autoSellJunk = false, slotSize = 44, itemBorders = "quality", theme = "dark",
    showRecentItems = false }
for _, key in ipairs(REV9_KEYS) do if loud[key] == nil then loud[key] = false end end
loud.wwtJunkThreshold = 10
loud.junkLook = "coin"
db, acct = Migrate(loud, { setupRev = 3, basicCategoriesMigrated = true, disabledCategories = {},
    charTemplate = { qtpCleanup = false, showPinnedItems = false, slotSize = 40 } }, 8)
assert(db.settingsRev == 11, "revision 8 profile reaches 11")
for _, key in ipairs(REV9_KEYS) do assert(db[key] == nil, key .. " is dropped from a revision 8 profile") end
assert(acct.charTemplate.qtpCleanup == nil and acct.charTemplate.showPinnedItems == nil and acct.charTemplate.slotSize == nil,
    "the character template is cleaned too")
assert(db.hideBagSlots == false, "an existing profile keeps showing the Blizzard bag bar")
assert(db.autoSellJunk == true and db.theme == "dark", "auto-sell is reset by revision 11, other settings keep their values")
assert(db.slotSize == nil and db.itemBorders == nil, "the fixed choices are gone")
assert(acct.disabledCategories["Recent Items"] == true, "Recent Items was off, so the category stays off")

local _, acct2 = Migrate({ showRecentItems = true }, { setupRev = 3, basicCategoriesMigrated = true, disabledCategories = {} }, 8)
assert(acct2.disabledCategories["Recent Items"] == nil, "Recent Items was on, so the category stays on")

local fresh = Wow.new({ items = {} })
fresh.load(".")
assert(fresh.ns.db.hideBagSlots == true and fresh.ns.db.settingsRev == 11, "a new profile hides the Blizzard bag bar")
local freshCats = fresh.ns.CategoryManager:GetToggleableCategories()
local recentOff = false
for _, entry in ipairs(freshCats) do
    if entry.key == "Recent Items" then recentOff = entry.defaultOn == false end
end
assert(recentOff, "Recent Items is a category switch that starts off")
assert(fresh.ns.accountDB.disabledCategories["Recent Items"] == true, "a new profile starts with Recent Items off")

-- 6. Revision 10: fixed choices are dropped from profiles and the template; what is still a setting stays.
local rev10 = { accent = "custom", accentCustom = "ff0000", windowTexture = "marble", showEmblems = false, slotSize = 44,
    bgOpacity = 90, itemBorders = "off", showItemLevel = false, showBindType = true, splitSetGear = true,
    fullBagPrompt = false, autoCloseBags = true, theme = "dark", autoSellJunk = false, bagScale = 1.2, bagColumns = 9,
    bgCustom = "202020", colors = { bar = "303030" } }
db, acct = Migrate(rev10, { setupRev = 3, charTemplate = { accent = "gold", slotSize = 40, bagScale = 1.2 } }, 9)
assert(db.settingsRev == 11, "revision 9 profile reaches 11")
for _, key in ipairs(REV10_KEYS) do assert(db[key] == nil, key .. " is dropped from a revision 9 profile") end
assert(db.autoSellJunk == true and db.sellGreenGear == false and db.greenSellMargin == 30 and db.sellBoundGear == false,
    "revision 11 puts the auto-sell choices back to their defaults")
assert(db.theme == "dark" and db.bagScale == 1.2 and db.bagColumns == 9,
    "the settings that remain keep their values, including the saved window columns")
assert(db.bgCustom == "202020" and db.colors.bar == "303030", "picked colors stay")
assert(acct.charTemplate.accent == nil and acct.charTemplate.slotSize == nil and acct.charTemplate.bagScale == 1.2,
    "the template drops the fixed choices only")
-- A new character built from an old template does not get the dropped choices back.
db = Migrate({}, { setupRev = 3, charTemplate = { accent = "gold", itemBorders = "off", settingsRev = 9 } }, nil)
assert(db.accent == nil and db.itemBorders == nil, "a template with dropped choices starts no new character with them")
-- Players who left the defaults see no change: the fixed values are what the defaults were.
db = Migrate({}, { setupRev = 3 }, 9)
assert(db.theme == "rustic" and db.autoOpen == "common" and db.bagColumns == 12, "defaults stay")

-- The rare chores moved from buttons to slash commands.
ns.db.bankSnapshot = { items = {} }
ns.Slash.HandleCommand("clear")
assert(ns.db.bankSnapshot == nil, "/eb clear forgets the bank snapshot")

-- The default view choice stores two settings: Plain bag is OneBag without sections.
local view = c.settingsList.MONRABAG_defaultBagView
assert(#view._opts() == 4 and view.def == "all", "four views, default All Items")
view.set("plain")
assert(ns.db.defaultBagView == "onebag" and ns.db.oneBagPlain == true and view.get() == "plain", "Plain bag")
view.set("multibag")
assert(ns.db.defaultBagView == "multibag" and ns.db.oneBagPlain == false and view.get() == "multibag", "MultiBag clears Plain")
print("30 ok")
