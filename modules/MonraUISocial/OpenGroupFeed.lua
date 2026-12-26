-- Our share of OpenGroup's World chat relay. Saying we run 0.6.3 puts us in the tree that carries Trade and
-- LookingForGroup lines between layers, so what arrives is passed on as its Nearby.lua does it (same ranges, same
-- budget, same order), or players below us would miss it. We show none of it and add nothing of our own: lines are
-- only kept, for an hour, to answer somebody who just logged in.
local UI = MonraUI.UI
local P, Net = UI.OpenGroupProto, UI.OpenGroup
if not P or not Net then return end

local RATE, BURST, FLUSH_AFTER = 0.4, 12, 2
local KEEP, MAX_LINES, MAX_BATCH, MAX_ASSEMBLIES, PER_SENDER = 3600, 600, 200, 50, 4
local LINES_A_MESSAGE, COMBAT_LINES = 8, 24
local BACKLOG_LINES, BACKLOG_PARTS, BACKLOG_GAP = 150, 8, 60
local REPAIR_EVERY, POST_AGE = 600, 600
local repairAt

local history, index = {}, {} -- lines of the last hour; key -> line
local seen, assemblies, passedOn, lastSent = {}, {}, {}, {}
local outbox, outLo, outHi, outOpen, flushing = {}, nil, nil, false, false
local tokens, tokensAt = BURST, nil
local answeredAt = -BACKLOG_GAP

local function keyOf(leader, text) return Net.short(leader) .. "\31" .. text end

local function tokensLeft()
    local now = time()
    tokens = math.min(BURST, tokens + (now - (tokensAt or now)) * RATE)
    tokensAt = now
    return tokens
end

