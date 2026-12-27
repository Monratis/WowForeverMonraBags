-- What we give the network of our own, as OpenGroup does: the groups our Group Finder search found, and our layer's
-- Trade and LookingForGroup posts. One player reports at a time (the name that sorts first; the others stand by), so
-- this mostly stays silent. Both can be switched off. Follows its Nearby.lua.
local UI = MonraUI.UI
local P, Net = UI.OpenGroupProto, UI.OpenGroup
if not P or not Net or not Net.Feed or not UI.OpenGroupParse then return end
local Feed, Parse = Net.Feed, UI.OpenGroupParse

local REPORT_EVERY, CLAIM_KEEP, RESULTS_KEEP, MAX_TARGETS, CLAIMED = 90, 150, 300, 8, 10
local LINES_EVERY, CLAIM_EVERY, REPEAT, MAX_PENDING = 20, 60, 600, 60
local SAME_AT, DIFF_AT, MIN_GROUPS = 0.9, 0.3, 5
local POST_KEEP, OLD_BELOW, LINE_STALE = 600, 603, 90

local found, foundAt = {}, nil -- leader -> a group of our own search results
local overlap, counting = {}, {} -- layer -> how many of its groups we found ourselves
local claims = { f = {}, c = {}, t = {} } -- what -> name -> when they said they report it
local pending, sentKeys = {}, {}
local posts, chatTurn = {}, 0 -- author -> their group post on our layer
local digest, turn, claimedAt, round = 0, 0, -CLAIM_EVERY, nil

local function plain(value)
    if UI.Secret(value) then return nil end
    return value
end

local function on()
    return Net.IsOn() and not Net.Theirs()
end

---------------------------------------------------------------------------
-- Who reports
---------------------------------------------------------------------------
-- layers can share one server, and with it one Group Finder: nearly the same results say so
local function sameServer(layer)
    local mine = Net.Shard()
    if not layer or layer <= 0 or mine <= 0 then return nil end
    if layer == mine then return true end
    local o = overlap[layer]
    if not o or o.total < MIN_GROUPS then return nil end
    local share = o.seen / o.total
    if share >= SAME_AT then return true elseif share <= DIFF_AT then return false end
end

local function mayReport(what)
    local own, now = Net.me() or "", time()
    for name, at in pairs(claims[what]) do
        if now - at < CLAIM_KEEP and name < own then return false end
    end
    return true
end

function Net.handlers.R1(sender, d)
    local peer = Net.live()[sender]
    if not peer then return end
    local name = Net.short(sender)
    if d.what:find("f", 1, true) and sameServer(peer.shard) == true then claims.f[name] = time() end
    for _, what in ipairs({ "c", "t" }) do
        if d.what:find(what, 1, true) and peer.shard == Net.Shard() then claims[what][name] = time() end
    end
end

local passOn = Net.handlers.F1
function Net.handlers.F1(sender, d)
    if d.shard > 0 and d.shard ~= Net.Shard() then
        local c = counting[sender]
        if not c or c.digest ~= d.digest then c = { digest = d.digest, seen = 0, total = 0 } counting[sender] = c end
        for _, item in ipairs(d.items) do
            c.total = c.total + 1
            if found[item.leader] then c.seen = c.seen + 1 end
        end
        if d.part == d.parts then overlap[d.shard], counting[sender] = c, nil end
    end
    passOn(sender, d)
end

