-- Our own crafting window (with "New look: character windows").
local UI = MonraUI.UI
local Kit = UI.Kit
local text, tex = Kit.Text, Kit.Tex
local GOLD, TEXT, MUTED = Kit.GOLD, Kit.TEXT, Kit.MUTED

local craft

local function safeNum(val, fallback)
    if UI.Secret(val) or val == nil or type(val) ~= "number" then return fallback or 0 end
    return val
end

local function safeStr(val, fallback)
    if UI.Secret(val) or val == nil or type(val) ~= "string" then return fallback or "" end
    return val
end

local function leave(window)
    if not window then return end
    window._closing = true
    pcall(window.Hide, window)
    window._closing = nil
end

local function open(window, key)
    window:Go(key)
    window:Show()
    if window.nav then window.nav.SetIndex(1) end
end

-- the game's professions window: while it is up, ours stays away, or the player sees the profession twice
local function gameShown()
    return ProfessionsFrame and ProfessionsFrame:IsShown()
end

local function pickRow(row)
    row.pick = Kit.Picked(row)
    row.icon = tex(row, "ARTWORK", 0)
    row.icon:SetSize(22, 22)
    row.icon:SetPoint("LEFT", 6, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.name = text(row, 12, TEXT)
    row.name:SetPoint("LEFT", 36, 0)
    row.name:SetWidth(200)
    row.note = text(row, 11, MUTED, "RIGHT")
    row.note:SetPoint("RIGHT", -8, 0)
end

---------------------------------------------------------------------------
-- Crafting
---------------------------------------------------------------------------
-- narrower than our other windows: it stands beside bags and the game's own frames
local WIDTH, X = 760, 310
local WIDE = 420 -- the right-hand column
-- the game's difficulty colours: how likely a craft is to raise the skill
local DIFFICULTY = {
    [0] = { "ff8040", "Orange: a skill point every time" },
    [1] = { "ffff00", "Yellow: a skill point most of the time" },
    [2] = { "40bf40", "Green: a skill point now and then" },
    [3] = { "9d9d9d", "Grey: no more skill points" },
}
local GREY = 3
local AH_CUT = 0.05 -- the faction auction house keeps this much of a sale
local SORTS = { "Category", "Name", "Skill-up", "Can make", "Profit", "Skill needed" }
local FILTERS = {
    { "onlyCan", "Can make now" },
    { "onlyUp", "Gives a skill point" },
    { "onlyFav", "Favourites only" },
    { "onlyProfit", "Makes a profit" },
    { "hideUnlearned", "Hide what I have not learned" },
}

-- What an item costs: Monra - Libraries' price (the published auction data with our own scans over it), else what
-- Auctionator or TSM has seen, or a vendor's when lower. Returns that and the auction price alone.
local function priceOf(itemID) return UI.Shopping.Price(itemID) end

local function coins(amount)
    return (amount < 0 and "-" or "") .. Kit.Coins(math.abs(amount))
end

local function itemName(itemID)
    local name = safeStr(C_Item.GetItemNameByID(itemID), "")
    return name ~= "" and name or "..."
end

local function itemLink(itemID)
    local _, link = C_Item.GetItemInfo(itemID)
    return link
end

-- the profession the game has open: 0 when it asked for its window without one (the professions key or button)
local function openLine()
    local base = C_TradeSkillUI.GetBaseProfessionInfo and C_TradeSkillUI.GetBaseProfessionInfo()
    return base and safeNum(base.professionID, 0) or 0
end

-- our own data of a recipe of the open profession (CraftData.lua)
local function craftData(line, id)
    local lineData = UI.CraftData and UI.CraftData[line]
    return lineData and id and lineData[id]
end

-- what a recipe takes and makes: from the game, or from our own data for one the game does not describe
local function ingredients(id)
    local list, output, quantity = {}, 0, 1
    local schematic = C_TradeSkillUI.GetRecipeSchematic(id, false)
    for _, slot in ipairs(schematic and schematic.reagentSlotSchematics or {}) do
        local reagent = slot.reagents and slot.reagents[1]
        local need = safeNum(slot.quantityRequired, 0)
        if reagent and not UI.Secret(reagent.itemID) and reagent.itemID and slot.required ~= false and need > 0 then
            list[#list + 1] = { id = reagent.itemID, need = need }
        end
    end
    if schematic then
        output, quantity = safeNum(schematic.outputItemID, 0), math.max(1, safeNum(schematic.quantityMin, 1))
    end
    local data = #list == 0 and craftData(openLine(), id)
    if data then
        for i = 1, #data[7], 2 do list[#list + 1] = { id = data[7][i], need = data[7][i + 1] } end
        output, quantity = data[4], math.max(1, data[5])
    end
    return list, output, quantity
end

-- how many of a material a craft may use: the game's own count for crafting
local function held(itemID)
    if ItemUtil and ItemUtil.GetCraftingReagentCount then
        return safeNum(ItemUtil.GetCraftingReagentCount(itemID), 0)
    end
    return safeNum(C_Item.GetItemCount(itemID, true), 0)
end

-- How many can be made. The game's numAvailable reads 0 for some recipes with every material in the bags
-- (Mooncloth), so the materials are counted too, as the game's own window does.
local function craftable(id, told)
    local most
    for _, item in ipairs(ingredients(id)) do
        local fits = math.floor(held(item.id) / item.need)
        most = most and math.min(most, fits) or fits
    end
    return math.max(told, most or 0)
end

-- materials for one craft, and what a vendor and the auction house (after its cut) pay for the result; nil for what
-- no price is known of
local function worth(id)
    local list, output, quantity = ingredients(id)
    local cost = #list > 0 and 0 or nil
    for _, item in ipairs(list) do
        local price = priceOf(item.id)
        cost = cost and price and cost + price * item.need or nil
    end
    local vendor, auction
    if output > 0 then
        local each = safeNum(select(11, C_Item.GetItemInfo(output)), 0)
        if each > 0 then vendor = each * quantity end
        local _, price = priceOf(output)
        if price then auction = math.floor(price * quantity * (1 - AH_CUT)) end
    end
    return cost, vendor, auction
end

-- the better of the two ways to sell, less the materials; false when that cannot be told. Kept for a while: every
-- keystroke in the search redraws the list, and sorting by profit prices every recipe of the profession.
local gains, KEEP = {}, 10
local function profit(recipe)
    local kept = gains[recipe.id]
    if kept and GetTime() - kept.at < KEEP then return kept.gain end
    local cost, vendor, auction = worth(recipe.id)
    local sale = auction and vendor and math.max(auction, vendor) or auction or vendor
    local gain = cost and sale and sale - cost or false
    gains[recipe.id] = { gain = gain, at = GetTime() }
    return gain
end

-- what each way of selling leaves; the better one is lit
local function drawProfit(page, chosen, cost, vendor, auction, times)
    page.vendorCard:SetShown(chosen ~= nil)
    page.auctionCard:SetShown(chosen ~= nil)
    if not chosen then return end
    local byVendor = cost and vendor and (vendor - cost) * times or nil
    local byAuction = cost and auction and (auction - cost) * times or nil
    local function note(sale) return sale and "sells for " .. coins(sale * times) or "no price known" end
    page.vendorCard:Set("Vendor", byVendor, note(vendor),
        byVendor ~= nil and byVendor > 0 and (not byAuction or byVendor > byAuction))
    page.auctionCard:Set("Auction house (5% cut)", byAuction, note(auction),
        byAuction ~= nil and byAuction > 0 and (not byVendor or byAuction >= byVendor))
end

-- a profit short enough for the list: "+1.6g", "-7c"
local function shortGain(amount)
    local n = math.abs(amount)
    local words = n >= 10000 and ("%.1fg"):format(n / 10000) or n >= 100 and ("%ds"):format(math.floor(n / 100))
        or ("%dc"):format(n)
    return (amount >= 0 and "|cff73d973+" or "|cffd96a5a-") .. words .. "|r"
end

local function category(info, output)
    local found = info and info.categoryID and C_TradeSkillUI.GetCategoryInfo
        and C_TradeSkillUI.GetCategoryInfo(info.categoryID)
    if found and safeStr(found.name, "") ~= "" then return found.name, safeNum(found.uiOrder, 999) end
    if output and output > 0 then
        local _, _, kind = C_Item.GetItemInfoInstant(output)
        if safeStr(kind, "") ~= "" then return kind, 1000 end
    end
    return "Other", 2000
end

-- Season of Discovery recipes are still in the game's tables, but Forever does not have them (the same rule as
-- tools/gen_craft_data.py).
local function seasonal(id, output)
    return id >= 400000 and id < 1240000 and (output or 0) < 270000
end

-- seconds until a recipe can be made again, 0 when it can now
local function cooling(id)
    return id and C_TradeSkillUI.GetRecipeCooldown and safeNum(C_TradeSkillUI.GetRecipeCooldown(id), 0) or 0
end

-- every recipe of the open profession: the learned ones, and the rest from the game and our own data
local function allRecipes()
    local list, seen = {}, {}
    local line = openLine()
    local function add(id)
        if seen[id] then return end
        seen[id] = true
        local info = C_TradeSkillUI.GetRecipeInfo(id)
        local data = craftData(line, id)
        local output = data and data[4]
        local name = safeStr(info and info.name, "")
        if name == "" and C_Spell and C_Spell.GetSpellName then name = safeStr(C_Spell.GetSpellName(id), "") end
        if name == "" then return end
        local learned = info and info.learned and true or false
        if not learned and seasonal(id, output or select(2, ingredients(id))) then return end
        local group, order = category(info, output)
        list[#list + 1] = {
            id = id, name = name, learned = learned, category = group, order = order,
            icon = info and info.icon or (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id)),
            can = learned and craftable(id, safeNum(info.numAvailable, 0)) or 0,
            difficulty = learned and safeNum(info.relativeDifficulty, -1) or -1,
            favorite = info and info.favorite and true or false,
            skill = data and data[1] > 0 and data[1] or nil,
        }
    end
    local every = C_TradeSkillUI.GetAllRecipeIDs or C_TradeSkillUI.GetFilteredRecipeIDs
    for _, id in ipairs(every() or {}) do add(id) end
    for id in pairs(UI.CraftData and UI.CraftData[line] or {}) do add(id) end
    return list
