-- GearQuest's recommended enchant is written once on a comparison tooltip, not again under the finished card.
local sim = require("modules")

local texts = { "Dusky Bracers", "Recommended enchantment:" }
local module
local data = { TooltipShowsGearQuest = function() return false end } -- (rank lines off: it never finds itself)
local env = sim.environment({
    GearQuest = { Data = data, L = { ["Recommended enchantment:"] = "Recommended enchantment:" } },
    MonraUI = { UI = {
        STYLE = {}, Skin = { Frame = function() end },
        Secret = function() return false end,
        Module = function(_, fn) module = fn end,
    } },
})
for i = 1, 2 do
    env["ShoppingTooltip1TextLeft" .. i] = { GetText = function() return texts[i] end }
end
sim.load("modules/MonraUISystem/Tooltips.lua", env)
module()
module() -- (switched on again: answered for once)

local tip = { GetName = function() return "ShoppingTooltip1" end, NumLines = function() return #texts end }
assert(not data:TooltipShowsGearQuest(tip), "nothing of GearQuest's written yet: it may write")
tip.gqEnchantAdded = true
assert(data:TooltipShowsGearQuest(tip), "its enchant is there: not written again")
texts[2] = "46 Armor"
assert(not data:TooltipShowsGearQuest(tip), "rebuilt without it: it may write again")
