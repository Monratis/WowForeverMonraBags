-- What a healer puts on a button: only what is cast on allies, grouped by what it is for, the trinkets worn, and
-- how much a heal gives per second and per point of mana.
local UI = MonraUI.UI
local Healer = UI.Healer

Healer.GROUPS = { { key = "heal", label = "Healing" }, { key = "cleanse", label = "Dispel and resurrection" },
    { key = "buff", label = "Buffs" }, { key = "other", label = "Other spells for allies" } }

-- rank 1 spell ids: only the name in the player's language is taken from them. Spells without a range (group heals,
-- totems, a healer's own cooldowns) are offered only because they are listed here.
local LISTS = {
    heal = { 2050, 2054, 2060, 2061, 139, 17, 596, 15237, 14751, -- priest
        635, 19750, 633, 20473, 20216, -- paladin
        5185, 774, 8936, 18562, 740, 17116, -- druid
        331, 8004, 1064, 16188, 5394 }, -- shaman
    cleanse = { 527, 528, 552, 2006, 4987, 1152, 7328, 2782, 2893, 8946, 20484, 526, 2870, 2008, 8166, 8170, 8143,
        475 },
    buff = { 1243, 21562, 14752, 27681, 976, 27683, 6346, 10060, 1706, -- priest
        19740, 19742, 20217, 1038, 19977, 20911, 25782, 25894, 25898, 25895, 25890, 25899, 1022, 1044, 6940, -- paladin
        1126, 21849, 467, 29166, -- druid
        546, 131, 5675, 16190, -- shaman
        1459, 23028, 604, 1008, 130, -- mage
        5697, 132 }, -- warlock
    -- put down beside the group rather than cast on one of it
    other = { 724 }, -- Lightwell
}

local groupOf
local function listed(name)
    if not groupOf then
        groupOf = {}
        for group, ids in pairs(LISTS) do
            for _, id in ipairs(ids) do
                local known = C_Spell.GetSpellName(id)
                if known then groupOf[known] = group end
            end
        end
    end
    return groupOf[name]
end

-- the group of a spell cast on allies, nil for one a healer has no button for (self buffs, auras, seals)
function Healer.Group(name, spellID)
    local group = listed(name)
    if group then return group end
    -- a spell the lists do not know counts when it reaches another: self buffs have no range
    if C_Spell.SpellHasRange and not C_Spell.SpellHasRange(spellID or name) then return nil end
    return "other"
end

-- offered on the buttons: a listed spell always (the game does not call every totem or well helpful),
-- any other only when it is helpful and reaches another
function Healer.Offered(name, spellID)
    if listed(name) then return listed(name) end
    if not C_Spell.IsSpellHelpful(spellID) then return nil end
    return Healer.Group(name, spellID)
end

-- worn trinkets that do something when used
function Healer.Trinkets()
    local list = {}
    for slot = 13, 14 do
        local id = GetInventoryItemID and GetInventoryItemID("player", slot)
        if id and C_Item and C_Item.GetItemSpell and C_Item.GetItemSpell(id) then
            list[#list + 1] = { kind = "item", name = "item:" .. id }
        end
    end
    return list
end

---------------------------------------------------------------------------
-- Healing per second and per mana, read off the spell's own description (English clients; else nothing is shown)
---------------------------------------------------------------------------
local GLOBAL_COOLDOWN = 1.5

-- direct: the middle of the range; over: the total of a heal over time and its seconds
local function amounts(text)
    text = text:gsub("(%d),(%d)", "%1%2")
    -- Holy Shock names the amount before the word: "... damage to an enemy, or 204 to 220 healing to an ally"
    local first, last = text:match("(%d+) to (%d+) healing")
    if first then return (first + last) / 2 end
    -- only what follows the word: a nova says what it deals to enemies first
    local from = text:find("[Hh]eal")
    if not from then return end
    text = text:sub(from)
    local low, high = text:match("(%d+) to (%d+)")
    local direct = low and (low + high) / 2
    local over, seconds = text:match("(%d+)[^%d%.]- over (%d+) sec")
    if not direct and not over then direct = tonumber(text:match("[Hh]eal%a*[^%d%.]- for (%d+)")) end
    return direct, tonumber(over), tonumber(seconds)
end

local MANA = 0

local function manaCost(id)
    local costs = C_Spell.GetSpellPowerCost and C_Spell.GetSpellPowerCost(id)
    if UI.Secret(costs) or not costs then return end
    for _, entry in ipairs(costs) do
        local kind, cost = entry.type, entry.cost
        if not UI.Secret(cost) and kind == MANA and cost and cost > 0 then return cost end
    end
end

-- spell: an id, or a name for the highest rank known. Healing per second (whole), then per mana (one decimal).
function Healer.Numbers(spell)
    local info = C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(spell)
    if not info or Healer.Group(info.name, info.spellID) ~= "heal" then return end
    local text = C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(info.spellID)
    if UI.Secret(text) or not text or UI.Secret(info.castTime) then return end
    -- totems and channels heal in ticks ("every 2 seconds"): one tick is not the spell's worth, so no number
    if text:find("every %d+ sec") then return end
    local direct, over, seconds = amounts(text)
    local time = math.max((info.castTime or 0) / 1000, GLOBAL_COOLDOWN)
    local total, rate = direct and direct + (over or 0) or over, nil
    if direct then
        -- what lands when the cast ends; the part that trickles in afterwards only counts for mana
        rate = direct / time
    elseif over and seconds and seconds > 0 then
        rate = over / seconds
    end
    if not rate then return end
    local cost = manaCost(info.spellID)
    return math.floor(rate + 0.5), cost and math.floor(total / cost * 10 + 0.5) / 10
end
