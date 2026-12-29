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
