-- Spell Rank Checker: scans action bar slots for spells where a higher rank is already known in the spellbook.
-- Read-only and zero taint; reports politely when downranked spells are found (silent when everything is up to date).
local UI = MonraUI.UI

local Ranks = {}
UI.SpellRanks = Ranks

local MAX_SLOTS = 180
local pending = false
local timer

local function rankNumber(subName)
    if UI.Secret(subName) or type(subName) ~= "string" then return nil end
    if subName:find("%", 1, true) then return nil end
    return tonumber(subName:match("(%d+)"))
end

-- Returns map: spellName -> { rank = highestRank, spellID = id, subName = text }
function Ranks.HighestKnown()
    local best = {}
    local function consider(name, subName, spellID)
        if UI.Secret(name) or UI.Secret(subName) or UI.Secret(spellID) then return end
        local r = rankNumber(subName)
        if not name or not r then return end
        local cur = best[name]
        if not cur or r > cur.rank then
            best[name] = { rank = r, spellID = spellID, subName = subName }
        end
    end

    local book = _G.C_SpellBook
    if book and book.GetNumSpellBookSkillLines and book.GetSpellBookSkillLineInfo and book.GetSpellBookItemInfo then
        local bank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0
        local spellType = Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Spell
        local lines = book.GetNumSpellBookSkillLines() or 0
        for line = 1, lines do
            local info = book.GetSpellBookSkillLineInfo(line)
            if info and (not info.offSpecID or info.offSpecID == 0) then
                local start = (info.itemIndexOffset or 0) + 1
                local finish = (info.itemIndexOffset or 0) + (info.numSpellBookItems or 0)
                for idx = start, finish do
                    local item = book.GetSpellBookItemInfo(idx, bank)
                    if item and (not spellType or item.itemType == spellType) and not item.isPassive then
                        local sub = item.subName
                        if (type(sub) == "nil" or (not UI.Secret(sub) and sub == ""))
                            and type(item.spellID) ~= "nil" and not UI.Secret(item.spellID)
                            and C_Spell and C_Spell.GetSpellSubtext then
                            sub = C_Spell.GetSpellSubtext(item.spellID)
                        end
                        consider(item.name, sub, item.spellID)
                    end
                end
            end
        end
    elseif GetNumSpellTabs and GetSpellTabInfo and GetSpellBookItemName then
        for tab = 1, GetNumSpellTabs() or 0 do
            local _, _, offset, num, _, offspecID = GetSpellTabInfo(tab)
            if not offspecID or offspecID == 0 then
                for idx = (offset or 0) + 1, (offset or 0) + (num or 0) do
                    local itemType = GetSpellBookItemInfo and GetSpellBookItemInfo(idx, "spell") or "SPELL"
                    local passive = IsPassiveSpell and IsPassiveSpell(idx, "spell") or false
                    if not UI.Secret(itemType) and itemType == "SPELL" and not passive then
                        local name, sub = GetSpellBookItemName(idx, "spell")
                        consider(name, sub, nil)
                    end
                end
            end
        end
    end
    return best
end

local function spellInfo(id)
    if not id then return nil, nil end
    if C_Spell and C_Spell.GetSpellName then
        local name = C_Spell.GetSpellName(id)
        local sub = C_Spell.GetSpellSubtext and C_Spell.GetSpellSubtext(id) or nil
        return name, sub
    end
    if GetSpellInfo then
        local name, sub = GetSpellInfo(id)
        return name, sub
    end
    return nil, nil
end

-- Returns list of { slot, name, currentRank, bestRank, spellID, bestSpellID }.
function Ranks.Scan()
    if not (HasAction and GetActionInfo) then return {} end
    local best = Ranks.HighestKnown()
    local found = {}
    for slot = 1, MAX_SLOTS do
        if HasAction(slot) then
            local kind, id = GetActionInfo(slot)
            if type(kind) ~= "nil" and not UI.Secret(kind) and kind == "spell"
                and type(id) ~= "nil" and not UI.Secret(id) then
                local name, sub = spellInfo(id)
                if not UI.Secret(name) and not UI.Secret(sub) then
                    local cur = rankNumber(sub)
                    local known = name and best[name] or nil
                    if cur and known and known.rank > cur then
                        found[#found + 1] = {
                            slot = slot,
                            name = name,
                            currentRank = cur,
                            bestRank = known.rank,
                            spellID = id,
                            bestSpellID = known.spellID,
                        }
                    end
                end
            end
        end
    end
    return found
end

function Ranks.AutoEnabled()
    return UI.DB().spellRankCheck ~= false
end

function Ranks.SetAutoEnabled(on)
    UI.DB().spellRankCheck = on and true or false
end

function Ranks.Report(quiet)
    local out = Ranks.Scan()
    -- the automatic check says a thing once per character, not at every loading screen
    local db = UI.DB()
    db.spellRankSaid = db.spellRankSaid or {}
    local who = tostring(UnitName and UnitName("player") or "?") .. "-" .. tostring(GetRealmName and GetRealmName() or "?")
    if #out == 0 then
        db.spellRankSaid[who] = nil
        if not quiet then UI.Say("All spells on your bars are at the highest known rank.") end
        return out
    end
    local seen, parts = {}, {}
    for _, entry in ipairs(out) do
        local key = entry.name .. ":" .. entry.currentRank
        if not seen[key] then
            seen[key] = true
            parts[#parts + 1] = string.format("%s (R%d -> R%d, slot %d)",
                entry.name, entry.currentRank, entry.bestRank, entry.slot)
        end
    end
    local line = table.concat(parts, ", ")
    if quiet and db.spellRankSaid[who] == line then return out end
    db.spellRankSaid[who] = line
    UI.Say("Lower spell ranks on bars: " .. line)
    return out
end

local function scheduleCheck()
    if not Ranks.AutoEnabled() or not (C_Timer and C_Timer.NewTimer) then return end
    if InCombatLockdown() then
        pending = true
        return
    end
    if timer then timer:Cancel() end
    timer = C_Timer.NewTimer(3, function()
        timer = nil
        if InCombatLockdown() then
            pending = true
            return
        end
        Ranks.Report(true)
    end)
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("SPELLS_CHANGED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" then
        if pending then
            pending = false
            scheduleCheck()
        end
        return
    end
    scheduleCheck()
end)
