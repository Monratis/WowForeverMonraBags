-- "No feature runs twice": the shared MonraConflicts asks which of us draws a part when another addon that does the
-- same is loaded too, and turns the loser off.
local F = MonraUI
local UI = F.UI

-- ours: the key in db.ui
local PARTS = {
    { ours = "units", feature = "ui.unitframes", label = "Unit frames" },
    { ours = "group", feature = "ui.groupframes", label = "Party and raid frames" },
    { ours = "healer", feature = "ui.healer", label = "Healer" },
    { ours = "buffs", feature = "ui.buffs", label = "Buffs" },
    { ours = "bars", feature = "ui.actionbars", label = "Action bars" },
    { ours = "autopad", feature = "ui.controller", label = "Automatic Gamepad UI" },
    { ours = "chat", feature = "ui.chat", label = "Chat" },
    { ours = "plates", feature = "ui.nameplates", label = "Nameplates" },
    { ours = "skinchar", feature = "ui.skin.character", label = "Character windows" },
    { ours = "skintrade", feature = "ui.skin.trading", label = "Trading windows" },
    { ours = "skinworld", feature = "ui.skin.world", label = "World windows" },
    { ours = "skinsocial", feature = "ui.skin.social", label = "Social windows" },
    { ours = "skinsystem", feature = "ui.skin.system", label = "Menus and tooltips" },
    { ours = "skinhud", feature = "ui.skin.hud", label = "Minimap and buffs" },
    { ours = "skinmail", feature = "ui.mail", label = "Mail" },
    -- our large window, part of the social windows but asked about on its own: no setting of its own, it steps
    -- aside only while the other finder is picked and loaded (UI.Yields)
    { ours = "skinsocial", feature = "ui.groupfinder", label = "Group finder", noSetting = true },
}

local WINDOWS_LABEL = "New look of the game's windows"
local WINDOWS = { "ui.skin.character", "ui.skin.trading", "ui.skin.world", "ui.skin.social", "ui.skin.system" }

-- One addon doing one job: picking us turns it off in the AddOns list.
local WHOLE = {
    { "ui.unitframes", "EllesmereUIUnitFrames", "EllesmereUI Unit Frames" },
    { "ui.groupframes", "EllesmereUIRaidFrames", "EllesmereUI Raid Frames" },
    { "ui.healer", "HealKit", "HealKit" },
    { "ui.buffs", "EllesmereUIAuraBuffReminders", "EllesmereUI Aura Reminders" },
    { "ui.actionbars", "EllesmereUIActionBars", "EllesmereUI Action Bars" },
    { "ui.actionbars", "ConsolePort_Bar", "ConsolePort Bar" },
    { "ui.actionbars", "DeckUI", "DeckUI: Gamepad" },
    { "ui.controller", "ControllerForever", "Controller Forever" },
    { "ui.controller", "ConsolePort", "ConsolePort" },
    { "ui.controller", "EasyController", "Easy Controller" },
    { "ui.controller", "ControllerCompanion", "Controller Companion" },
    { "ui.controller", "DeckKit", "DeckKit" },
    { "ui.skin.trading", "ControllerForever_AuctionHouse", "Controller Forever Auction House" },
    { "ui.skin.trading", "ControllerCompanion_Auction", "Controller Companion Auction House" },
    { "ui.chat", "EllesmereUIChat", "EllesmereUI Chat" },
    { "ui.nameplates", "EllesmereUINameplates", "EllesmereUI Nameplates" },
    { "ui.nameplates", "Plater", "Plater" },
    { "ui.nameplates", "Platynator", "Platynator" },
    { "ui.skin.hud", "EllesmereUIMinimap", "EllesmereUI Minimap" },
    { "ui.mail", "Posty_Forever", "Posty" },
    { "ui.skin.social", "EllesmereUIFriends", "EllesmereUI Friends" },
    { "ui.skin.social", "EllesmereUIGroupFinder", "EllesmereUI Group Finder" },
    { "ui.groupfinder", "LFGForever", "LFG Forever" },
    { WINDOWS, "EllesmereUIBlizzardSkin", "EllesmereUI Blizzard Skin", "ui.skin@EllesmereUIBlizzardSkin" },
    { WINDOWS, "ControllerForever_WindowSkins", "Controller Forever window skins",
        "ui.skin@ControllerForever_WindowSkins" },
}

