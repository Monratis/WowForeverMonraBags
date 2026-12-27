-- The levelling planner: from a skill to a target, one skill point at a time, it takes the recipe whose point costs
-- least (or earns most), and joins the points of one recipe into a step. No game calls, so it is tested on its own.
local UI = MonraUI.UI
local Plan = {}
UI.CraftPlan = Plan

-- staying with the recipe already being made is worth a little: a route that flips every point is no route
local STAY = 0.05

-- the chance that one craft gives a skill point: sure until yellow, then falling to none at grey
function Plan.Chance(skill, yellow, grey)
    if skill >= grey then return 0 end
    if skill < yellow or grey <= yellow then return 1 end
    return (grey - skill) / (grey - yellow)
end

local function usable(recipe, skill)
    return recipe.learned or (recipe.learn > 0 and recipe.learn <= skill)
end

-- What the materials of so many crafts cost in money: what the player holds (bags and bank) is used first and costs
-- nothing, a material cheaper made than bought is made from its own. left is what remains of the stock and is used
-- up; nil when a price that is needed is missing.
local function spend(recipe, crafts, stock, left, depth)
    local cost, needs = 0, recipe.needs
    for i = 1, #needs, 2 do
        local id, want = needs[i], needs[i + 1] * crafts
        local have = left[id] or stock.held(id)
        local used = math.min(have, want)
        left[id], want = have - used, want - used
        if want > 0 then
            local by = depth < 4 and recipe.made and recipe.made[id]
            local part
            if by then
                part = spend(by, want / by.count, stock, left, depth + 1)
            else
                local price = stock.price(id)
                part = price and price * want
            end
            cost = cost and part and cost + part
        end
    end
    return cost
end

-- the money for so many crafts; taken: use the stock up (the recipe was picked) instead of only asking
local function materialCost(recipe, crafts, stock, taken)
    if not stock then return recipe.cost and recipe.cost * crafts end
    local left = setmetatable({}, { __index = stock.left })
    local cost = spend(recipe, crafts, stock, left, 0)
    if taken then
        for id, count in pairs(left) do stock.left[id] = count end
    end
    return cost
end

-- what a point from this recipe costs at this skill; nil when a price is missing
local function score(recipe, skill, mode, chance, bought, stock)
    -- priced for the crafts one point is expected to take
    local points = materialCost(recipe, 1 / chance, stock)
    if not points then return nil end
    if mode == "profit" then points = points - (recipe.sale or 0) / chance end
    if not recipe.learned and not bought[recipe.id] and recipe.pattern then
        if not recipe.patternPrice then return nil end
        -- the pattern is paid once: spread over the points it can still give
        points = points + recipe.patternPrice / math.max(1, recipe.grey - skill)
    end
    return points
end

local function pick(recipes, skill, mode, current, bought, stock)
    local best, bestScore, bestChance, priced
    for _, recipe in ipairs(recipes) do
        local chance = usable(recipe, skill) and Plan.Chance(skill, recipe.yellow, recipe.grey) or 0
        if chance > 0 then
            local value = score(recipe, skill, mode, chance, bought, stock)
            if value and recipe == current then value = value - math.abs(value) * STAY end
            local better
            if value then
                better = not priced or value < bestScore or (value == bestScore and recipe.id < best.id)
            else
                -- nothing priced yet: the surest point, a known recipe first
                better = not priced and (not best or chance > bestChance or (chance == bestChance and
                    (recipe.learned and not best.learned or recipe.learned == best.learned and recipe.id < best.id)))
            end
            if better then
                best, bestScore, bestChance, priced = recipe, value, chance, value ~= nil
            end
        end
    end
    return best, bestChance
end

-- recipes: { id, learned, learn, yellow, grey, cost, sale, pattern, patternPrice }, money for one craft.
-- With stock = { held = function(itemID), price = function(itemID) } the recipes give needs = { id, count, ... }
-- instead of cost, and what is held is used first.
-- Returns { steps = { {recipe, from, to, crafts, cost, sale, buyPattern} }, reached, cost, sale, unpriced }.
function Plan.Route(recipes, skill, target, mode, stock)
    if stock then stock = { held = stock.held, price = stock.price, left = {} } end
    local route = { steps = {}, reached = skill, cost = 0, sale = 0, unpriced = 0 }
    local bought, step, current = {}, nil, nil
    while route.reached < target do
        local recipe, chance = pick(recipes, route.reached, mode, current, bought, stock)
        if not recipe then break end
        if recipe ~= current then
            step = { recipe = recipe, from = route.reached, expected = 0, cash = 0, priced = true }
            if not recipe.learned and not bought[recipe.id] then
                step.buyPattern, bought[recipe.id] = recipe.pattern, true
            end
            route.steps[#route.steps + 1] = step
            current = recipe
        end
        step.expected = step.expected + 1 / chance
        local cash = materialCost(recipe, 1 / chance, stock, true)
        if cash then step.cash = step.cash + cash else step.priced = false end
        route.reached = route.reached + 1
        step.to = route.reached
    end
    for _, s in ipairs(route.steps) do
        local recipe = s.recipe
        s.crafts = math.ceil(s.expected - 1e-6)
        if s.priced then
            s.cost = math.floor(s.cash + 0.5) + (s.buyPattern and recipe.patternPrice or 0)
            s.sale = (recipe.sale or 0) * s.crafts
            route.cost, route.sale = route.cost + s.cost, route.sale + s.sale
        else
            route.unpriced = route.unpriced + 1
        end
    end
    return route
end
