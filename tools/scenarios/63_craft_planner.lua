-- The levelling route and the shopping lists: held materials are used first, the cheaper point wins, and what was
-- bought but still waits in the mail is not listed to be bought again.
local sim = require("modules")

local held = {}
local db = {}
local UI = { DB = function() return db end }
local env = sim.environment({
    MonraUI = { UI = UI },
    C_Item = {
        GetItemCount = function(id) return held[id] or 0 end,
        GetItemNameByID = function(id) return "item " .. id end,
    },
    MonraAHData = { Price = function(id) return ({ [100] = 10, [200] = 12 })[id] end },
})
sim.load("modules/MonraUI/Shopping.lua", env)
sim.load("modules/MonraUICharacter/CraftData.lua", env)
sim.load("modules/MonraUICharacter/CraftPlan.lua", env)
local Plan, Shopping = UI.CraftPlan, UI.Shopping

local stock = { held = function(id) return held[id] or 0 end, price = Shopping.Price }
local cheap = { id = 1, learned = true, learn = 0, yellow = 60, grey = 80, needs = { 100, 1 } }
local dear = { id = 2, learned = true, learn = 0, yellow = 60, grey = 80, needs = { 200, 1 } }
local route = Plan.Route({ cheap, dear }, 1, 21, "cheap", stock)
assert(route.reached == 21 and route.cost == 200 and route.steps[1].recipe == cheap, "the cheaper point wins")
held[200] = 15
route = Plan.Route({ cheap, dear }, 1, 21, "cheap", stock)
assert(route.steps[1].recipe == dear and route.steps[1].cost == 0, "what is held is used first")
assert(route.cost == 50, "then the rest is bought: " .. route.cost)

held[200] = nil
local list = Shopping.Add("test", { [100] = 20 })
Shopping.Bought(list, 100, 20)
local rows = Shopping.Rows(list)
assert(rows[1].short == 0 and rows[1].from == "Mail", "bought and in the mail is not bought again")
held[100] = 20
rows = Shopping.Rows(list)
assert(rows[1].from == "Done" and not list.bought[100], "taken out of the mail it counts as held")
held[100] = 5
assert(Shopping.Rows(list)[1].short == 15, "used up, it is missing again")

-- listing a route again replaces it, "To list" adds
assert(Shopping.Add("route", { [100] = 20 }, true).items[100] == 20)
assert(Shopping.Add("route", { [100] = 20 }, true).items[100] == 20, "listed again, not doubled")
assert(Shopping.Add("route", { [100] = 5 }).items[100] == 25)

-- collected and used up with no list on screen: it does not stay "in the mail"
held[100] = 10
local mail = Shopping.Add("mail", { [100] = 20 })
Shopping.Bought(mail, 100, 10)
held[100] = 0
Shopping.Settle()
held[100] = 10
Shopping.Settle()
assert(not mail.bought[100], "arrived after some was used")

for line, recipes in pairs(UI.CraftData) do
    for spell, data in pairs(recipes) do
        assert(#data == 8 and #data[7] % 2 == 0 and data[2] <= data[3], "recipe " .. spell .. " of " .. line)
    end
end
