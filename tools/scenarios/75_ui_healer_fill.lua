-- "Fill in my heals": the class's known heals go on empty buttons only, each spell once, and targeting and the menu
-- move to Ctrl where a plain click now heals.
local sim = require("modules")

local names = { [2050] = "Lesser Heal", [2054] = "Heal", [2060] = "Greater Heal", [2061] = "Flash Heal",
    [139] = "Renew", [17] = "Power Word: Shield", [527] = "Dispel Magic" }
local db, pad = {}, { {}, {}, {}, {} }
local env = sim.environment({
    MonraUI = { UI = {
        DB = function() return db end,
        Module = function() end,
        Selector = { DB = function() return pad end },
    } },
    CreateFrame = function() return sim.blank() end,
    UnitClass = function() return "Priest", "PRIEST" end,
    C_Spell = { GetSpellName = function(id) return names[id] end },
})
sim.load("modules/MonraUIHealer/Healer.lua", env)
local Healer = env.MonraUI.UI.Healer

local known = { "Lesser Heal", "Renew", "Power Word: Shield" }
Healer.Spells = function()
    local list = {}
    for i, name in ipairs(known) do list[i] = { name = name, ranks = {} } end
    return list
end
Healer.DB = function()
    db.heal = db.heal or { clicks = {} }
    return db.heal
end

local heals = Healer.ClassHeals()
assert(heals.fast == "Lesser Heal" and heals.big == nil, "one spell serves one use")

local clicks = Healer.DB().clicks
clicks["3"] = { kind = "macro", name = "Mine" }
assert(Healer.FillMouse() == 2, "the fast heal and the shield are added")
assert(clicks["1"].name == "Lesser Heal" and clicks["shift-1"].name == "Power Word: Shield")
assert(clicks["3"].name == "Mine", "a button already set is left alone")
assert(clicks["ctrl-1"].kind == "target" and clicks["ctrl-2"] == nil, "targeting moves, the free right click stays")
assert(Healer.FillMouse() == 0, "nothing twice")

known = { "Lesser Heal", "Flash Heal", "Greater Heal", "Renew", "Dispel Magic" }
assert(Healer.FillPad() == 4)
assert(pad[1][1].name == "Flash Heal" and pad[1][2].name == "Greater Heal" and pad[1][3].name == "Renew")
assert(pad[2][1].name == "Dispel Magic" and pad[1][4] == nil)

-- a spell already on any button is not put on a second one
db.heal.clicks = { ["shift-wheelup"] = { kind = "spell", name = "Flash Heal" } }
db.heal.keys = { { spell = "Renew" } }
Healer.FillMouse()
for key, value in pairs(db.heal.clicks) do
    assert(value.name ~= "Flash Heal" or key == "shift-wheelup", "no second Flash Heal")
    assert(value.name ~= "Renew", "Renew is on a key already")
end

-- only spells for allies, and the healing per second read off their description
local all = { [1] = "Heal", [2] = "Renew", [3] = "Holy Nova", [4] = "Inner Fire", [5] = "New Blessing",
    [2054] = "Heal", [139] = "Renew", [15237] = "Holy Nova" }
local texts = { [1] = "Heal your target for 300 to 400.", [2] = "Heals the target of 45 damage over 15 sec.",
    [3] = "Causes 29 to 34 Holy damage to enemies and heals all party members for 54 to 66.",
    [4] = "Heals a friendly target for 93 to 107 and another 98 over 21 sec.",
    [5] = "Summons a Totem with 5 health that heals group members for 6 every 2 seconds." }
env.C_Spell = {
    GetSpellName = function(id) return all[id] end,
    SpellHasRange = function(id) return id == 5 end,
    GetSpellInfo = function(id) return { name = all[id], spellID = id, castTime = id == 1 and 2500 or 0 } end,
    GetSpellDescription = function(id) return texts[id] end,
    GetSpellPowerCost = function(id) return { { type = 0, cost = id == 1 and 155 or 30 } } end,
}
env.MonraUI.UI.Secret = function() return false end
sim.load("modules/MonraUIHealer/Spells.lua", env)
assert(Healer.Group("Heal", 1) == "heal" and Healer.Group("Inner Fire", 4) == nil, "no self buffs")
assert(Healer.Group("New Blessing", 5) == "other", "an unknown spell with a range is offered")
env.C_Spell.IsSpellHelpful = function() return false end
assert(Healer.Offered("Heal", 1) == "heal" and Healer.Offered("New Blessing", 5) == nil, "a listed spell needs no flag")
local hps, hpm = Healer.Numbers(1)
assert(hps == 140 and hpm == 2.3, "per second and per mana")
assert(Healer.Numbers(2) == 3 and Healer.Numbers(3) == 40)
-- the direct part alone per second, nothing for a ticking totem
all[6], all[7] = "Heal", "Heal"
texts[6], texts[7] = texts[4], texts[5]
all[8] = "Heal"
texts[8] = "Blasts the target, causing 204 to 220 Holy damage to an enemy, or 204 to 220 healing to an ally."
assert(Healer.Numbers(8) == 141, "the healing half of a spell that also harms")
assert(Healer.Numbers(6) == 67 and Healer.Numbers(7) == nil)
