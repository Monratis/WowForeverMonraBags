-- Monra UI, talent plan: a Plan button on the game's talent window. In plan mode a click on a talent plans a
-- point instead of spending it, and the plan is drawn on the real talents (the order of each point). Plans are
-- presets per class, can be reordered in a panel beside the window, and can be spent by themselves, in order, when
-- a talent point is free. The rules are the game's (Forever grid): five points in a tree per row, one prerequisite
-- that must be full, the points you have.
-- our own question boxes (Monra - Libraries), never the game's StaticPopup: it taints the game's dialogs
local Popup = MonraPopup or { Dialogs = {}, Show = function()
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("Monra: please update Monra - Libraries.") end
end }
local UI = MonraUI.UI
local Painted, L = UI.Painted, UI.TalentPlanText
local MEDIA = "Interface\\AddOns\\MonraUI\\media\\"

local P = {}
UI.TalentPlan = P

local GRID, PER_TIER, BASE_LEVEL = 600, 5, 10
local ROW, WIDTH = 45, 304 -- a row of the path, and the column the panel adds to the window
local FIT_WIDTH, FIT_HEIGHT = 200, 140 -- the room the game keeps around its talent window when it scales it
local EDGE = 16 -- and what stays free at the sides when the column is out

local function settings()
    local db = MonraUI.InitDB()
    if db.talentPlan == nil then db.talentPlan = true end
    if db.talentAutoLearn == nil then db.talentAutoLearn = false end
    return db
end

-- (a Quest Buddy from before the plan moved here has its own: two of them must never spend points)
local function enabled()
    return settings().talentPlan ~= false and not (StaticPopupDialogs and StaticPopupDialogs["QTP_TALENT_NEW"])
end

local function plain(value)
    if value == nil or (issecretvalue and issecretvalue(value)) then return nil end
    return value
end

