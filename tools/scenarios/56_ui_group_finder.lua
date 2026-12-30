-- The large group finder: a leader whose zone the game does not tell is given no walk time (never the player's own),
-- collecting a group asks the game about the group a few times per redraw, not once per listing, and the game's own
-- window is never shown or hidden by the addon (that taints its panels).
local sim = require("modules")
local widget, _, made = sim.widgets()

local asked, frames = 0, {}
local results, areas = {}, {}
for i = 1, 100 do results[i] = i end
areas[1], areas[2] = "The Barrens", nil

local env, module
local keys, cover, gamepad, skins = nil, widget(), false, {}
env = sim.environment({
    time = function() return 1000 end,
    ShowUIPanel = function() error("ShowUIPanel taints") end,
    HideUIPanel = function() error("HideUIPanel taints") end,
    SetPassThroughButtons = nil,
    MonraGamepad = { IsGamepadStyle = function() return gamepad end },
    LFGBrowseFrame = widget(), LFGParentFrame = widget(),
    CreateFrame = function(_, name)
        local f = widget()
        f.GetEffectiveScale = function() return 1 end
        frames[#frames + 1] = f
        if name then env[name] = f end
        return f
    end,
    UIParent = widget(), UISpecialFrames = {}, GameTooltip = widget(), SlashCmdList = {},
    InCombatLockdown = function() return false end,
    GetTime = function() return 1000 end,
    GetRealZoneText = function() return "Wailing Caverns" end,
    CreateVector2D = function(x, y) return { x = x, y = y } end,
    wipe = function(t) for k in pairs(t) do t[k] = nil end return t end,
    hooksecurefunc = function() end,
    C_Timer = { After = function() end, NewTicker = function() return { Cancel = function() end } end },
    C_Map = {
        GetMapInfo = function(id) return { name = id == 1413 and "The Barrens" or ("zone " .. id) } end,
        GetWorldPosFromMapPos = function() return 1, { x = 0, y = 0 } end,
        GetBestMapForUnit = function() return 1413 end,
        GetPlayerMapPosition = function() return { x = 0.5, y = 0.5 } end,
    },
    QuestTrackerProAPI = { GetDungeonDoor = function() return 1, 700, 0 end },
    C_ChatInfo = { InChatMessagingLockdown = function() return false end, SendChatMessage = function() end },
    C_PartyInfo = { InviteUnit = function() end },
    IsInGroup = function() return false end,
    IsInRaid = function() return false end,
    GetNumGroupMembers = function() return 0 end,
    UnitIsGroupLeader = function() return true end,
    UnitIsGroupAssistant = function() return false end,
    UnitExists = function() return false end,
    UnitName = function() asked = asked + 1 return "Me" end,
    UnitClass = function() return "Warrior", "WARRIOR" end,
    UnitLevel = function() return 20 end,
    UnitIsUnit = function() return false end,
    C_LFGListRoles = { GetRoles = function() return { tank = true } end },
    C_LFGList = {
        GetAvailableCategories = function() return { 1 } end,
        GetLfgCategoryInfo = function() return { name = "Dungeons" } end,
        GetAvailableActivities = function() return { 7 } end,
        GetActivityInfoTable = function()
            return { shortName = "Wailing Caverns", mapID = 43, maxNumPlayers = 5, categoryID = 1,
                minLevelSuggestion = 17, maxLevelSuggestion = 24 }
        end,
        GetFilteredSearchResults = function() return #results, results end,
        GetSearchResultInfo = function(id)
            return { leaderName = "Player" .. id, numMembers = 1, activityIDs = { 7 }, age = id }
        end,
        -- lone healers: the group (the player, a tank) still misses one
        GetSearchResultPlayerInfo = function(id)
            return { name = "Player" .. id, classFilename = "PRIEST", areaName = areas[id], lfgRoles = { healer = true } }
        end,
        HasActiveEntryInfo = function() return true end,
        GetActiveEntryInfo = function() return { activityIDs = { 7 } } end,
    },
})

local saved = {}
local white = { 1, 1, 1 }
env.MonraUI = { UI = {
    Secret = function() return false end,
    Try = function(fn, ...) fn(...) return true end,
    Module = function(_, fn)
        local first = module
        module = first and function() first() fn() end or fn
    end,
    Kit = { Keys = function(list) keys = list end, Cover = function() return cover end },
    Skin = { When = function(_, fn) skins[#skins + 1] = fn end },
    DB = function() return saved end,
    Asked = { listeners = {}, GREEN = white, Note = function() end, Since = function() end, Words = function() return "" end },
    FinderArt = { piece = function() return widget() end, face = function() end, roleArt = function() end, MEDIA = "",
        HEADLINE = {}, BODY = {}, GOLD = white, CREAM = white, MUTED = white },
} }

local UI = env.MonraUI.UI
UI.EscapeCloses = function() end -- (Style.lua)

-- another layer's group, heard over the network; a leader the game also lists is shown once, from the game
local rows = { { leader = "Far Away", acts = { 7 }, size = 1, need = 2, class = "PRIEST", level = 19, shard = 12,
    got = 990, note = "heals" }, { leader = "Player1", acts = { 7 }, size = 3, need = 1, shard = 12, got = 990 } }
local probed = 0
UI.OpenGroup = { listeners = {}, Rows = function() return rows end, IsOn = function() return true end,
    AskAll = function() end, Theirs = function() return false end, SetOn = function() end, Shares = function() return true end, SetShare = function() end, Probe = function() probed = probed + 1 end,
    Start = function() end }

for _, file in ipairs({ "FinderZones", "FinderLocale", "FinderWords", "Finder", "FinderFilters", "FinderMessages", "FinderLead", "FinderPost", "FinderList", "FinderTools",
    "FinderTalk", "FinderFrame", "RaidPlanner" }) do
    sim.load("modules/MonraUISocial/" .. file .. ".lua", env)
end

UI.OpenFinder()
local window = env.MonraFinderFrame
window.scripts.OnShow(window)

local far = {}
for _, listing in ipairs(UI.Finder.listings()) do far[listing.name] = listing end
local remote = far["Far Away"]
assert(remote and remote.network and remote.layer == 12 and remote.solo.HEALER and not remote.solo.TANK,
    "a group of another layer is listed with its roles")
assert(not far.Player1.network, "the game's own result wins")
UI.Finder.refresh()
window.scripts.OnEvent(window, "LFG_LIST_SEARCH_RESULTS_RECEIVED")
assert(probed == 10, "only a few leaders of a search are asked, got " .. probed)
assert(far.Player1 and far.Player1.walk, "a known zone has a walk time")
assert(far.Player2 and not far.Player2.walk, "an unknown zone has no walk time, got " .. tostring(far.Player2.walk))

-- nobody to suggest is the dearest redraw: every listing is looked at
env.C_LFGList.GetSearchResultPlayerInfo = function(id)
    return { name = "Player" .. id, classFilename = "WARRIOR", areaName = areas[id], lfgRoles = { tank = true } }
end
UI.Finder.regather()
asked = 0
UI.Finder.refresh()
print(("  one redraw with 100 listings asks the group's names %d times"):format(asked))
assert(asked <= 40, "the group is read over and over in one redraw: " .. asked)

-- the key and the menu button are ours, a gamepad keeps the game's
local theirsHidden
env.LFGParentFrame.HookScript = function(_, name, fn) if name == "OnShow" then theirsHidden = fn end end
local right
cover.SetPassThroughButtons = function(_, button) right = button end
module()
skins[#skins]()
assert(keys and keys[1][1] == "TOGGLEGROUPFINDER" and keys[1][4](), "the group finder key opens ours")
assert(right == "RightButton", "a right click goes on to the game's button")
gamepad = true
assert(not keys[1][4](), "with a gamepad the key stays the game's")
cover.scripts.OnEvent(cover)
assert(not cover.shown, "and so does the button")
window.shown = true
theirsHidden({ IsShown = function() return true end })
assert(not window.shown, "their window opens: ours steps aside")
-- with a pad theirs is hidden again before its own hooks run, and ours has just opened in its place
window.shown = true
theirsHidden({ IsShown = function() return false end })
assert(window.shown, "their window swapped away: ours stays")

-- only the roles my class can take, and only the places of my level
env.UnitClass = function() return "Hunter", "HUNTER" end
local mine, wrong = UI.Finder.mine()
assert(mine.dps and not mine.tank and not mine.healer and wrong, "a hunter is damage only, whatever was ticked")
assert(not UI.Finder.can("HUNTER", "TANK") and not UI.Finder.can("HUNTER", "HEALER") and UI.Finder.can(nil, "TANK"))
local function placeShown() UI.Finder.refresh() return window.places[2]:IsShown() end
window:Show()
env.UnitLevel = function() return 20 end
assert(placeShown(), "a place of my level is listed")
env.UnitLevel = function() return 16 end
assert(not placeShown(), "a place above my level is hidden")
env.UnitLevel = function() return 25 end
UI.Finder.chosen()[7] = true
UI.Finder.regather()
assert(not placeShown() and not UI.Finder.chosen()[7], "an outgrown place is hidden and picked no more")

-- the eye moves while the group is listed
UI.Finder.refresh()
assert(window.eye.moving:IsShown() and not window.eye.still:IsShown(), "a listed group has a moving eye")
env.C_LFGList.HasActiveEntryInfo = function() return false end
UI.Finder.refresh()
assert(window.eye.still:IsShown() and not window.eye.moving:IsShown(), "else the eye rests")

-- asking to join, then collecting my own group: the leader's refusal is not somebody who wants in
env.C_LFGList.HasActiveEntryInfo = function() return true end
env.C_LFGList.GetSearchResultInfo = function(id)
    return { leaderName = "Player" .. id, numMembers = 3, activityIDs = { 7 }, age = id }
end
env.C_LFGList.GetSearchResultMemberCounts = function() return { TANK = 1, HEALER = 0, DAMAGER = 2 } end
env.UnitLevel, env.UI = function() return 20 end, nil
UI.Try = function(fn, ...) fn(...) return true end
env.ChatFrameUtil = { SendTell = function() end }
UI.Finder.regather()
UI.Finder.refresh()
local row = window.rows[1]
local leader = row.listing.name
row.go.scripts.OnClick(row.go)
assert(UI.Finder.answersMe(leader), "the request to join waits for its answer")
local listener
for _, w in ipairs(made) do if w.events.CHAT_MSG_SYSTEM then listener = w end end -- (the leader panel's, not the talks')
local function written(text)
    for _, w in ipairs(made) do if w.words == text then return true end end
    return false
end
-- the list of who wants in: one row each
local function entry(name)
    UI.Finder.refresh()
    for _, r in ipairs(UI.Finder.applicantRows) do
        if r:IsShown() and r.who and r.who.name == name then return r end
    end
end
listener.scripts.OnEvent(listener, "CHAT_MSG_WHISPER", "sorry, full", leader)
assert(not entry(leader), "a refusal is not listed as somebody who wants in")
listener.scripts.OnEvent(listener, "CHAT_MSG_WHISPER", "inv dps", "Newcomer")
assert(entry("Newcomer") and entry("Newcomer").who.said == "inv dps", "somebody else who asks is listed")
UI.Finder.invite("Newcomer", "Damage")
listener.scripts.OnEvent(listener, "CHAT_MSG_WHISPER", "no thanks", "Newcomer")
assert(not entry("Newcomer"), "who turns it down leaves the list")
listener.scripts.OnEvent(listener, "CHAT_MSG_WHISPER", "did you watch the game?", "Chatter")
assert(not entry("Chatter"), "chat is not somebody who wants in")
listener.scripts.OnEvent(listener, "CHAT_MSG_WHISPER", "lvl 21 heal, inv pls", "Healbot")
local healbot = entry("Healbot")
assert(healbot and healbot.who.role and healbot.who.level == 21, "who asks for a place is listed with role and level")
assert(written("? min"), "a player the game tells no zone of is not guessed at")
listener.scripts.OnEvent(listener, "CHAT_MSG_WHISPER", "nvm", "Healbot")
assert(not entry("Healbot"), "who turns it down is no longer listed")
-- the classes wanted stand at the top, then the higher level; a class the group has is dimmed
listener.scripts.OnEvent(listener, "CHAT_MSG_WHISPER", "lvl 25 dps inv", "Highone")
listener.scripts.OnEvent(listener, "CHAT_MSG_WHISPER", "lvl 30 dps inv", "Higher")
local function at(name) for i, r in ipairs(UI.Finder.applicantRows) do
    if r:IsShown() and r.who and r.who.name == name then return i end end end
UI.Finder.refresh()
assert(at("Higher") < at("Highone"), "the higher level stands first")
entry("Highone").who.class = nil -- (a whisper in this test carries no class)
assert(#UI.Finder.wantButtons == 9, "a button for every class")
UI.Finder.wantButtons[6].scripts.OnClick(UI.Finder.wantButtons[6])
assert(UI.DB().finderWant.SHAMAN, "a wanted class is remembered")
UI.Finder.wantButtons[6].scripts.OnClick(UI.Finder.wantButtons[6])
-- the window with the whole list: every player a row, the invite beside them
UI.Finder.openList(function() return "Wants to join", { { name = "Listed", level = 9, label = "Invite", on = true,
    click = function() end } } end)
assert(UI.Finder.listWindow and UI.Finder.listWindow.rows[1].who.name == "Listed", "the whole list opens")
UI.Finder.listWindow:Hide()
-- every language of the game is read, whatever the client's own
local function alone(name, text)
    listener.scripts.OnEvent(listener, "GROUP_LEFT")
    listener.scripts.OnEvent(listener, "CHAT_MSG_WHISPER", text, name)
end
local joins = { "Lad mich ein, Stufe 20", "une place pour un soigneur ?", "¿me invitáis? sanador", "mi inviti? curatore",
    "me convida pra vaga", "ИНВ, ХИЛ 22", "возьмите танком", "组我", "求組 坦", "초대해주세요", "힐 가능", "dawaj, leczę" }
for i, text in ipairs(joins) do
    alone("Joiner" .. i, text)
    assert(entry("Joiner" .. i), "asks for a place, so is listed: " .. text)
end
local noes = { "Nein danke", "non merci", "no gracias", "no grazie", "não obrigado", "Не надо", "不用了", "괜찮아요",
    "nie dzięki", "Désolé, complet" }
for i, text in ipairs(noes) do
    alone("Refuser" .. i, text)
    assert(not entry("Refuser" .. i), "turns it down: " .. text)
end

-- the game's small window: asking to join waits for an answer, offering a lone player a group invites and does not
local small = widget()
small.SendMessageButton = widget()
small.SendMessageButton.GetFrameLevel = function() return 1 end
small.selectionBehavior = { HasSelection = function() return true end,
    GetSelectedElementData = function() return { { data = { resultID = 1 } } } end }
local before = #frames
gamepad = false
env.LFGBrowseFrame = small
skins[1]()
local button
for i = before + 1, #frames do
    if frames[i].scripts.OnClick then button = frames[i] end
end
assert(button, "the small window has our button")
local invites, tells = {}, {}
env.C_PartyInfo.InviteUnit = function(name) invites[#invites + 1] = name end
env.ChatFrameUtil = { SendTell = function(name) tells[#tells + 1] = name end }
local function pick(name, members)
    env.C_LFGList.GetSearchResultInfo = function()
        return { leaderName = name, numMembers = members, activityIDs = { 7 }, age = 1 }
    end
end
pick("Smallgroup", 3)
button.scripts.OnClick(button, "LeftButton")
assert(UI.Finder.answersMe("Smallgroup"), "a request to join from the small window awaits its answer")
pick("Smallloner", 1)
button.scripts.OnClick(button, "LeftButton")
assert(invites[1] == "Smallloner" and not UI.Finder.answersMe("Smallloner"),
    "a lone player is invited, and their answer is listed")
button.scripts.OnClick(button, "LeftButton")
assert(#invites == 1 and tells[1] == "Smallloner", "a second click writes by hand")
pick("Smallother", 3)
button.scripts.OnClick(button, "RightButton")
assert(tells[2] == "Smallother" and not UI.Finder.answersMe("Smallother"), "right click writes by hand")