-- Whole interfaces: only the part we do too is switched off, in their own settings (MonraSuites), and given back
-- when the answer changes. Without a switch for it the player is told to do it there.
local SUITES = { { "ElvUI", "ElvUI" }, { "GW2_UI", "GW2 UI" }, { "Tukui", "Tukui" } }
local SUITE_DOES = {
    { "ui.unitframes", "units" }, { "ui.groupframes", "group" }, { "ui.actionbars", "bars" }, { "ui.chat", "chat" },
    { "ui.skin.hud", "hud" }, { "ui.nameplates", "nameplates" },
}

local features, rules = {}, {}
for _, part in ipairs(PARTS) do
    features[part.feature] = {
        label = part.label,
        core = true, -- built at login: a new pick needs a reload
        on = function() local db = UI.DB() return UI.builders[part.ours] and db[part.ours] end,
        set = not part.noSetting and function(on) UI.DB()[part.ours] = on end or nil,
    }
end
for _, w in ipairs(WHOLE) do
    rules[#rules + 1] = { id = w[4], feature = w[1], addon = w[2], name = w[3], whole = true, ownSide = true,
        label = w[1] == WINDOWS and WINDOWS_LABEL or nil }
end
local function suiteRule(rule, part)
    if not (MonraSuites and MonraSuites.Rule(rule.addon, part, rule)) then rule.manual = true end
    rules[#rules + 1] = rule
end
for _, suite in ipairs(SUITES) do
    for _, does in ipairs(SUITE_DOES) do
        suiteRule({ feature = does[1], addon = suite[1], name = suite[2] }, does[2])
    end
    if suite[1] ~= "Tukui" then
        suiteRule({ id = "ui.skin@" .. suite[1], feature = WINDOWS, addon = suite[1], name = suite[2],
            label = WINDOWS_LABEL }, "windows")
    end
    suiteRule({ id = "ui.tooltip@" .. suite[1], feature = "ui.skin.system", addon = suite[1], name = suite[2],
        label = "Tooltips" }, "tooltip")
end

-- one of our parts that are loaded does what a loaded addon of theirs does
local function overlap()
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    local built = {}
    for _, part in ipairs(PARTS) do built[part.feature] = UI.builders[part.ours] ~= nil end
    for _, rule in ipairs(rules) do
        if loaded(rule.addon) then
            local does = type(rule.feature) == "table" and rule.feature or { rule.feature }
            for _, feature in ipairs(does) do
                if built[feature] then return true end
            end
        end
    end
    return false
end

-- Registered only when one of those modules is loaded: without them there is nothing to ask, and the shared
-- window keeps to the bags.
local conflicts
function UI.RegisterConflicts()
    if conflicts or not MonraConflicts or not overlap() then return end
    conflicts = MonraConflicts:New({
        folder = "MonraUI", title = "Monra UI", command = "/mui conflicts",
        -- per character; nothing to read before the saved settings are in
        store = function()
            if not F.Ready() then return nil end
            local db = UI.DB()
            db.conflicts = db.conflicts or {}
            return db.conflicts
        end,
        features = features,
        rules = rules,
        -- GW2 UI's settings are shared by all characters: what they were is kept for all of them
        accountStore = function()
            if not F.Ready() then return nil end
            MonraUIAccountDB = MonraUIAccountDB or {}
            return MonraUIAccountDB
        end,
    })
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    UI.RegisterConflicts()
end)

-- whether another addon was picked for a part, so that ours stays quiet
function UI.Yields(feature)
    UI.RegisterConflicts()
    return conflicts and conflicts:Yields(feature) or false
end

-- The player switched a part of ours on after picking the other addon: forget that pick, so the window asks again
-- (and can turn their module off).
function UI.PartSwitchedOn(ours)
    if not conflicts then return end
    for _, part in ipairs(PARTS) do
        if part.ours == ours and not part.noSetting then
            for _, rule in ipairs(rules) do
                local does = type(rule.feature) == "table" and rule.feature or { rule.feature }
                local same = false
                for _, feature in ipairs(does) do same = same or feature == part.feature end
                if same and conflicts:Choice(rule) == "them" then
                    conflicts:Choose(rule.id, nil)
                end
            end
        end
    end
end

function UI.ShowConflicts()
    UI.RegisterConflicts()
    if conflicts then conflicts:Print(UI.Say) end
    if MonraConflictCenter then MonraConflictCenter:Open() end
end
