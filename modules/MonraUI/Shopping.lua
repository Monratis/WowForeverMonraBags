-- Shopping lists of materials, shared by the crafting window (which makes them) and our auction window (which buys
-- from them), and what one of an item costs.
local UI = MonraUI.UI
local Shopping = {}
UI.Shopping = Shopping

local function number(value, fallback)
    if value == nil or (issecretvalue and issecretvalue(value)) or type(value) ~= "number" then return fallback end
    return value
end

local function auctionator()
    return Auctionator and Auctionator.API and Auctionator.API.v1
end

local function ask(method, ...)
    local api = auctionator()
    if not (api and api[method]) then return nil end
    local ok, value = pcall(api[method], "MonraUI", ...)
    if ok then return value end
end

function Shopping.VendorPrice(itemID) return ask("GetVendorPriceByItemID", itemID) end

-- Which auction house the player uses: ours, else Auctionator's, else the game's own.
function Shopping.OwnAuction()
    return UI.Auction ~= nil and UI.Auction.Used ~= nil and UI.Auction.Used() or false
end

-- searches an exact name in Auctionator; false without Auctionator or when it cannot search now
function Shopping.SearchAuctionator(name)
    local api = auctionator()
    if not (api and api.MultiSearchExact) then return false end
    return (pcall(api.MultiSearchExact, "MonraUI", { name }))
end

-- Returns what one costs at its cheapest (vendor or auction), and the auction's price alone.
function Shopping.Price(itemID)
    local auction
    if MonraAHData then auction = MonraAHData.Price(itemID) end
    if not auction then auction = ask("GetAuctionPriceByItemID", itemID) end
    if not auction and TSM_API and TSM_API.GetCustomPriceValue then
        local ok, value = pcall(TSM_API.GetCustomPriceValue, "DBMarket", "i:" .. itemID)
        if ok then auction = value end
    end
    local vendor = Shopping.VendorPrice(itemID)
    if vendor and (not auction or vendor < auction) then return vendor, auction end
    return auction, auction
end

-- "..." while the game has not told the name yet
function Shopping.Name(itemID)
    local name = C_Item.GetItemNameByID(itemID)
    if name and not (issecretvalue and issecretvalue(name)) then return name end
    if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(itemID) end
    return "..."
end

-- in the bags and the bank together
function Shopping.Held(itemID) return number(C_Item.GetItemCount(itemID, true), 0) end

-- { { name, items = { [itemID] = how many }, bought = { [itemID] = { count, held } } } }
function Shopping.All()
    local db = UI.DB()
    db.craftLists = db.craftLists or {}
    return db.craftLists
end

-- A list is only gone after a yes (our own question box, never the game's StaticPopup).
function Shopping.AskDelete(list, after)
    local Popup = MonraPopup
    if not (list and Popup) then return end
    Popup.Dialogs.MONRA_DELETE_LIST = Popup.Dialogs.MONRA_DELETE_LIST or {
        text = "Delete the shopping list \"%s\"?",
        button1 = YES,
        button2 = NO,
        OnAccept = function(box)
            local all = Shopping.All()
            for i = #all, 1, -1 do
                if all[i] == box.data.list then table.remove(all, i) end
            end
            box.data.after()
        end,
    }
    Popup.Show("MONRA_DELETE_LIST", list.name, nil, { list = list, after = after })
end

-- Puts materials on the list of that name, making it if need be. replace: they are what the list holds now (a route
-- or a step listed again), else they come on top of what it has.
function Shopping.Add(name, items, replace)
    local all, list = Shopping.All(), nil
    for _, one in ipairs(all) do
        if one.name == name then list = one end
    end
    if not list then
        list = { name = name, items = {} }
        all[#all + 1] = list
    end
    if replace then list.items = {} end
    for id, count in pairs(items) do list.items[id] = (list.items[id] or 0) + count end
    return list
end

-- What was bought and still waits in the mail: not in the bags yet, not to be bought again. What arrived is taken
-- off step by step, each time more of it is held than the last time looked.
local function settle(list, itemID, held)
    local bought = list.bought and list.bought[itemID]
    if not bought then return 0 end
    if held > bought.held then bought.count = bought.count - (held - bought.held) end
    bought.held = held
    if bought.count <= 0 then
        list.bought[itemID] = nil
        return 0
    end
    return bought.count
end

function Shopping.Settle()
    for _, list in ipairs(Shopping.All()) do
        for itemID in pairs(list.bought or {}) do settle(list, itemID, Shopping.Held(itemID)) end
    end
end

-- every change of the bags is looked at, a list on screen or not: what is collected and used up at once still counts
if CreateFrame then
    local watch = CreateFrame("Frame")
    watch:RegisterEvent("BAG_UPDATE_DELAYED")
    watch:SetScript("OnEvent", Shopping.Settle)
end

function Shopping.Bought(list, itemID, count)
    local held = Shopping.Held(itemID)
    local before = settle(list, itemID, held)
    list.bought = list.bought or {}
    list.bought[itemID] = { count = before + count, held = held }
end

-- The list as rows, what is still to buy first, and what it costs. Returns rows, total, how many have no price.
function Shopping.Rows(list)
    local rows, total, unpriced = {}, 0, 0
    for id, need in pairs(list and list.items or {}) do
        local have = Shopping.Held(id)
        local mail = settle(list, id, have)
        local short = math.max(0, need - have - mail)
        local price = Shopping.Price(id)
        local vendor = Shopping.VendorPrice(id)
        local from = short > 0 and (vendor and price and vendor <= price and "Vendor" or "Auction")
            or have < need and "Mail" or "Done"
        rows[#rows + 1] = { id = id, need = need, have = have, short = short, price = price, from = from,
            cost = price and price * short or nil }
        if short > 0 then
            if price then total = total + price * short else unpriced = unpriced + 1 end
        end
    end
    table.sort(rows, function(a, b)
        if (a.short == 0) ~= (b.short == 0) then return b.short == 0 end
        if a.from ~= b.from then return a.from < b.from end
        return a.id < b.id
    end)
    return rows, total, unpriced
end

-- What is still to buy at the auction becomes a shopping list of Auctionator's, which handles it from there. False
-- without Auctionator, or while the game has not told every name yet (nothing is sent half).
function Shopping.ToAuctionator(list)
    local api = auctionator()
    if not (api and api.CreateShoppingList) then return false end
    local terms = {}
    for _, row in ipairs((Shopping.Rows(list))) do
        local name = row.from == "Auction" and Shopping.Name(row.id)
        if name == "..." then return false end
        if name then
            terms[#terms + 1] = ask("ConvertToSearchString",
                { searchString = name, isExact = true, quantity = row.short }) or name
        end
    end
    return (pcall(api.CreateShoppingList, "MonraUI", "Monra: " .. list.name, terms))
end