---------------------------------------------------------------------------
-- Our own search results
---------------------------------------------------------------------------
local function groupOf(id, now)
    local info = C_LFGList.GetSearchResultInfo(id)
    if not info or plain(info.isDelisted) or plain(info.hasSelf) then return nil end
    local leader, size, ids = plain(info.leaderName), plain(info.numMembers) or 1, plain(info.activityIDs)
    if not leader or leader == "" or Net.isMe(leader) or not ids or not ids[1] then return nil end
    local need = 0
    if size <= 1 then
        local member = C_LFGList.GetSearchResultPlayerInfo(id, 1)
        local roles = member and plain(member.lfgRoles) or {}
        local class = member and plain(member.classFilename)
        local function can(role) return not UI.Finder or not UI.Finder.can or UI.Finder.can(class, role) end
        if plain(roles.tank) and can("TANK") then need = need + P.TANK end
        if plain(roles.healer) and can("HEALER") then need = need + P.HEALER end
        if plain(roles.dps) then need = need + P.DAMAGE end
    elseif size < 5 then
        local counts = C_LFGList.GetSearchResultMemberCounts(id)
        if counts then
            if (plain(counts.TANK) or 1) < 1 then need = need + P.TANK end
            if (plain(counts.HEALER) or 1) < 1 then need = need + P.HEALER end
            if (plain(counts.DAMAGER) or 3) < 3 then need = need + P.DAMAGE end
        end
    end
    return { leader = leader, act = ids[1], more = { ids[2], ids[3], ids[4] }, size = size, need = need, got = now }
end

local function readResults()
    local get = C_LFGList.GetFilteredSearchResults or C_LFGList.GetSearchResults
    local _, ids = get()
    ids = plain(ids)
    if not ids then return end
    local now = time()
    foundAt = now
    for _, id in ipairs(ids) do
        local group = groupOf(id, now)
        if group then found[group.leader] = group end
    end
end