local function call(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, value = pcall(f, ...)
    if ok then return plain(value) end
end

local function say(text)
    UI.Say(text)
end

local lastWarn, lastWarnAt = nil, 0
local function warn(text)
    local now = GetTime and GetTime() or 0
    if text == lastWarn and now - lastWarnAt < 1 then return end
    lastWarn, lastWarnAt = text, now
    if UIErrorsFrame then UIErrorsFrame:AddMessage(text, 1, 0.3, 0.3) end
    say(text) -- (the talent window can cover the red text: the chat keeps it)
end

---------------------------------------------------------------------------
-- The tree: what the game's talent data says (C_Traits)
---------------------------------------------------------------------------
local model, modelConfig
local planning, tfFrame = false, nil -- plan mode on; the game's talent page (set when it is hooked)

local viewing -- the spec group the talent window shows (nil: the window is closed)

local function activeGroup()
    local spec = _G.C_SpecializationInfo
    return spec and call(spec.GetActiveSpecGroup) or 1
end

-- The group the plan is for: what the window shows (the other spec can be planned too), else the active one.
local function currentGroup() return viewing or activeGroup() end

local function configID()
    local spec = _G.C_SpecializationInfo
    local group = currentGroup()
    local id = spec and call(spec.GetCombatConfigIDForSpecGroup, group)
    if id then return id end
    if group == activeGroup() then
        return _G.C_ClassTalents and call(_G.C_ClassTalents.GetActiveConfigID) or nil
    end
end

local function nameIcon(traits, cid, info)
    local entryID = info.entryIDs and info.entryIDs[1]
    local entry = entryID and call(traits.GetEntryInfo, cid, entryID)
    local def = type(entry) == "table" and entry.definitionID and call(traits.GetDefinitionInfo, entry.definitionID)
    if type(def) ~= "table" then return nil, nil end
    -- (an override can be an empty string: the spell's own name and icon then)
    local name, icon = def.overrideName, def.overrideIcon
    if name == "" then name = nil end
    if icon == 0 then icon = nil end
    local spellID = def.spellID or def.overriddenSpellID
    if spellID and (not name or not icon) and _G.C_Spell then
        local s = call(_G.C_Spell.GetSpellInfo, spellID)
        if type(s) == "table" then name, icon = name or s.name, icon or s.iconID end
    end
    return name, icon, spellID
end

-- The first talent point comes at level 10, earlier by the rank of the legacy "Talented" talent (up to 5 ranks: from
-- level 5 when it is full). Read each time: it is learned while playing.
local function firstLevel()
    local legacy = _G.Constants and _G.Constants.LegacyConsts
    local traits = _G.C_Traits
    local rank = 0
    if legacy and legacy.LEGACY_TREE_ADVENTURE_ID and legacy.LEGACY_TREE_ADVENTURE_TALENTED_NODE_ID and traits
        and traits.GetConfigIDByTreeID then
        local cid = call(traits.GetConfigIDByTreeID, legacy.LEGACY_TREE_ADVENTURE_ID)
        local info = cid and call(traits.GetNodeInfo, cid, legacy.LEGACY_TREE_ADVENTURE_TALENTED_NODE_ID)
        if type(info) == "table" then rank = math.max(0, math.min(5, tonumber(plain(info.activeRank)) or 0)) end
    end
    return BASE_LEVEL - rank
end
P.FirstLevel = firstLevel

local function snap(delta) return math.floor(delta / GRID + 0.5) + 1 end

-- { cid, nodes = { [nodeID] = { tab, tier, column, max, prereq, name, icon } }, cap }
local function build()
    local traits = _G.C_Traits
    local cid = traits and configID()
    if not cid then return nil end
    local config = call(traits.GetConfigInfo, cid)
    if type(config) ~= "table" or type(config.treeIDs) ~= "table" then return nil end
    local raw = {}
    for _, treeID in ipairs(config.treeIDs) do
        for _, nodeID in ipairs(call(traits.GetTreeNodes, treeID) or {}) do
            local info = call(traits.GetNodeInfo, cid, nodeID)
            -- (one the game hides is not a talent to plan or buy: its window skips it too)
            if type(info) == "table" and plain(info.isVisible) ~= false and plain(info.posX) and plain(info.posY) then
                raw[#raw + 1] = { id = nodeID, x = info.posX, y = info.posY, max = info.maxRanks or 1,
                    group = info.groupIDs and info.groupIDs[1], edges = info.visibleEdges, info = info }
            end
        end
    end
    if #raw == 0 then return nil end
    -- (nodes far below the grid are not talents)
    local ys = {}
    for _, n in ipairs(raw) do ys[#ys + 1] = n.y end
    table.sort(ys)
    local cut
    for i = 2, #ys do
        if ys[i] - ys[i - 1] > GRID * 4 then cut = ys[i]; break end
    end
    local list = {}
    for _, n in ipairs(raw) do
        if not (cut and n.y >= cut) then list[#list + 1] = n end
    end
    -- the trees side by side: by their group, or by the gaps between columns
    local xs, seen = {}, {}
    for _, n in ipairs(list) do
        if not seen[n.x] then seen[n.x] = true; xs[#xs + 1] = n.x end
    end
    table.sort(xs)
    local clusterOf, minX, count = {}, { xs[1] }, 1
    for i, x in ipairs(xs) do
        if i > 1 and x - xs[i - 1] > GRID * 2.5 then count = count + 1; minX[count] = x end
        clusterOf[x] = count
    end
    local minY = list[1].y
    for _, n in ipairs(list) do if n.y < minY then minY = n.y end end

    local nodes = {}
    for _, n in ipairs(list) do
        local tab = clusterOf[n.x]
        local name, icon, spell = nameIcon(traits, cid, n.info)
        nodes[n.id] = { tab = tab, tier = snap(n.y - minY), column = snap(n.x - minX[tab]), max = n.max,
            name = name or "?", icon = icon, spell = spell, edges = n.edges }
    end
    -- one prerequisite each: the node that points at it (not a pair that points both ways)
    local pointsAt = {}
    for id, n in pairs(nodes) do
        for _, e in ipairs(n.edges or {}) do
            local target = e.targetNode and nodes[e.targetNode]
            if target then pointsAt[id .. ">" .. e.targetNode] = true end
        end
    end
    for id, n in pairs(nodes) do
        for _, e in ipairs(n.edges or {}) do
            local target = e.targetNode and nodes[e.targetNode]
            if target and not target.prereq then
                if not pointsAt[e.targetNode .. ">" .. id] or n.tier < target.tier then target.prereq = id end
            end
        end
    end
    for _, n in pairs(nodes) do n.edges = nil end
    return { cid = cid, nodes = nodes }
end

local function getModel()
    local cid = configID()
    if model and modelConfig ~= cid then model = nil end
    if not model then
        local ok, m = pcall(build)
        model = ok and m or nil
        modelConfig = cid
    end
    return model
end

local function liveRank(cid, nodeID)
    local info = call(_G.C_Traits.GetNodeInfo, cid, nodeID)
    return type(info) == "table" and plain(info.ranksPurchased) or 0
end

local function unspent(m)
    local traits = _G.C_Traits
    local total, found = 0, false
    for _, treeID in ipairs((call(traits.GetConfigInfo, m.cid) or {}).treeIDs or {}) do
        local currencies = call(traits.GetTreeCurrencyInfo, m.cid, treeID, false)
        for _, cur in ipairs(type(currencies) == "table" and currencies or {}) do
            total, found = total + (plain(cur.quantity) or 0), true
        end
    end
    if found then return total end
    return _G.GetUnspentTalentPoints and call(_G.GetUnspentTalentPoints, false, false) or 0
end

---------------------------------------------------------------------------
-- Plans: presets per class, each a list of node ids, one per point, in the order they are taken
---------------------------------------------------------------------------
-- A plan belongs to a class and to a spec group (the two talent sets of dual spec each have their own).
local function classKey(group)
    local _, class = UnitClass("player")
    return (class or "?") .. ":" .. tostring(group or currentGroup())
end

local function bookFor(group)
    local q = settings()
    q.talentPlans = q.talentPlans or {}
    local key = classKey(group)
    local b = q.talentPlans[key]
    if not b then
        b = { active = 1, list = {} }
        q.talentPlans[key] = b
    end
    if #b.list == 0 then b.list[1] = { name = L.TP_PRESET:format(1), steps = {} } end
    if not b.list[b.active] then b.active = 1 end
    return b
end

local function book() return bookFor(currentGroup()) end

local function current() local b = book() return b.list[b.active], b end

function P.Steps() return current().steps end

local reasons = { max = "TP_WHY_MAX", cap = "TP_WHY_CAP", tier = "TP_WHY_TIER", prereq = "TP_WHY_PREREQ",
    missing = "TP_WHY_MISSING" }

local function why(step, m)
    local text = L[reasons[step.why] or "TP_WHY_MISSING"]
    if step.why == "tier" then
        return text:format(step.need or 0)
    elseif step.why == "prereq" then
        local pre = m and step.prereq and m.nodes[step.prereq]
        return text:format(pre and pre.name or "?")
    end
    return text
end
P.Why = why

-- Walks the plan as the game would take it: what is already learned counts first, then each point in turn.
-- Every step gets state "done" (learned), "ok" (can be taken after the ones before it) or "bad" with a reason.
function P.Simulate(steps, snap)
    local m = getModel()
    if not m then return nil end
    local rank, live, tabPoints, total = {}, {}, {}, 0
    for id, n in pairs(m.nodes) do
        local r = snap and snap[id] or liveRank(m.cid, id)
        rank[id], live[id] = r, r
        tabPoints[n.tab] = (tabPoints[n.tab] or 0) + r
        total = total + r
    end
    local seen, out = {}, {}
    local first = firstLevel()
    local maxLevel = _G.GetMaxPlayerLevel and _G.GetMaxPlayerLevel() or 60
    -- (the same number of points in all: the legacy talent only brings the first ones sooner)
    local cap = math.max(0, maxLevel - BASE_LEVEL + 1)
    local doneCount = 0
    for i, id in ipairs(steps) do
        local n = m.nodes[id]
        local s = { node = id, level = first }
        out[i] = s
        if not n then
            s.state, s.why = "bad", "missing"
        else
            seen[id] = (seen[id] or 0) + 1
            s.rank, s.max = seen[id], n.max
            if seen[id] <= live[id] then
                s.state = "done"
            elseif rank[id] >= n.max then
                s.state, s.why = "bad", "max"
            elseif total >= cap then
                s.state, s.why = "bad", "cap"
            elseif (tabPoints[n.tab] or 0) < (n.tier - 1) * PER_TIER then
                s.state, s.why, s.need = "bad", "tier", (n.tier - 1) * PER_TIER - (tabPoints[n.tab] or 0)
            elseif n.prereq and rank[n.prereq] < m.nodes[n.prereq].max then
                s.state, s.why, s.prereq = "bad", "prereq", n.prereq
            else
                s.state = "ok"
                rank[id], tabPoints[n.tab], total = rank[id] + 1, (tabPoints[n.tab] or 0) + 1, total + 1
            end
        end
        -- (the level a point comes at counts the points really spent, whoever planned them)
        if s.state == "done" then
            doneCount = doneCount + 1
            s.level = first - 1 + doneCount
        elseif s.state == "ok" then
            s.level = first - 1 + total
        else
            s.level = first + total
        end
    end
    return out
end

local function badCount(res)
    local c = 0
    for _, s in ipairs(res or {}) do if s.state == "bad" then c = c + 1 end end
    return c
end

local function copy(steps)
    local out = {}
    for i, v in ipairs(steps) do out[i] = v end
    return out
end

local result, dirty = nil, true
local function changed()
    dirty = true
    if P.Repaint then P.Repaint() end
end

-- A change is taken when it leaves the plan no worse than it was (the game too will not take back a point
-- another one stands on).
local function accept(new, why2)
    getModel()
    local before, after = P.Simulate(current().steps), P.Simulate(new)
    if not after then return false end
    if badCount(after) > badCount(before) then
        warn(why2 or L.TP_NEEDED)
        return false
    end
    current().steps = new
    changed()
    return true
end

-- The talents a click would plan right now (as { [nodeID] = true }), for telling what a new point opens up.
local function plannable(m, steps)
    local out = {}
    local snap = {}
    for id in pairs(m.nodes) do snap[id] = liveRank(m.cid, id) end
    for id in pairs(m.nodes) do
        local try = {}
        for i, v in ipairs(steps) do try[i] = v end
        try[#try + 1] = id
        local res = P.Simulate(try, snap)
        local last = res and res[#res]
        if last and last.state == "ok" then out[id] = true end
    end
    return out
end

function P.Add(nodeID)
    P.Resume()
    local m = getModel()
    if not (m and m.nodes[nodeID]) then return false end
    local new = copy(current().steps)
    -- (points learned already count as the plan's first ones: a click always plans one more, never one that is there)
    local planned = 0
    for _, id in ipairs(new) do if id == nodeID then planned = planned + 1 end end
    local pad = liveRank(m.cid, nodeID) - planned
    if pad > 0 then
        local at = #new + 1
        for i, st in ipairs(P.Simulate(new) or {}) do
            if st.state ~= "done" then at = i; break end
        end
        for _ = 1, pad do table.insert(new, at, nodeID) end
    end
    new[#new + 1] = nodeID
    local res = P.Simulate(new)
    local last = res and res[#res]
    if not last then return false end
    if last.state == "bad" then
        warn(why(last, m))
        return false
    end
    local before = plannable(m, current().steps)
    current().steps = new
    local names = {}
    for id in pairs(plannable(m, new)) do
        if not before[id] then names[#names + 1] = m.nodes[id].name end
    end
    if #names > 0 then
        table.sort(names)
        local shown = #names > 4 and (table.concat(names, ", ", 1, 4) .. "...") or table.concat(names, ", ")
        say(L.TP_UNLOCKED:format(shown))
    end
    changed()
    return true
end

function P.Remove(index)
    P.Resume()
    local steps = current().steps
    if not steps[index] then return false end
    local new = copy(steps)
    table.remove(new, index)
    return accept(new)
end

function P.RemoveNode(nodeID)
    P.Resume()
    local steps = current().steps
    for i = #steps, 1, -1 do
        if steps[i] == nodeID then
            local new = copy(steps)
            table.remove(new, i)
            local m = getModel()
            local n = m and m.nodes[nodeID]
            return accept(new, L.TP_NEEDED_BY:format(n and n.name or "?"))
        end
    end
    warn(L.TP_NOT_PLANNED)
    return false
end

function P.Move(index, delta)
    local steps = current().steps
    local to = index + delta
    if not (steps[index] and steps[to]) then return false end
    local new = copy(steps)
    new[index], new[to] = new[to], new[index]
    return accept(new, L.TP_ORDER_BREAKS)
end

-- Puts the points in an order the game accepts, keeping the order wanted as far as it can be; what can never be
-- taken is dropped.
function P.AutoOrder()
    local steps = copy(current().steps)
    local out = {}
    local progress = true
    while #steps > 0 and progress do
        progress = false
        for i = 1, #steps do
            local try = copy(out)
            try[#try + 1] = steps[i]
            local res = P.Simulate(try)
            if res and res[#res].state ~= "bad" and badCount(res) == 0 then
                out[#out + 1] = table.remove(steps, i)
                progress = true
                break
            end
        end
    end
    current().steps = out
    changed()
    return #steps
end

function P.Clear()
    P.Resume()
    current().steps = {}
    changed()
end

-- The path as it is listed: points of one talent that follow each other are one entry
-- { node, first, last (indexes of its steps), count, from, to (levels), rank, max, done, bad }.
function P.Groups(res)
    local out = {}
    for i, s in ipairs(res or {}) do
        local g = out[#out]
        if not g or g.node ~= s.node then
            g = { node = s.node, first = i, count = 0, from = s.level, done = 0, max = s.max }
            out[#out + 1] = g
        end
        g.last, g.to, g.rank, g.count = i, s.level, s.rank, g.count + 1
        if s.state == "done" then g.done = g.done + 1 end
        if s.state == "bad" then g.bad = true end
    end
    return out
end

-- An entry of the path trades places with its neighbour.
function P.MoveGroup(at, delta)
    local groups = P.Groups(P.Simulate(current().steps))
    local a, b = groups[math.min(at, at + delta)], groups[math.max(at, at + delta)]
    if not (a and b and a ~= b) then return false end
    local steps = current().steps
    local new = {}
    for i = 1, a.first - 1 do new[#new + 1] = steps[i] end
    for i = b.first, b.last do new[#new + 1] = steps[i] end
    for i = a.first, a.last do new[#new + 1] = steps[i] end
    for i = b.last + 1, #steps do new[#new + 1] = steps[i] end
    return accept(new, L.TP_ORDER_BREAKS)
end

-- Presets
function P.Presets() local b = book() return b.list, b.active end

function P.Select(i)
    P.Resume()
    local b = book()
    if b.list[i] then b.active = i; changed() end
end

function P.New(name, steps)
    local b = book()
    b.list[#b.list + 1] = { name = name or L.TP_PRESET:format(#b.list + 1), steps = steps or {} }
    b.active = #b.list
    changed()
end

function P.Rename(name)
    if name and name ~= "" then current().name = name:sub(1, 40); changed() end
end

function P.Duplicate()
    local p = current()
    P.New(L.TP_COPY:format(p.name), copy(p.steps))
end

-- The active preset, copied to the other spec's presets (its tree is the same: a class has one).
function P.CopyToOtherSpec()
    local group = currentGroup()
    local other = group == 1 and 2 or 1
    local p = current()
    local target = bookFor(other)
    target.list[#target.list + 1] = { name = p.name, steps = copy(p.steps) }
    say(L.TP_COPIED:format(p.name))
    return #target.list
end

function P.Delete()
    local b = book()
    table.remove(b.list, b.active)
    b.active = math.max(1, b.active - 1)
    book()
    changed()
end

---------------------------------------------------------------------------
-- Spending the points
---------------------------------------------------------------------------
local busy = false
local commitFailed = false -- the game said the save under way did not happen
local COMMIT_WAIT = 12 -- seconds for the save's cast and the server

-- Saving talents is a cast: moving breaks it, and it would break a cast under way.
local function occupied()
    local speed = _G.GetUnitSpeed and GetUnitSpeed("player")
    if speed and not (issecretvalue and issecretvalue(speed)) and speed > 0 then return true end
    if _G.UnitCastingInfo and type((UnitCastingInfo("player"))) ~= "nil" then return true end
    return _G.UnitChannelInfo ~= nil and type((UnitChannelInfo("player"))) ~= "nil"
end
local listeners = {} -- told after points were learned (Quest Buddy's level up card)
local halted -- why auto-learn stopped itself: it stays stopped until the player acts (Learn next, the option)
local attempts = {} -- when auto-learn last went to spend: only a few in a couple of minutes
local blockedShown -- the point the plan was waiting at when it last said so
local leftPlan -- the player has just left plan mode: the next auto-learn may spend with the talent window open
local learned = {} -- what was spent from the plan: { at, auto, list }

local function halt(reason)
    halted = reason
    say(L.TP_PAUSED:format(reason))
    if P.Repaint then P.Repaint() end
end

function P.Halted() return halted end

-- How many changes wait in the game's own talent window (nil when the game cannot say).
local function stagedChanges(m)
    local traits = _G.C_Traits
    if not traits.GetStagedChanges then return nil end
    local ok, buy, refund, pick = pcall(traits.GetStagedChanges, m.cid)
    if not ok then return nil end
    return (buy and #buy or 0) + (refund and #refund or 0) + (pick and #pick or 0)
end

local function canSpend(m)
    if InCombatLockdown and InCombatLockdown() then return false end
    local traits, classTalents = _G.C_Traits, _G.C_ClassTalents
    if classTalents and classTalents.CanChangeTalents then
        local ok, can, canAdd = pcall(classTalents.CanChangeTalents)
        if ok and can == false and not canAdd then return false end
    end
    if traits.CanEditConfig then
        local ok, can = pcall(traits.CanEditConfig, m.cid)
        if ok and can == false then return false end
    end
    local waiting = stagedChanges(m)
    return not (waiting and waiting > 0)
end

local function rollback(m)
    if _G.C_Traits.RollbackConfig then pcall(_G.C_Traits.RollbackConfig, m.cid) end
end

-- The game was told to save: it must show the points now, else auto-learn stops itself and nothing is claimed.
local confirm
function confirm(m, got, silent, refused, waited)
    waited = waited or 0
    -- (saving is a cast, and ranks count the points not saved yet too: only nothing left waiting and no failure
    -- say it went through)
    local waiting = stagedChanges(m)
    local done = not commitFailed and not (waiting and waiting > 0)
    for _, t in ipairs(done and got or {}) do
        if liveRank(m.cid, t.node) < t.rank then done = false end
    end
    if not done then
        if not commitFailed and waited < COMMIT_WAIT then
            C_Timer.After(0.25, function() confirm(m, got, silent, refused, waited + 0.25) end)
            return
        end
        busy = false
        rollback(m)
        if commitFailed then
            -- (broken off, by moving for one: the next quiet moment tries again, a limited number of times)
            say(L.TP_INTERRUPTED)
        else
            halt(L.TP_HALT_UNCONFIRMED)
        end
        return
    end
    local names = {}
    for _, t in ipairs(got) do
        names[#names + 1] = t.name
    end
    busy = false
    say(L.TP_LEARNED:format(table.concat(names, ", ")))
    -- (kept for the level up screen: by itself, or by the button)
    learned[#learned + 1] = { at = GetTime(), auto = silent and true or false, list = got }
    while #learned > 10 do table.remove(learned, 1) end
    if refused then halt(L.TP_HALT_REFUSED:format(refused)) end
    for _, fn in ipairs(listeners) do pcall(fn) end
    changed()
end

-- How many points are in the talents now.
local function spentPoints(m)
    local total = 0
    for nodeID in pairs(m.nodes) do total = total + liveRank(m.cid, nodeID) end
    return total
end

-- The player acts on the plan (Learn next, an edit, another preset): auto-learn goes on after a talent reset.
function P.Resume()
    local b = book()
    b.reset, b.spent = nil, nil
    if halted == L.TP_HALT_RESET then halted = nil end
end

-- Spends as many free points as the plan has next steps for, strictly in the plan's order: the first point not
-- learned yet must be one the game takes. By itself ("silent") it is also careful: never while the talent window is
-- open (unless the player has just left plan mode in it: "fromPlan"), in plan mode, in a fight or dead, and it stops
-- for good (until the player acts) at the first thing that is not as expected. Returns how many points it sent.
function P.Learn(silent, fromPlan)
    if P.Sync then P.Sync() end
    local traits = _G.C_Traits
    local m = traits and getModel()
    if not m or busy then return 0 end
    if currentGroup() ~= activeGroup() then
        -- (points go to the active spec only: the window may show the other one)
        if not silent then say(L.TP_ACTIVATE) end
        return 0
    end
    -- (points came back: the talents were reset, the player may be after another build - never put back by itself.
    -- Kept with the plans, so it holds over a reload.)
    local b, spent = book(), spentPoints(m)
    if b.spent and spent < b.spent and unspent(m) > 0 then b.reset, b.spent = true, spent end
    if not b.spent or spent > b.spent then b.spent = spent end
    if not silent then
        halted = nil -- (the player asked for it)
        b.reset = nil
    elseif b.reset then
        if not halted then halt(L.TP_HALT_RESET) end
        return 0
    elseif halted or planning or (not fromPlan and tfFrame and tfFrame:IsShown())
        or (_G.UnitIsDeadOrGhost and _G.UnitIsDeadOrGhost("player")) then
        return 0
    end
    local free = unspent(m)
    if free <= 0 then
        if not silent then say(L.TP_NO_POINTS) end
        return 0
    end
    if not canSpend(m) then
        if not silent then say(L.TP_CANT) end
        return 0
    end
    if occupied() then
        if not silent then say(L.TP_STAND) end
        return 0
    end
    local take, blocked = {}, nil
    for _, s in ipairs(P.Simulate(current().steps) or {}) do
        if s.state ~= "done" then
            if s.state ~= "ok" then
                if #take == 0 then blocked = s end
                break
            end
            if #take >= free then break end
            take[#take + 1] = s
        end
    end
    if #take == 0 then
        if blocked then
            local text = L.TP_BLOCKED:format(m.nodes[blocked.node] and m.nodes[blocked.node].name or "?")
            if not silent or blockedShown ~= blocked.node then say(text) end
            blockedShown = blocked.node
        elseif not silent then
            say(L.TP_NOTHING)
        end
        return 0
    end
    blockedShown = nil
    if silent then
        local now = GetTime()
        for i = #attempts, 1, -1 do
            if now - attempts[i] > 120 then table.remove(attempts, i) end
        end
        if #attempts >= 4 then halt(L.TP_HALT_RATE); return 0 end
        attempts[#attempts + 1] = now
    end
    local got, refused = {}, nil
    for _, s in ipairs(take) do
        local n = m.nodes[s.node]
        local ok, done = pcall(traits.PurchaseRank, m.cid, s.node)
        if not ok or done == false then refused = n.name; break end
        got[#got + 1] = { node = s.node, name = n.name, icon = n.icon, rank = s.rank, max = s.max, level = s.level }
    end
    if #got == 0 then
        rollback(m)
        if silent then halt(L.TP_HALT_REFUSED:format(refused or "?")) else say(L.TP_FAILED) end
        return 0
    end
    -- (what waits must be exactly what was sent: nothing of anyone else's goes with it)
    local waiting = stagedChanges(m)
    local distinct, seenNode = 0, {}
    for _, t in ipairs(got) do
        if not seenNode[t.node] then seenNode[t.node] = true; distinct = distinct + 1 end
    end
    -- (the game lists the nodes with changes, not each rank)
    if waiting and waiting ~= distinct then
        rollback(m)
        if silent then halt(L.TP_HALT_STAGE) else say(L.TP_FAILED) end
        return 0
    end
    -- (class talents are saved as the game's own window saves them: C_ClassTalents with no saved loadout, as
    -- Forever has none. It takes a loadout's id, never the talents' own, which C_Traits would take)
    local classCommit = _G.C_ClassTalents and _G.C_ClassTalents.CommitConfig
    commitFailed, busy = false, true
    local ok, done
    if classCommit then ok, done = pcall(classCommit) else ok, done = pcall(traits.CommitConfig, m.cid) end
    if not ok or done == false then
        busy = false
        rollback(m)
        if silent then halt(L.TP_HALT_FAILED) else say(L.TP_FAILED) end
        return 0
    end
    C_Timer.After(0.5, function() confirm(m, got, silent, refused) end)
    return #got
end

-- What was learned lately, newest last: { { name, icon, rank, max, level } ... } and whether all of it was by itself.
function P.Recent(age)
    local out, auto = {}, true
    local from = GetTime() - (age or 300)
    for _, entry in ipairs(learned) do
        if entry.at >= from then
            for _, t in ipairs(entry.list) do out[#out + 1] = t end
            if not entry.auto then auto = false end
        end
    end
    return out, auto
end

-- The next point the plan would take now: { name, icon, rank, max, level }, or nil.
function P.Next()
    local m = getModel()
    local res = m and P.Simulate(current().steps)
    for _, s in ipairs(res or {}) do
        if s.state == "ok" then
            local n = m.nodes[s.node]
            return { name = n.name, icon = n.icon, rank = s.rank, max = s.max, level = s.level }
        end
    end
end

local autoQueued = false
local function autoLearn()
    autoQueued = false
    local fromPlan = leftPlan
    leftPlan = nil
    if enabled() and settings().talentAutoLearn and #current().steps > 0 then P.Learn(true, fromPlan) end
end

local function queueAuto()
    if autoQueued or not (enabled() and settings().talentAutoLearn) then return end
    autoQueued = true
    C_Timer.After(1.5, autoLearn)
end

local events = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_LEVEL_UP", "PLAYER_TALENT_UPDATE", "TRAIT_CONFIG_UPDATED",
    "TRAIT_NODE_CHANGED", "ACTIVE_PLAYER_SPECIALIZATION_CHANGED", "PLAYER_REGEN_ENABLED",
    "CONFIG_COMMIT_FAILED", "PLAYER_STOPPED_MOVING" }) do
    pcall(events.RegisterEvent, events, e)
end
events:SetScript("OnEvent", function(_, event)
    if event == "CONFIG_COMMIT_FAILED" and busy then commitFailed = true end
    dirty = true
    if event == "TRAIT_CONFIG_UPDATED" or event == "ACTIVE_PLAYER_SPECIALIZATION_CHANGED" then model = nil end
    if event == "ACTIVE_PLAYER_SPECIALIZATION_CHANGED" and P.Repaint then P.Repaint() end
    if event ~= "TRAIT_NODE_CHANGED" then queueAuto() end
end)

-- What the options changed.
function P.Update()
    halted = nil
    if not enabled() then
        if P.Hide then P.Hide() end
    elseif P.Show then
        P.Show()
    end
    queueAuto()
end

---------------------------------------------------------------------------
-- Drawing: the plan on the game's talents, the button and the column beside the window
---------------------------------------------------------------------------
local frame, head, list, content, rows = nil, nil, nil, nil, {}
local button, corner, overlays, driver = nil, nil, {}, nil -- corner: the toggle at the window's foot
local hot = nil

local GOLD, CREAM, TEXT, MUTED = Painted.GOLD, Painted.CREAM, Painted.TEXT, Painted.MUTED
local RED = { 1, 0.42, 0.36 }
-- small print: brighter than the usual muted, or it is lost on the paint
local SUB = { 0.8, 0.77, 0.7 }

local function words(parent, size, color, head_, justify)
    return Painted.words(parent, size, color, head_, justify)
end

local function art(parent, file, layer, sub, c, alpha)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(MEDIA .. file)
    t:SetVertexColor(c and c[1] or 1, c and c[2] or 1, c and c[3] or 1, alpha or 1)
    return t
end

local function slice(parent, file, margin, layer, sub, c, alpha)
    local t = Painted.slice(parent, file, margin, layer, sub)
    t:SetVertexColor(c and c[1] or 1, c and c[2] or 1, c and c[3] or 1, alpha or 1)
    return t
end

local function nodeOf(btn)
    local id = plain(btn.nodeID)
    if not id and btn.nodeInfo then id = plain(btn.nodeInfo.ID) end
    if not id and btn.GetNodeID then id = call(btn.GetNodeID, btn) end
    if not id and btn.GetNodeInfo then
        local info = call(btn.GetNodeInfo, btn)
        id = type(info) == "table" and plain(info.ID) or nil
    end
    return id
end

local function eachButton(fn)
    local tf = tfFrame
    if not tf then return end
    local done = false
    if tf.EnumerateAllTalentButtons then
        local ok = pcall(function()
            for a, b in tf:EnumerateAllTalentButtons() do
                local btn = type(b) == "table" and b or a
                if type(btn) == "table" and btn.IsShown and btn:IsShown() then
                    local id = nodeOf(btn)
                    if id then fn(btn, id); done = true end
                end
            end
        end)
        if ok and done then return end
    end
    local parent = tf.ButtonsParent
    if parent and parent.GetChildren then
        for _, btn in ipairs({ parent:GetChildren() }) do
            if btn.IsShown and btn:IsShown() then
                local id = nodeOf(btn)
                if id then fn(btn, id) end
            end
        end
    end
end

local function overlayTip(self)
    -- (our own tooltip: the game's OnEnter would run its code from here and taint it)
    local btn = self.btn
    local id = nodeOf(btn)
    local m = id and getModel()
    local node = m and m.nodes[id]
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if node and node.spell and GameTooltip.SetSpellByID and pcall(GameTooltip.SetSpellByID, GameTooltip, node.spell) then
        GameTooltip:AddLine(" ")
    else
        GameTooltip:SetText(node and node.name or "?", 1, 1, 1)
    end
    if node then
        local ranks = liveRank(m.cid, id)
        GameTooltip:AddLine(L.TP_RANK_LINE:format(ranks, node.max), 0.8, 0.8, 0.8)
    end
    if GameTooltip:IsShown() or node then
        local more = id and enabled() and P.Simulate((function()
            local t = {}
            for i, v in ipairs(current().steps) do t[i] = v end
            t[#t + 1] = id
            return t
        end)())
        local last = more and more[#more]
        if last and last.state == "bad" then
            GameTooltip:AddLine(P.Why(last, getModel()), 1, 0.3, 0.3, true)
            GameTooltip:AddLine(L.TP_ORDER_HINT, 0.8, 0.8, 0.8, true)
        else
            GameTooltip:AddLine(L.TP_TIP_ADD, 0.6, 0.8, 1)
        end
        GameTooltip:AddLine(L.TP_TIP_REMOVE, 0.6, 0.8, 1)
        GameTooltip:Show()
    end
end

local function overlayLeave(self)
    GameTooltip:Hide()
end

-- What the plan puts on one talent: a gold rim, the number of its entry in the path, and "now » planned".
local function makeOverlay(btn)
    local o = CreateFrame("Button", nil, btn:GetParent() or tfFrame)
    o.btn = btn
    o:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local icon = btn.Icon or o
    o.glow = art(o, "glow.tga", "BACKGROUND", 0, CREAM, 0.5)
    o.glow:SetBlendMode("ADD")
    o.glow:SetPoint("CENTER", icon)
    o.rim = slice(o, "box4bold.tga", 6, "BORDER", 0, GOLD)
    o.rim:SetPoint("TOPLEFT", icon, "TOPLEFT", -3, 3)
    o.rim:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 3, -3)

    o.plate = slice(o, "round.tga", 9, "ARTWORK", 1, { 0.03, 0.027, 0.024 })
    o.plate:SetSize(44, 18)
    o.plate:SetPoint("CENTER", icon, "BOTTOM", 0, 1)
    o.line = slice(o, "roundline.tga", 9, "ARTWORK", 2, GOLD)
    o.line:SetAllPoints(o.plate)
    o.text = words(o, 13, CREAM, false, "CENTER")
    o.text:SetPoint("CENTER", o.plate, "CENTER", 0, 0)

    o.disc = art(o, "round.tga", "ARTWORK", 3, { 0.1, 0.08, 0.05 })
    o.disc:SetSize(21, 21)
    o.disc:SetPoint("CENTER", icon, "TOPLEFT", 1, -1)
    o.ring = art(o, "roundline.tga", "ARTWORK", 4, GOLD)
    o.ring:SetAllPoints(o.disc)
    o.order = words(o, 13, CREAM, false, "CENTER")
    o.order:SetPoint("CENTER", o.disc, "CENTER", 0, 0)
    -- a tick for an entry that is learned already
    o.check = o:CreateTexture(nil, "OVERLAY", nil, 3)
    o.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    o.check:SetSize(18, 18)
    o.check:SetPoint("CENTER", o.disc)

    o:SetScript("OnEnter", overlayTip)
    o:SetScript("OnLeave", overlayLeave)
    o:SetScript("OnClick", function(self, mouse)
        if P.Sync then P.Sync() end
        local id = nodeOf(self.btn)
        if not id then return end
        if mouse == "RightButton" then P.RemoveNode(id) else P.Add(id) end
        if GameTooltip:IsOwned(self) then overlayTip(self) end
    end)
    overlays[btn] = o
    return o
end

-- Which spec group the window shows now (its Primary / Secondary tabs).
local function syncGroup()
    local tab = tfFrame and tfFrame.GetTab and call(tfFrame.GetTab, tfFrame)
    local group
    if tab ~= nil and tab == tfFrame.primarySpecTabID then group = 1
    elseif tab ~= nil and tab == tfFrame.secondarySpecTabID then group = 2 end
    if group == viewing then return false end
    viewing, model, dirty = group, nil, true
    return true
end

P.Sync = syncGroup

-- what the plan says about each talent: { order, pending (points still to take), bad, next }
local function marksOf(groups)
    local at, nextSeen = {}, false
    for i, g in ipairs(groups) do
        local mark = at[g.node]
        if not mark then
            mark = { order = i, pending = 0 }
            at[g.node] = mark
        end
        local left = g.count - g.done
        if left > 0 then
            -- (the number is that of its first entry with something still to take)
            if mark.pending == 0 then mark.order = i end
            mark.pending = mark.pending + left
            if not nextSeen and not g.bad then mark.next, nextSeen = true, true end
        end
        if g.bad then mark.bad = true end
    end
    return at
end

-- The window makes room for the column. The game centres it as if the column were not there, so rather than shrink
-- it until both halves fit, it slides left by what would leave the screen and shrinks only when both cannot fit.
local moved = nil -- where the game had the window before we slid it

local function makeRoom(width)
    local window = _G.PlayerSpellsFrame
    if not window then return end
    if UI.Skin then UI.Skin.Extend(window, width) end
    if InCombatLockdown and InCombatLockdown() then return end
    if width == 0 then
        if moved then
            window:ClearAllPoints()
            window:SetPoint((table.unpack or unpack)(moved))
            moved = nil
        end
        if _G.UIPanelUpdateScaleForFit then pcall(UIPanelUpdateScaleForFit, window, FIT_WIDTH, FIT_HEIGHT) end
        return
    end
    local screen, high = UIParent:GetWidth(), UIParent:GetHeight()
    local w, h = window:GetWidth(), window:GetHeight()
    if not (screen and w and screen > 0 and w > 0 and h > 0) then return end
    local scale = math.min(1, screen / (w + width + EDGE), high / (h + FIT_HEIGHT))
    if math.abs(window:GetScale() - scale) > 0.001 then window:SetScale(scale) end
    local left, top = window:GetLeft(), window:GetTop()
    if not (left and top) then return end
    -- (in the window's own units)
    local over = left + w + width - screen / scale
    if over > 0.5 then
        moved = moved or { window:GetPoint(1) }
        window:ClearAllPoints()
        window:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", math.max(EDGE / 2, left - over), top)
    end
end

local function drawMark(o, id, mark, have)
    local shown = mark ~= nil and enabled()
    local pending = shown and mark.pending > 0
    local edge = shown and mark.bad and RED or (hot == id or shown and mark.next) and CREAM or GOLD
    o.rim:SetShown(shown or hot == id)
    o.rim:SetVertexColor(edge[1], edge[2], edge[3], 1)
    o.glow:SetShown(hot == id or (pending and mark.next) or false)
    o.plate:SetShown(pending); o.line:SetShown(pending); o.text:SetShown(pending)
    o.disc:SetShown(shown); o.ring:SetShown(shown)
    o.order:SetShown(pending)
    o.check:SetShown(shown and not pending)
    if pending then
        o.text:SetText(have .. " \194\187 " .. (have + mark.pending))
        -- (a blocked entry gets "!" too: not only a red rim)
        o.order:SetText(mark.bad and "!" or tostring(mark.order))
    end
end

local function refreshOverlays()
    -- (the game places its window anew when other windows open beside it)
    if planning then makeRoom(WIDTH) end
    if syncGroup() and frame and frame:IsShown() then P.Repaint() end
    if dirty or not result then
        result = P.Simulate(current().steps) or {}
        dirty = false
    end
    local at = marksOf(P.Groups(result))
    local m = getModel()
    local touched = {}
    eachButton(function(btn, id)
        local o = overlays[btn] or makeOverlay(btn)
        touched[btn] = true
        o:SetParent(btn:GetParent() or tfFrame)
        o:ClearAllPoints()
        o:SetAllPoints(btn)
        o:SetFrameLevel(btn:GetFrameLevel() + 8)
        o:EnableMouse(planning)
        o.glow:SetSize(btn:GetWidth() * 2, btn:GetHeight() * 2)
        drawMark(o, id, at[id], at[id] and m and liveRank(m.cid, id) or 0)
        o:Show()
    end)
    for btn, o in pairs(overlays) do
        if not touched[btn] then o:Hide() end
    end
end

function P.Planning()
    return planning and enabled() and true or false
end

-- In plan mode: the points each tree has with the whole plan taken ({ [tree] = points }), for its head.
function P.Totals()
    if not (planning and enabled()) then return nil end
    local m = getModel()
    if not m then return nil end
    local totals = {}
    for id, n in pairs(m.nodes) do totals[n.tab] = (totals[n.tab] or 0) + liveRank(m.cid, id) end
    for _, s in ipairs(P.Simulate(current().steps) or {}) do
        if s.state == "ok" then
            local tab = m.nodes[s.node].tab
            totals[tab] = totals[tab] + 1
        end
    end
    return totals
end

local function rowHover(r, on)
    -- (over one of its own small buttons the row is still the one pointed at)
    on = on or (r.IsMouseOver and r:IsMouseOver()) or false
    r.hover:SetShown(on)
    r.rank:SetAlpha(on and 0 or 1)
    for _, b in ipairs(r.tools) do b:SetAlpha(on and 1 or 0) end
    local node = on and r.node or nil
    if hot ~= node then
        hot = node
        refreshOverlays()
    end
    if on then
        GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
        GameTooltip:SetText(L.TP_TIP_REMOVE, 1, 1, 1)
        GameTooltip:Show()
    else
        GameTooltip:Hide()
    end
end

-- up, down or out: small marks that show on the row pointed at
local function rowTool(r, x, mark, onClick)
    local b = CreateFrame("Button", nil, r)
    b:SetSize(18, ROW - 16)
    b:SetPoint("RIGHT", r, "RIGHT", x, 0)
    if mark == "x" then
        local cross = words(b, 17, TEXT, false, "CENTER")
        cross:SetPoint("CENTER")
        cross:SetText("\195\151")
    else
        local chevron = Painted.chevron(b, mark == "up", CREAM)
        chevron:SetPoint("CENTER")
    end
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function() rowHover(r, true) end)
    b:SetScript("OnLeave", function() rowHover(r, false) end)
    b:SetAlpha(0)
    return b
end

local function makeRow(i)
    local r = CreateFrame("Button", nil, content)
    r:SetHeight(ROW)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.next = art(r, "stroke.tga", "BACKGROUND", 0, { 0.9, 0.65, 0.24 }, 0.32)
    r.next:SetPoint("TOPLEFT", -8, 4)
    r.next:SetPoint("BOTTOMRIGHT", 8, -4)
    r.hover = r:CreateTexture(nil, "BACKGROUND", nil, 1)
    r.hover:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.1)
    r.hover:SetAllPoints()
    r.hover:Hide()
    r.hair = r:CreateTexture(nil, "BORDER")
    r.hair:SetColorTexture(1, 0.94, 0.82, 0.07)
    r.hair:SetPoint("BOTTOMLEFT", 70, 0)
    r.hair:SetPoint("BOTTOMRIGHT", -4, 0)
    r.hair:SetHeight(1)

    r.number = words(r, 13, GOLD, false, "CENTER")
    r.number:SetPoint("CENTER", r, "LEFT", 13, 0)
    r.done = r:CreateTexture(nil, "ARTWORK")
    r.done:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    r.done:SetSize(18, 18)
    r.done:SetPoint("CENTER", r, "LEFT", 13, 0)
    r.rim = slice(r, "round.tga", 9, "ARTWORK", 0, GOLD)
    r.rim:SetSize(34, 34)
    r.rim:SetPoint("LEFT", 26, 0)
    r.icon = r:CreateTexture(nil, "ARTWORK", nil, 1)
    r.icon:SetSize(30, 30)
    r.icon:SetPoint("CENTER", r.rim)
    r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    r.rank = words(r, 13, TEXT, false, "RIGHT")
    r.rank:SetPoint("RIGHT", r, "RIGHT", -8, 0)
    r.name = words(r, 14, CREAM)
    r.name:SetPoint("TOPLEFT", 70, -7)
    r.name:SetPoint("RIGHT", r, "RIGHT", -62, 0)
    r.sub = words(r, 12, SUB)
    r.sub:SetPoint("TOPLEFT", 70, -26)
    r.sub:SetPoint("RIGHT", r, "RIGHT", -62, 0)

    r.tools = {
        rowTool(r, -42, "up", function() P.MoveGroup(r.at, -1) end),
        rowTool(r, -23, "down", function() P.MoveGroup(r.at, 1) end),
        rowTool(r, -4, "x", function() P.Remove(r.last) end),
    }
    r:SetScript("OnClick", function(self, mouse)
        if mouse == "RightButton" then P.Remove(self.last) end
    end)
    r:SetScript("OnEnter", function(self) rowHover(self, true) end)
    r:SetScript("OnLeave", function(self) rowHover(self, false) end)
    rows[i] = r
    return r
end

local function levels(g)
    return g.from == g.to and L.TP_LEVEL:format(g.from) or L.TP_LEVELS:format(g.from, g.to)
end

local function fillRow(r, g, i, count, m, isNext, free)
    local n = m and m.nodes[g.node]
    local done = g.done == g.count
    r.at, r.index, r.last, r.node = i, g.first, g.last, g.node
    r.number:SetText(i)
    r.number:SetShown(not done)
    r.done:SetShown(done)
    r.icon:SetTexture(n and n.icon or nil)
    r.icon:SetDesaturated(done)
    local rim = g.bad and RED or done and MUTED or GOLD
    r.rim:SetVertexColor(rim[1], rim[2], rim[3], 1)
    r.name:SetText(n and n.name or "?")
    Painted.color(r.name, g.bad and RED or done and MUTED or isNext and CREAM or TEXT)
    local now = isNext and math.min(free, g.count - g.done) or 0
    r.sub:SetText(now > 0 and L.TP_NEXT_NOW:format(now) or levels(g))
    Painted.color(r.sub, now > 0 and CREAM or SUB)
    r.rank:SetText(g.rank and g.max and (g.rank .. "/" .. g.max) or "")
    Painted.color(r.rank, done and MUTED or TEXT)
    r.next:SetShown(isNext)
    r.tools[1]:SetShown(i > 1)
    r.tools[2]:SetShown(i < count)
    r:Show()
end

local function repaintPanel()
    if not (frame and frame:IsShown()) then return end
    local m = getModel()
    local p, b = current()
    result = P.Simulate(p.steps) or {}
    dirty = false
    head.text:SetText(p.name .. (#b.list > 1 and ("  " .. b.active .. "/" .. #b.list) or ""))
    local groups = P.Groups(result)
    local free = m and unspent(m) or 0
    local nextAt, done = nil, 0
    for i, g in ipairs(groups) do
        done = done + g.done
        if not nextAt and g.done < g.count and not g.bad then nextAt = i end
    end
    for i, g in ipairs(groups) do
        local r = rows[i] or makeRow(i)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(i - 1) * ROW)
        r:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -(i - 1) * ROW)
        fillRow(r, g, i, #groups, m, i == nextAt, free)
    end
    for i = #groups + 1, #rows do rows[i]:Hide() end
    content:SetHeight(math.max(1, #groups * ROW))
    -- (a shorter list must pull the view back; the scroll frame refreshes its range only on demand)
    if list.UpdateScrollChildRect then list:UpdateScrollChildRect() end
    list:SetVerticalScroll(math.max(0, math.min(list:GetVerticalScroll(),
        math.max(0, content:GetHeight() - list:GetHeight()))))
    frame.empty:SetShown(#groups == 0)
    if halted then
        frame.count:SetText(L.TP_PAUSED:format(halted))
        Painted.color(frame.count, RED)
    else
        frame.count:SetText(L.TP_COUNT:format(done, #result))
        Painted.color(frame.count, SUB)
    end
    frame.learn:SetOff(nextAt == nil)
end

local function autoOrder()
    local dropped = P.AutoOrder()
    if dropped > 0 then say(L.TP_DROPPED:format(dropped)) end
end

local function showMenu(owner)
    local b = book()
    if _G.MenuUtil and MenuUtil.CreateContextMenu then
        MenuUtil.CreateContextMenu(owner, function(_, root)
            for i, preset in ipairs(b.list) do
                root:CreateRadio(preset.name, function() return book().active == i end, function() P.Select(i) end)
            end
            root:CreateDivider()
            root:CreateButton(L.TP_AUTO_ORDER, autoOrder)
            root:CreateButton(L.TP_CLEAR, function() Popup.Show("MONRAUI_TALENT_CLEAR") end)
            root:CreateDivider()
            root:CreateButton(L.TP_NEW, function() Popup.Show("MONRAUI_TALENT_NEW") end)
            root:CreateButton(L.TP_RENAME, function() Popup.Show("MONRAUI_TALENT_RENAME") end)
            root:CreateButton(L.TP_DUPLICATE, function() P.Duplicate() end)
            root:CreateButton(L.TP_COPY_OTHER, function() P.CopyToOtherSpec() end)
            if #b.list > 1 then root:CreateButton(L.TP_DELETE, function() Popup.Show("MONRAUI_TALENT_DELETE") end) end
        end)
    else
        -- (no menus: a click goes to the next preset)
        P.Select(b.active % #b.list + 1)
    end
end

local function padControl(window)
    local pad = _G.MonraGamepad
    if not (pad and pad.AttachNav) then return end
    C_Timer.After(0, function()
        local opts = { auto = true, beside = true }
        if pad.CreatePromptBar then
            opts.promptBar = pad.CreatePromptBar(window, { { key = "A", label = "Select" },
                { key = "X", label = "Right-click" }, { key = "LT/RT", label = "Scroll" },
                { key = "B", label = "Back" } }, { height = 24, below = true })
        end
        window.gamepadNav = pad.AttachNav(window, opts)
    end)
end

-- the preset's name on a stroke of gold; a click opens the menu
local function buildHead()
    head = CreateFrame("Button", nil, frame)
    head:SetPoint("TOPLEFT", 8, -4)
    head:SetPoint("TOPRIGHT", -12, -4)
    head:SetHeight(28)
    local stroke = art(head, "stroke.tga", "BACKGROUND", 0, { 0.9, 0.65, 0.24 }, 0.45)
    stroke:SetPoint("TOPLEFT", -22, 3)
    stroke:SetPoint("BOTTOMRIGHT", -20, -3)
    head.text = words(head, 16, CREAM, true)
    head.text:SetPoint("LEFT", 6, 0)
    head.mark = Painted.chevron(head, false, CREAM)
    head.mark:SetPoint("RIGHT", -6, 0)
    head.text:SetPoint("RIGHT", head.mark, "LEFT", -6, 0)
    head:SetScript("OnClick", showMenu)
    head:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(L.TP_PRESETS_TIP, 1, 1, 1, 1, true)
    end)
    head:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function buildList()
    local ink = art(frame, "ink.tga", "BACKGROUND", 0, nil, 0.8)
    ink:SetPoint("TOPLEFT", -10, 0)
    ink:SetPoint("BOTTOMRIGHT", 0, 90)
    list = CreateFrame("ScrollFrame", nil, frame)
    list:SetPoint("TOPLEFT", 8, -56)
    list:SetPoint("BOTTOMRIGHT", -12, 96)
    content = CreateFrame("Frame", nil, list)
    content:SetSize(WIDTH - 20, 1)
    list:SetScrollChild(content)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(self, delta)
        local range = math.max(0, content:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.max(0, math.min(range, self:GetVerticalScroll() - delta * ROW)))
    end)
    frame.empty = words(list, 12, TEXT, false, "CENTER")
    frame.empty:SetPoint("TOPLEFT", 16, -16)
    frame.empty:SetPoint("TOPRIGHT", -16, -16)
    frame.empty:SetWordWrap(true)
    frame.empty:SetText(L.TP_EMPTY)
    frame.count = words(frame, 12, SUB)
    frame.count:SetPoint("TOPLEFT", 14, -36)
    frame.count:SetPoint("RIGHT", frame, "RIGHT", -12, 0)
end

local function paintAuto(toggle)
    local on = settings().talentAutoLearn and true or false
    toggle.tick:SetShown(on)
    Painted.color(toggle.label, on and CREAM or TEXT)
end

-- "Spend points by itself": in the column while planning, at the window's foot otherwise. A plain button with its
-- own box and tick: a game CheckButton here would be dressed by the window's skin.
local function autoToggle(parent)
    local auto = CreateFrame("Button", nil, parent)
    auto:SetSize(22, 22)
    local back = slice(auto, "box4.tga", 6, "BACKGROUND", 0, { 0.09, 0.078, 0.07 }, 0.85)
    back:SetAllPoints()
    local box = slice(auto, "box4line.tga", 6, "BORDER", 0, GOLD)
    box:SetAllPoints()
    auto.tick = auto:CreateTexture(nil, "ARTWORK")
    auto.tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    auto.tick:SetSize(26, 26)
    auto.tick:SetPoint("CENTER")
    auto.label = words(auto, 14, TEXT)
    auto.label:SetPoint("LEFT", auto, "RIGHT", 8, 0)
    auto.label:SetText(L.OPT_TALENT_AUTO)
    auto:SetHitRectInsets(0, -200, -2, -2) -- the words are part of the box
    auto:SetScript("OnClick", function()
        settings().talentAutoLearn = not settings().talentAutoLearn
        P.Update()
        queueAuto()
        P.Repaint()
    end)
    auto:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
        GameTooltip:SetText(L.OPT_TALENT_AUTO, 1, 1, 1)
        GameTooltip:AddLine(L.QT_TALENT_AUTO, 1, 0.82, 0, true)
        GameTooltip:Show()
    end)
    auto:SetScript("OnLeave", function() GameTooltip:Hide() end)
    paintAuto(auto)
    return auto
end

local function buildFooter()
    -- (the same option as in the options window, where it can be seen)
    frame.auto = autoToggle(frame)
    frame.auto:SetPoint("BOTTOMLEFT", 10, 60)

    -- (the panel's height follows the window: the buttons hang from its foot)
    local foot = CreateFrame("Frame", nil, frame)
    foot:SetPoint("BOTTOMLEFT", 8, 12)
    foot:SetSize(WIDTH - 20, 38)
    frame.learn = Painted.button(foot, 0, 0, WIDTH - 72, 38, L.TP_LEARN,
        { main = true, size = 15, click = function() P.Learn(false) end })
    frame.learn:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L.TP_LEARN_TIP, 1, 1, 1, 1, true)
    end)
    frame.learn:HookScript("OnLeave", function() GameTooltip:Hide() end)
    frame.more = Painted.button(foot, WIDTH - 66, 0, 46, 38, "...", { size = 20, click = showMenu })
end

local function buildPanel()
    if frame then return end
    -- (a child of the window: it scales and hides with it)
    frame = CreateFrame("Frame", "MonraUITalentPlanPanel", _G.PlayerSpellsFrame or tfFrame)
    frame:SetWidth(WIDTH)
    frame:EnableMouse(true)
    frame:Hide()
    buildHead()
    buildList()
    buildFooter()
    frame:SetScript("OnHide", function() hot = nil end)
    padControl(frame)
end

function P.ShowPanel()
    buildPanel()
    local window = _G.PlayerSpellsFrame or tfFrame
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", window, "TOPRIGHT", 0, -44)
    frame:SetPoint("BOTTOMLEFT", window, "BOTTOMRIGHT", 0, 0)
    paintAuto(frame.auto)
    makeRoom(WIDTH)
    frame:Show()
    repaintPanel()
end

local function setPlanning(on)
    local was = planning
    planning = on and enabled() and true or false
    if button then button:SetMain(planning) end
    if corner then corner:SetShown(not planning and enabled()) end
    if planning then
        P.ShowPanel()
    elseif frame then
        frame:Hide()
        if was then makeRoom(0) end
    end
    dirty = true
    if tfFrame and tfFrame:IsShown() then refreshOverlays() end
end

function P.Repaint()
    if corner then paintAuto(corner) end
    if frame then paintAuto(frame.auto) end
    if frame and frame:IsShown() then repaintPanel() end
    if tfFrame and tfFrame:IsShown() then dirty = true; refreshOverlays() end
end

function P.Hide()
    setPlanning(false)
    for _, o in pairs(overlays) do o:Hide() end
    if button then button:Hide() end
    if corner then corner:Hide() end
end

function P.Show()
    if not (tfFrame and tfFrame:IsShown() and enabled()) then return end
    if button then button:Show() end
    if corner then
        corner:SetShown(not planning)
        paintAuto(corner)
    end
    refreshOverlays()
end

local function inspecting()
    local outer = _G.PlayerSpellsFrame
    return outer and outer.IsInspecting and outer:IsInspecting()
end

local function makeButton()
    local outer = _G.PlayerSpellsFrame
    -- (on the window itself, above its title bar: on the talents page it would sit under it)
    local owner = outer or tfFrame
    button = Painted.button(owner, 0, 0, 92, 30, L.TP_BUTTON, { size = 14, click = function()
        setPlanning(not planning)
        -- (only the player's own click spends right away: the other ways out of plan mode close or change the window)
        if not planning then leftPlan = true; queueAuto() end
    end })
    _G.MonraUITalentPlanButton = button
    button:SetFrameStrata("HIGH")
    button:SetFrameLevel(owner:GetFrameLevel() + 50)
    button:ClearAllPoints()
    -- (left of the window's close button, and of other planners' buttons there)
    local anchor = _G.TalentPlannerModernToggleButton
    anchor = (anchor and anchor:IsShown() and anchor) or (outer and (_G.PlayerSpellsFrameCloseButton or outer.CloseButton))
    if anchor then button:SetPoint("RIGHT", anchor, "LEFT", -8, 0)
    else button:SetPoint("TOPRIGHT", tfFrame, "TOPRIGHT", -30, -6) end
    button:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(L.TP_BUTTON, 1, 1, 1)
        GameTooltip:AddLine(L.TP_BUTTON_TIP, 1, 0.82, 0, true)
        GameTooltip:Show()
    end)
    button:HookScript("OnLeave", function() GameTooltip:Hide() end)

    corner = autoToggle(owner)
    corner:SetFrameStrata("HIGH")
    corner:SetFrameLevel(owner:GetFrameLevel() + 50)
    corner:SetPoint("BOTTOMLEFT", tfFrame, "BOTTOMLEFT", 36, 30)
end

local function opened()
    if not enabled() or inspecting() then
        P.Hide()
        return
    end
    if not button then makeButton() end
    button:Show()
    corner:SetShown(not planning)
    paintAuto(corner)
    dirty = true
    refreshOverlays()
end

local function hook()
    if tfFrame then return true end
    local outer = _G.PlayerSpellsFrame
    local tf = outer and outer.TalentsFrame
    if not (tf and tf.HookScript) then return false end
    tfFrame = tf
    tf:HookScript("OnShow", opened)
    tf:HookScript("OnHide", function()
        viewing, model, dirty = nil, nil, true
        setPlanning(false)
        if button then button:Hide() end
        if corner then corner:Hide() end
        queueAuto()
    end)
    -- (closed: the game places the window anew the next time, so the remembered place is stale)
    if outer.HookScript then outer:HookScript("OnHide", function() moved = nil end) end
    driver = CreateFrame("Frame", nil, tf)
    local acc = 0
    driver:SetScript("OnUpdate", function(_, elapsed)
        acc = acc + elapsed
        if acc < 0.25 then return end
        acc = 0
        -- (plan mode left during a fight: the window goes back once it is over)
        if moved and not planning then makeRoom(0) end
        if enabled() and not inspecting() then
            refreshOverlays()
        elseif planning or button and button:IsShown() then
            -- (someone else's talents are shown: no planning over them)
            P.Hide()
        elseif enabled() and button and not button:IsShown() and tfFrame:IsShown() then
            P.Show()
        end
    end)
    if tf:IsShown() then opened() end
    return true
end

local function popupText(self)
    local box = self.EditBox or self.editBox
    return box and box:GetText() or ""
end
local function namePopup(text, accept, initial)
    return { text = text, button1 = ACCEPT or "OK", button2 = CANCEL or "Cancel", hasEditBox = 1, maxLetters = 40,
        timeout = 0, whileDead = 1, hideOnEscape = 1, preferredIndex = 3,
        OnShow = function(self)
            local box = self.EditBox or self.editBox
            if box then box:SetText(initial and initial() or ""); box:HighlightText() end
        end,
        OnAccept = function(self) accept(popupText(self)) end,
        EditBoxOnEnterPressed = function(box)
            local parent = box:GetParent()
            accept(box:GetText())
            parent:Hide()
        end }
end
Popup.Dialogs["MONRAUI_TALENT_NEW"] = namePopup(L.TP_NEW_ASK, function(name)
    P.New(name ~= "" and name or nil)
end)
Popup.Dialogs["MONRAUI_TALENT_RENAME"] = namePopup(L.TP_RENAME_ASK, function(name) P.Rename(name) end,
    function() return current().name end)
Popup.Dialogs["MONRAUI_TALENT_CLEAR"] = { text = L.TP_CLEAR_ASK, button1 = YES or "Yes", button2 = NO or "No",
    timeout = 0, whileDead = 1, hideOnEscape = 1, preferredIndex = 3, OnAccept = function() P.Clear() end }
Popup.Dialogs["MONRAUI_TALENT_DELETE"] = { text = L.TP_DELETE_ASK, button1 = YES or "Yes", button2 = NO or "No",
    timeout = 0, whileDead = 1, hideOnEscape = 1, preferredIndex = 3, OnAccept = function() P.Delete() end }

-- The plans and switches set while the plan was part of Quest Buddy, taken over once.
local function takeOver()
    -- (a Quest Buddy that still has the planner goes on changing these: copied only once it is gone, or an old
    -- plan would later be spent by itself)
    if StaticPopupDialogs and StaticPopupDialogs["QTP_TALENT_NEW"] then return end
    local db = settings()
    local old = type(_G.QuestTrackerProDB) == "table" and _G.QuestTrackerProDB.quests
    if db.talentFromQuestBuddy or type(old) ~= "table" then return end
    db.talentFromQuestBuddy = true
    if type(old.talentPlan) == "boolean" then db.talentPlan = old.talentPlan end
    if type(old.talentAutoLearn) == "boolean" then db.talentAutoLearn = old.talentAutoLearn end
    if type(old.talentPlans) ~= "table" then return end
    db.talentPlans = db.talentPlans or {}
    for key, plans in pairs(old.talentPlans) do
        if not db.talentPlans[key] then db.talentPlans[key] = CopyTable(plans) end
    end
end
P.TakeOver = takeOver

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function(self, event)
    -- (Quest Buddy's saved plans are in by now)
    if event == "PLAYER_LOGIN" then takeOver() end
    if hook() and event == "PLAYER_LOGIN" then self:UnregisterAllEvents() end
end)
hook()

-- For Quest Buddy's level up card.
MonraUITalentPlan = {
    Recent = function(age)
        if not enabled() then return {}, true end
        return P.Recent(age)
    end,
    Next = function()
        if enabled() then return P.Next() end
    end,
    OnLearned = function(fn) listeners[#listeners + 1] = fn end,
}

UI.HubPage(function(api, parent)
    local C = UI.HubControls(api, parent)
    api.SettingsPanel:GetLayout(parent):AddInitializer(api.CreateSettingsListSectionHeaderInitializer(L.OPT_TALENT_PLAN))
    C.check("talentPlan", L.OPT_TALENT_PLAN, function() return settings().talentPlan ~= false end, function(on)
        settings().talentPlan = on
        P.Update()
    end, L.QT_TALENT_PLAN)
    C.check("talentAutoLearn", L.OPT_TALENT_AUTO, function() return settings().talentAutoLearn and true or false end,
        function(on)
            settings().talentAutoLearn = on
            P.Update()
        end, L.QT_TALENT_AUTO)
end)
