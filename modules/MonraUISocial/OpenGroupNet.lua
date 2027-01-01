-- Groups from other layers, over the OpenGroup network (https://github.com/openmap-world/opengroup, MIT): hidden
-- addon whispers between players who run OpenGroup or this group finder. Behaviour follows its Core.lua and
-- Nearby.lua, kept careful so their network is never worse for having us in it:
--  * with OpenGroup itself installed nothing is sent; its lists are only read, so one character never answers twice
--  * listings at about half of its fan-out, and none in combat or instances; nothing at all in chat lockdown
--  * we say we are its newest version, so we carry our share of passing Trade and LookingForGroup batches on
--    (OpenGroupFeed.lua), at its own send rate
--  * nothing is ever written to a chat anybody reads, and everything received is treated as untrusted
local UI = MonraUI.UI
local P = UI.OpenGroupProto
if not P then return end

local Net = { listeners = {} }
UI.OpenGroup = Net

local PEER_KEEP, PEER_MAX = 7 * 86400, 300
local ANNOUNCE_EVERY, ANNOUNCE_PEERS = 90, 12
local RELAY_COUNT, KNOWN_SENT, PEERS_PROBED = 2, 3, 10
local SHARED, SHARED_AGE, SHARD_HELLOS = 20, 2 * 86400, 15
local NEAR_MAX, GROUP_KEEP = 30, 300
local OFFLINE_FOR, PROBE_AGAIN, VERIFY_WAIT, WITHDRAW = 600, 1800, 60, 100
local MAX_LISTINGS = 300
local BURST, PER_TICK, MAX_QUEUE, STALE_SEND = 8, 0.25, 200, 60 -- a tick is a quarter second
local BUDGET_MAX, BUDGET_RATE = 20, 1
local SHARD_CHANNELS = { "^Trade", "^LookingForGroup", "^LFG", "^General", "^Local" }

local listings, remote, partial, chatPartial = {}, {}, {}, {} -- leader -> listing; leader -> group elsewhere; digests
local probed, answered, budget, sentTo, directAt, verify = {}, {}, {}, {}, {}, {}
local relayQ, queue, slow, tokens = {}, {}, {}, BURST
local peers, saved, mine, shardSeen, started
local announceAt, told = 1, {} -- told: who heard our goodbye, greeted again when switched back on
local lastGroupHello, lastShardHello, lastShard, lastAsked = -1000, -1000, nil, -1000
local group, lastTold, wasIn = nil, -1000, false -- group: what our leader has it listed for
local nearQueue, nearAsked = {}, {}
local asked = {} -- who asked to join, told once a minute

local function plain(value)
    if UI.Secret(value) then return nil end
    return value
end

function Net.Theirs()
    return C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("OpenGroup") and true or false
end

function Net.IsOn()
    return not (saved and saved.off)
end

local function active()
    return started and Net.IsOn() and not Net.Theirs()
end

local function changed()
    for _, listener in ipairs(Net.listeners) do listener() end
end

---------------------------------------------------------------------------
-- Names and layers
---------------------------------------------------------------------------
-- "First Surname-Realm" is sent as is; who it is, is the part before the realm
local function short(name)
    return name:match("^([^%-]+)") or name
end

-- Forever's names have two parts, and UnitName hands the second one back separately
local function me()
    local name, rest = UnitName("player")
    name, rest = plain(name), plain(rest)
    if not name then return nil end
    if not name:find(" ", 1, true) and rest and rest ~= "" then return name .. " " .. rest end
    return name
end

local function isMe(name)
    local own = me()
    return own ~= nil and short(name) == short(own)
end

local function ignored(name)
    if not (C_FriendList and C_FriendList.IsIgnored) then return false end
    local ok, yes = pcall(C_FriendList.IsIgnored, short(name))
    return ok and yes == true
end

local function shardOfChannel(name)
    name = plain(name)
    if type(name) ~= "string" then return nil end
    local base = name:gsub("^%d+%.%s*", "")
    for _, pattern in ipairs(SHARD_CHANNELS) do
        if base:find(pattern) then return P.shardFromChannel(name) end
    end
end

-- the number the game puts after Trade or LookingForGroup; 0 when it tells none
function Net.Shard()
    local list = GetChannelList and { GetChannelList() } or {}
    for i = 2, #list, 3 do
        local n = shardOfChannel(list[i])
        if n then return n end
    end
    for id = 1, GetChannelName and 10 or 0 do
        local ok, _, name, instance = pcall(GetChannelName, id)
        name = ok and plain(name)
        if type(name) == "string" then
            for _, pattern in ipairs(SHARD_CHANNELS) do
                if name:gsub("^%d+%.%s*", ""):find(pattern) then
                    local n = P.shardFromChannel(name) or tonumber(plain(instance))
                    if n and n > 0 and n <= 99999 then return n end
                    break
                end
            end
        end
    end
    return shardSeen or 0
end

local function level()
    return plain(UnitLevel("player")) or 0
end

---------------------------------------------------------------------------
-- Sending
---------------------------------------------------------------------------
local function quiet()
    if InCombatLockdown() then return true end
    if IsInInstance and IsInInstance() then return true end
    return C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() and true or false
end

-- low: hellos to players who may not run the addon, so finding more never delays an answer.
-- duty: what others wait for (batches passed on, "I report", answers): first out, never dropped as old,
-- and neither combat nor an instance holds it
local function send(target, message, low, duty)
    if not message or not target or target == "" or isMe(target) or not active() then return end
    local q = duty and relayQ or low and slow or queue
    if #q < MAX_QUEUE then q[#q + 1] = { target, message, time(), duty } end
end

local function nextItem(busy)
    if relayQ[1] then return table.remove(relayQ, 1) end
    if busy then return nil end
    return table.remove(queue, 1) or table.remove(slow, 1)
end

local function pump()
    tokens = math.min(BURST, tokens + PER_TICK)
    if #relayQ == 0 and #queue == 0 and #slow == 0 then return end
    if Net.Theirs() then wipe(relayQ) wipe(queue) wipe(slow) return end
    if C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then return end
    local busy = quiet()
    while tokens >= 1 do
        local item = nextItem(busy)
        if not item then return end
        if item[4] or time() - item[3] <= STALE_SEND then
            tokens = tokens - 1
            sentTo[short(item[1])] = time()
            pcall(C_ChatInfo.SendAddonMessage, P.PREFIX, item[2], "WHISPER", item[1])
        end
    end
end

Net.Quiet = quiet

---------------------------------------------------------------------------
-- Players known to run it
---------------------------------------------------------------------------
local function addPeer(name, shard, lvl, version)
    local peer = peers[name] or {}
    if version and version ~= "" then peer.v = version end
    peer.shard, peer.level, peer.seen, peer.off = shard or peer.shard or 0, lvl or peer.level or 0, time(), nil
    peers[name] = peer
    probed[name] = nil
end

local function live()
    local out, now = {}, time()
    for name, peer in pairs(peers or {}) do
        if not (peer.off and now - peer.off < OFFLINE_FOR) then out[name] = peer end
    end
    return out
end

-- newest heard first, ignored players left out
local function recent(max)
    local list = {}
    for name in pairs(live()) do
        if not ignored(name) then list[#list + 1] = name end
    end
    table.sort(list, function(a, b) return (peers[a].seen or 0) > (peers[b].seen or 0) end)
    for i = #list, max + 1, -1 do list[i] = nil end
    return list
end

-- a hidden hello to someone who may run it; only those who do answer
function Net.Probe(name)
    if not active() or not name or peers[name] or isMe(name) or ignored(name) then return end
    if probed[name] and time() - probed[name] < PROBE_AGAIN then return end
    probed[name] = time()
    send(name, P.hello(Net.Shard(), level()), true)
end

-- "No player named X" after a whisper of ours: keep the line out of chat and leave X alone for a while
local missPattern
local function missed(_, _, text)
    text = plain(text)
    if type(text) ~= "string" then return false end
    if not missPattern then
        local format = ERR_CHAT_PLAYER_NOT_FOUND_S or "No player named '%s' is currently playing."
        missPattern = "^" .. format:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%s", "(.+)") .. "$"
    end
    local name = text:match(missPattern)
    if not name then return false end
    name = short(name)
    if not sentTo[name] or time() - sentTo[name] > 30 then return false end
    for peer, info in pairs(peers) do
        if short(peer) == name then
            info.off = time()
            if Net.onPeerGone then Net.onPeerGone(peer) end
        end
    end
    return true
end

---------------------------------------------------------------------------
-- The player's own group, as listed in the game's Group Finder
---------------------------------------------------------------------------
local function roleBits()
    local bits = 0
    local group = IsInGroup() and UI.Finder and UI.Finder.missing and UI.Finder.missing()
    local ticked = C_LFGListRoles and C_LFGListRoles.GetRoles and C_LFGListRoles.GetRoles()
    -- (only what my class can take)
    local own = not group and (UI.Finder and UI.Finder.mine() or ticked) or {}
    if group and group.TANK or own.tank then bits = bits + P.TANK end
    if group and group.HEALER or own.healer then bits = bits + P.HEALER end
    if group and group.DAMAGER or own.dps then bits = bits + P.DAMAGE end
    return bits
end

-- who is in the group: class and role each, as OpenGroup 0.6.3 sends them (not for raids)
local ROLE_BIT = { TANK = 1, HEALER = 2, DAMAGER = 4 }
local function partyMembers()
    if (GetNumGroupMembers() or 0) <= 1 or IsInRaid() then return nil end
    local out = {}
    for _, unit in ipairs({ "player", "party1", "party2", "party3", "party4" }) do
        if unit == "player" or UnitExists(unit) then
            local _, class = UnitClass(unit)
            local role = UnitGroupRolesAssigned and plain(UnitGroupRolesAssigned(unit))
            if plain(class) then out[#out + 1] = { class = class, role = ROLE_BIT[role] or 0 } end
        end
    end
    return #out > 1 and out or nil
end

local function ownListing()
    if not (C_LFGList and C_LFGList.HasActiveEntryInfo and C_LFGList.HasActiveEntryInfo()) then return nil end
    if IsInGroup() and not UnitIsGroupLeader("player") then return nil end
    -- in a chat lockdown the listing cannot be read: that is not the same as being gone
    local info = plain(C_LFGList.GetActiveEntryInfo())
    local ids = info and plain(info.activityIDs)
    if not ids then return nil, true end
    if #ids == 0 then return nil end
    local activity = C_LFGList.GetActivityInfoTable(ids[1])
    local _, class = UnitClass("player")
    local acts = {}
    for i = 1, math.min(#ids, P.MAX_ACTS) do acts[i] = ids[i] end
    return { leader = me(), level = level(), size = math.max(1, GetNumGroupMembers()), age = 0, hops = 0,
        class = class, need = roleBits(), cat = activity and activity.categoryID or 0, acts = acts,
        price = 0, quest = 0, title = "", note = "", members = partyMembers() }
end

local function ownMessage()
    local listing = mine and ownListing()
    if not listing then return nil end
    listing.seq, listing.shard = mine.seq, Net.Shard()
    return P.listing(listing)
end

-- our party hears what we are listed for, or that we are not
local function tellGroup(force)
    if not active() or not IsInGroup() or not UnitIsGroupLeader("player") then return end
    if GetTime() - lastTold < (force and 5 or 60) then return end
    if select(2, ownListing()) then return end
    lastTold = GetTime()
    local message = ownMessage()
    message = message and P.groupListing(select(2, P.parse(message))) or P.groupUnlisted(saved.seq)
    pcall(C_ChatInfo.SendAddonMessage, P.PREFIX, message, IsInRaid() and "RAID" or "PARTY")
end

local function announce(urgent)
    tellGroup(false)
    local message = ownMessage()
    if not message then return end
    -- round everybody known, a few each time
    local names = recent(PEER_MAX)
    table.sort(names)
    for _ = 1, math.min(ANNOUNCE_PEERS, #names) do
        announceAt = (announceAt - 1) % #names + 1
        send(names[announceAt], message, false, urgent)
        announceAt = announceAt + 1
    end
end

local function delist(urgent)
    if not mine then return end
    mine = nil
    saved.seq = saved.seq + 1
    tellGroup(true)
    local own = me()
    if not own then return end
    local message = P.unlist(own, saved.seq)
    for _, name in ipairs(recent(ANNOUNCE_PEERS * 2)) do send(name, message, false, urgent) end
end

-- told again only when what it says changes (the timer keeps it alive)
local function ownChanged(urgent)
    if not active() then return end
    local listing, unreadable = ownListing()
    if unreadable then return end
    if not listing then delist() return end
    local says = table.concat(listing.acts, ",") .. "/" .. listing.size .. "/" .. listing.need
    if mine and mine.says == says then return end
    saved.seq = saved.seq + 1
    mine = { seq = saved.seq, says = says }
    announce(urgent)
    tellGroup(true)
    return true
end

---------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------
local function spend(sender)
    local now = GetTime()
    local b = budget[sender]
    if not b then b = { n = BUDGET_MAX, t = now } budget[sender] = b end
    b.n, b.t = math.min(BUDGET_MAX, b.n + (now - b.t) * BUDGET_RATE), now
    if b.n < 1 then return false end
    b.n = b.n - 1
    return true
end

local function count(t)
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n
end

-- room for one more: the oldest goes
local function cap(t)
    if count(t) <= MAX_LISTINGS then return end
    local oldest
    for name, entry in pairs(t) do
        if not oldest or entry.got < t[oldest].got then oldest = name end
    end
    t[oldest] = nil
end

local function relay(listing, sender)
    if listing.hops >= P.MAX_HOPS then return end
    local copy = {}
    for key, value in pairs(listing) do copy[key] = value end
    copy.hops, copy.age = listing.hops + 1, time() - listing.got
    local message = P.listing(copy)
    for _, name in ipairs(P.relayTargets(live(), listing, sender, RELAY_COUNT, math.random)) do
        send(name, message)
    end
end

local function store(listing)
    listing.got = time() - listing.age
    if listing.hops == 0 then
        directAt[listing.leader], verify[listing.leader] = time(), nil
    elseif not (directAt[listing.leader] and time() - directAt[listing.leader] < P.MAX_AGE) then
        -- passed on by somebody else: the leader is asked, and it goes if they do not answer
        listing.unconfirmed = true
        if not verify[listing.leader] then
            verify[listing.leader] = time()
            send(listing.leader, P.hello(Net.Shard(), level()), true)
        end
    end
    listings[listing.leader] = listing
    cap(listings)
    changed()
end

-- a few fresh ones for somebody who just said hello
local function sendKnown(to)
    local n = 0
    for _, listing in pairs(listings) do
        if n >= KNOWN_SENT then return end
        local age = time() - listing.got
        if age < P.MAX_AGE and listing.leader ~= to then
            local copy = {}
            for key, value in pairs(listing) do copy[key] = value end
            copy.age, copy.hops = age, math.min(P.MAX_HOPS, listing.hops + 1)
            send(to, P.listing(copy))
            n = n + 1
        end
    end
end

-- others take us for a node of their relay until they hear an older version from us
local function withdraw()
    wipe(told)
    for _, name in ipairs(recent(PEER_MAX)) do
        if #told >= WITHDRAW then return end
        if (P.versionNumber(peers[name].v) or 0) >= P.FEED_VERSION then
            told[#told + 1] = name
            send(name, P.hello(Net.Shard(), level(), P.OLD_VERSION), false, true)
        end
    end
end

-- who else runs it, for somebody new: other layers than theirs first
local function sharePeers(to, toShard)
    local far, near = {}, {}
    for _, name in ipairs(recent(60)) do
        local peer = peers[name]
        if name ~= to and time() - (peer.seen or 0) < SHARED_AGE then
            local list = peer.shard ~= toShard and far or near
            list[#list + 1] = { name, peer.shard or 0 }
        end
    end
    for _, entry in ipairs(near) do far[#far + 1] = entry end
    for first = 1, math.min(SHARED, #far), P.MAX_PX do
        local chunk = {}
        for i = first, math.min(SHARED, #far, first + P.MAX_PX - 1) do chunk[#chunk + 1] = far[i] end
        send(to, P.peerList(chunk))
    end
end

local handlers = {}

function handlers.H1(sender, d)
    addPeer(sender, d.shard, d.level, d.version)
    if answered[sender] and time() - answered[sender] < 30 then return end
    answered[sender] = time()
    send(sender, P.answer(Net.Shard(), level()), false, true)
    send(sender, ownMessage())
    sendKnown(sender)
    sharePeers(sender, d.shard)
end

function handlers.A1(sender, d)
    local new = not peers[sender]
    addPeer(sender, d.shard, d.level, d.version)
    send(sender, ownMessage())
    if new then sharePeers(sender, d.shard) end
end

-- somebody running OpenGroup asks to join the player's listed group
function handlers.J1(sender, d)
    if not mine or asked[sender] and time() - asked[sender] < 60 then return end
    asked[sender] = time()
    local class = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[d.class] or d.class
    UI.Say(("%s asks to join your group: level %d %s."):format(short(sender), d.level, class))
end

local function placeName(listing)
    local id = listing.acts and listing.acts[1]
    local ok, info = pcall(C_LFGList.GetActivityInfoTable, id)
    return ok and info and info.fullName or listing.title ~= "" and listing.title or "a group"
end

-- what the leader has the group listed for, told to its members; only the leader speaks for the group
local function fromLeader(sender)
    for i = 1, IsInRaid() and 40 or 4 do
        local unit = (IsInRaid() and "raid" or "party") .. i
        if UnitExists(unit) and UnitIsGroupLeader(unit) then
            local name, rest = UnitName(unit)
            name, rest = plain(name), plain(rest)
            if not name then return false end
            if not name:find(" ", 1, true) and rest and rest ~= "" then name = name .. " " .. rest end
            return short(sender) == short(name)
        end
    end
    return false
end

function handlers.G1(sender, d)
    if not fromLeader(sender) then return end
    if not group then UI.Say(("Your group is listed for %s."):format(placeName(d))) end
    group = { got = time() }
end

function handlers.G0(sender)
    if not group or not fromLeader(sender) then return end
    group = nil
    UI.Say("Your group is no longer listed.")
end

function handlers.GQ()
    tellGroup(true)
end

function handlers.I1(sender, d)
    UI.Say(("%s's auto invite just invited you%s."):format(short(sender), d.title ~= "" and (" for " .. d.title) or ""))
end

-- asked as OpenGroup asks, next to the whisper, so their auto invite can act on it
function Net.Join(name)
    if not active() then return end
    local _, class = UnitClass("player")
    send(name, P.join(class, level(), roleBits()))
end

function handlers.X1(sender, d)
    if peers[sender] then peers[sender].seen = time() end
    for i = 1, math.min(PEERS_PROBED, #d.peers) do Net.Probe(d.peers[i].name) end
end

function handlers.P1(sender, d)
    send(sender, P.pong(d.token, Net.Shard()))
end

function handlers.L1(sender, listing)
    if peers[sender] then peers[sender].seen = time() else addPeer(sender) end
    if isMe(listing.leader) or ignored(listing.leader) then return end
    -- the leader's own message: the name the game gave us is the one to whisper
    if listing.hops == 0 then listing.leader = sender end
    local held = listings[listing.leader]
    if listing.hops == 0 and held and held.unconfirmed and listing.seq >= held.seq then
        held.unconfirmed, directAt[listing.leader], verify[listing.leader] = nil, time(), nil
    end
    if P.isNewer(held, listing) or P.isRefresh(held, listing, time()) then
        store(listing)
        relay(listing, sender)
    end
end

function handlers.U1(sender, d, message)
    local held = listings[d.leader] or listings[sender]
    if not held or d.seq < held.seq then return end
    -- a listing heard straight from its leader can only be taken back by that leader; relayed ones by any relay
    if held.hops == 0 and short(sender) ~= short(held.leader) then return end
    listings[held.leader] = nil
    changed()
    if d.seq > 0 then
        for _, name in ipairs(P.relayTargets(live(), held, sender, RELAY_COUNT, math.random)) do send(name, message) end
    end
end

-- another layer's Group Finder, passed on by a player there
function handlers.F1(sender, d)
    if peers[sender] then peers[sender].seen = time() end
    if d.shard <= 0 or d.shard == Net.Shard() then return end
    local pending = partial[sender]
    if not pending or pending.digest ~= d.digest then
        pending = { digest = d.digest, seen = {}, at = time() }
        partial[sender] = pending
    end
    for _, item in ipairs(d.items) do
        local name = item.leader
        if not isMe(name) and not ignored(name) then
            local acts = {}
            if item.act > 0 then acts[1] = item.act end
            for _, id in ipairs(item.more) do acts[#acts + 1] = id end
            remote[name] = { leader = name, shard = d.shard, reporter = sender, size = item.size, need = item.need,
                acts = acts, got = time() - item.age }
            pending.seen[name] = true
            cap(remote)
        end
    end
    -- the last part: what this player no longer lists is gone
    if d.part == d.parts then
        for name, group in pairs(remote) do
            if group.reporter == sender and not group.chat and not pending.seen[name] then remote[name] = nil end
        end
        partial[sender] = nil
    end
    changed()
end

-- another layer's LookingForGroup posts, from a version before the relay tree
function handlers.C1(sender, d)
    if peers[sender] then peers[sender].seen = time() end
    if d.shard <= 0 or d.shard == Net.Shard() then return end
    local pending = chatPartial[sender]
    if not pending or pending.digest ~= d.digest then
        pending = { digest = d.digest, seen = {}, at = time() }
        chatPartial[sender] = pending
    end
    for _, item in ipairs(d.items) do
        local name, held = item.leader, remote[item.leader]
        if not isMe(name) and not ignored(name) and not listings[name] and not (held and not held.chat) then
            remote[name] = { leader = name, chat = true, shard = d.shard, reporter = sender, size = item.size,
                need = item.need, acts = item.act > 0 and { item.act } or {}, note = item.text,
                got = time() - item.age }
            pending.seen[name] = true
            cap(remote)
        end
    end
    if d.part == d.parts then
        for name, entry in pairs(remote) do
            if entry.chat and entry.reporter == sender and not pending.seen[name] then remote[name] = nil end
        end
        chatPartial[sender] = nil
    end
    changed()
end

function Net.Receive(message, channel, sender)
    message, channel, sender = plain(message), plain(channel), plain(sender)
    if not active() or type(message) ~= "string" or type(sender) ~= "string" then return end
    -- only hellos travel to more than one player, and in the party the group's listing
    local grouped = channel == "PARTY" or channel == "RAID"
    if channel ~= "WHISPER" and not ((channel == "GUILD" or grouped) and message:sub(1, 3) == "H1;"
        or grouped and message:sub(1, 1) == "G") then return end
    -- the group's listing is the party's business: nobody outside can whisper it
    if channel == "WHISPER" and message:sub(1, 1) == "G" then return end
    if isMe(sender) or ignored(sender) or not spend(sender) then return end
    local kind, data = P.parse(message)
    if kind and handlers[kind] then handlers[kind](sender, data, message) end
end

-- what OpenGroupFeed.lua builds on
Net.handlers, Net.send, Net.live, Net.me, Net.short, Net.isMe, Net.ignored = handlers, send, live, me, short, isMe, ignored

-- a group post from another layer's LookingForGroup, shown with the rest
function Net.AddPost(leader, shard, post, age)
    if listings[leader] or (remote[leader] and not remote[leader].chat) then return end
    remote[leader] = { leader = leader, chat = true, shard = shard, size = post.size, need = post.need,
        acts = post.acts, note = post.text:sub(1, 120), got = time() - age }
    cap(remote)
    changed()
end

---------------------------------------------------------------------------
-- What the group finder shows
---------------------------------------------------------------------------
-- every group known from the network (or from OpenGroup itself), one per leader
function Net.Rows()
    local rows, seen = {}, {}
    if not Net.IsOn() then return rows end
    local theirs = Net.Theirs() and _G.OpenGroup
    local now = time()
    for _, source in ipairs({ theirs and theirs.listings or listings, theirs and theirs.remote or remote }) do
        for name, l in pairs(type(source) == "table" and source or {}) do
            if not seen[name] and type(l) == "table" and type(l.acts) == "table" and #l.acts > 0 and l.got
                and now - l.got < P.MAX_AGE and not isMe(name) and not ignored(name) then
                seen[name] = true
                rows[#rows + 1] = l
            end
        end
    end
    return rows
end

---------------------------------------------------------------------------
-- Keeping it going
---------------------------------------------------------------------------
-- players around: the ones moused over or with a nameplate get one quiet hello, one every two seconds
function Net.Nearby(unit)
    if not active() or not unit or quiet() or not UnitIsPlayer(unit) or UnitIsUnit(unit, "player")
        or UnitFactionGroup(unit) ~= UnitFactionGroup("player") then return end
    local name, rest = UnitName(unit)
    name, rest = plain(name), plain(rest)
    if not name then return end
    if not name:find(" ", 1, true) and rest and rest ~= "" then name = name .. " " .. rest end
    name = short(name)
    if peers[name] or nearAsked[name] or #nearQueue >= NEAR_MAX then return end
    nearAsked[name] = true
    nearQueue[#nearQueue + 1] = name
end

local function nearTick()
    if #nearQueue > 0 and not quiet() then Net.Probe(table.remove(nearQueue, 1)) end
end

-- Battle.net friends playing this game on our side
local function probeBattleNet()
    if not (C_BattleNet and C_BattleNet.GetFriendAccountInfo and BNGetNumFriends) then return end
    for i = 1, math.min(100, (BNGetNumFriends()) or 0) do
        local account = C_BattleNet.GetFriendAccountInfo(i)
        local game = account and account.gameAccountInfo
        local name = game and plain(game.characterName)
        if name and name ~= "" and plain(game.isOnline) and plain(game.clientProgram) == (BNET_CLIENT_WOW or "WoW")
            and (not plain(game.factionName) or game.factionName == UnitFactionGroup("player"))
            and (not WOW_PROJECT_ID or not game.wowProjectID or game.wowProjectID == WOW_PROJECT_ID) then
            local realm = plain(game.realmName)
            Net.Probe(realm and realm ~= "" and (name .. "-" .. realm:gsub("%s", "")) or name)
        end
    end
end

local function broadcast(channel)
    if not active() or quiet() then return end
    pcall(C_ChatInfo.SendAddonMessage, P.PREFIX, P.hello(Net.Shard(), level()), channel)
end

local function helloGroup()
    if GetTime() - lastGroupHello < 30 or (GetNumGroupMembers() or 0) <= 1 then return end
    lastGroupHello = GetTime()
    broadcast(IsInRaid() and "RAID" or "PARTY")
end

-- the people most likely to run it too: those heard before, the guild, the group, friends
local function hello()
    for _, name in ipairs(recent(PEERS_PROBED)) do send(name, P.hello(Net.Shard(), level()), true) end
    if IsInGuild and IsInGuild() then broadcast("GUILD") end
    helloGroup()
    probeBattleNet()
    if C_FriendList and C_FriendList.GetNumFriends then
        for i = 1, math.min(50, C_FriendList.GetNumFriends() or 0) do
            local info = C_FriendList.GetFriendInfoByIndex(i)
            if info and plain(info.connected) then Net.Probe(plain(info.name)) end
        end
    end
end

-- a search asks those heard from lately again: each answers with its listing and who else it knows
function Net.AskAll()
    if not active() or GetTime() - lastAsked < 10 then return end
    lastAsked = GetTime()
    for _, name in ipairs(recent(SHARD_HELLOS)) do send(name, P.hello(Net.Shard(), level()), true) end
end

local sinceAnnounce = 0
local function tick()
    local now, gone = time(), false
    for _, source in ipairs({ listings, remote }) do
        for name, entry in pairs(source) do
            if now - entry.got > P.MAX_AGE then source[name], gone = nil, true end
        end
    end
    for name, asked in pairs(verify) do
        if listings[name] and listings[name].unconfirmed and now - asked > VERIFY_WAIT then
            listings[name], gone = nil, true
        end
        if now - asked > PROBE_AGAIN then verify[name] = nil end
    end
    for name, peer in pairs(peers) do
        if now - (peer.seen or 0) > PEER_KEEP then peers[name] = nil end
    end
    if count(peers) > PEER_MAX then
        local keep = {}
        for _, name in ipairs(recent(PEER_MAX)) do keep[name] = peers[name] end
        wipe(peers)
        for name, peer in pairs(keep) do peers[name] = peer end
    end
    for name, at in pairs(answered) do if now - at > 60 then answered[name] = nil end end
    for name, b in pairs(budget) do if GetTime() - b.t > 120 then budget[name] = nil end end
    for name, pending in pairs(partial) do if now - pending.at > 120 then partial[name] = nil end end
    for name, pending in pairs(chatPartial) do if now - pending.at > 120 then chatPartial[name] = nil end end
    for name, at in pairs(asked) do if now - at > 60 then asked[name] = nil end end
    -- on another layer now: those heard from lately are told, so they file us under it
    local shard = Net.Shard()
    if shard > 0 and shard ~= lastShard then
        if lastShard and GetTime() - lastShardHello >= 30 then
            lastShardHello = GetTime()
            for _, name in ipairs(recent(SHARD_HELLOS)) do send(name, P.hello(shard, level()), true) end
        end
        lastShard = shard
    end
    sinceAnnounce = sinceAnnounce + 5
    if sinceAnnounce >= ANNOUNCE_EVERY then
        sinceAnnounce = 0
        if not ownChanged() then announce() end
    end
    if group and now - group.got > GROUP_KEEP then
        group = nil
        UI.Say("Your group is no longer listed.")
    end
    if gone then changed() end
end

-- what of our own we give the network, each switched off on its own
function Net.Shares(what)
    return not (saved and saved[what])
end

function Net.SetShare(what, on)
    if saved then saved[what] = not on or nil end
end

function Net.SetOn(on)
    if not saved then return end
    if on then
        saved.off = nil
        -- goodbyes still waiting are taken back, and whoever heard one is greeted again
        wipe(relayQ)
        if active() then
            -- our own listing first: the greetings below may take a minute or two to go out
            ownChanged(not quiet())
            for _, name in ipairs(told) do send(name, P.hello(Net.Shard(), level()), false, true) end
            wipe(told)
            hello()
        end
    else
        -- what was waiting is dropped; our group is said to be gone while we still may speak
        wipe(relayQ)
        wipe(queue)
        wipe(slow)
        delist(true)
        withdraw()
        saved.off = true
        wipe(listings)
        wipe(remote)
    end
    changed()
end

function Net.Start()
    if started or not (C_ChatInfo and C_ChatInfo.SendAddonMessage and C_Timer) then return end
    local db = UI.DB()
    db.opengroup = db.opengroup or {}
    saved = db.opengroup
    saved.seq = saved.seq or 0
    saved.peers = saved.peers or {}
    -- a whisper never reaches the other faction
    local faction = UnitFactionGroup("player") or "?"
    saved.peers[faction] = saved.peers[faction] or {}
    peers = saved.peers[faction]
    -- kept over a reload, so that switching back on still reaches whoever heard the goodbye
    saved.told = saved.told or {}
    saved.told[faction] = saved.told[faction] or {}
    told = saved.told[faction]
    started = true

    C_ChatInfo.RegisterAddonMessagePrefix(P.PREFIX)
    local frame = CreateFrame("Frame")
    for _, event in ipairs({ "CHAT_MSG_ADDON", "CHAT_MSG_CHANNEL", "CHAT_MSG_CHANNEL_NOTICE", "GROUP_ROSTER_UPDATE",
        "LFG_LIST_ACTIVE_ENTRY_UPDATE", "UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED", "CHAT_MSG_WHISPER",
        "CHAT_MSG_WHISPER_INFORM" }) do
        frame:RegisterEvent(event)
    end
    frame:SetScript("OnEvent", function(_, event, a1, a2, a3, a4, ...)
        if event == "CHAT_MSG_ADDON" then
            if plain(a1) == P.PREFIX then Net.Receive(a2, a3, a4) end
        elseif event == "GROUP_ROSTER_UPDATE" then
            helloGroup()
            ownChanged()
            -- just joined somebody's group: ask what it is listed for
            local inside = IsInGroup()
            if not inside then group = nil
            elseif not wasIn and not UnitIsGroupLeader("player") then
                C_Timer.After(5, function()
                    if active() and IsInGroup() then
                        pcall(C_ChatInfo.SendAddonMessage, P.PREFIX, P.groupAsk(), IsInRaid() and "RAID" or "PARTY")
                    end
                end)
            end
            wasIn = inside
        elseif event == "UPDATE_MOUSEOVER_UNIT" then
            Net.Nearby("mouseover")
        elseif event == "NAME_PLATE_UNIT_ADDED" then
            Net.Nearby(a1)
        elseif event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_WHISPER_INFORM" then
            -- who the player talks to is who groups are made with
            Net.Probe(plain(a2))
        elseif event == "LFG_LIST_ACTIVE_ENTRY_UPDATE" then
            ownChanged()
        else
            shardSeen = shardOfChannel(a4) or shardOfChannel((select(5, ...))) or shardSeen
        end
    end)
    local filter = ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter or ChatFrame_AddMessageEventFilter
    if filter then filter("CHAT_MSG_SYSTEM", missed) end
    C_Timer.NewTicker(0.25, pump)
    C_Timer.NewTicker(2, nearTick)
    C_Timer.NewTicker(5, tick)
    -- said once: it is on until switched off
    if not saved.noticed and not Net.Theirs() then
        saved.noticed = true
        UI.Say("Group finder: groups from other layers are on (OpenGroup network). What it shares, and the switch: \"Other layers\" in the finder window (/mgf).")
    end
    -- the channels and the other addon are there a moment after login
    C_Timer.After(10, function()
        if active() then hello() ownChanged() end
    end)
end
