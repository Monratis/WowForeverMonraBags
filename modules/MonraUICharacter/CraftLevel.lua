-- The crafting window's two planning pages: the levelling route (UI.CraftPlan over UI.CraftData, with today's
-- prices) and the shopping lists made from it or from single recipes.
local UI = MonraUI.UI
local Kit = UI.Kit
local text = Kit.Text
local GOLD_TEXT, TEXT, MUTED = Kit.GOLD_TEXT, Kit.TEXT, Kit.MUTED
local Level = {}
UI.CraftLevel = Level

local GREEN, RED = { 0.45, 0.85, 0.45 }, { 0.85, 0.42, 0.35 }
local ORANGE, YELLOW = { 1, 0.55, 0.27 }, { 1, 0.9, 0.3 }
local AH_CUT = 0.05
local RANKS = { 75, 150, 225 }
local RANK_NAMES = { [75] = "Journeyman", [150] = "Expert", [225] = "Artisan" }

local h -- the window's helpers: priceOf, vendorPrice, itemName, linked, findAtAuction, refresh, open

local function number(value, fallback)
    if value == nil or (issecretvalue and issecretvalue(value)) then return fallback end
    return tonumber(value) or fallback
end

local function coins(amount) return Kit.Coins(math.max(0, math.floor(amount + 0.5))) end

local function money(amount)
    return (amount < 0 and "-" or "+") .. coins(math.abs(amount))
end

local function profession()
    local info = C_TradeSkillUI.GetBaseProfessionInfo and C_TradeSkillUI.GetBaseProfessionInfo()
    if not info then return 0, "", 0, 0 end
    local name = info.professionName
    if not name or (issecretvalue and issecretvalue(name)) then name = "" end
    return number(info.professionID, 0), name, number(info.skillLevel, 0), number(info.maxSkillLevel, 0)
end

local function spellName(id)
    local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)
    if name and not (issecretvalue and issecretvalue(name)) then return name end
    local info = C_TradeSkillUI.GetRecipeInfo(id)
    return info and info.name or "..."
end

local function spellIcon(id)
    return C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id) or 134400
end

-- The skill a trainer asks for and the fee are not in the game's tables. Every visit to a trainer writes them down
-- (by recipe name); until then SkillUp Forever is asked, when it is installed.
local function learnedAt()
    local db = UI.DB()
    db.trainerRecipes = db.trainerRecipes or {}
    return db.trainerRecipes
end

local function readTrainer()
    if not (GetNumTrainerServices and GetTrainerServiceSkillReq) then return end
    local known = learnedAt()
    for i = 1, number(GetNumTrainerServices(), 0) do
        local name = GetTrainerServiceInfo(i)
        local _, skill = GetTrainerServiceSkillReq(i)
        skill = number(skill, 0)
        if name and not (issecretvalue and issecretvalue(name)) and skill > 0 then
            known[name] = { skill = skill, fee = number(GetTrainerServiceCost and GetTrainerServiceCost(i), 0) }
        end
    end
end

local watch = CreateFrame("Frame")
watch:RegisterEvent("TRAINER_SHOW")
watch:RegisterEvent("TRAINER_UPDATE")
watch:SetScript("OnEvent", function()
    local ok, err = pcall(readTrainer)
    if not ok and geterrorhandler then geterrorhandler()(err) end
end)

local function trainerSkill(id)
    local api = SkillUpForever and SkillUpForever.API
    if not (api and api.RecipeRequirement) then return 0 end
    local ok, need = pcall(api.RecipeRequirement, id)
    return ok and need and number(need.skill, 0) or 0
end

