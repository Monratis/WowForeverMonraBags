-- MonraBagSystem: upgrade arrows on gear tiles, asked from Pawn and GearQuest Forever, or from
-- Quest Tracker Pro while its own weights are the ones scoring.
-- Each addon keeps its own switch: Pawn's "bag upgrade advisor", GearQuest's "hide upgrade arrows" and Quest Tracker
-- Pro's "QTP scores on items".
local _, ns = ...

local IsSecret = ns.IsSecret

local Upgrades = {}
ns.Upgrades = Upgrades

-- Pawn answers per link and is the slow part, so its answers are kept until Pawn says its arrows are stale, gear
-- is swapped or the bags open again (Pawn does not always say so, e.g. after a swap in combat or at login).
local _pawnByLink = {}

function Upgrades.Forget()
    wipe(_pawnByLink)
end

-- Pawn's own verdict, whether or not its arrows are shown: true / false, or nil when it cannot answer yet (stats
-- not loaded or its time budget used up). A second result of true means it raised an error instead.
local function PawnVerdict(link)
    if type(PawnShouldItemLinkHaveUpgradeArrow) ~= "function" then return false end
    if not PawnIsInitialized then return nil end
    local known = _pawnByLink[link]
    if known ~= nil then return known end
    -- No level check: the arrow follows Pawn's tooltip, which calls gear for a later level an upgrade too.
    local ok, isUpgrade = pcall(PawnShouldItemLinkHaveUpgradeArrow, link, false)
    if not ok then return nil, true end
    if isUpgrade ~= nil then
        isUpgrade = isUpgrade == true
        _pawnByLink[link] = isUpgrade
    end
    return isUpgrade
end

-- What Pawn's arrow shows: its own switch turns it off.
local function PawnSays(link)
    if PawnIsInitialized and not (PawnCommon and PawnCommon.ShowBagUpgradeAdvisor) then return false end
    local verdict, failed = PawnVerdict(link)
    if failed then return false end
    return verdict
end

-- The same green "+N" GearQuest prints in the item tooltip: this piece against what is worn in its slot.
-- GearQuest caches the comparison by level band and worn gear, so asking per tile stays cheap.
local function GearQuestDelta(gq, data, link)
    local entry = data:EntryForItemLink(link)
    if not entry then return nil end
    if entry.itemId and gq.Equip and gq.Equip.ClassCanWearItem and not gq.Equip:ClassCanWearItem(entry.itemId) then
        return nil
    end
    local slotName, handKind
    if gq.Log and gq.Log.RankListContext then
        slotName, handKind = gq.Log:RankListContext(entry)
    elseif data.NormalizeSlotName then
        slotName = data:NormalizeSlotName(entry.slot)
    end
    local ctx = data:GearScoreContext(slotName, handKind)
    if not ctx or (entry.itemId and ctx.equippedIds and ctx.equippedIds[entry.itemId]) then return nil end
    return data:GearScoreArrowDelta(entry, ctx)
end

-- GearQuest's verdict: true / false, or nil when it cannot judge for this character right now.
local function GearQuestVerdict(link)
    local gq = _G.GearQuest
    local data = type(gq) == "table" and gq.Data
    if not (type(data) == "table" and data.EntryForItemLink and data.GearScoreContext and data.GearScoreArrowDelta) then
        return false
    end
    -- Simulation ranks gear for another class or level.
    if gq.IsPreviewEnabled and gq:IsPreviewEnabled() then return nil end
    local ok, delta = pcall(GearQuestDelta, gq, data, link)
    if not ok then return nil end
    return type(delta) == "number" and delta > 0
end

local function GearQuestSays(link)
    local settings = GearQuestForeverDB and GearQuestForeverDB.settings
    if settings and settings.hideUpgradeArrows then return false end
    return GearQuestVerdict(link) == true
end

local _qtpHeard = false

-- Quest Tracker Pro's API while its own weights score (they then stand in for Pawn's and GearQuest's arrows), and
-- whether its arrows are switched on; else nil.
local function OwnScoring()
    local api = _G.QuestTrackerProAPI
    if type(api) ~= "table" or type(api.UsesOwnScoring) ~= "function" then return nil end
    local ok, active, arrows = pcall(api.UsesOwnScoring)
    if not (ok and active) then return nil end
    return api, arrows
end

-- Its verdict, gear for a later level too like Pawn's: true / false, or nil when it cannot answer yet.
local function OwnVerdict(api, link)
    local ok, isUpgrade = pcall(api.IsUpgrade, link, true)
    if not ok then return false end
    return isUpgrade
end

-- The arrow (true / false / nil = not yet) of Pawn - or of Quest Tracker Pro in its place - and GearQuest's (true /
-- false) for one item link.
function Upgrades.Check(link)
    if type(link) ~= "string" or IsSecret(link) then return false, false end
    local api, arrows = OwnScoring()
    if api then
        if not arrows then return false, false end
        return OwnVerdict(api, link), false
    end
    return PawnSays(link), GearQuestSays(link)
end

-- For selling, not drawing: true only when an upgrade addon says so, whatever its arrow switches say. No answer is
-- not a yes. The second result is true when Pawn should be asked again soon.
function Upgrades.IsSureUpgrade(link)
    -- A secret link cannot be shown to either addon, so nothing is known about the item.
    if IsSecret(link) then return true, false end
    if type(link) ~= "string" then return false, false end
    if GearQuestVerdict(link) == true then return true, false end
    local api = OwnScoring()
    if api then
        local own = OwnVerdict(api, link)
        if own then return true, false end
        if own == nil then return false, true end
    end
    local pawn, failed = PawnVerdict(link)
    return pawn == true, pawn == nil and not failed
end

local _refreshQueued = false

local function RefreshWindows()
    _refreshQueued = false
    for _, window in ipairs({ ns.BagWindow, ns.BankWindow, ns.GuildBankWindow, ns.OfflineView }) do
        if window and window.RefreshIfShown then window.RefreshIfShown() end
    end
end

-- GearQuest rebuilds its rankings over a few frames after a spec or filter change, so repaint a moment later.
local function QueueRefresh()
    if _refreshQueued then return end
    _refreshQueued = true
    C_Timer.After(1, RefreshWindows)
end

-- The junk rules ask about gray and white gear too; when Pawn could not answer yet, they sort again a moment later.
Upgrades.RefreshSoon = QueueRefresh

local _gqHooked = false

-- A change of scoring, gear, level or talents in Quest Tracker Pro repaints the arrows.
function Upgrades.HookQuestTracker()
    local api = _G.QuestTrackerProAPI
    if _qtpHeard or type(api) ~= "table" or type(api.OnUpgradesChanged) ~= "function" then return end
    _qtpHeard = true
    pcall(api.OnUpgradesChanged, QueueRefresh)
end

function Upgrades.HookGearQuest()
    if _gqHooked then return end
    local indicator = type(_G.GearQuest) == "table" and _G.GearQuest.Indicator
    if type(indicator) ~= "table" then return end
    _gqHooked = true
    for _, method in ipairs({ "ScheduleRebuildCache", "ApplyArrowVisibility" }) do
        if type(indicator[method]) == "function" then
            hooksecurefunc(indicator, method, QueueRefresh)
        end
    end
end