end

-- A search asks for a recipe by its name, so filters and closed categories do not hide what it finds.
local function wanted(page, recipe)
    if page.search ~= "" then return recipe.name:lower():find(page.search, 1, true) ~= nil end
    if page.onlyCan and recipe.can <= 0 then return false end
    if page.onlyUp and not (recipe.difficulty >= 0 and recipe.difficulty < GREY) then return false end
    if page.onlyFav and not recipe.favorite then return false end
    if page.hideUnlearned and not recipe.learned then return false end
    if page.hidden[recipe.category] then return false end
    if page.onlyProfit then
        local gain = profit(recipe)
        if not (gain and gain > 0) then return false end
    end
    return true
end

local function before(sort)
    return function(a, b)
        if sort == "Category" then
            if a.order ~= b.order then return a.order < b.order end
            if a.category ~= b.category then return a.category < b.category end
        end
        if a.learned ~= b.learned then return a.learned end
        if sort == "Category" or sort == "Can make" then
            if (a.can > 0) ~= (b.can > 0) then return a.can > 0 end
            if sort == "Can make" and a.can ~= b.can then return a.can > b.can end
        elseif sort == "Skill-up" then
            local x, y = a.difficulty < 0 and 9 or a.difficulty, b.difficulty < 0 and 9 or b.difficulty
            if x ~= y then return x < y end
        elseif sort == "Profit" then
            local x, y = profit(a) or -math.huge, profit(b) or -math.huge
            if x ~= y then return x > y end
        elseif sort == "Skill needed" then
            local x, y = a.skill or 9999, b.skill or 9999
            if x ~= y then return x < y end
        end
        return a.name < b.name
    end
end

