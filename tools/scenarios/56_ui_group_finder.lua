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
    Module = function(_, fn) module = fn end,
    Kit = { Keys = function(list) keys = list end, Cover = function() return cover end },
    Skin = { When = function(_, fn) skins[#skins + 1] = fn end },
    DB = function() return saved end,
    Asked = { listeners = {}, GREEN = white, Note = function() end, Since = function() end, Words = function() return "" end },
    FinderArt = { piece = function() return widget() end, face = function() end, roleArt = function() end, MEDIA = "",
        HEADLINE = {}, BODY = {}, GOLD = white, CREAM = white, MUTED = white },
} }

local UI = env.MonraUI.UI

-- another layer's group, heard over the network; a leader the game also lists is shown once, from the game
local rows = { { leader = "Far Away", acts = { 7 }, size = 1, need = 2, class = "PRIEST", level = 19, shard = 12,
    got = 990, note = "heals" }, { leader = "Player1", acts = { 7 }, size = 3, need = 1, shard = 12, got = 990 } }
local probed = 0
UI.OpenGroup = { listeners = {}, Rows = function() return rows end, IsOn = function() return true end,
    AskAll = function() end, Theirs = function() return false end, SetOn = function() end, Shares = function() return true end, SetShare = function() end, Probe = function() probed = probed + 1 end,
    Start = function() end }

for _, file in ipairs({ "FinderZones", "Finder", "FinderFilters", "FinderMessages", "FinderLead" }) do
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
theirsHidden()
assert(not window.shown, "their window opens: ours steps aside")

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
for _, w in ipairs(made) do if w.events.CHAT_MSG_WHISPER then listener = w end end
local function written(text)
    for _, w in ipairs(made) do if w.words == text then return true end end
    return false
end
listener.scripts.OnEvent(listener, "CHAT_MSG_WHISPER", "sorry, full", leader)
assert(not written("sorry, full"), "a refusal is not listed as somebody who wants in")
listener.scripts.OnEvent(listener, "CHAT_MSG_WHISPER", "inv dps", "Newcomer")
assert(written("inv dps") and written("Newcomer"), "somebody else who writes is listed")
UI.Finder.invite("Newcomer", "Damage")
listener.scripts.OnEvent(listener, "CHAT_MSG_WHISPER", "no thanks", "Newcomer")
UI.Finder.refresh()
local suggested = 0
for _, w in ipairs(made) do if w.words == "Newcomer" then suggested = suggested + 1 end end
assert(suggested == 1, "an invited player who answers is listed, not suggested again, got " .. suggested)
-- only somebody who wants in is suggested: chat and a refusal are read, not acted on
local function count(text)
    local n = 0
    for _, w in ipairs(made) do if w.words == text then n = n + 1 end end
    return n
end
listener.scripts.OnEvent(listener, "CHAT_MSG_WHISPER", "did you watch the game?", "Chatter")
assert(not written("Invite next: damage") or count("Chatter") == 1, "chat is listed but not suggested")
listener.scripts.OnEvent(listener, "CHAT_MSG_WHISPER", "lvl 21 heal, inv pls", "Healbot")
UI.Finder.refresh()
assert(count("Healbot") == 2, "who asks for a place is listed and suggested next, got " .. count("Healbot"))
assert(written("lvl 21, 0 m"), "the level they gave stands under the name")
listener.scripts.OnEvent(listener, "CHAT_MSG_WHISPER", "nvm", "Healbot")
UI.Finder.refresh()
assert(count("Healbot") == 1 and written("said no, 0 m"), "who turns it down is no longer suggested")
-- every language of the game is read, whatever the client's own
local function alone(name, text)
    listener.scripts.OnEvent(listener, "GROUP_LEFT")
    listener.scripts.OnEvent(listener, "CHAT_MSG_WHISPER", text, name)
    UI.Finder.refresh()
end
local joins = { "Lad mich ein, Stufe 20", "une place pour un soigneur ?", "¿me invitáis? sanador", "mi inviti? curatore",
    "me convida pra vaga", "ИНВ, ХИЛ 22", "возьмите танком", "组我", "求組 坦", "초대해주세요", "힐 가능", "dawaj, leczę" }
for i, text in ipairs(joins) do
    alone("Joiner" .. i, text)
    assert(count("Joiner" .. i) == 2, "asks for a place, so is suggested: " .. text)
end
local noes = { "Nein danke", "non merci", "no gracias", "no grazie", "não obrigado", "Не надо", "不用了", "괜찮아요",
    "nie dzięki", "Désolé, complet" }
for i, text in ipairs(noes) do
    alone("Refuser" .. i, text)
    assert(written("said no, 0 m") and count("Refuser" .. i) == 1, "turns it down: " .. text)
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