-- to players of other servers; those who run it report themselves and are left out
local function reportResults()
    local mine, now = Net.Shard(), time()
    for leader, group in pairs(found) do
        if now - group.got >= RESULTS_KEEP then found[leader] = nil end
    end
    -- what could not be sent is not claimed: in combat and instances somebody else reports
    if not on() or not Net.Shares("noResults") or mine <= 0 or Net.Quiet() then return end
    local peers = Net.live()
    local items = {}
    for leader, group in pairs(found) do
        if not peers[leader] then
            group.age = now - group.got
            items[#items + 1] = group
        end
    end
    if #items == 0 or not foundAt or now - foundAt >= RESULTS_KEEP or not mayReport("f") then return end
    table.sort(items, function(a, b) return a.got > b.got end)
    local far, near = {}, {}
    for name, peer in pairs(peers) do
        local same = sameServer(peer.shard)
        if (peer.shard or 0) > 0 and same ~= true then far[#far + 1] = name end
        if same == true then near[#near + 1] = name end
    end
    if #far == 0 then return end
    table.sort(far)
    table.sort(near)
    digest = digest + 1
    local messages = P.finderDigest(mine, digest, items)
    for _ = 1, math.min(MAX_TARGETS, #far) do
        turn = turn % #far + 1
        for _, message in ipairs(messages) do Net.send(far[turn], message, true) end
    end
    for i = 1, math.min(CLAIMED, #near) do Net.send(near[i], P.reporting(#items, "f"), true) end
end

-- versions below 603 are not in the relay tree: group posts reach them the older way
local function reportPosts()
    local mine, now = Net.Shard(), time()
    if not on() or not Net.Shares("noLines") or mine <= 0 or Net.Quiet() then return end
    local peers = Net.live()
    local items = {}
    for author, post in pairs(posts) do
        if now - post.got >= POST_KEEP then
            posts[author] = nil
        elseif not peers[author] then
            post.age = now - post.got
            items[#items + 1] = post
        end
    end
    if #items == 0 or not mayReport("c") then return end
    table.sort(items, function(a, b) return a.got > b.got end)
    local old, near = {}, {}
    for name, peer in pairs(peers) do
        local layer = peer.shard or 0
        if layer > 0 and layer ~= mine and (P.versionNumber(peer.v) or 0) < OLD_BELOW then old[#old + 1] = name end
        if layer == mine then near[#near + 1] = name end
    end
    if #old == 0 then return end
    table.sort(old)
    table.sort(near)
    digest = digest + 1
    local messages = P.chatDigest(mine, digest, items)
    for _ = 1, math.min(MAX_TARGETS, #old) do
        chatTurn = chatTurn % #old + 1
        for _, message in ipairs(messages) do Net.send(old[chatTurn], message, true) end
    end
    for i = 1, math.min(CLAIMED, #near) do Net.send(near[i], P.reporting(#items, "c"), true) end
end

---------------------------------------------------------------------------
-- Our layer's Trade and LookingForGroup posts
---------------------------------------------------------------------------
-- links -> tokens that keep the name and quality, so a line reads right even before the game has
-- the item: {i<item>[:enchant:suffix]=Name#q}, {e<enchant>=Name}, {s<spell>=Name}. Colours go,
-- both the old |cffrrggbb and the newer named |cn<name>: kind (|cnIQ3: = quality 3).
local QUALITY_HEX = { ["9d9d9d"] = 0, ["ffffff"] = 1, ["1eff00"] = 2, ["0070dd"] = 3, ["a335ee"] = 4, ["ff8000"] = 5, ["e6cc80"] = 6 }
local function qualityOf(colour)
	if not colour then return nil end
	local q = colour:match("^|cnIQ(%d):")
	if q then return tonumber(q) end
	local hex = colour:match("^|c%x%x(%x%x%x%x%x%x)")
	return hex and QUALITY_HEX[hex:lower()] or nil
end
local function safeName(n) return (n or ""):gsub("[{}=#~%^|;]", " ") end
local function token(kind, payload, name, colour)
	name = safeName(name)
	if kind == "item" then
		local f = {}
		for v in (payload .. ":"):gmatch("([^:]*):") do f[#f + 1] = v end
		local id, ench, suffix = tonumber(f[1]), tonumber(f[2]) or 0, tonumber(f[7]) or 0
		if not id then return name end
		local q = qualityOf(colour)
		return ("{i%d%s%s%s}"):format(id, (ench ~= 0 or suffix ~= 0) and (":" .. ench .. ":" .. suffix) or "",
			name ~= "" and ("=" .. name) or "", q and ("#" .. q) or "")
	elseif kind == "enchant" or kind == "spell" then
		local id = tonumber(payload:match("^(%d+)"))
		if not id then return name end
		return ("{%s%d%s}"):format(kind == "enchant" and "e" or "s", id, name ~= "" and ("=" .. name) or "")
	end
	return name
end
-- strip colour codes of both kinds
local function stripColours(text)
	return (text:gsub("|cn[^:|]*:", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end
local function packLinks(text)
	-- icons inside link names (crafting quality and the like) go first
	text = text:gsub("|A.-|a", ""):gsub("|T.-|t", "")
	-- coloured links: the colour tells the quality
	text = text:gsub("(|c[^|]*)|H(%a+):([^|]*)|h%[(.-)%]|h|r", function(colour, kind, payload, name) return token(kind, payload, name, colour) end)
	text = text:gsub("|H(%a+):([^|]*)|h%[(.-)%]|h", function(kind, payload, name) return token(kind, payload, name, nil) end)
	text = stripColours(text):gsub("|H.-|h(.-)|h", "%1"):gsub("|T.-|t", ""):gsub("|", "")
	return text
end

local function kindOf(channel)
    local name = channel:lower()
    if name:find("trade", 1, true) then return "t" end
    if name:find("lookingforgroup", 1, true) or name:find("^lfg") then return "l" end
end

local function onPost(text, author, channel, guid)
    text, author, channel = plain(text), plain(author), plain(channel)
    if not Net.Shares("noLines") then wipe(posts) return end
    if not on() or not text or not author or not channel or #text < 3 then return end
    local kind = kindOf(channel)
    if not kind or Net.isMe(author) or Net.ignored(author) then return end
    local packed = packLinks(text):gsub("[ \t\r\n]+", " ")
    -- a group post is remembered for older versions, and its author may run it too
    local post = kind == "l" and Parse.parse(text)
    if post then
        posts[Net.short(author)] = { leader = Net.short(author), act = post.acts[1] or 0, need = post.need,
            size = post.size, text = post.text, got = time() }
        Net.Probe(author)
    end
    if not Parse.keep(packed) then return end
    local class
    if plain(guid) and GetPlayerInfoByGUID then
        local ok, _, token = pcall(GetPlayerInfoByGUID, guid)
        if ok then class = plain(token) end
    end
    local line = { key = Feed.keyOf(author, packed), leader = Net.short(author), text = packed, kind = kind,
        chan = Net.Shard(), class = class, got = time(), own = true }
    Feed.remember(line)
    if sentKeys[line.key] and time() - sentKeys[line.key] < REPEAT then return end
    for _, waiting in ipairs(pending) do
        if waiting.key == line.key then return end
    end
    pending[#pending + 1] = line
    if #pending > MAX_PENDING then table.remove(pending, 1) end
end

-- in a city, where Trade is: only from there can Trade be reported
local function inTrade()
    local list = { GetChannelList() }
    for i = 2, #list, 3 do
        local name = plain(list[i])
        if name and name:gsub("^%d+%.%s*", ""):lower():find("^trade") then return true end
    end
    return false
end

-- somebody else on our layer says they report these
local function reportedByOthers(what)
    local now = time()
    for _, at in pairs(claims[what]) do
        if now - at < CLAIM_KEEP then return true end
    end
    return false
end

local function reportLines()
    local mine, now = Net.Shard(), time()
    if #pending == 0 or Net.Quiet() then return end
    if not on() or not Net.Shares("noLines") or mine <= 0 then wipe(pending) return end
    local lfg, trade = mayReport("c"), inTrade() and mayReport("t")
    local items, what = {}, {}
    -- lines held through a fight or an instance: old ones are dropped only when somebody else reports
    local keep = { l = reportedByOthers("c") and LINE_STALE or REPEAT, t = reportedByOthers("t") and LINE_STALE or REPEAT }
    for i = #pending, 1, -1 do
        local line = pending[i]
        if now - line.got <= keep[line.kind] and (line.kind == "l" and lfg or line.kind == "t" and trade) then
            line.age, what[line.kind] = now - line.got, true
            items[#items + 1] = line
            sentKeys[line.key] = now
        end
    end
    wipe(pending)
    if #items == 0 then return end
    local known, own = Feed.known(), Feed.myName()
    -- the others on our layer stand by
    if now - claimedAt > CLAIM_EVERY then
        claimedAt = now
        local told, claim = 0, P.reporting(#items, (what.l and "c" or "") .. (what.t and "t" or ""))
        local peers = Net.live()
        for _, name in ipairs(known) do
            if told < CLAIMED and name ~= own and peers[name].shard == mine then
                told = told + 1
                Net.send(name, claim, false, true)
            end
        end
    end
    -- into the tree at its root, the name that sorts first
    local root = known[1]
    if not root or own and own < root then
        Feed.queueOut(items)
    else
        Feed.sendBatch(items, nil, nil, { { name = root, open = true } })
    end
end

---------------------------------------------------------------------------
if C_LFGList then
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("CHAT_MSG_CHANNEL")
    frame:RegisterEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED")
    frame:SetScript("OnEvent", function(_, event, text, author, _, channelName, _, _, _, _, baseName, _, _, guid)
        if event == "LFG_LIST_SEARCH_RESULTS_RECEIVED" then
            if on() then readResults() end
        else
            onPost(text, author, plain(baseName) or plain(channelName), guid)
        end
    end)
end

C_Timer.NewTicker(REPORT_EVERY, function()
    reportResults()
    reportPosts()
end)
-- every 20 seconds, on the same beat for everyone
C_Timer.NewTicker(1, function()
    local now = math.floor(time() / LINES_EVERY)
    if now ~= round then
        round = now
        reportLines()
    end
end)
C_Timer.NewTicker(30, function()
    local now = time()
    for _, list in pairs(claims) do
        for name, at in pairs(list) do if now - at > CLAIM_KEEP then list[name] = nil end end
    end
    for key, at in pairs(sentKeys) do if now - at > REPEAT then sentKeys[key] = nil end end
end)