-- What one of an item costs at its cheapest: bought, or made by a recipe of this profession the player knows.
-- Returns the price and, when making it wins, the recipe. seen stops two recipes that make each other's material.
local function cheapest(id, makers, known, seen)
    if known[id] then return known[id].price, known[id].by end
    local price, by = h.priceOf(id), nil
    local maker = makers[id]
    if maker and not seen[id] then
        seen[id] = true
        local cost = 0
        for i = 1, #maker.needs, 2 do
            local each = cheapest(maker.needs[i], makers, known, seen)
            cost = cost and each and cost + each * maker.needs[i + 1] or nil
        end
        seen[id] = nil
        if cost and (not price or cost / maker.count < price) then price, by = cost / maker.count, maker end
    end
    known[id] = { price = price, by = by }
    return price, by
end

-- every recipe of the profession as the planner wants it, priced now
local function candidates(line)
    local list, makers = {}, {}
    for id, data in pairs(UI.CraftData and UI.CraftData[line] or {}) do
        local learn, yellow, grey, output, count, pattern, needs, taughtFee = unpack(data)
        local info = C_TradeSkillUI.GetRecipeInfo(id)
        local learned = info and info.learned and true or false
        local fee
        if not learned then
            -- what a trainer showed this player beats the bundled numbers
            local told = learnedAt()[spellName(id)]
            if told then learn, fee = told.skill, told.fee
            elseif learn == 0 then learn = trainerSkill(id)
            elseif taughtFee > 0 then fee = taughtFee end
        end
        local recipe = { id = id, learned = learned, learn = learn, yellow = yellow, grey = grey, needs = needs,
            count = count, output = output, pattern = pattern > 0 and pattern or nil, fee = fee }
        list[#list + 1] = recipe
        if learned and output > 0 and (not makers[output] or id < makers[output].id) then makers[output] = recipe end
    end
    local known = {}
    for _, recipe in ipairs(list) do
        local cost, made = 0, {}
        for i = 1, #recipe.needs, 2 do
            local price, by = cheapest(recipe.needs[i], makers, known, {})
            if by then made[recipe.needs[i]] = by end
            cost = cost and price and cost + price * recipe.needs[i + 1] or nil
        end
        recipe.cost, recipe.made, recipe.sale = cost, made, 0
        if recipe.output > 0 then
            local vendor = number(select(11, C_Item.GetItemInfo(recipe.output)), 0) * recipe.count
            local _, auction = h.priceOf(recipe.output)
            recipe.sale = math.max(vendor, auction and math.floor(auction * recipe.count * (1 - AH_CUT)) or 0)
        end
        recipe.patternPrice = recipe.pattern and h.priceOf(recipe.pattern) or nil
        -- a trainer's fee is paid once, like a pattern
        if recipe.fee then recipe.pattern, recipe.patternPrice = 0, recipe.fee end
    end
    -- what each made material is itself cheaper made from
    for _, maker in pairs(makers) do
        maker.made = {}
        for i = 1, #maker.needs, 2 do
            local _, by = cheapest(maker.needs[i], makers, known, {})
            maker.made[maker.needs[i]] = by
        end
    end
    return list
end

-- in the bags and the bank together
local function held(id) return number(C_Item.GetItemCount(id, true), 0) end

-- answers of fn(id) kept, both of them; false stands for none
local function once(fn)
    local first, second = {}, {}
    return function(id)
        if first[id] == nil then
            local a, b = fn(id)
            first[id], second[id] = a or false, b or false
        end
        return first[id] or nil, second[id] or nil
    end
end

-- Adds what making something takes: a material that is cheaper made than bought brings its own materials, for the
-- part not already held (what is held goes on the list itself, and shows there as done).
local function addNeeds(out, stock, recipe, crafts, depth)
    local needs = recipe.needs
    for i = 1, #needs, 2 do
        local id, count = needs[i], needs[i + 1] * crafts
        local by = depth < 4 and recipe.made and recipe.made[id]
        if by then
            stock[id] = stock[id] or held(id)
            local used = math.min(stock[id], count)
            stock[id], count = stock[id] - used, count - used
            if used > 0 then out[id] = (out[id] or 0) + used end
            if count > 0 then addNeeds(out, stock, by, math.ceil(count / by.count), depth + 1) end
        else
            out[id] = (out[id] or 0) + count
        end
    end
end

-- the materials of some steps of a route, added up: { [itemID] = how many }
local function materials(steps)
    local out, stock = {}, {}
    for _, step in ipairs(steps) do addNeeds(out, stock, step.recipe, step.crafts, 0) end
    return out
end

---------------------------------------------------------------------------
-- Levelling
---------------------------------------------------------------------------
local function nextRank(skill)
    for _, cap in ipairs({ 75, 150, 225, 300 }) do
        if skill < cap then return cap end
    end
    return 300
end

local function stepRows(route, maxSkill)
    local rows, cap = {}, maxSkill
    for _, step in ipairs(route.steps) do
        for _, boundary in ipairs(RANKS) do
            if boundary >= cap and step.to > boundary then
                rows[#rows + 1] = { rank = boundary }
                cap = boundary + 75
            end
        end
        rows[#rows + 1] = step
    end
    return rows
end

local function drawStep(row, step)
    row.icon:SetShown(true)
    if step.rank then
        row.icon:SetTexture(134939)
        row.range:SetText(tostring(step.rank))
        row.name:SetText("Trainer: " .. RANK_NAMES[step.rank])
        Kit.Color(row.name, GOLD_TEXT)
        row.note:SetText("Show >")
        Kit.Color(row.note, GOLD_TEXT)
        Kit.Picked(row):SetShown(false)
        return
    end
    local recipe = step.recipe
    row.icon:SetTexture(spellIcon(recipe.id))
    row.range:SetText(step.from .. "-" .. step.to)
    row.name:SetText(spellName(recipe.id) .. "  x" .. step.crafts .. (recipe.learned and "" or "  (learn)"))
    Kit.Color(row.name, step.from < recipe.yellow and ORANGE or YELLOW)
    if step.cost then
        row.note:SetText(money(step.sale - step.cost))
        Kit.Color(row.note, step.sale >= step.cost and GREEN or RED)
    else
        row.note:SetText("no price")
        Kit.Color(row.note, MUTED)
    end
end

local levelling = {
    key = "level", label = "Levelling",
    events = { "TRADE_SKILL_LIST_UPDATE", "BAG_UPDATE_DELAYED" },
    prompts = { { key = "A", label = "Select" }, { key = "B", label = "Close" } },
    build = function(page)
        Kit.Panel(page, 14, -92, 438, 494)
        Kit.Panel(page, 460, -92, 286, 494)
        page.mode = "cheap"
        page.head = text(page, 15, GOLD_TEXT)
        page.head:SetPoint("TOPLEFT", 26, -106)
        page.cheap = Kit.Button(page, "Cheapest", 100, function() page.mode = "cheap" h.refresh() end)
        page.cheap:SetPoint("TOPLEFT", 232, -100)
        page.profit = Kit.Button(page, "Most profit", 100, function() page.mode = "profit" h.refresh() end)
        page.profit:SetPoint("TOPLEFT", 340, -100)
        page.list = Kit.List(page, { x = 22, y = -134, width = 422, rows = 13, height = 34,
            build = function(row)
                row.range = text(row, 11, MUTED)
                row.range:SetPoint("LEFT", 6, 0)
                row.icon = Kit.Tex(row, "ARTWORK", 0)
                row.icon:SetSize(26, 26)
                row.icon:SetPoint("LEFT", 58, 0)
                row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
                row.name = text(row, 12, TEXT)
                row.name:SetPoint("LEFT", 92, 0)
                row.name:SetWidth(228)
                row.name:SetWordWrap(false)
                row.note = text(row, 12, TEXT, "RIGHT")
                row.note:SetPoint("RIGHT", -8, 0)
            end,
            draw = function(row, step)
                drawStep(row, step)
                if not step.rank then Kit.Picked(row):SetShown(step.recipe.id == page.picked) end
            end,
            click = function(step)
                if step.rank then
                    local _, name = profession()
                    return UI.CraftWhere.Trainer(name, step.rank + 1)
                end
                page.picked = step.recipe.id
                h.refresh()
            end })
        page.lists = { page.list }
        page.none = text(page, 13, MUTED, "CENTER")
        page.none:SetPoint("TOPLEFT", 40, -300)
        page.none:SetWidth(386)

        local Cards = UI.CraftCards
        Cards.Heading(page, 474, -104, 260, "Whole route")
        page.totals = {}
        for i, label in ipairs({ "Materials and patterns", "Crafts sell for", "In the end" }) do
            local y = -132 - (i - 1) * 22
            local words = text(page, 12, MUTED)
            words:SetPoint("TOPLEFT", 474, y)
            words:SetText(label)
            local value = text(page, i == 3 and 14 or 12, TEXT, "RIGHT")
            value:SetPoint("TOPRIGHT", page, "TOPLEFT", 734, y)
            page.totals[i] = value
        end
        page.stepHead = text(page, 13, GOLD_TEXT)
        page.stepHead:SetPoint("TOPLEFT", 474, -212)
        page.stepHead:SetWidth(260)
        page.tiles = Cards.Tiles(page, 474, -240, 260, {
            click = function(item)
                if not h.findAtAuction(item.name) then h.linked(item.id) end
            end,
            enter = function(tile, item)
                GameTooltip:SetOwner(tile, "ANCHOR_RIGHT")
                if pcall(GameTooltip.SetItemByID, GameTooltip, item.id) then GameTooltip:Show() end
            end })
        page.note = text(page, 11, MUTED)
        page.note:SetPoint("TOPLEFT", 474, -336)
        page.note:SetWidth(260)
        page.listRoute = Kit.Button(page, "Shopping list: whole route", 260, function()
            local _, name = profession()
            if page.route and #page.route.steps > 0 then
                UI.Shopping.Add(name .. " " .. page.route.steps[1].from .. "-" .. page.route.reached,
                    materials(page.route.steps), true)
                h.open("shop")
            end
        end)
        page.listRoute:SetPoint("TOPLEFT", 474, -468)
        page.listStep = Kit.Button(page, "List: this step", 126, function()
            if page.step then
                UI.Shopping.Add(spellName(page.step.recipe.id) .. " x" .. page.step.crafts, materials({ page.step }), true)
                h.open("shop")
            end
        end)
        page.listStep:SetPoint("TOPLEFT", 474, -502)
        page.make = Kit.Button(page, "Craft", 126, function()
            local step = page.step
            if step and step.recipe.learned and not InCombatLockdown() then
                C_TradeSkillUI.CraftRecipe(step.recipe.id, step.crafts)
            end
        end)
        page.make:SetPoint("TOPLEFT", 608, -502)
    end,
    refresh = function(page)
        local line, _, skill, maxSkill = profession()
        -- the rank worked on, and the next one once this one is nearly done
        local target = nextRank(skill + 30)
        -- each price and count is asked for once a redraw: the route looks at them thousands of times
        local plain = h
        h = setmetatable({ priceOf = once(plain.priceOf) }, { __index = plain })
        local ok, route = pcall(function()
            return UI.CraftPlan.Route(candidates(line), skill, target, page.mode,
                { held = once(held), price = h.priceOf })
        end)
        h = plain
        if not ok then error(route, 0) end
        page.route = route
        page.head:SetText("Route  " .. skill .. "  >  " .. target)
        Kit.Picked(page.cheap):SetShown(page.mode == "cheap")
        Kit.Picked(page.profit):SetShown(page.mode == "profit")
        local rows = stepRows(route, maxSkill)
        page.list:Set(rows)

        page.step = nil
        for _, step in ipairs(route.steps) do
            if step.recipe.id == page.picked then page.step = step end
        end
        page.step = page.step or route.steps[1]

        page.totals[1]:SetText(coins(route.cost))
        page.totals[2]:SetText(coins(route.sale))
        page.totals[3]:SetText(money(route.sale - route.cost))
        Kit.Color(page.totals[3], route.sale >= route.cost and GREEN or RED)

        local step, items = page.step, {}
        if step then
            for id, need in pairs(materials({ step })) do
                items[#items + 1] = { id = id, need = need, have = held(id), name = h.itemName(id),
                    icon = C_Item.GetItemIconByID(id) }
            end
            table.sort(items, function(a, b) return a.id < b.id end)
        end
        page.tiles:Set(items)
        page.stepHead:SetText(step and spellName(step.recipe.id) .. "  x" .. step.crafts or "")
        local notes = {}
        if step and step.buyPattern == 0 then
            notes[#notes + 1] = "Learn it at the trainer first: " .. coins(step.recipe.patternPrice) .. "."
        elseif step and step.buyPattern then
            notes[#notes + 1] = "Buy " .. h.itemName(step.buyPattern) .. " first."
        end
        if step and not step.recipe.learned and not step.buyPattern then notes[#notes + 1] = "Learn it first." end
        if route.unpriced > 0 then notes[#notes + 1] = route.unpriced .. " steps have no price yet." end
        if route.reached < target and route.reached > skill then
            notes[#notes + 1] = "No known recipe gives points past " .. route.reached .. "."
        end
        page.note:SetText(table.concat(notes, "\n"))
        page.none:SetText(#rows > 0 and "" or skill >= 300 and "Nothing left to learn." or
            "No recipe known gives a point from skill " .. skill .. ".")
        page.listRoute:SetShown(#route.steps > 0)
        page.listStep:SetShown(step ~= nil)
        page.make:SetShown(step ~= nil and step.recipe.learned)
        if step then page.make:SetText("Craft " .. step.crafts) end
    end,
}

---------------------------------------------------------------------------
-- Shopping lists
---------------------------------------------------------------------------
local function say(words)
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cffe3bf78Monra:|r " .. words) end
end

local shopping = {
    key = "shop", label = "Shopping list",
    events = { "BAG_UPDATE_DELAYED" },
    prompts = { { key = "A", label = "Select" }, { key = "B", label = "Close" } },
    build = function(page)
        Kit.Panel(page, 14, -92, 180, 494)
        Kit.Panel(page, 202, -92, 544, 494)
        page.picked, page.row = 1, 1
        UI.CraftCards.Heading(page, 26, -104, 156, "Lists")
        page.names = Kit.List(page, { x = 20, y = -132, width = 168, rows = 12, height = 34,
            build = function(row)
                row.name = text(row, 12, TEXT)
                row.name:SetPoint("LEFT", 8, 0)
                row.name:SetWidth(154)
                row.name:SetWordWrap(true)
                row.name:SetMaxLines(2)
            end,
            draw = function(row, entry)
                row.name:SetText(entry.list.name)
                Kit.Picked(row):SetShown(entry.index == page.picked)
            end,
            click = function(entry)
                page.picked, page.row = entry.index, 1
                h.refresh()
            end })
        for _, head in ipairs({ { "Material", 252 }, { "Have / need", 440 }, { "From", 460 }, { "Each", 608 },
            { "Cost", 730 } }) do
            local label = text(page, 11, MUTED)
            label:SetText(head[1])
            if head[1] == "Material" or head[1] == "From" then
                label:SetPoint("TOPLEFT", head[2], -104)
            else
                label:SetPoint("TOPRIGHT", page, "TOPLEFT", head[2], -104)
            end
        end
        page.items = Kit.List(page, { x = 210, y = -122, width = 528, rows = 11, height = 34,
            build = function(row)
                row.icon = Kit.Tex(row, "ARTWORK", 0)
                row.icon:SetSize(26, 26)
                row.icon:SetPoint("LEFT", 4, 0)
                row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
                local function at(x, justify)
                    local f = text(row, 12, TEXT, justify)
                    f:SetPoint(justify == "RIGHT" and "RIGHT" or "LEFT", row, "LEFT", x, 0)
                    return f
                end
                row.name = at(40)
                row.name:SetWidth(132)
                row.name:SetWordWrap(false)
                row.count, row.from = at(230, "RIGHT"), at(250)
                row.price, row.cost = at(398, "RIGHT"), at(520, "RIGHT")
            end,
            draw = function(row, item)
                row.icon:SetTexture(C_Item.GetItemIconByID(item.id) or 134400)
                row.name:SetText(h.itemName(item.id))
                row.count:SetText(item.have .. " / " .. item.need)
                Kit.Color(row.count, item.short == 0 and GREEN or RED)
                row.from:SetText(item.from)
                Kit.Color(row.from, item.short == 0 and GREEN or GOLD_TEXT)
                row.price:SetText(item.short > 0 and item.price and coins(item.price) or "-")
                row.cost:SetText(item.short > 0 and item.cost and coins(item.cost) or "-")
                Kit.Picked(row):SetShown(item.id == page.row)
            end,
            click = function(item)
                page.row = item.id
                if not h.findAtAuction(h.itemName(item.id), true) then h.linked(item.id) end
                h.refresh()
            end })
        page.lists = { page.names, page.items }
        page.total = text(page, 14, GOLD_TEXT, "RIGHT")
        page.total:SetPoint("TOPRIGHT", page, "TOPLEFT", 734, -504)
        page.hint = text(page, 11, MUTED)
        page.hint:SetPoint("TOPLEFT", 216, -506)
        local function current() return UI.Shopping.All()[page.picked] end
        page.search = Kit.Button(page, "Search next on the auction", 210, function()
            local rows, after = UI.Shopping.Rows(current()), page.row
            local start = 0
            for i, row in ipairs(rows) do
                if row.id == after then start = i end
            end
            for n = 1, #rows do
                local row = rows[(start + n - 1) % #rows + 1]
                if row.from == "Auction" then
                    page.row = row.id
                    if not h.findAtAuction(h.itemName(row.id), true) then say("Open the auction house first.") end
                    break
                end
            end
            h.refresh()
        end)
        page.search:SetPoint("TOPLEFT", 214, -544)
        page.send = Kit.Button(page, "Send to Auctionator", 180, function()
            local list = current()
            if not list then return end
            say(UI.Shopping.ToAuctionator(list) and "Sent to Auctionator: " .. list.name
                or "Item names are still loading, try again in a moment.")
        end)
        page.send:SetPoint("TOPLEFT", 432, -544)
        page.delete = Kit.Button(page, "Delete list", 114, function()
            table.remove(UI.Shopping.All(), page.picked)
            page.picked, page.row = 1, 1
            h.refresh()
        end)
        page.delete:SetPoint("TOPLEFT", 620, -544)
        page.none = text(page, 13, MUTED, "CENTER")
        page.none:SetPoint("TOPLEFT", 240, -300)
        page.none:SetWidth(470)
    end,
    refresh = function(page)
        local all, names = UI.Shopping.All(), {}
        page.picked = math.max(1, math.min(page.picked, #all))
        for i, list in ipairs(all) do names[i] = { index = i, list = list } end
        page.names:Set(names)
        local list = all[page.picked]
        local rows, total, unpriced = UI.Shopping.Rows(list)
        page.items:Set(rows)
        page.total:SetText(list and "Still to buy  " .. coins(total) or "")
        page.hint:SetText(unpriced > 0 and unpriced .. " without a price" or "")
        page.none:SetText(list and "" or "No list yet. Make one on the Levelling page, or with \"To list\" on a recipe.")
        -- Auctionator handles lists itself: with it, we only hand the list over
        local theirs = Auctionator ~= nil and not UI.Shopping.OwnAuction()
        page.search:SetShown(list ~= nil and not theirs)
        page.delete:SetShown(list ~= nil)
        page.send:SetShown(list ~= nil and theirs)
    end,
}

function Level.Pages(helpers)
    h = helpers
    return levelling, shopping
end
