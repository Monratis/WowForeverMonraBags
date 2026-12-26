-- Groups from other layers over the OpenGroup network: what is heard is shown, what is sent is little, nothing is sent
-- with OpenGroup installed, in combat or switched off, and nothing that arrives can raise an error.
local sim = require("modules")
local widget = sim.widgets()

local now, combat, theirs, entry = 1000, false, false, false
local sent, tickers, afters, frames = {}, {}, {}, {}
local frame

local env = sim.environment({
    time = function() return now end,
    GetTime = function() return now end,
    GetPlayerInfoByGUID = function() return "Mage", "MAGE" end,
    wipe = function(t) for k in pairs(t) do t[k] = nil end return t end,
    CreateFrame = function() local f = widget() frames[#frames + 1] = f return f end,
    C_Timer = {
        NewTicker = function(every, fn) tickers[every] = fn return { Cancel = function() end } end,
        After = function(_, fn) afters[#afters + 1] = fn end,
    },
    C_ChatInfo = {
        RegisterAddonMessagePrefix = function() end,
        SendAddonMessage = function(prefix, message, channel, target)
            assert(prefix == "OpenGroup" and #message <= 255, "a message the game would refuse: " .. message)
            sent[#sent + 1] = { message = message, channel = channel, target = target }
        end,
        InChatMessagingLockdown = function() return false end,
    },
    C_AddOns = { IsAddOnLoaded = function(name) return theirs and name == "OpenGroup" end },
    C_FriendList = { GetNumFriends = function() return 0 end, IsIgnored = function(name) return name == "Bad Actor" end },
    C_LFGList = {
        HasActiveEntryInfo = function() return entry end,
        GetActiveEntryInfo = function() return { activityIDs = { 7 } } end,
        GetActivityInfoTable = function()
            return { categoryID = 2, fullName = "Wailing Caverns", shortName = "", minLevelSuggestion = 15 }
        end,
        GetAvailableCategories = function() return { 2 } end,
        GetAvailableActivities = function() return { 7 } end,
        GetFilteredSearchResults = function() return 2, { 1, 2 } end,
        GetSearchResultInfo = function(id) return { leaderName = "Found " .. id, numMembers = 2, activityIDs = { 7 } } end,
        GetSearchResultMemberCounts = function() return { TANK = 0, HEALER = 1, DAMAGER = 1 } end,
    },
    C_LFGListRoles = { GetRoles = function() return { healer = true } end },
    GetChannelList = function() return 1, "General - Barrens", false, 2, "Trade 47", false end,
    InCombatLockdown = function() return combat end,
    IsInInstance = function() return false end,
    IsInGuild = function() return false end,
    IsInGroup = function() return false end,
    IsInRaid = function() return false end,
    GetNumGroupMembers = function() return 0 end,
    UnitIsGroupLeader = function() return true end,
    UnitName = function() return "Ji", "Unit" end,
    UnitClass = function() return "Priest", "PRIEST" end,
    UnitLevel = function() return 20 end,
    UnitFactionGroup = function() return "Alliance" end,
})

local saved = {}
local said = {}
env.MonraUI = { UI = { Secret = function() return false end, DB = function() return saved end,
    Say = function(text) said[#said + 1] = text end } }
sim.load("modules/MonraUISocial/OpenGroupProto.lua", env)
sim.load("modules/MonraUISocial/OpenGroupParse.lua", env)
sim.load("modules/MonraUISocial/OpenGroupNet.lua", env)
sim.load("modules/MonraUISocial/OpenGroupFeed.lua", env)
sim.load("modules/MonraUISocial/OpenGroupShare.lua", env)
local Net, P = env.MonraUI.UI.OpenGroup, env.MonraUI.UI.OpenGroupProto

local function pass(seconds)
    for _ = 1, seconds * 4 do tickers[0.25]() end
end
local function hear(message, sender, channel)
    frame.scripts.OnEvent(frame, "CHAT_MSG_ADDON", "OpenGroup", message, channel or "WHISPER", sender)
end
local function sentTo(target, start)
    for _, m in ipairs(sent) do
        if m.target == target and m.message:sub(1, #start) == start then return m.message end
    end
end

Net.Start()
assert(#said == 1 and said[1]:find("Other layers"), "told once that it is on, and where the switch is")
said[1] = nil
-- the sharing frame was made when its file loaded, the network's when it started
local shareFrame
shareFrame, frame = frames[1], frames[#frames]
assert(Net.Shard() == 47, "the layer is read from the channel names")

-- somebody says hello: one answer, as the version whose chat relay we carry
hear("H1;12;30;0.6.3;0.6.3-beta", "Ola Nowak")
pass(5)
local answer = sentTo("Ola Nowak", "A1;")
assert(answer == "A1;47;20;0.6.3-beta;0.6.3-beta", "answered as " .. tostring(answer))

-- a listing from its leader is kept, under the name the game gave, and passed on to few
for i = 1, 6 do hear("H1;" .. (20 + i) .. ";30;0.6.3", "Peer " .. i) end
pass(60)
sent = {}
hear("L1;Ola;3;12;30;1;0;0;PRIEST;2;2;7;0;0;;heals here", "Ola Nowak")
pass(30)
local rows = Net.Rows()
assert(#rows == 1 and rows[1].leader == "Ola Nowak" and rows[1].acts[1] == 7 and rows[1].shard == 12,
    "the listing is shown under the leader's full name")
assert(#sent <= 2, "one listing is passed on to at most two: " .. #sent)

-- another layer's Group Finder, passed on; its last part takes away what is gone
hear("F1;12;1;1;1;Ann Lee/7/3/1/5,Bo Kim/7/2/0/5", "Ola Nowak")
assert(#Net.Rows() == 3, "groups of another layer are shown")
hear("F1;12;2;1;1;Ann Lee/7/3/1/5", "Ola Nowak")
assert(#Net.Rows() == 2, "what the reporter no longer lists is gone")

-- rubbish and ignored players change nothing and raise nothing
for _, junk in ipairs({ "", ";;;;", "L1;;;;", "F1;x;y;z;q;,,,", "Z9;1", "H1;-4;9999;x", ("A"):rep(300),
    "L1;A;nan;1;1;1;0;0;X;1;1;7;0;0;t;n", "U1;;", "X1;:,:" }) do
    hear(junk, "Noise Maker")
end
hear("L1;Bad;1;12;30;1;0;0;MAGE;4;2;7;0;0;;x", "Bad Actor")
hear("L1;Eve;1;12;30;1;0;0;MAGE;4;2;7;0;0;;x", "Eve Vile", "SAY")
assert(#Net.Rows() == 2, "rubbish is not shown")

-- the player's own listing in the game is told, with no text of theirs
sent, entry = {}, true
frame.scripts.OnEvent(frame, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
pass(30)
local own = sentTo("Ola Nowak", "L1;")
assert(own and own:find("^L1;Ji Unit;%d+;47;20;1;0;0;PRIEST;2;2;7;0;0;;"), "our listing: " .. tostring(own))
assert(#sent <= 12, "told to few players: " .. #sent)
sent = {}
hear("J1;MAGE;21;4", "Ola Nowak")
hear("J1;MAGE;21;4", "Ola Nowak")
assert(#said == 1 and said[1]:find("Ola Nowak asks to join"), "a request to join is told once")
hear("H1;12;30;0.6.3-beta;0.6.3-beta", "Brand New")
pass(30)
assert(sentTo("Brand New", "X1;"), "somebody new learns who else runs it")
sent, entry = {}, false
frame.scripts.OnEvent(frame, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
pass(30)
assert(sentTo("Ola Nowak", "U1;Ji Unit;"), "taken back when it is delisted")

-- the chat relay: a batch of two messages is put together and passed on to the two halves of the range
local lines = {}
for i = 1, 12 do
    lines[i] = { leader = "Trader " .. i, age = i, kind = i % 2 == 0 and "l" or "t", chan = 12,
        text = "WTS {i" .. (1000 + i) .. "=Thing " .. i .. "} cheap, whisper me " .. ("abcdefgh"):rep(i) }
end
local batch = P.feedPack("Ola Nowak", 12, 77, lines, "A")
assert(#batch > 1, "the test batch has more than one part")
now = now + 100
for _, part in ipairs(batch) do hear(part, "Ola Nowak") end
sent, combat = {}, true
for i = 1, #afters do afters[i]() end
assert(#sent == 0, "packed after the fight, not in it")
combat = false
local todo = afters[#afters]
todo()
pass(60)
local got, ranges = {}, {}
for _, m in ipairs(sent) do
    local kind, d = P.parse(m.message)
    if kind == "T1" then
        got[m.target] = (got[m.target] or "") .. d.piece
        ranges[m.target] = d.lo
    end
end
local targets = 0
for name, packed in pairs(got) do
    targets = targets + 1
    assert(ranges[name] == name, "each copy starts its range at who it is for")
    assert(#P.feedUnpack(packed) == 12, "every line travels on")
end
assert(targets == 2, "passed to two players, got " .. targets)

-- a batch for everybody goes to the root first: the name that sorts before the rest
now = now + 100
sent = {}
lines[1].text = "WTB something else"
for _, part in ipairs(P.feedPack("Ola Nowak", 12, 78, { lines[1] })) do hear(part, "Ola Nowak") end
afters[#afters]()
pass(30)
local up = sentTo("Brand New", "T1;")
assert(up and not select(2, P.parse(up)).lo, "sent to the root with an open range")

-- somebody just logged in asks for the last hour: it comes past the hop limit
sent = {}
hear("B1;150", "New Comer")
pass(30)
local backlog = sentTo("New Comer", "T1;")
assert(backlog and select(2, P.parse(backlog)).hop == P.FEED_HOPS, "the backlog is answered and goes no further")

-- our own search results go to players of other servers; our layer's posts go into the tree
sent = {}
now = now + 200
shareFrame.scripts.OnEvent(shareFrame, "LFG_LIST_SEARCH_RESULTS_RECEIVED")
tickers[90]()
pass(30)
local f1 = sentTo("Ola Nowak", "F1;47;")
assert(f1 and f1:find("Found 1/7/2/5/0"), "our results: " .. tostring(f1))
local function post(text, author, channel)
    channel = channel or "Trade"
    shareFrame.scripts.OnEvent(shareFrame, "CHAT_MSG_CHANNEL", text, author, "", "2. " .. channel .. " 47", "", "", 0, 2, channel, 0, 0, "Player-1")
end
local function beat()
    now = now + 20
    tickers[1]()
    for i = 1, #afters do afters[i]() end
    pass(30)
end
sent = {}
post("WTS |cff0070dd|Hitem:123:0:0:0:0:0:0|h[Blue Thing]|h|r cheap", "Sel Ler")
post("hello everyone", "Chat Ter")
post("WTS gold www.example.com", "Spam Mer")
beat()
local posted = ""
for _, m in ipairs(sent) do
    local kind, d = P.parse(m.message)
    if kind == "T1" and m.target == "Brand New" then posted = posted .. d.piece end
end
local told = P.feedUnpack(posted)
assert(told and #told == 1 and told[1].text == "WTS {i123=Blue Thing#3} cheap" and told[1].class == "MAGE",
    "one post worth passing on, its link kept")

-- each share has its own switch
Net.SetShare("noResults", false)
Net.SetShare("noLines", false)
sent = {}
tickers[90]()
post("WTB something", "Buy Er")
beat()
assert(not sentTo("Ola Nowak", "F1;") and not sentTo("Brand New", "T1;"), "switched off, nothing of ours is sent")
Net.SetShare("noResults", true)
Net.SetShare("noLines", true)

-- chat posts are read as OpenGroup reads them
local read = env.MonraUI.UI.OpenGroupParse.parse("LFM WC need heals")
assert(read and read.acts[1] == 7 and read.need == P.HEALER, "a group post names its place and roles")
assert(not env.MonraUI.UI.OpenGroupParse.parse("WTS boost WC"), "a sale is no group post")

-- another layer's LookingForGroup post, come through the tree, is listed
now = now + 100
for _, part in ipairs(P.feedPack("Ola Nowak", 12, 79, { { leader = "Far Poster", age = 5, kind = "l", chan = 12,
    text = "LF tank WC" } }, "A")) do hear(part, "Ola Nowak") end
local listed
for _, row in ipairs(Net.Rows()) do listed = listed or row.leader == "Far Poster" and row end
assert(listed and listed.need == P.TANK and listed.shard == 12, "the post is shown with its role")

-- older versions get group posts the older way
hear("H1;12;30;0.6.2;0.6.2", "Old Timer")
sent = {}
post("LF2M WC need tank", "Grp Seeker", "LookingForGroup")
local reached = false
-- (eight players a round, in turn)
for _ = 1, 3 do
    tickers[90]()
    pass(30)
    reached = reached or sentTo("Old Timer", "C1;47;") ~= nil
    assert(not sentTo("Brand New", "C1;"), "not to those in the relay tree")
end
assert(reached, "the older version is sent the post")

-- asking to join goes as theirs does, and an invite of theirs is told
sent = {}
Net.Join("Ola Nowak")
pass(10)
assert(sentTo("Ola Nowak", "J1;PRIEST;20;2"), "join request: " .. tostring(sentTo("Ola Nowak", "J1;")))
hear("I1;Wailing Caverns", "Ola Nowak")
assert(said[#said]:find("auto invite just invited you"), "their invite is told")

-- nothing leaves in combat
sent, combat = {}, true
hear("H1;12;30;0.6.3", "New Player")
pass(10)
assert(#sent == 1 and sentTo("New Player", "A1;"), "in combat only the short answer goes: " .. #sent)
combat = false

-- a flood from one sender is answered once
sent = {}
now = now + 100
for _ = 1, 200 do hear("P1;123456", "Flood Er") end
pass(120)
assert(#sent <= 25, "one sender cannot make us send without end: " .. #sent)

-- switched off: nothing heard, nothing sent, nothing shown
sent = {}
Net.SetOn(false)
pass(60)
assert(sentTo("Ola Nowak", "H1;47;20;0.6.2;0.6.2"), "switched off: taken out of their relay")
sent = {}
hear("H1;12;30;0.6.3", "Another One")
pass(10)
assert(#sent == 0 and #Net.Rows() == 0 and saved.opengroup.off, "off means off")
assert(#saved.opengroup.told.Alliance > 0, "who heard the goodbye is kept over a reload")
sent, entry = {}, true
Net.SetOn(true)
pass(10)
assert(sent[1] and sent[1].message:sub(1, 3) == "L1;", "switched back on, our listing goes first: "
    .. tostring(sent[1] and sent[1].message))
assert(#saved.opengroup.told.Alliance == 0 and sentTo("Ola Nowak", "H1;47;20;0.6.3"), "and they are greeted again")
entry = false
frame.scripts.OnEvent(frame, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
pass(60)

-- with OpenGroup installed we only read its lists
theirs, sent = true, {}
env.OpenGroup = { listings = { ["Zed Zero"] = { leader = "Zed Zero", acts = { 7 }, got = now, shard = 3 } }, remote = {} }
hear("H1;12;30;0.6.3", "Third One")
for _, fn in ipairs(afters) do fn() end
pass(30)
assert(#sent == 0, "with OpenGroup installed nothing is sent")
rows = Net.Rows()
assert(#rows == 1 and rows[1].leader == "Zed Zero", "its list is shown")

-- two players claiming a newer major version do not shut us up
theirs, sent = false, {}
hear("H1;12;30;1.0.0;1.0.0", "Fu Ture")
hear("H1;12;30;1.0.0;1.0.0", "Far Ahead")
pass(30)
sent = {}
hear("H1;12;30;0.6.3", "Late Comer")
pass(30)
assert(sentTo("Late Comer", "A1;"), "still answering")

-- the party's messages cannot be whispered
local lines = #said
sent = {}
for _ = 1, 40 do hear("GQ", "Ji") end
hear("G1;Ji;1;47;20;2;0;0;PRIEST;2;2;7;0;0;;", "Annoying Stranger")
pass(5)
assert(#sent == 0 and #said == lines, "a whispered party message does nothing")

-- an older version's chat digest is shown, and its end takes away what is gone
now = now + 100
for _, message in ipairs(P.chatDigest(12, 5, { { leader = "Old Poster", age = 3, act = 7, need = P.TANK,
    size = 2, text = "LF tank WC" } })) do hear(message, "Old Timer") end
local function row(name)
    for _, r in ipairs(Net.Rows()) do if r.leader == name then return r end end
end
assert(row("Old Poster") and row("Old Poster").shard == 12, "the digest's post is listed")
for _, message in ipairs(P.chatDigest(12, 6, {})) do hear(message, "Old Timer") end
assert(not row("Old Poster"), "gone from the next digest")

-- half-sent batches from one player do not stop the relay for others, and what is passed on is never dropped
now = now + 100
pass(120)
for i = 1, 80 do
    now = now + 2
    hear(("T1;Bad Peer;47;%d;1;2;0;;;abc"):format(i), "Bad Peer")
end
hear("H1;47;20;0.6.3", "Zed Last")
for i = 1, 30 do hear("H1;12;20;0.6.3", "Queue Filler " .. i) end
sent = {}
for _, part in ipairs(P.feedPack("Ann Other", 47, 991, { { leader = "Some Seller", age = 1, kind = "t", chan = 47,
    text = "WTS Thorium Bar" } })) do hear(part, "Ann Other") end
for i = 1, #afters do afters[i]() end
for i = 1, 400 do
    now = now + 1
    pass(1)
end
local relayed = false
for _, m in ipairs(sent) do relayed = relayed or m.message:sub(1, 3) == "T1;" end
assert(relayed, "the batch is passed on past a full queue and half-sent ones")