-- the rows of the list: recipes, under their categories when sorted so
local function rowsFor(page, found)
    local sort = SORTS[page.sort]
    table.sort(found, before(sort))
    if sort ~= "Category" then return found end
    local rows, head = {}, nil
    for _, recipe in ipairs(found) do
        if not head or head.header ~= recipe.category then
            head = { header = recipe.category, count = 0 }
            rows[#rows + 1] = head
        end
        head.count = head.count + 1
        if page.search ~= "" or not page.collapsed[recipe.category] then rows[#rows + 1] = recipe end
    end
    return rows
end

-- the list while picking filters: the switches, then every category
local function filterRows(page, all)
    local rows = { { done = true, label = "Back to recipes" }, { reset = true, label = "Show everything" } }
    for _, filter in ipairs(FILTERS) do
        rows[#rows + 1] = { key = filter[1], label = filter[2], on = page[filter[1]] }
    end
    local names, seen = {}, {}
    for _, recipe in ipairs(all) do
        if not seen[recipe.category] then
            seen[recipe.category] = true
            names[#names + 1] = recipe.category
        end
    end
    table.sort(names)
    for _, name in ipairs(names) do
        rows[#rows + 1] = { category = name, label = "Show: " .. name, on = not page.hidden[name] }
    end
    return rows
end

local function filterCount(page)
    local n = 0
    for _, filter in ipairs(FILTERS) do
        if page[filter[1]] then n = n + 1 end
    end
    for _ in pairs(page.hidden) do n = n + 1 end
    return n
end

local function clearFilters(page)
    for _, filter in ipairs(FILTERS) do page[filter[1]] = false end
    wipe(page.hidden)
end

local function sellsFor(itemID)
    local price, auction = priceOf(itemID)
    if auction then return ", AH " .. coins(auction) end
    if price then return ", vendor " .. coins(price) end
    return ""
end

local KNOWN = { 0.45, 0.85, 0.45 }
-- what the game says a craft asks for: { name, met, type }, only those with a name
local function asked(id)
    local list = {}
    if not (id and C_TradeSkillUI.GetRecipeRequirements) then return list end
    for _, need in ipairs(C_TradeSkillUI.GetRecipeRequirements(id) or {}) do
        local name = safeStr(need.name, "")
        if name ~= "" then list[#list + 1] = { name = name, met = need.met and true or false, type = need.type } end
    end
    return list
end

-- the tools and places a craft asks for, as the game tells them: the missing ones in red
local function requirements(id)
    local words = {}
    for _, need in ipairs(asked(id)) do
        words[#words + 1] = (need.met and "|cff73d973" or "|cffd96a5a") .. need.name .. "|r"
    end
    return #words > 0 and "Needs: " .. table.concat(words, ", ") or ""
end

local MET, UNMET = { 0.45, 0.85, 0.45 }, { 0.85, 0.42, 0.35 }
-- the names of the places, for when the game gives none
local PLACES = { [1] = "Anvil", [3] = "Forge", [4] = "Cooking Fire", [543] = "Black Forge", [623] = "Black Anvil",
    [663] = "Alchemy Lab", [883] = "Moonwell", [1362] = "Icebellow Anvil" }
local COOKING_FIRE = 4

-- a row for each place and tool a recipe asks for, and how to get what is missing. pick(recipeID) shows the recipe
-- that makes it.
local function needs(recipe, add, pick)
    local where, data = UI.CraftWhere, UI.CraftNeeds and UI.CraftNeeds[recipe.id]
    local told = asked(recipe.id)
    local function take(match)
        for i, need in ipairs(told) do
            if match(need) then return table.remove(told, i) end
        end
    end
    local function row(name, met, words, go)
        add("Needs " .. name .. (words ~= "" and ": " .. words or ""), go, met and MET or met == false and UNMET or nil)
    end
    -- the recipe of this profession that makes a thing, by the item or by its name
    local function maker(itemID, name)
        for spell, made in pairs(UI.CraftData and UI.CraftData[openLine()] or {}) do
            if spell ~= recipe.id and (itemID and made[4] == itemID
                or not itemID and C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spell) == name) then
                return function() pick(spell) end
            end
        end
    end
    for i = 2, data and #data or 1 do
        local item = data[i]
        local name = itemName(item)
        local game = take(function(need) return need.name == name end)
        local met = game and game.met or safeNum(C_Item.GetItemCount(item), 0) > 0
        local words, go = "you have it", nil
        if not met then
            if safeNum(C_Item.GetItemCount(item, true), 0) > 0 then
                words = "it is in your bank"
            elseif UI.CraftToolVendors and UI.CraftToolVendors[item] then
                words, go = "buy it from a vendor", function() where.Vendor(item) end
            else
                go = maker(item)
                words = go and "make it: click for the recipe" or "you do not have it"
            end
        end
        row(name, met, words, go)
    end
    local focus = data and data[1] or 0
    if focus > 0 then
        local game = take(function(need) return need.type == 0 or need.name == PLACES[focus] end)
        local name = game and game.name or PLACES[focus] or "a special place"
        local met = game and game.met
        local known = UI.CraftPlaces and UI.CraftPlaces[focus]
        local words = met and "you are there" or known and "Show leads to the nearest" or "not here"
        if focus == COOKING_FIRE and not met then words = "or cast Basic Campfire (Simple Wood, Flint and Tinder)" end
        row(name, met, words, not met and known and function() where.Place(focus, name) end or nil)
    end
    -- what only the game knows of (Forever's camp things)
    for _, need in ipairs(told) do
        local words, go = need.met and "ready" or "", nil
        if not need.met then
            if safeNum(C_Item.GetItemCount(need.name), 0) > 0 then
                words = "it is in your bags: use it to set it up"
            else
                go = maker(nil, need.name)
                words = go and "you can make it: click for the recipe" or "not here"
            end
        end
        row(need.name, need.met, words, go)
    end
end

-- where a recipe comes from: the game's own words, then trainer, pattern, vendors, quests and drops (our own data)
local function sources(recipe, pick)
    local lines = {}
    local function add(words, go, color) lines[#lines + 1] = { words = words, go = go, color = color } end
    local where, line = UI.CraftWhere, openLine()
    needs(recipe, add, pick)
    local wanted_ = #lines
    if recipe.learned then add("You know this recipe.", nil, KNOWN) end
    local own = C_TradeSkillUI.GetRecipeSourceText and safeStr(C_TradeSkillUI.GetRecipeSourceText(recipe.id), "")
    if own and own ~= "" then add(own) end
    local data = craftData(line, recipe.id)
    local skill, scroll, fee = data and data[1] or 0, data and data[6] or 0, data and data[8] or 0
    if scroll == 0 and (fee > 0 or UI.CraftTaught and UI.CraftTaught[recipe.id]) then
        add(("Trainer%s%s"):format(skill > 0 and ", skill " .. skill or "",
            fee > 0 and ", costs " .. coins(fee) or ""), function() where.Trainer(line, skill) end)
    end
    if scroll > 0 then
        add(("Recipe item: %s%s%s"):format(itemName(scroll), skill > 0 and ", skill " .. skill or "",
            sellsFor(scroll)))
    end
    local from = scroll > 0 and UI.CraftSources and UI.CraftSources[scroll] or {}
    for _, npc in ipairs(from.v or {}) do
        local name, zone = where.Known(npc)
        if name then add(("Sold by %s, %s"):format(name, zone), function() where.Npc(npc) end) end
    end
    for _, quest in ipairs(from.q or {}) do
        add("Quest: " .. quest[3], function() where.Quest(quest[1], quest[3], quest[2]) end)
    end
    for _, drop in ipairs(from.d or {}) do
        local name, zone = where.Known(drop[1])
        if name then
            add(("Drops from %s, %s (%g%%)"):format(name, zone, drop[2]), function() where.Npc(drop[1]) end)
        end
    end
    if from.w then add("World drop") end
    if #lines == wanted_ then add("No source known.") end
    return lines
end

-- Room for other addons under the sources. Each puts one function into the global table, whenever it loads:
--   MonraCraftSections = MonraCraftSections or {}
--   MonraCraftSections["My Addon"] = function(recipeID, outputItemID)
--       return { "a line", { text = "a line to click", onClick = function() end } }
--   end
local ADDON_LINES = 10 -- the most one addon may add

local function addonSections(lines, recipeID)
    local names = {}
    for name, provider in pairs(MonraCraftSections or {}) do
        if type(name) == "string" and type(provider) == "function" then names[#names + 1] = name end
    end
    table.sort(names)
    if #names == 0 then return end
    local _, output = ingredients(recipeID)
    for _, name in ipairs(names) do
        local ok, given = pcall(MonraCraftSections[name], recipeID, output > 0 and output or nil)
        if not ok then
            geterrorhandler()(given)
        elseif type(given) == "table" and #given > 0 then
            lines[#lines + 1] = { words = name, color = Kit.GOLD_TEXT }
            for i = 1, math.min(#given, ADDON_LINES) do
                local entry = type(given[i]) == "table" and given[i] or { text = given[i] }
                local words, click = safeStr(entry.text, ""), entry.onClick
                if words ~= "" then
                    lines[#lines + 1] = { words = words, go = type(click) == "function" and function()
                        local done, err = pcall(click)
                        if not done then geterrorhandler()(err) end
                    end or nil }
                end
            end
        end
    end
end

-- shift-click puts the link into the chat line
local function linked(link)
    if not (IsModifiedClick("CHATLINK") and not UI.Secret(link) and link) then return false end
    Kit.InsertLink(link)
    return true
end

-- asked only on a shift-click: a plain click must pick the recipe whatever the link functions do
local function linkedRecipe(id)
    return IsModifiedClick("CHATLINK") and linked(C_TradeSkillUI.GetRecipeLink(id))
end

-- Shift-click on a material while the auction house is open searches it there, in our window or the game's. With a
-- chat line being typed, shift-click still puts the link into it.
local function auctionOpen()
    local house = AuctionHouseFrame
    return house ~= nil and house:IsShown()
end

local function findAtAuction(name, asked)
    if not ((asked or IsShiftKeyDown()) and auctionOpen()) or name == "..." then return false end
    if Kit.ActiveChat() then return false end
    if UI.Auction and UI.Auction.FindItem and UI.Auction.FindItem(name) then return true end
    if UI.Shopping.SearchAuctionator(name) then return true end
    local bar = AuctionHouseFrame.SearchBar
    if not (bar and bar:IsVisible()) then return false end
    bar.SearchBox:SetText(name)
    bar:StartSearch()
    return true
end

local function recipeTip(owner, recipeID)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if pcall(GameTooltip.SetRecipeResultItem, GameTooltip, recipeID) then GameTooltip:Show() end
end

local function tracked(recipeID)
    return recipeID and C_TradeSkillUI.IsRecipeTracked and C_TradeSkillUI.IsRecipeTracked(recipeID, false) or false
end

local function searchBox(page)
    local box = CreateFrame("EditBox", nil, page)
    box.monraField = true -- the pad keyboard may fill it
    box:SetPoint("TOPLEFT", 22, -100)
    box:SetSize(264, 24)
    box:SetAutoFocus(false)
    box:SetFontObject(ChatFontNormal)
    box:SetTextInsets(8, 8, 0, 0)
    box:SetJustifyH("LEFT")
    box.padSkip = true
    local back = tex(box, "BACKGROUND", 0, 0, 0, 0, 0.55)
    back:SetAllPoints()
    Kit.Lines(box, GOLD[1], GOLD[2], GOLD[3], 0.35)
    local hint = text(box, 12, MUTED)
    hint:SetPoint("LEFT", 8, 0)
    hint:SetText("Search")
    box:SetScript("OnTextChanged", function(self)
        local words = self:GetText() or ""
        hint:SetShown(words == "")
        page.search, page.choosing = words:lower(), false
        page.list.offset = 0
        craft:Refresh()
    end)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    box:SetScript("OnEnterPressed", box.ClearFocus)
    box:SetScript("OnHide", box.ClearFocus)
end

local function listRow(row)
    pickRow(row)
    row.icon:SetPoint("LEFT", 10, 0)
    row.name:SetWidth(180)
    row.rule = tex(row, "ARTWORK", 0)
    Kit.Fade(row.rule, "HORIZONTAL", GOLD[1], GOLD[2], GOLD[3], 0.45, 0.05)
    row.rule:SetHeight(1)
    row.rule:SetPoint("LEFT", row.name, "RIGHT", 8, 0)
    row.rule:SetPoint("RIGHT", -34, 0)
end

local function drawHeading(page, row, item)
    row.name:SetWidth(0)
    row.name:SetText(item.header)
    Kit.Color(row.name, Kit.GOLD_TEXT)
    local shut = page.search == "" and page.collapsed[item.header]
    row.note:SetText(shut and "+ " .. item.count or tostring(item.count))
end

local function drawRow(page, row, item)
    local recipe = item.id ~= nil
    row.icon:SetShown(recipe)
    row.pick:SetShown(recipe and page.picked == item.id)
    row.rule:SetShown(item.header ~= nil)
    row.band:SetShown(recipe)
    row.band:SetPoint("BOTTOMLEFT", 38, -1)
    row.name:SetAlpha(1)
    row.name:SetWidth(recipe and 178 or 210)
    Kit.Color(row.name, TEXT)
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", recipe and 38 or 8, 0)
    if item.line then
        row.icon:Show()
        row.icon:SetTexture(item.icon or 134400)
        row.icon:SetDesaturated(false)
        row.name:SetWidth(178)
        row.name:SetPoint("LEFT", 38, 0)
        row.name:SetText(item.label)
        row.note:SetText(item.rank)
    elseif item.header then
        drawHeading(page, row, item)
    elseif not recipe then
        row.name:SetText(item.label)
        row.note:SetText(item.on == nil and "" or item.on and "|cff73d973on|r" or "|cff888888off|r")
    else
        row.icon:SetTexture(item.icon or 134400)
        row.icon:SetDesaturated(not item.learned)
        local c = DIFFICULTY[item.difficulty]
        local words = (item.favorite and "* " or "") .. item.name
        row.name:SetText(c and ("|cff" .. c[1] .. words .. "|r") or words)
        row.name:SetAlpha(item.learned and (item.can > 0 and 1 or 0.7) or 0.45)
        if item.can > 0 then row.name:SetText(row.name:GetText() .. " [" .. item.can .. "]") end
        local gain = profit(item)
        if not item.learned then
            row.note:SetText(item.skill and "skill " .. item.skill or "new")
        else
            local words = gain and shortGain(gain) or ""
            local left = cooling(item.id)
            if left > 0 then
                words = "|cffd96a5a" .. UI.CraftCooldowns.Span(left) .. "|r"
            elseif UI.CraftCooldowns.Every(item.id) then
                words = "|cff66bbffCD|r " .. words
            end
            row.note:SetText(words)
        end
    end
end

-- the character's professions that have a crafting window, as the game's own side tabs pick them
local function professions()
    local rows = {}
    if not GetProfessions then return rows end
    local function add(...)
        for i = 1, select("#", ...) do
            local index = select(i, ...)
            if index then
                local name, icon, rank, maxRank, _, offset, line = GetProfessionInfo(index)
                local spell = offset and C_SpellBook.GetSpellBookItemInfo(offset + 1, Enum.SpellBookSpellBank.Player)
                if spell and spell.spellID and C_TradeSkillUI.CanTradeSkillShowCraftingUI(spell.spellID) then
                    rows[#rows + 1] = { line = line, label = safeStr(name, "?"), icon = icon,
                        rank = safeNum(rank, 0) .. " / " .. safeNum(maxRank, 0) }
                end
            end
        end
    end
    add(GetProfessions())
    return rows
end

-- what the list says when there is nothing to pick: the game's own words for a character without a profession
local function noProfession()
    local first, second, cooking, fishing, firstAid = GetProfessions()
    if first or second or cooking or fishing or firstAid then return "None of your professions has recipes." end
    return "|cffffd100" .. (PROFESSIONS_FIRST_PROFESSION or "First Profession") .. "|r\n\n"
        .. (PROFESSIONS_MISSING_PROFESSION or "Visit a profession trainer to learn one.")
end

local function switchProfession(page)
    page.switching = not page.switching
    page.choosing, page.list.offset = false, 0
    craft:Refresh()
end

local function clickRow(page, item)
    if item.line then
        page.switching, page.picked, page.list.offset = false, nil, 0
        if item.line ~= openLine() and not C_TradeSkillUI.OpenTradeSkill(item.line) then
            Kit.Say(item.label .. " did not open.")
        end
    elseif item.header then
        page.collapsed[item.header] = not page.collapsed[item.header]
    elseif item.id then -- before the filter rows: a recipe has a category too
        if linkedRecipe(item.id) then return end
        page.picked = item.id
    elseif item.done then
        page.choosing, page.list.offset = false, 0
    elseif item.reset then
        clearFilters(page)
    elseif item.key then
        page[item.key] = not page[item.key]
    elseif item.category then
        page.hidden[item.category] = not page.hidden[item.category] or nil
    end
    craft:Refresh()
end

-- the game tables' thresholds (green lies halfway between yellow and grey)
local function levelsOf(id)
    local data = craftData(openLine(), id)
    if not data then return nil end
    return { orange = data[1] > 0 and data[1] or nil, yellow = data[2], green = math.floor((data[2] + data[3]) / 2),
        grey = data[3] }
end

-- that a recipe is a timed one, and how long until it can be made again
local function timed(id)
    local left, every = cooling(id), UI.CraftCooldowns.Every(id)
    if left > 0 then return "|cffd96a5aCooldown: ready in " .. UI.CraftCooldowns.Span(left) .. "|r" end
    return every and "|cff66bbffTimed craft, once per " .. UI.CraftCooldowns.Span(every) .. "|r" or ""
end

-- the line over the buttons: what the craft asks for, and what keeps it from being made now
local function blocked(id, list)
    local missing = {}
    for _, item in ipairs(list) do
        if item.have < item.need then missing[#missing + 1] = (item.need - item.have) .. " x " .. item.name end
    end
    local words = requirements(id)
    if #missing > 0 then
        words = words .. (words ~= "" and "   " or "") .. "|cffd96a5aMissing: " .. table.concat(missing, ", ") .. "|r"
    end
    return words
end

-- an enchant is cast onto an item: ours lists what may take it and the click picks one
local function enchants(id)
    local schematic = C_TradeSkillUI.GetRecipeSchematic and C_TradeSkillUI.GetRecipeSchematic(id, false)
    local kind = schematic and schematic.recipeType
    return C_TradeSkillUI.CraftEnchant ~= nil and not UI.Secret(kind) and Enum.TradeskillRecipeType ~= nil
        and kind ~= nil and kind == Enum.TradeskillRecipeType.Enchant
end

-- The other player's item in the trade window's "will not be traded" slot.
local TRADE_SLOT = 7
local function tradeItem()
    if not (TradeFrame and TradeFrame:IsShown() and GetTradeTargetItemLink) then return nil end
    local link = GetTradeTargetItemLink(TRADE_SLOT)
    if UI.Secret(link) then return nil end
    return link
end

-- an enchant for someone else's item is cast first and then given its target, as in the game's own window
local function enchantTrade(id)
    C_TradeSkillUI.CraftRecipe(id, 1)
    if SpellIsTargeting and SpellIsTargeting() then
        ClickTargetTradeButton(TRADE_SLOT)
    else
        Kit.Say("The enchant did not ask for a target. Cast it from the game's own profession window.")
    end
end

-- our own list: the controller walks it, which it cannot be relied on to do in a context menu
local picker
local PICK_ROWS = 14
local function openPicker(entries, at)
    if not picker then
        picker = Kit.Small({
            name = "MonraEnchantPick", width = 320,
            prompts = { { key = "PAD1", label = "Enchant" }, { key = "PAD2", label = "Close" } },
            dress = function(window)
                local back = window:CreateTexture(nil, "BACKGROUND")
                back:SetAllPoints()
                back:SetColorTexture(0.05, 0.045, 0.038, 0.97)
                UI.Border(window)
                window.title = UI.Font(window, 14, "CENTER")
                window.title:SetPoint("TOP", 0, -10)
                window.title:SetText("Enchant")
                window.rows = {}
                local close = CreateFrame("Button", nil, window)
                close:SetSize(24, 24)
                close:SetPoint("TOPRIGHT", -4, -4)
                local cross = UI.Font(close, 18, "CENTER")
                cross:SetPoint("CENTER")
                cross:SetText("\195\151")
                close:SetScript("OnClick", function() window:Hide() end)
                close.padSkip = true -- B closes
            end,
        })
        picker:SetFrameStrata("DIALOG")
        picker:SetPoint("CENTER")
    end
    -- more than fit: the last row turns to the next lot
    if #entries > PICK_ROWS then
        local all, from = entries, at or 1
        entries = {}
        for i = from, math.min(from + PICK_ROWS - 2, #all) do entries[#entries + 1] = all[i] end
        local after = from + PICK_ROWS - 1
        entries[#entries + 1] = { label = "|cffffd100More...|r",
            run = function() openPicker(all, after <= #all and after or 1) end }
    end
    local count = #entries
    for i = 1, math.max(count, #picker.rows) do
        local row = picker.rows[i]
        if not row then
            row = CreateFrame("Button", nil, picker)
            row:SetSize(300, 24)
            row:SetPoint("TOPLEFT", 10, -32 - (i - 1) * 26)
            UI.Skin.Button(row, "gold")
            row.words = UI.Font(row, 12, "CENTER")
            row.words:SetPoint("CENTER")
            row:SetScript("OnClick", function(self)
                picker:Hide()
                self.run()
            end)
            picker.rows[i] = row
        end
        local entry = i <= count and entries[i]
        row:SetShown(entry and true or false)
        if entry then
            row.words:SetText(entry.label)
            row.run = entry.run
        end
    end
    picker:SetHeight(42 + count * 26)
    picker:Show()
end

local function pickEnchantTarget(id)
    local targets = {}
    for _, guid in ipairs(C_TradeSkillUI.GetEnchantItems(id) or {}) do
        local location = C_Item.GetItemLocation(guid)
        local link = location and C_Item.GetItemLink(location)
        if not UI.Secret(link) and link then
            targets[#targets + 1] = { guid = guid, location = location, link = link }
        end
    end
    local entries = {}
    local theirs = tradeItem()
    if theirs then
        entries[1] = { label = "|cffffd100Trade:|r " .. theirs, run = function() enchantTrade(id) end }
    end
    for _, target in ipairs(targets) do
        local worn = target.location.IsEquipmentSlot and target.location:IsEquipmentSlot()
        entries[#entries + 1] = {
            label = target.link .. (worn and "  |cff888888(worn)|r" or ""),
            run = function()
                -- looked up again: the bags may have changed while the list stood open
                local now = C_Item.GetItemLocation(target.guid)
                if not now then return Kit.Say("That item is no longer there.") end
                C_TradeSkillUI.CraftEnchant(id, 1, {}, now)
            end,
        }
    end
    if #entries == 0 then
        return Kit.Say("Nothing in your bags, on you or in the trade window can take this enchant.")
    end
    openPicker(entries)
end

local function create(anchor, id, count)
    if enchants(id) then return pickEnchantTarget(id) end
    C_TradeSkillUI.CraftRecipe(id, count)
end

-- the profession's own link, into the chat line or the macro being written
local function shareProfession()
    local link = C_TradeSkillUI.GetTradeSkillListLink and C_TradeSkillUI.GetTradeSkillListLink()
    if UI.Secret(link) or not link then return Kit.Say("This profession cannot be linked.") end
    if Kit.ActiveChat() or (UI.macroText and UI.macroText:HasFocus()) then
        Kit.InsertLink(link)
    else
        Kit.OpenChat(link)
    end
end

local function detail(page, chosen)
    local id = chosen and chosen.id
    if id ~= page.shown then
        page.shown, page.count = id, 1
        page.places.offset = 0
    end
    page.result:SetShown(chosen ~= nil)
    page.result.icon:SetTexture(chosen and chosen.icon or 134400)
    page.name:SetText(chosen and chosen.name or "")
    local c = chosen and DIFFICULTY[chosen.difficulty]
    local words = c and ("|cff" .. c[1] .. c[2] .. "|r") or chosen and not chosen.learned and "Not learned" or ""
    page.skill:SetText(words)
    local base = chosen and C_TradeSkillUI.GetBaseProfessionInfo and C_TradeSkillUI.GetBaseProfessionInfo()
    page.bar:Set(chosen and levelsOf(id) or nil, base and safeNum(base.skillLevel, 0) or 0)
    page.tools:SetText(timed(id))

    local list = chosen and ingredients(id) or {}
    local ids, lacking, unpriced = {}, 0, false
    for _, item in ipairs(list) do
        ids[item.id] = true
        item.have = held(item.id)
        item.price = priceOf(item.id)
        item.name, item.icon = itemName(item.id), C_Item.GetItemIconByID(item.id)
        local short = math.max(0, item.need - item.have)
        if item.price then lacking = lacking + short * item.price elseif short > 0 then unpriced = true end
    end
    local output = chosen and select(2, ingredients(id)) or 0
    if output > 0 then ids[output] = true end -- its vendor price arrives with the item's data
    local data = chosen and craftData(openLine(), id)
    -- the names of the recipe item and of the tools
    local named = { data and data[6] > 0 and data[6] or nil }
    local tools = UI.CraftNeeds and id and UI.CraftNeeds[id]
    for i = 2, tools and #tools or 1 do named[#named + 1] = tools[i] end
    for _, item in ipairs(named) do
        ids[item] = true
        if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(item) end
    end
    page.reagentIDs = ids
    page.materials:Set(list)

    page.most = chosen and chosen.can or 0
    page.count = math.max(1, math.min(page.most, page.count))
    local cost, vendor, auction
    if chosen then cost, vendor, auction = worth(id) end
    local times = page.count
    drawProfit(page, chosen, cost, vendor, auction, times)
    local head = cost and "Materials " .. coins(cost * times) or ""
    if head ~= "" and times > 1 then head = head .. " for " .. times .. " crafts" end
    if lacking > 0 and not unpriced then head = head .. "      still to buy " .. coins(lacking) end
    page.money:SetText(chosen and head or "")
    local places = chosen and sources(chosen, function(recipeID)
        page.picked = recipeID
        craft:Refresh()
    end) or {}
    if chosen then addonSections(places, id) end
    page.places:Set(places)

    page.less:SetShown(page.most > 1)
    page.more:SetShown(page.most > 1)
    page.amount:SetShown(page.most > 1)
    if not page.amount:HasFocus() then page.amount:SetText(tostring(page.count)) end
    -- a learned recipe keeps its buttons: greyed out while materials are missing or it is cooling down
    local mine, ready = chosen ~= nil and chosen.learned, page.most > 0 and cooling(id) == 0
    for _, button in ipairs({ page.one, page.all }) do
        button:SetShown(mine)
        button:SetEnabled(ready)
        button:SetAlpha(ready and 1 or 0.4)
    end
    page.why:SetText(mine and blocked(id, list) or requirements(id))
    page.one:SetText(page.count > 1 and "Create " .. page.count or "Create")
    page.all:SetText(page.most > 1 and "Create all (" .. page.most .. ")" or "Create all")
    page.track:SetShown(chosen ~= nil and C_TradeSkillUI.SetRecipeTracked ~= nil)
    page.track:SetText(tracked(id) and "Untrack" or "Track")
    page.toList:SetShown(chosen ~= nil)
    page.favorite:SetShown(chosen ~= nil and chosen.learned and C_TradeSkillUI.SetRecipeFavorite ~= nil)
    page.favorite:SetText(chosen and chosen.favorite and "Unfavourite" or "Favourite")
end

local recipes = {
    key = "craft", label = "Recipes",
    events = { "TRADE_SKILL_LIST_UPDATE", "BAG_UPDATE_DELAYED", "TRACKED_RECIPE_UPDATE", "PLAYER_EQUIPMENT_CHANGED" },
    prompts = { { key = "A", label = "Select" }, { key = "X", label = "Change profession" },
        { key = "B", label = "Back / close" } },
    onX = function(page)
        if openLine() ~= 0 and #professions() > 1 then switchProfession(page) end
    end,
    -- B steps back out of the profession list or the filters before it closes the window
    onCancel = function(page)
        if not (page.switching or page.choosing) then return false end
        page.switching, page.choosing, page.list.offset = false, false, 0
        craft:Refresh()
        return true
    end,
    build = function(page)
        Kit.Panel(page, 14, -92, 280, 494)
        Kit.Panel(page, 302, -92, 444, 494)
        page.search, page.count, page.sort = "", 1, 1
        page.hidden, page.collapsed = {}, {}

        page.filter = Kit.Button(page, "Filters", 129, function()
            page.choosing = not page.choosing
            page.list.offset = 0
            craft:Refresh()
        end)
        page.filter:SetPoint("TOPLEFT", 22, -130)
        page.order = Kit.Button(page, "Sort", 129, function()
            page.sort = page.sort % #SORTS + 1
            page.list.offset, page.choosing = 0, false
            craft:Refresh()
        end)
        page.order:SetPoint("TOPLEFT", 157, -130)
        page.list = Kit.List(page, { x = 22, y = -162, width = 264, rows = 14, height = 28, build = listRow,
            start = function(item) return item.id ~= nil end, -- a recipe, not a heading
            draw = function(row, item) drawRow(page, row, item) end,
            click = function(item) clickRow(page, item) end,
            enter = function(row, item) if item.id then recipeTip(row, item.id) end end })
        page.lists[1] = page.list
        page.switch = Kit.Button(page, "Change profession", 264, function() switchProfession(page) end)
        page.switch:SetPoint("TOPLEFT", 22, -558)
        searchBox(page)
        page.share = Kit.Button(page, "Link", 70, shareProfession)
        page.share:SetPoint("TOPRIGHT", page, "TOPLEFT", X + WIDE - 108, -98)
        page.empty = text(page, 13, MUTED, "CENTER")
        page.empty:SetPoint("CENTER", page, "TOPLEFT", 154, -300)
        page.empty:SetWidth(240)
        page.empty:SetWordWrap(true)

        local result = CreateFrame("Button", nil, page)
        result:SetPoint("TOPLEFT", X, -100)
        result:SetSize(42, 42)
        result.icon = tex(result, "ARTWORK", 0)
        result.icon:SetPoint("TOPLEFT", 1, -1)
        result.icon:SetPoint("BOTTOMRIGHT", -1, 1)
        Kit.Lines(result, GOLD[1], GOLD[2], GOLD[3], 0.7)
        result.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        result:SetScript("OnEnter", function(self) if page.picked then recipeTip(self, page.picked) end end)
        result:SetScript("OnLeave", GameTooltip_Hide)
        result:SetScript("OnClick", function()
            if page.picked then linkedRecipe(page.picked) end
        end)
        page.result = result
        page.name = text(page, 18, Kit.GOLD_TEXT)
        page.name:SetPoint("TOPLEFT", X + 52, -102)
        page.name:SetWidth(190)
        page.skill = text(page, 12, MUTED)
        page.skill:SetPoint("TOPLEFT", X + 52, -124)
        page.skill:SetWidth(WIDE - 160)
        page.favorite = Kit.Button(page, "Favourite", 100, function()
            local info = page.picked and C_TradeSkillUI.GetRecipeInfo(page.picked)
            if not info then return end
            C_TradeSkillUI.SetRecipeFavorite(page.picked, not info.favorite)
            craft:Refresh()
        end)
        page.favorite:SetPoint("TOPLEFT", X + WIDE - 100, -98)
        -- the materials of as many crafts as the amount says, onto this recipe's shopping list
        page.toList = Kit.Button(page, "To list", 100, function()
            if not page.picked then return end
            local items = {}
            for _, item in ipairs(ingredients(page.picked)) do items[item.id] = item.need * page.count end
            if not next(items) then return end
            UI.Shopping.Add(page.name:GetText() or "Recipe", items)
            craft:Go("shop")
        end)
        page.toList:SetPoint("TOPLEFT", X + WIDE - 100, -124)

        local Cards = UI.CraftCards
        page.bar = Cards.SkillBar(page, X + 52, -140, WIDE - 162)
        Cards.Heading(page, X, -172, WIDE, "Materials")
        page.tools = text(page, 11, TEXT, "RIGHT")
        page.tools:SetPoint("TOPRIGHT", page, "TOPLEFT", X + WIDE, -174)
        page.tools:SetWidth(WIDE - 90)
        page.materials = Cards.Tiles(page, X, -198, WIDE, {
            click = function(item)
                if not findAtAuction(item.name) then linked(itemLink(item.id)) end
            end,
            enter = function(tile, item)
                GameTooltip:SetOwner(tile, "ANCHOR_RIGHT")
                if pcall(GameTooltip.SetItemByID, GameTooltip, item.id) then
                    if item.price then GameTooltip:AddLine("Each: " .. coins(item.price), 1, 1, 1) end
                    if auctionOpen() then GameTooltip:AddLine("Shift-click: search the auction house", 0.5, 0.8, 1) end
                    GameTooltip:Show()
                end
            end })
        local half = math.floor((WIDE - 10) / 2)
        page.vendorCard = Cards.Profit(page, X, -288, half, 78)
        page.auctionCard = Cards.Profit(page, X + half + 10, -288, half, 78)
        page.money = text(page, 12, MUTED)
        page.money:SetPoint("TOPLEFT", X + 2, -374)
        page.money:SetWidth(WIDE - 4)
        Cards.Heading(page, X, -398, WIDE, "Needs and where to get it")
        page.why = text(page, 12, TEXT)
        page.why:SetPoint("TOPLEFT", X + 2, -520)
        page.why:SetWidth(WIDE - 4)
        page.why:SetWordWrap(false)
        page.places = Kit.List(page, { x = X, y = -422, width = WIDE - 8, rows = 3, height = 26,
            build = function(row)
                row.name = text(row, 12, TEXT)
                row.name:SetPoint("LEFT", 6, 0)
                row.name:SetWidth(WIDE - 70)
                row.note = text(row, 11, Kit.GOLD_TEXT, "RIGHT")
                row.note:SetPoint("RIGHT", -8, 0)
            end,
            draw = function(row, line)
                row.name:SetText(line.words)
                Kit.Color(row.name, line.color or TEXT)
                row.note:SetText(line.go and "Show >" or "")
            end,
            click = function(line) if line.go then line.go() end end,
            enter = function(row, line)
                GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
                GameTooltip:SetText(line.words, 1, 1, 1, 1, true)
                if line.go then GameTooltip:AddLine("Click to follow.", GOLD[1], GOLD[2], GOLD[3]) end
                GameTooltip:Show()
            end })
        page.lists[2] = page.places

        local function button(x, width, label, act)
            local b = Kit.Button(page, label, width, act)
            b:SetPoint("TOPLEFT", x, -542)
            return b
        end
        local function step(by)
            page.count = math.max(1, math.min(page.most, page.count + by))
            craft:Refresh()
        end
        page.less = button(X, 24, "-", function() step(-1) end)
        -- how many, stepped with - and + or typed
        local amount = CreateFrame("EditBox", nil, page)
        amount.monraField = true -- the pad keyboard may fill it
        amount:SetPoint("CENTER", page, "TOPLEFT", X + 38, -555)
        amount:SetSize(28, 22)
        amount:SetAutoFocus(false)
        amount:SetNumeric(true)
        amount:SetMaxLetters(4)
        amount:SetFontObject(ChatFontNormal)
        amount:SetJustifyH("CENTER")
        amount.padSkip = true
        amount:SetScript("OnTextChanged", function(self, typed)
            local n = typed and tonumber(self:GetText())
            if not n then return end
            page.count = math.max(1, math.min(page.most, n))
            craft:Refresh()
        end)
        amount:SetScript("OnEscapePressed", amount.ClearFocus)
        amount:SetScript("OnEnterPressed", amount.ClearFocus)
        amount:SetScript("OnHide", amount.ClearFocus)
        amount:SetScript("OnEditFocusLost", function(self) self:SetText(tostring(page.count)) end)
        page.amount = amount
        page.more = button(X + 52, 24, "+", function() step(1) end)
        page.one = button(X + 78, 76, "Create", function()
            if page.picked then create(page.one, page.picked, page.count) end
        end)
        Kit.Picked(page.one):SetShown(true)
        page.all = button(X + 156, 100, "Create all", function()
            if page.picked and page.most > 0 then create(page.all, page.picked, page.most) end
        end)
        page.track = button(X + 260, 56, "Track", function()
            if not (page.picked and C_TradeSkillUI.SetRecipeTracked) then return end
            C_TradeSkillUI.SetRecipeTracked(page.picked, not tracked(page.picked), false)
            craft:Refresh()
        end)

        -- walking up to an anvil fires no event: look once a second whether what the game asks for changed
        local since, seen = 0, nil
        page:SetScript("OnUpdate", function(_, elapsed)
            since = since + elapsed
            if since < 1 then return end
            since = 0
            local now = (page.picked or "") .. requirements(page.picked)
            if seen and now ~= seen then craft:Refresh() end
            seen = now
        end)

        -- filter GET_ITEM_INFO_RECEIVED so unrelated item lookups don't redraw the whole recipe list
        local itemInfo = CreateFrame("Frame", nil, page)
        itemInfo:RegisterEvent("GET_ITEM_INFO_RECEIVED")
        itemInfo:SetScript("OnEvent", function(_, _, itemID)
            if craft and craft:IsShown() and not UI.Secret(itemID) and itemID
                and page.reagentIDs and page.reagentIDs[itemID] then
                wipe(gains) -- a price the list was waiting for
                craft:Refresh()
            end
        end)
    end,
    refresh = function(page)
        local all = allRecipes()
        local found, chosen = {}, nil
        for _, recipe in ipairs(all) do
            if wanted(page, recipe) then found[#found + 1] = recipe end
            -- what is being looked at stays on the right even when a filter takes it off the list
            if recipe.id == page.picked then chosen = recipe end
        end
        local rows = rowsFor(page, found)
        if not chosen then
            for _, row in ipairs(rows) do
                if row.id then chosen = row break end
            end
            -- (a recipe asked for while the game still loads its profession stays wanted)
            local loading = C_TradeSkillUI.IsDataSourceChanging and C_TradeSkillUI.IsDataSourceChanging()
            if chosen and not loading then page.picked = chosen.id end
        end
        local line = openLine()
        local own = professions()
        local picking = page.switching or line == 0
        page.share:SetShown(not picking and C_TradeSkillUI.GetTradeSkillListLink ~= nil)
        page.filter:SetShown(not picking)
        page.order:SetShown(not picking)
        page.switch:SetShown(line ~= 0 and #own > 1)
        page.switch:SetText(page.switching and "Back to recipes" or "Change profession")
        if picking then
            page.list:Set(own)
            page.empty:SetText(#own > 0 and "" or noProfession())
        else
            page.list:Set(page.choosing and filterRows(page, all) or rows)
            page.empty:SetText((page.choosing or #rows > 0) and "" or #all == 0 and "No recipes learned yet."
                or "Nothing matches.")
        end
        local n = filterCount(page)
        page.filter:SetText(page.choosing and "Done" or n > 0 and "Filters (" .. n .. ")" or "Filters")
        page.order:SetText("Sort: " .. SORTS[page.sort])
        detail(page, chosen)
    end,
    hidden = function(page)
        page.choosing, page.switching = false, false
        if not craft._closing then C_TradeSkillUI.CloseTradeSkill() end
    end,
}

UI.Module("skinchar", function()
    if craft then return end
    local levelling, shopping = UI.CraftLevel.Pages({
        priceOf = priceOf, itemName = itemName, findAtAuction = findAtAuction,
        linked = function(itemID) linked(itemLink(itemID)) end,
        refresh = function() craft:Refresh() end,
        open = function(key) craft:Go(key) end,
    })
    craft = Kit.Window({ name = "MonraCraftFrame", pages = { recipes, levelling, shopping }, alone = true, width = WIDTH, title = function()
        local info = C_TradeSkillUI.GetBaseProfessionInfo and C_TradeSkillUI.GetBaseProfessionInfo()
        if openLine() == 0 then return "Professions", #professions() > 0 and "Choose a profession" or "" end
        local profName = safeStr(info.professionName, "Professions")
        local lvl = math.floor(safeNum(info.skillLevel, 0))
        local maxLvl = math.floor(safeNum(info.maxSkillLevel, 0))
        local under = ("Skill %d / %d"):format(lvl, maxLvl)
        -- where the enchanter is told how to disenchant with our bags
        local enchanting = info.professionID == 333 or info.parentProfessionID == 333
        if enchanting and IsPlayerSpell and IsPlayerSpell(13262) then
            under = under .. "   |cffb48cffDisenchant: Alt + click an item in your bags. Controller: right stick "
                .. "(green items), or Y.|r"
        end
        return profName ~= "" and profName or "Professions", under
    end })

    if ShowProfessionsFrame and C_TradeSkillUI then
        -- not in a fight: opening from here would be blocked and blamed on us
        ShowProfessionsFrame = function()
            -- the game calls this again for every profession opened from its own window (its side tabs, a cast)
            if gameShown() then return leave(craft) end
            if InCombatLockdown() then
                -- ours already up just shows the profession the game switched to; closing it would lose the window
                if craft:IsShown() then return craft:Refresh() end
                C_TradeSkillUI.CloseTradeSkill()
                return Kit.Say(ERR_NOT_IN_COMBAT or "Not in combat.")
            end
            open(craft, "craft")
        end
    end
    -- The professions key (K). The game has no toggle for ours: until its own window is loaded it only asks to show
    -- professions, so ours never closed on a second press. The key is ours, and the game's while its window is up.
    local rebind
    if ShowProfessionsFrame and C_TradeSkillUI then
        rebind = Kit.Keys({ { "TOGGLEPROFESSIONBOOK", "MonraProfessionsToggle", function()
            if craft:IsShown() then craft:Hide() return end
            if InCombatLockdown() then return Kit.Say(ERR_NOT_IN_COMBAT or "Not in combat.") end
            open(craft, "craft")
        end, function() return not gameShown() end } })
    end
    -- and the game may show its window without asking (the objective tracker, other addons): ours goes then
    local function watch()
        if not ProfessionsFrame then return false end
        ProfessionsFrame:HookScript("OnShow", function()
            leave(craft)
            if rebind then rebind() end
        end)
        ProfessionsFrame:HookScript("OnHide", function() if rebind then rebind() end end)
        return true
    end
    if not watch() then
        local wait = CreateFrame("Frame")
        wait:RegisterEvent("ADDON_LOADED")
        wait:SetScript("OnEvent", function(self)
            if watch() then self:UnregisterAllEvents() end
        end)
    end
    local events = CreateFrame("Frame")
    for _, event in ipairs({ "TRADE_SKILL_CLOSE", "OPEN_RECIPE_RESPONSE" }) do
        pcall(events.RegisterEvent, events, event)
    end
    events:SetScript("OnEvent", function(_, event, recipeID)
        if event == "OPEN_RECIPE_RESPONSE" then
            -- (whatever asked: another addon, the tracker; a search or filter must not keep it off the screen)
            local page = craft:Page("craft")
            if UI.Secret(recipeID) or not recipeID then return end
            page.picked, page.choosing = recipeID, false
            craft:Refresh()
        else leave(craft) end
    end)
end)