-- the players in the tree, by name: everybody who says 603 or newer
local function known()
    local out = {}
    for name, peer in pairs(Net.live()) do
        if (P.versionNumber(peer.v) or 0) >= P.FEED_VERSION then out[#out + 1] = name end
    end
    table.sort(out)
    return out
end

local function myName()
    local own = Net.me()
    return own and Net.short(own)
end

-- the players strictly between lo and hi, split in two halves; the first of each gets the batch and that half
local function children(lo, hi)
    local own, list = myName(), {}
    for _, name in ipairs(known()) do
        if (not lo or name > lo) and (not hi or name < hi) and name ~= own then list[#list + 1] = name end
    end
    if #list == 0 then return {} end
    local half = math.ceil(#list / 2)
    local first, second = list[1], list[half + 1]
    local out = { { name = first, lo = first, hi = second or hi } }
    if second then out[2] = { name = second, lo = second, hi = hi } end
    return out
end

-- within the budget: LookingForGroup before Trade, the newest first, the rest is let go
local function fit(items, targets, digest)
    local keep = {}
    for i, item in ipairs(items) do keep[i] = item end
    table.sort(keep, function(a, b)
        if a.kind ~= b.kind then return a.kind == "l" end
        return a.age < b.age
    end)
    local room = math.floor(tokensLeft())
    -- packing costs processor time: never more lines than could be sent, and few in a fight
    local most = math.max(1, math.floor(room / targets)) * LINES_A_MESSAGE
    if InCombatLockdown() then most = math.min(most, COMBAT_LINES) end
    while #keep > most do table.remove(keep) end
    local own = Net.me() or "?"
    local messages = P.feedPack(own, Net.Shard(), digest, keep)
    while #keep > 0 and #messages * targets > room do
        for _ = 1, math.max(1, math.floor(#keep * 0.2)) do table.remove(keep) end
        messages = #keep > 0 and P.feedPack(own, Net.Shard(), digest, keep) or {}
    end
    return keep
end

local function sendBatch(items, lo, hi, kids)
    local now = time()
    if not kids then
        kids = children(lo, hi)
        -- a batch for everybody, but somebody sorts before us: they are the root
        if not lo and not hi then
            local first, own = known()[1], myName()
            if first and own and first < own then kids = { { name = first, open = true } } end
        end
    end
    if #kids == 0 then return end
    for _, item in ipairs(items) do item.age = math.max(0, now - item.got) end
    local digest = math.random(1, 2 ^ 30)
    local keep = fit(items, #kids, digest)
    for _, kid in ipairs(kids) do
        for _, message in ipairs(P.feedPack(Net.me() or "?", Net.Shard(), digest, keep, kid.lo, kid.hi)) do
            if tokensLeft() >= 1 then
                tokens = tokens - 1
                Net.send(kid.name, message, true, true)
            end
        end
        -- remembered for half a minute, in case they turn out to be gone
        local last = lastSent[kid.name]
        if not last or now - last.at > 30 or last.lo ~= kid.lo or last.hi ~= kid.hi or last.open ~= kid.open then
            last = { items = {}, keys = {}, lo = kid.lo, hi = kid.hi, open = kid.open }
            lastSent[kid.name] = last
        end
        last.at = now
        for _, item in ipairs(keep) do
            local key = keyOf(item.leader, item.text)
            if not last.keys[key] then
                last.keys[key] = true
                last.items[#last.items + 1] = item
            end
        end
    end
end

local function flush()
    flushing = false
    local items, lo, hi = outbox, outLo or nil, outHi or nil
    if outOpen then lo, hi = nil, nil end
    outbox, outLo, outHi, outOpen = {}, nil, nil, false
    if #items > 0 then sendBatch(items, lo, hi) end
end

-- this round's range takes in (lo, hi); false stands for an open end
local function widen(lo, hi)
    if outOpen then return end
    if outLo == nil and outHi == nil then
        outLo, outHi = lo or false, hi or false
    else
        if outLo ~= false and (not lo or lo < outLo) then outLo = lo or false end
        if outHi ~= false and (not hi or hi > outHi) then outHi = hi or false end
    end
    if outLo == false and outHi == false then outOpen = true end
end

local function queueOut(items, lo, hi)
    widen(lo, hi)
    for _, item in ipairs(items) do
        local key = keyOf(item.leader, item.text)
        if not passedOn[key] then
            passedOn[key] = time()
            outbox[#outbox + 1] = item
            if #outbox > MAX_BATCH then table.remove(outbox, 1) end
        end
    end
    if #outbox == 0 then
        outLo, outHi, outOpen = nil, nil, false
    elseif not flushing then
        flushing = true
        C_Timer.After(FLUSH_AFTER, flush)
    end
end

local function remember(line)
    local held = index[line.key]
    if held then
        held.own = held.own or line.own
        held.got = math.max(held.got, line.got)
        return
    end
    history[#history + 1] = line
    index[line.key] = line
    if #history > MAX_LINES then index[table.remove(history, 1).key] = nil end
end

-- one message of a batch: once all parts are in, its lines are kept and passed down the tree
function Net.handlers.T1(sender, d)
    local now = time()
    local peer = Net.live()[sender]
    if peer then peer.seen = now end
    local id = d.origin .. ":" .. d.digest .. ":" .. d.part
    if seen[id] or Net.isMe(d.origin) then return end
    seen[id] = now
    local key = d.origin .. ":" .. d.digest
    local batch = assemblies[key]
    if not batch then
        -- half-sent batches must not shut others out: the oldest goes, a sender's own first
        local total, theirs, oldest, ownOldest = 0, 0, nil, nil
        for k, held in pairs(assemblies) do
            total = total + 1
            if not oldest or held.at < assemblies[oldest].at then oldest = k end
            if held.from == sender then
                theirs = theirs + 1
                if not ownOldest or held.at < assemblies[ownOldest].at then ownOldest = k end
            end
        end
        if theirs >= PER_SENDER then assemblies[ownOldest] = nil
        elseif total >= MAX_ASSEMBLIES then assemblies[oldest] = nil end
        batch = { parts = d.parts, got = 0, pieces = {}, at = now, from = sender }
        assemblies[key] = batch
    end
    if batch.pieces[d.part] or d.parts ~= batch.parts then return end
    batch.pieces[d.part], batch.got = d.piece, batch.got + 1
    if batch.got < batch.parts then return end
    assemblies[key] = nil
    local items = P.feedUnpack(table.concat(batch.pieces))
    if not items then return end
    local lines = {}
    for _, item in ipairs(items) do
        if not Net.isMe(item.leader) and not Net.ignored(item.leader) then
            item.got = now - item.age
            remember({ key = keyOf(item.leader, item.text), leader = item.leader, text = item.text, kind = item.kind,
                chan = item.chan, class = item.class, got = item.got })
            lines[#lines + 1] = item
            if item.kind == "l" and item.chan ~= Net.Shard() and item.age < POST_AGE and UI.OpenGroupParse then
                local post = UI.OpenGroupParse.parse(item.text)
                if post and #post.acts > 0 then Net.AddPost(item.leader, item.chan, post, item.age) end
            end
        end
    end
    -- a backlog comes past the hop limit and is for us alone
    if d.hop < P.FEED_HOPS and #lines > 0 then queueOut(lines, d.lo, d.hi) end
end

-- the last hour, for somebody who just logged in
function Net.handlers.B1(sender, d)
    local now = time()
    if now - answeredAt < BACKLOG_GAP or InCombatLockdown() then return end
    local items = {}
    for i = #history, 1, -1 do
        local line = history[i]
        if now - line.got < KEEP and not (line.own and not Net.Shares("noLines")) and (not d.since or line.got > d.since)
            and #items < math.min(d.max, BACKLOG_LINES) then
            items[#items + 1] = { leader = line.leader, age = now - line.got, kind = line.kind, chan = line.chan,
                text = line.text, class = line.class }
        end
    end
    if #items == 0 then return end
    -- the newest lines that fit: all of them, or 30% fewer at a time. Tried from the smallest, since packing all of
    -- them first took long enough to be seen as a stutter.
    local sizes, size = { #items }, #items
    while size > 1 do
        size = size - math.max(1, math.floor(size * 0.3))
        sizes[#sizes + 1] = size
    end
    local messages
    for i = #sizes, 1, -1 do
        local newest = {}
        for k = 1, sizes[i] do newest[k] = items[k] end
        local tried = P.feedPack(Net.me() or "?", 0, math.random(1, 2 ^ 30), newest)
        if messages and #tried > BACKLOG_PARTS then break end
        messages = tried
    end
    answeredAt = now
    for _, message in ipairs(messages) do
        Net.send(sender, P.feedHop(message, P.FEED_HOPS) or message, true, true)
    end
end

-- a player we sent lines to is gone: whoever takes their place in the tree gets them
function Net.onPeerGone(name)
    local short = Net.short(name)
    local last = lastSent[short]
    lastSent[short] = nil
    if not last or time() - last.at > 30 then return end
    if not last.open then
        sendBatch(last.items, last.lo, last.hi, children(last.lo, last.hi))
        return
    end
    local first, own = known()[1], myName()
    local root = not first or (own and own < first)
    sendBatch(last.items, nil, nil, root and children(nil, nil) or nil)
end

-- what OpenGroupShare.lua builds on
Net.Feed = { known = known, myName = myName, remember = remember, queueOut = queueOut, sendBatch = sendBatch,
    keyOf = keyOf }

-- the last hour, or what the tree missed: one player is asked
local function askBacklog(since, any)
    local list, peers = known(), Net.live()
    if not Net.IsOn() or Net.Theirs() or #list == 0 then return end
    local ask = list[math.random(1, #list)]
    if not any then
        for _, name in ipairs(list) do
            if (peers[name].seen or 0) > (peers[ask].seen or 0) then ask = name end
        end
    end
    Net.send(ask, P.backlogAsk(BACKLOG_LINES, since), true)
end

C_Timer.After(60, function() askBacklog() end)
C_Timer.NewTicker(15, function()
    local now = time()
    repairAt = repairAt or now + math.random(60, REPAIR_EVERY)
    if now < repairAt then return end
    repairAt = now + REPAIR_EVERY
    askBacklog(now - 2 * REPAIR_EVERY - 60, true)
end)

C_Timer.NewTicker(30, function()
    local now = time()
    for i = #history, 1, -1 do
        if now - history[i].got >= KEEP then index[table.remove(history, i).key] = nil end
    end
    for key, at in pairs(seen) do if now - at > KEEP then seen[key] = nil end end
    for key, at in pairs(passedOn) do if now - at > KEEP then passedOn[key] = nil end end
    for key, batch in pairs(assemblies) do if now - batch.at > 120 then assemblies[key] = nil end end
    for name, last in pairs(lastSent) do if now - last.at > 30 then lastSent[name] = nil end end
end)
