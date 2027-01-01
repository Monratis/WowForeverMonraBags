-- The large group finder's tools: sorting, hiding, the saved talks, the raid planner and the languages.
local sim = require("modules")
local widget, _, made = sim.widgets()

local sent, saved, module = {}, {}, nil
local white = { 1, 1, 1 }
local env
env = sim.environment({
    time = function() return 1000 end,
    date = function() return "30.12 10:00" end,
    CreateFrame = function(_, name)
        local f = widget()
        f.GetEffectiveScale = function() return 1 end
        f.SetEnabled = function(self, on) self.enabled = on and true or false end
        f.IsEnabled = function(self) return self.enabled ~= false end
        f.Clear = function() end
        f.lines = {}
        f.AddMessage = function(self, text) self.lines[#self.lines + 1] = text end
        if name then env[name] = f end
        return f
    end,
    MonraGamepad = false, -- (another scenario may have left the real one behind)
    UIParent = widget(), UISpecialFrames = {}, GameTooltip = widget(), SlashCmdList = {},
    InCombatLockdown = function() return false end,
    GetTime = function() return 1000 end,
    GetLocale = function() return "enUS" end,
    wipe = function(t) for k in pairs(t) do t[k] = nil end return t end,
    hooksecurefunc = function() end,
    C_Timer = { After = function(_, fn) fn() end, NewTicker = function() return { Cancel = function() end } end },
    C_Map = {},
    C_ChatInfo = { InChatMessagingLockdown = function() return false end,
        SendChatMessage = function(text, channel) sent[#sent + 1] = channel .. " " .. text end },
    C_PartyInfo = { InviteUnit = function() end },
    IsInGroup = function() return true end,
    IsInRaid = function() return true end,
    GetNumGroupMembers = function() return 2 end,
    GetRaidRosterInfo = function(i)
        if i == 1 then return "Brann", 0, 1, 60, "Warrior", "WARRIOR" end
        return "Ysa", 0, 2, 60, "Priest", "PRIEST"
    end,
    UnitGroupRolesAssigned = function(unit) return unit == "raid1" and "TANK" or "NONE" end,
    UnitIsGroupLeader = function() return false end,
    UnitIsGroupAssistant = function() return false end,
    UnitExists = function() return false end,
    UnitName = function() return "Me" end,
    UnitClass = function() return "Warrior", "WARRIOR" end,
    UnitLevel = function() return 60 end,
    UnitIsUnit = function() return false end,
    C_LFGListRoles = { GetRoles = function() return { tank = true } end },
    C_LFGList = {
        GetAvailableCategories = function() return { 1 } end,
        GetLfgCategoryInfo = function() return { name = "Raids" } end,
        GetAvailableActivities = function() return { 9 } end,
        GetActivityInfoTable = function()
            return { shortName = "Molten Core", mapID = 409, maxNumPlayers = 40, categoryID = 1,
                minLevelSuggestion = 60, maxLevelSuggestion = 60 }
        end,
        GetFilteredSearchResults = function() return 3, { 1, 2, 3 } end,
        GetSearchResultInfo = function(id)
            return { leaderName = ({ "Ann", "Bob", "Cat" })[id], numMembers = ({ 30, 10, 20 })[id],
                activityIDs = { 9 }, age = id }
        end,
        GetSearchResultPlayerInfo = function(id) return { name = "x", classFilename = "MAGE", level = 60 - id } end,
        GetSearchResultMemberCounts = function() return { TANK = 1, HEALER = 1, DAMAGER = 1 } end,
        GetSearchResultEncounterInfo = function(id) return id == 2 and { "Lucifron" } or nil end,
    },
})
env.MonraUI = { UI = {
    Secret = function() return false end,
    Try = function(fn, ...) fn(...) return true end,
    Module = function(_, fn) module = fn end,
    Kit = { Say = function() end },
    Skin = { When = function() end },
    DB = function() return saved end,
    Asked = { listeners = {}, GREEN = white, Note = function() end, Since = function() end, Words = function() return "" end },
    FinderArt = { piece = function() return widget() end, face = function() end, roleArt = function() end, MEDIA = "",
        HEADLINE = {}, BODY = {}, GOLD = white, CREAM = white, MUTED = white },
} }
local UI = env.MonraUI.UI
UI.EscapeCloses = function() end -- (Style.lua)
for _, file in ipairs({ "FinderZones", "FinderLocale", "FinderWords", "Finder", "FinderFilters", "FinderMessages",
    "FinderLead", "FinderPost", "FinderList", "FinderTools", "FinderTalk", "FinderFrame", "RaidPlanner" }) do
    sim.load("modules/MonraUISocial/" .. file .. ".lua", env)
end
UI.OpenFinder()
local window = env.MonraFinderFrame
window.scripts.OnShow(window)
local F = UI.Finder

local function names()
    local out = {}
    for _, listing in ipairs(F.listings()) do out[#out + 1] = listing.name end
    return table.concat(out, " ")
end
assert(names() == "Ann Bob Cat", "closest, then newest: " .. names())
saved.finderSort = "group"
F.regather()
assert(names() == "Bob Cat Ann", "by group size: " .. names())
saved.finderSortDown = true
F.regather()
assert(names() == "Ann Cat Bob", "and the other way: " .. names())
assert(F.listings()[3].bosses[1] == "Lucifron", "a raid's bosses are told")

F.hide("Cat")
assert(names() == "Ann Bob" and F.hiddenByMe == 1, "a hidden listing is left out and counted: " .. names())
assert(window.rows[1].listing.name == "Ann")
assert(not F.rowClick(window.rows[1], "LeftButton"), "a plain click picks the row")
assert(F.rowClick(window.rows[1], "RightButton"), "the right button opens the menu")

-- talks: only with players met in the finder
local listener
for _, w in ipairs(made) do
    if w.events.CHAT_MSG_WHISPER_INFORM then listener = w end
end
-- (the widgets made by CreateFrame above are not in `made`; find it there too)
assert(listener, "the talks listen")
listener.scripts.OnEvent(listener, "CHAT_MSG_WHISPER", "inv?", "Ann")
listener.scripts.OnEvent(listener, "CHAT_MSG_WHISPER_INFORM", "sure", "Ann")
listener.scripts.OnEvent(listener, "CHAT_MSG_WHISPER", "hi mum", "Stranger")
assert(#saved.finderTalk == 1 and #saved.finderTalk[1].lines == 2 and saved.finderTalk[1].lines[2].me,
    "my and their lines are kept, a stranger's are not")
F.toggleTalk()
env.MonraFinderTalk.scripts.OnShow(env.MonraFinderTalk)

-- the planner starts with the raid and tells it in plain lines
UI.OpenRaidPlanner()
local planner = env.MonraRaidPlanner
planner.scripts.OnShow(planner)
assert(planner.seats[1].text.words == "Brann" and planner.seats[6].text.words == "Ysa", "seated by the raid's groups")
planner.to[1].scripts.OnClick(planner.to[1])
assert(sent[1] == "RAID Group 1: Brann (Tank)" and sent[2] == "RAID Group 2: Ysa (Healer)",
    "told as lines: " .. tostring(sent[1]) .. " / " .. tostring(sent[2]))
planner.save.scripts.OnClick(planner.save)
assert(#saved.raidPlans == 1 and saved.raidPlans[1].seats[1].name == "Brann", "saved")

-- languages: every language has every text, with the same marks
local function marks(text)
    local out = {}
    for mark in text:gmatch("%%[ds]") do out[#out + 1] = mark end
    for mark in text:gmatch("{%a+}") do out[#out + 1] = mark end
    table.sort(out)
    return table.concat(out)
end
local count = 0
for english in pairs(UI.FinderWords.deDE) do
    count = count + 1
    for code, set in pairs(UI.FinderWords) do
        assert(set[english] and set[english] ~= "", code .. " lacks: " .. english)
        assert(marks(set[english]) == marks(english), code .. " changes the marks of: " .. english)
    end
end
assert(count > 150, "too few texts: " .. count)
-- and every text the code asks for is there
for _, file in ipairs({ "Finder", "FinderFilters", "FinderMessages", "FinderLead", "FinderPost", "FinderList", "FinderTools", "FinderTalk",
    "FinderFrame", "RaidPlanner" }) do
    local source = io.open("modules/MonraUISocial/" .. file .. ".lua"):read("a")
    for text in source:gmatch('[^%w_]T%("(.-)"%)') do
        text = text:gsub('\\"', '"')
        assert(UI.FinderWords.deDE[text], file .. " asks for a text no language has: " .. text)
    end
end
saved.finderLanguage = "plPL"
assert(UI.FinderText("Search") == "Szukaj")
saved.finderLanguage = nil
assert(UI.FinderText("Search") == "Search")
-- raid buttons: shown only when browsing a raid category, never merely because the player is in a raid
assert(F.freshButton:IsShown() and F.plannerButton:IsShown(), "raid category shows raid buttons")
local actInfo = {
    [7] = { shortName = "Deadmines", mapID = 36, maxNumPlayers = 5, categoryID = 2,
        minLevelSuggestion = 17, maxLevelSuggestion = 26 },
    [8] = { shortName = "UBRS", mapID = 229, maxNumPlayers = 10, categoryID = 2,
        minLevelSuggestion = 55, maxLevelSuggestion = 60 },
    [9] = { shortName = "Molten Core", mapID = 409, maxNumPlayers = 40, categoryID = 1,
        minLevelSuggestion = 60, maxLevelSuggestion = 60 },
    [10] = { shortName = "Warsong Gulch", mapID = 489, maxNumPlayers = 10, categoryID = 4,
        isPvpActivity = true, minLevelSuggestion = 10, maxLevelSuggestion = 60 },
}
local catActs = { [1] = { 9 }, [2] = { 7 }, [3] = { 7, 8 }, [4] = { 10 } }
env.C_LFGList.GetAvailableActivities = function(cat) return catActs[cat] or {} end
env.C_LFGList.GetActivityInfoTable = function(id) return actInfo[id] end
-- still IsInRaid() == true: non-raid categories must hide the raid buttons
F.setCategory(2)
F.refresh()
assert(not F.freshButton:IsShown() and not F.plannerButton:IsShown(), "dungeons hide raid buttons even while in a raid")
F.setCategory(3)
F.refresh()
assert(not F.freshButton:IsShown() and not F.plannerButton:IsShown(), "mixed dungeon category hides raid buttons")
F.setCategory(4)
F.refresh()
assert(not F.freshButton:IsShown() and not F.plannerButton:IsShown(), "pvp category hides raid buttons")
F.setCategory(1)
F.refresh()
assert(F.freshButton:IsShown() and F.plannerButton:IsShown(), "raid category shows raid buttons again")

-- ready check & role check buttons: visible, enabled only for group leader or assistant
local readyCalls, roleCalls = 0, 0
env.C_PartyInfo.DoReadyCheck = function() readyCalls = readyCalls + 1 end
env.InitiateRolePoll = function() roleCalls = roleCalls + 1 end
F.refresh()
assert(F.readyButton:IsShown() and F.roleCheckButton:IsShown(), "ready check and role check buttons are shown")
assert(not F.readyButton:IsEnabled() and not F.roleCheckButton:IsEnabled(), "regular member cannot start checks")
F.readyButton.scripts.OnClick(F.readyButton)
F.roleCheckButton.scripts.OnClick(F.roleCheckButton)
assert(readyCalls == 0 and roleCalls == 0, "clicking while disabled does nothing")
env.UnitIsGroupAssistant = function() return true end
F.refresh()
assert(F.readyButton:IsEnabled() and F.roleCheckButton:IsEnabled(), "assistant can start checks")
F.readyButton.scripts.OnClick(F.readyButton)
F.roleCheckButton.scripts.OnClick(F.roleCheckButton)
assert(readyCalls == 1 and roleCalls == 1, "assistant click starts checks")
env.UnitIsGroupAssistant = function() return false end
env.UnitIsGroupLeader = function() return true end
F.refresh()
assert(F.readyButton:IsEnabled() and F.roleCheckButton:IsEnabled(), "leader can start checks")
F.readyButton.scripts.OnClick(F.readyButton)
F.roleCheckButton.scripts.OnClick(F.roleCheckButton)
assert(readyCalls == 2 and roleCalls == 2, "leader click starts checks")
env.InitiateRolePoll = nil
F.refresh()
assert(not F.roleCheckButton:IsEnabled(), "role check disabled without InitiateRolePoll")
env.InitiateRolePoll = function() roleCalls = roleCalls + 1 end

-- the List button: the ticked places go up, and come down again
local up, listedWith = false, nil
env.C_LFGList.HasActiveEntryInfo = function() return up end
env.C_LFGList.CreateListing = function(data) up, listedWith = true, data.activityIDs end
env.C_LFGList.RemoveListing = function() up = false end
env.IsInGroup = function() return false end
env.IsInRaid = function() return false end
F.refresh()
assert(not F.readyButton:IsEnabled() and not F.roleCheckButton:IsEnabled(), "solo player cannot start checks")
F.listButton.scripts.OnClick(F.listButton)
assert(not up, "nothing ticked: nothing listed")
F.chosen()[9] = true
F.listButton.scripts.OnClick(F.listButton)
assert(up and listedWith[1] == 9, "the ticked place is listed")
F.listButton.scripts.OnClick(F.listButton)
assert(not up, "and taken down again")
print("PASS finder tools")
