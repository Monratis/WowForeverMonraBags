-- The Buy page of our auction window: categories and filters on the left, what is on sale in the middle, the picked
-- item with its offers on the right. Searching asks the server on a click or Enter only. Nothing is paid without the
-- question in the middle of the window.
local UI = MonraUI.UI
local A = UI.Auction

local ROWS, STEP = 14, 35
local CATS, CAT_STEP = 11, 24
local OFFERS, OFFER_STEP = 5, 28
local QUALITIES = { "Any", "Common+", "Uncommon+", "Rare+", "Epic+" }
local RARITY = { "PoorQuality", "CommonQuality", "UncommonQuality", "RareQuality", "EpicQuality", "LegendaryQuality",
    "ArtifactQuality" }

local page = {}
A.pages.buy = page

local filters = { quality = 1, usable = false, upgrades = false }
local path = {} -- the picked category, its subcategory, the one under it
local sort = { key = "Price", reverse = false }
local results, shownFrom, catFrom = {}, 0, 0
local picked, pickedInfo -- the browse result on the right
local offers, offerFrom, offerPick = {}, 0, 1
local quantity = 1
local searched = false
local ui = {}
-- a material a shopping list asked for: searched now, picked when the search answers
local wanted
local shopping -- the list the material on the right is bought for: { list, itemID }

---------------------------------------------------------------------------
-- Asking the server
---------------------------------------------------------------------------
local function sorts(first, second)
    local order = Enum.AuctionHouseSortOrder
    return { { sortOrder = order[first], reverseSort = sort.reverse }, { sortOrder = order[second], reverseSort = false } }
end

local function copy(list)
    if not list then return nil end
    local out = {}
    for i, value in ipairs(list) do out[i] = value end
    return out
end

local function category()
    local node, list = nil, AuctionCategories
    for depth = 1, #path do
        node = list and list[path[depth]]
        list = node and node.subCategories
    end
    return node
end

local function level(box)
    local value = tonumber(box:GetText())
    return value and value > 0 and value or nil
end

local function filterList()
    local list, F = {}, Enum.AuctionHouseFilter
    local lowest = filters.quality == 1 and 1 or filters.quality
    for i = lowest, #RARITY do
        if F[RARITY[i]] then list[#list + 1] = F[RARITY[i]] end
    end
    if filters.usable then list[#list + 1] = F.UsableOnly end
    if filters.upgrades and F.UpgradesOnly then list[#list + 1] = F.UpgradesOnly end
    return list
end

local draw, drawOffers, drawPanel, pick

local showingFavorites -- the results are the favourites: sorting them must not turn into a search

local function favorites()
    return C_AuctionHouse.FavoritesAreAvailable ~= nil and C_AuctionHouse.FavoritesAreAvailable()
end

local function favorite(itemKey)
    return favorites() and C_AuctionHouse.IsFavoriteItem(itemKey) or false
end

local function setFavorite(itemKey)
    if not favorites() then return end
    local on = not C_AuctionHouse.IsFavoriteItem(itemKey)
    if on and C_AuctionHouse.HasMaxFavorites() then
        return UI.Kit.Say("The favourites list is full.")
    end
    C_AuctionHouse.SetFavoriteItem(itemKey, on)
    draw()
end

local function searchFavorites()
    if not favorites() then return end
    showingFavorites = true
    searched, shownFrom = true, 0
    picked, pickedInfo, offers, wanted, shopping = nil, nil, {}, nil, nil
    C_AuctionHouse.SearchForFavorites(sorts(sort.key, sort.key == "Name" and "Price" or "Name"))
    results = {}
    draw()
    drawPanel()
end

function page.search()
    local node = category()
    local list = filterList()
    if node and node.implicitFilter then list[#list + 1] = node.implicitFilter end
    showingFavorites = false
    searched, shownFrom = true, 0
    picked, pickedInfo, offers, wanted, shopping = nil, nil, {}, nil, nil
    C_AuctionHouse.SendBrowseQuery({
        searchString = ui.search:GetText() or "",
        sorts = sorts(sort.key, sort.key == "Name" and "Price" or "Name"),
        minLevel = level(ui.low),
        maxLevel = level(ui.high),
        filters = list,
        itemClassFilters = node and copy(node.filters),
    })
    results = {}
    draw()
    drawPanel()
end

---------------------------------------------------------------------------
-- The left column
---------------------------------------------------------------------------
local function categoryRows()
    local rows = {}
    local function walk(list, depth, trail)
        for i, node in ipairs(list or {}) do
            local token = node.HasFlag and node:HasFlag("WOW_TOKEN_FLAG")
            if not token then
                local here = { (table.unpack or unpack)(trail) }
                here[depth] = i
                local open = path[depth] == i
                for d = 1, depth - 1 do open = open and path[d] == trail[d] end
                rows[#rows + 1] = { node = node, depth = depth, path = here, open = open }
                if open then walk(node.subCategories, depth + 1, here) end
            end
        end
    end
    walk(AuctionCategories, 1, {})
    return rows
end

local function drawCategories()
    local rows = categoryRows()
    catFrom = math.max(0, math.min(catFrom, #rows - CATS))
    for i = 1, CATS do
        local button, entry = ui.cats[i], rows[i + catFrom]
        button.entry = entry
        button:SetShown(entry ~= nil)
        if entry then
            local sub = entry.depth > 1
            local exact = entry.open and #path == entry.depth
            A.face(button.words, sub and 11 or 13)
            button.words:ClearAllPoints()
            button.words:SetPoint("LEFT", sub and 32 + (entry.depth - 2) * 10 or 18, 0)
            button.words:SetText(entry.node.name)
            A.color(button.words, exact and A.CREAM or sub and A.MUTED or A.TEXT)
            button:SetPicked(exact)
        end
    end
end

local function cycleQuality(back)
    filters.quality = (filters.quality - 1 + (back and -1 or 1)) % #QUALITIES + 1
    ui.quality:SetText(QUALITIES[filters.quality])
end

local function toggle(key, words)
    filters[key] = not filters[key]
    words:SetText(filters[key] and "Yes" or "No")
    A.color(words, filters[key] and A.GOLD or A.MUTED)
end

local function hasUpgradeFilter()
    local wanted = Enum.AuctionHouseFilter.UpgradesOnly
    if not wanted or not C_AuctionHouse.GetFilterGroups then return false end
    for _, group in ipairs(C_AuctionHouse.GetFilterGroups() or {}) do
        for _, filter in ipairs(group.filters or {}) do
            if filter == wanted then return true end
        end
    end
    return false
end

local function buildLeft(frame)
    A.panel(frame, 12, 64, 212, A.H - 74, "RIGHT", 0.5)
    ui.search = A.field(frame, 30, 114, 176, { framed = true, letters = 60, enter = function() page.search() end })
    ui.search:SetJustifyH("LEFT")
    ui.hint = A.label(ui.search, 0, 0, "Search...", 12, A.MUTED)
    ui.hint:ClearAllPoints()
    ui.hint:SetPoint("LEFT", ui.search, "LEFT", 0, 0)
    ui.search:SetScript("OnTextChanged", function(self) ui.hint:SetShown(self:GetText() == "") end)

    A.caption(frame, 26, 148, 170, "Categories")
    ui.cats = {}
    for i = 1, CATS do
        local y = 176 + (i - 1) * CAT_STEP
        local row = A.row(frame, 22, y - 12, 182, CAT_STEP, function(self)
            local entry = self.entry
            if not entry then return end
            local exact = entry.open and #path == entry.depth
            path = { (table.unpack or unpack)(entry.path) }
            if exact then path[entry.depth] = nil end
            drawCategories()
            page.search()
        end, 0.5)
        row.words = A.words(row, 13)
        row.words:SetWidth(160)
        ui.cats[i] = row
    end
    A.wheel(frame, 14, 164, 202, CATS * CAT_STEP, function(by)
        catFrom = catFrom + by
        drawCategories()
    end):SetFrameLevel(frame:GetFrameLevel())

    A.caption(frame, 26, 450, 170, "Filters")
    local function line(i, label)
        local y = 482 + (i - 1) * 25
        A.label(frame, 32, y, label, 12, A.MUTED)
        return y
    end
    local function value(y, initial, color, click)
        local b = CreateFrame("Button", nil, frame)
        A.place(b, frame, 110, y - 11, 94, 22)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        local words = A.words(b, 12, color, false, "RIGHT")
        words:SetPoint("RIGHT", -4, 0)
        words:SetText(initial)
        b:SetScript("OnClick", function(_, mouse) click(words, mouse) end)
        return words, b
    end
    local y = line(1, "Level")
    local function number(x)
        local box = CreateFrame("EditBox", nil, frame)
        box.monraField = true -- the pad keyboard may fill it
        A.place(box, frame, x, y - 10, 30, 20)
        box:SetAutoFocus(false)
        box:SetNumeric(true)
        box:SetMaxLetters(3)
        A.face(box, 12)
        box:SetTextColor(A.GOLD[1], A.GOLD[2], A.GOLD[3])
        box:SetJustifyH("CENTER")
        local under = A.box(box, nil, nil, nil, nil, 0.91, 0.76, 0.38, 0.35)
        under:SetPoint("BOTTOMLEFT")
        under:SetPoint("BOTTOMRIGHT")
        under:SetHeight(1)
        box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        box:SetScript("OnEnterPressed", function(self) self:ClearFocus() page.search() end)
        return box
    end
    ui.low = number(134)
    A.label(frame, 169, y, "-", 12, A.GOLD, false, "CENTER")
    ui.high = number(174)
    y = line(2, "Quality")
    ui.quality = value(y, QUALITIES[filters.quality], A.GOLD, function(_, mouse) cycleQuality(mouse == "RightButton") end)
    y = line(3, "Usable by me")
    ui.usable = value(y, "No", A.MUTED, function(words) toggle("usable", words) end)
    if hasUpgradeFilter() then
        y = line(4, "Only upgrades")
        ui.upgrades = value(y, "No", A.MUTED, function(words) toggle("upgrades", words) end)
    end

    if C_AuctionHouse.SearchForFavorites then
        A.button(frame, 30, 590, 82, 30, "Search", { main = true, click = function() page.search() end })
        A.button(frame, 118, 590, 82, 30, "Favourites", { size = 12, click = searchFavorites })
    else
        A.button(frame, 40, 590, 150, 30, "Search", { main = true, click = function() page.search() end })
    end
end

---------------------------------------------------------------------------
-- The middle: what is on sale
---------------------------------------------------------------------------
local function info(itemKey)
    return itemKey and C_AuctionHouse.GetItemKeyInfo(itemKey)
end

local function needLevel(itemKey)
    local need = C_AuctionHouse.GetItemKeyRequiredLevel and C_AuctionHouse.GetItemKeyRequiredLevel(itemKey)
    return need and need > 0 and need or itemKey.itemLevel or 0
end

local function sameKey(a, b)
    return a and b and a.itemID == b.itemID and a.itemLevel == b.itemLevel and a.itemSuffix == b.itemSuffix
        and a.battlePetSpeciesID == b.battlePetSpeciesID
end

function draw()
    local n = #results
    shownFrom = math.max(0, math.min(shownFrom, n - ROWS))
    for i = 1, ROWS do
        local row, result = ui.rows[i], results[i + shownFrom]
        row.result = result
        row:SetShown(result ~= nil)
        if result then
            local about = info(result.itemKey)
            row.icon:Set(about and about.iconFileID or 134400, about and about.quality)
            row.name:SetText((favorite(result.itemKey) and "* " or "") .. (about and about.itemName or "..."))
            A.color(row.name, A.quality(about and about.quality))
            row.count:SetText(result.totalQuantity > 1 and ("\195\151" .. result.totalQuantity) or "")
            local need = needLevel(result.itemKey)
            row.level:SetText(need > 0 and need or "")
            row.price:Set(result.minPrice)
            row:SetPicked(picked ~= nil and sameKey(picked.itemKey, result.itemKey))
        end
    end
    local all = not C_AuctionHouse.HasFullBrowseResults or C_AuctionHouse.HasFullBrowseResults()
    ui.count:SetText(n == 0 and "" or ("%d of %d%s"):format(math.min(n, shownFrom + ROWS), n, all and "" or "+"))
    ui.empty:SetShown(n == 0)
    ui.empty:SetText(searched and (all and "Nothing on sale matches." or "Searching...")
        or "Type a name or pick a category.")
    for key, head in pairs(ui.heads) do
        local on = sort.key == key
        A.color(head.words, on and A.GOLD or A.MUTED)
        head.mark:SetShown(on)
        head.mark.up = not sort.reverse
        head.mark:SetAlpha(on and 1 or 0)
    end
    ui.up:SetShown(not sort.reverse)
    ui.down:SetShown(sort.reverse)
end

local function scroll(by)
    shownFrom = shownFrom + by
    draw()
    if shownFrom + ROWS * 2 >= #results and C_AuctionHouse.HasFullBrowseResults
        and not C_AuctionHouse.HasFullBrowseResults() then
        C_AuctionHouse.RequestMoreBrowseResults()
    end
end

local function buildMiddle(frame)
    ui.heads = {}
    local function head(key, x, words, anchor)
        local b = CreateFrame("Button", nil, frame)
        local label = A.words(b, 11, A.MUTED, false, anchor)
        label:SetText(words)
        A.place(b, frame, x, 74, 70, 20, anchor == "RIGHT" and "TOPRIGHT" or "TOPLEFT")
        label:SetPoint(anchor, b, anchor)
        b:SetScript("OnClick", function()
            if sort.key == key then sort.reverse = not sort.reverse else sort.key, sort.reverse = key, false end
            if showingFavorites then searchFavorites() elseif searched then page.search() else draw() end
        end)
        local mark = CreateFrame("Frame", nil, b)
        mark:SetSize(9, 6)
        if anchor == "RIGHT" then
            mark:SetPoint("LEFT", b, "RIGHT", 3, 0)
        else
            mark:SetPoint("LEFT", b, "LEFT", (label:GetStringWidth() or 24) + 5, 0)
        end
        ui.heads[key] = { words = label, mark = mark }
        return mark
    end
    head("Name", 244, "Item", "LEFT")
    head("Level", 690, "Level", "RIGHT")
    local priceMark = head("Price", 822, "Cheapest", "RIGHT")
    ui.up = A.chevron(priceMark, true, A.GOLD)
    ui.up:SetPoint("CENTER")
    ui.down = A.chevron(priceMark, false, A.GOLD)
    ui.down:SetPoint("CENTER")
    A.rule(frame, 236, 96, 592)

    A.wheel(frame, 228, 97, 610, ROWS * STEP, scroll)
    ui.rows = {}
    for i = 1, ROWS do
        local y = 115 + (i - 1) * STEP
        local row = A.row(frame, 236, y - 17, 592, STEP, function(self, mouse)
            if not self.result then return end
            if mouse == "RightButton" then return setFavorite(self.result.itemKey) end
            if IsModifiedClick() then
                local link = select(2, C_Item.GetItemInfo(self.result.itemKey.itemID))
                if link and HandleModifiedItemClick(link) then return end
            end
            wanted, shopping = nil, nil -- the player picked something else
            pick(self.result)
        end)
        row.bar = A.box(row, nil, nil, nil, nil, 1, 0.93, 0.73, 1)
        row.bar:SetPoint("LEFT", -2, 0)
        row.bar:SetSize(2, 24)
        row.bar:Hide()
        row.icon = A.icon(row, 28):At(8, 3)
        row.name = A.label(row, 48, 17, "", 14, A.TEXT, false, "LEFT", 268)
        row.count = A.label(row, 364, 17, "", 12, A.MUTED, false, "RIGHT")
        row.level = A.label(row, 454, 17, "", 12, A.TEXT, false, "RIGHT")
        row.price = A.coins(row, 11):At(588, 17)
        local line = A.box(row, 0, STEP - 1, 592, 1, 1, 0.94, 0.82, 0.065)
        line:SetDrawLayer("BORDER")
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:SetScript("OnEnter", function(self)
            if not self.result then return end
            A.tooltip(self, self.result.itemKey)
            if favorites() then
                GameTooltip:AddLine("Right-click: add to or take off favourites", 0.5, 0.8, 1)
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave", GameTooltip_Hide)
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", function(_, delta) scroll(-delta * 3) end)
        ui.rows[i] = row
    end
    ui.empty = A.label(frame, 532, 300, "", 13, A.MUTED, false, "CENTER")
    ui.count = A.label(frame, 236, 615, "", 11, A.MUTED)
    A.label(frame, 668, 615, "Your gold", 11, A.MUTED, false, "RIGHT")
    ui.money = A.coins(frame, 11):At(824, 615)
end

---------------------------------------------------------------------------
-- The right: the picked item and its offers
---------------------------------------------------------------------------
local WHERE = {
    INVTYPE_HEAD = 1, INVTYPE_NECK = 2, INVTYPE_SHOULDER = 3, INVTYPE_BODY = 4, INVTYPE_CHEST = 5, INVTYPE_ROBE = 5,
    INVTYPE_WAIST = 6, INVTYPE_LEGS = 7, INVTYPE_FEET = 8, INVTYPE_WRIST = 9, INVTYPE_HAND = 10, INVTYPE_FINGER = 11,
    INVTYPE_TRINKET = 13, INVTYPE_CLOAK = 15, INVTYPE_WEAPON = 16, INVTYPE_2HWEAPON = 16, INVTYPE_WEAPONMAINHAND = 16,
    INVTYPE_WEAPONOFFHAND = 17, INVTYPE_SHIELD = 17, INVTYPE_HOLDABLE = 17, INVTYPE_RANGED = 18,
    INVTYPE_RANGEDRIGHT = 18, INVTYPE_THROWN = 18, INVTYPE_RELIC = 18, INVTYPE_TABARD = 19,
}

local function about(itemKey)
    local _, _, subType, equip = C_Item.GetItemInfoInstant(itemKey.itemID)
    local words = {}
    if subType and subType ~= "" then words[#words + 1] = subType end
    local need = needLevel(itemKey)
    local slot = equip and WHERE[equip]
    if need > 0 then words[#words + 1] = "level " .. need end
    local text = table.concat(words, "  \194\183  ")
    local link = slot and GetInventoryItemLink("player", slot)
    if link then
        local worn = select(5, C_Item.GetItemInfo(link))
        if worn and worn > 0 then text = text .. ("  (worn: %d)"):format(worn) end
    end
    return text
end

local function commodity()
    return pickedInfo and pickedInfo.isCommodity
end

local function readOffers()
    offers = {}
    if not picked then return end
    local key = picked.itemKey
    if commodity() then
        for i = 1, C_AuctionHouse.GetNumCommoditySearchResults(key.itemID) do
            local r = C_AuctionHouse.GetCommoditySearchResultInfo(key.itemID, i)
            if r then offers[#offers + 1] = r end
        end
    else
        for i = 1, C_AuctionHouse.GetNumItemSearchResults(key) do
            local r = C_AuctionHouse.GetItemSearchResultInfo(key, i)
            if r then offers[#offers + 1] = r end
        end
    end
end

-- how many of a commodity others sell, and what so many of them cost, cheapest first
local function basket(want)
    local have, total = 0, 0
    for _, offer in ipairs(offers) do
        local free = offer.quantity - (offer.numOwnerItems or 0)
        local take = math.min(free, want - have)
        if take > 0 then
            have, total = have + take, total + take * offer.unitPrice
        end
        if have >= want then break end
    end
    return have, total
end

local function mineOffer(offer)
    return offer.containsOwnerItem or offer.containsAccountItem
end

local function topBid(offer)
    return offer.bidder ~= nil and offer.bidder == UnitGUID("player")
end

function drawOffers()
    offerFrom = math.max(0, math.min(offerFrom, #offers - OFFERS))
    local goods = commodity()
    for i = 1, OFFERS do
        local row, offer = ui.offers[i], offers[i + offerFrom]
        row.index = i + offerFrom
        row:SetShown(offer ~= nil)
        if offer then
            if goods then
                row.price:Set(offer.unitPrice)
                row.right:SetText((offer.containsOwnerItem and "yours  " or "") .. "\195\151" .. offer.quantity)
            else
                row.price:Set(offer.buyoutAmount or offer.bidAmount or offer.minBid)
                local note = mineOffer(offer) and "yours" or not offer.buyoutAmount and "bid only"
                    or A.timeLeft(offer.timeLeftSeconds, offer.timeLeft)
                row.right:SetText(note)
            end
            row:SetPicked(not goods and row.index == offerPick)
        end
    end
end

function drawPanel()
    local about1 = pickedInfo
    local key = picked and picked.itemKey
    ui.panelIcon:Set(about1 and about1.iconFileID, about1 and about1.quality)
    ui.title:SetText(about1 and about1.itemName or "")
    A.color(ui.title, A.quality(about1 and about1.quality))
    ui.about:SetText(key and about(key) or "Pick an item to see its offers")
    local have = picked ~= nil
    ui.offersHead:SetShown(have)
    ui.pay:SetShown(have)
    ui.buy:SetShown(have)
    drawOffers()

    local goods = commodity()
    ui.amount:SetShown(have and goods or false)
    local price, bid, note
    if have and goods then
        local available = basket(math.huge)
        if available > 0 and quantity > available then ui.amount:SetText(tostring(available)) end
        -- while the offers are on the way, the amount asked for stands
        quantity = math.max(1, available > 0 and math.min(quantity, available) or quantity)
        local got, total = basket(quantity)
        price = got > 0 and total or nil
        note = got == 0 and (#offers > 0 and "Only your own are on sale." or "Loading offers...") or nil
    elseif have then
        local offer = offers[offerPick]
        if offer and not mineOffer(offer) then
            price = offer.buyoutAmount
            bid = not topBid(offer) and offer.minBid and offer.minBid > 0 and offer.minBid or nil
        end
        note = not offer and "Loading offers..." or mineOffer(offer) and "This auction is yours."
            or topBid(offer) and "Yours is the highest bid." or nil
    end
    ui.price:Set(have and price or nil)
    ui.note:SetText(note or (price and price > GetMoney() and "Not enough gold." or ""))
    ui.buy:SetOff(not price or price > GetMoney())
    ui.bid:SetShown(bid ~= nil)
    if bid then
        ui.bid:SetLabel("Bid " .. UI.Auction.short(bid))
        ui.bid:SetOff(bid > GetMoney())
    end
end

function A.short(amount)
    local gold, silver, copper = math.floor(amount / 10000), math.floor(amount / 100) % 100, amount % 100
    local words = {}
    if gold > 0 then words[#words + 1] = gold .. "g" end
    if silver > 0 then words[#words + 1] = silver .. "s" end
    if copper > 0 or #words == 0 then words[#words + 1] = copper .. "c" end
    return table.concat(words, " ")
end

local function ask(picks)
    if not picked then return end -- an answer can arrive after a new search
    local key = picked.itemKey
    if commodity() then
        -- no order asked for: cheapest first, which the sum of a purchase counts on
        C_AuctionHouse.SendSearchQuery(C_AuctionHouse.MakeItemKey(key.itemID), {}, false)
    else
        local order = Enum.AuctionHouseSortOrder
        C_AuctionHouse.SendSearchQuery(key, { { sortOrder = order.Buyout, reverseSort = false },
            { sortOrder = order.Bid, reverseSort = false } }, false, level(ui.low), level(ui.high))
    end
    if picks then offerPick, offerFrom = 1, 0 end
end

function pick(result)
    local about1 = info(result.itemKey)
    if not about1 then return end -- its name is still on the way
    picked, pickedInfo, offers, quantity = result, about1, {}, 1
    ui.amount:SetText("1")
    A.CloseDialog()
    ask(true)
    draw()
    drawPanel()
end

---------------------------------------------------------------------------
-- Paying
---------------------------------------------------------------------------
local purchase -- a commodity purchase under way: itemID, quantity, total
local paying -- one confirmed, whose answer is still to come even if its question was closed
local ANSWER_TIMEOUT = 60 -- seconds to wait for a confirmed purchase's answer before letting go

local function confirm(title, price, act, extra)
    local d = {
        title = title, what = "You pay", name = pickedInfo.itemName, quality = pickedInfo.quality,
        icon = pickedInfo.iconFileID, price = price, yes = "Buy now", act = act,
    }
    for k, v in pairs(extra or {}) do d[k] = v end
    return A.Ask(d)
end

local function buyCommodity()
    if paying then return UI.Kit.Say("Wait for the last purchase to finish.") end
    local itemID = picked.itemKey.itemID
    local got, total = basket(quantity)
    if got == 0 then return end
    local order = { itemID = itemID, quantity = got, total = total }
    purchase = order
    local name = pickedInfo.itemName .. (got > 1 and ("  \195\151" .. got) or "")
    order.dialog = confirm("Buy this item?", total, function()
        order.sent = true
        order.list = shopping and shopping.itemID == order.itemID and shopping.list or nil
        paying = order
        C_AuctionHouse.ConfirmCommoditiesPurchase(order.itemID, order.quantity)
        C_Timer.After(ANSWER_TIMEOUT, function()
            if paying ~= order then return end
            paying = nil
            if purchase == order then purchase = nil end
            if order.dialog then
                order.dialog.act = nil
                order.dialog.yes:SetOff(true)
                order.dialog.note:SetText("The auction house did not answer.")
            end
        end)
    end, { name = name, waiting = true, note = "Asking for the price...", cancel = function()
        if purchase == order then
            purchase = nil
            if not order.sent then C_AuctionHouse.CancelCommoditiesPurchase() end
        end
    end })
    C_AuctionHouse.StartCommoditiesPurchase(order.itemID, order.quantity, math.floor(total / got))
end

local function buyItem()
    local offer = offers[offerPick]
    if not offer or not offer.buyoutAmount or mineOffer(offer) then return end
    local id, price = offer.auctionID, offer.buyoutAmount
    confirm("Buy this item?", price, function()
        C_AuctionHouse.PlaceBid(id, price)
        A.CloseDialog()
    end)
end

local function placeBid()
    local offer = offers[offerPick]
    if not offer or mineOffer(offer) or topBid(offer) or not offer.minBid or offer.minBid <= 0 then return end
    local id, price = offer.auctionID, offer.minBid
    confirm("Place this bid?", price, function()
        C_AuctionHouse.PlaceBid(id, price)
        A.CloseDialog()
    end, { what = "You bid", yes = "Place bid" })
end

local function buildRight(frame)
    A.panel(frame, 842, 64, 266, A.H - 74, "LEFT", 0.58)
    ui.panelIcon = A.roundIcon(frame, 66, 78, false):At(938, 84)
    local hover = CreateFrame("Button", nil, frame)
    A.place(hover, frame, 938, 84, 78, 78)
    hover:SetScript("OnEnter", function(self)
        if picked then A.tooltip(self, picked.itemKey) end
    end)
    hover:SetScript("OnLeave", GameTooltip_Hide)
    ui.title = A.label(frame, 977, 184, "", 20, A.TEXT, true, "CENTER", 250)
    ui.about = A.label(frame, 977, 207, "", 11, A.MUTED, false, "CENTER", 254)

    ui.offersHead = CreateFrame("Frame", nil, frame)
    ui.offersHead:SetAllPoints()
    A.caption(ui.offersHead, 866, 248, 190, "Offers")

    -- the server sends the offers in parts: the next one is asked for near the end of what is here
    local function moreOffers()
        if not picked or offerFrom + OFFERS * 2 < #offers then return end
        local key = picked.itemKey
        if commodity() then
            if C_AuctionHouse.HasFullCommoditySearchResults
                and not C_AuctionHouse.HasFullCommoditySearchResults(key.itemID) then
                C_AuctionHouse.RequestMoreCommoditySearchResults(key.itemID)
            end
        elseif C_AuctionHouse.HasFullItemSearchResults and not C_AuctionHouse.HasFullItemSearchResults(key) then
            C_AuctionHouse.RequestMoreItemSearchResults(key)
        end
    end
    local function scrollOffers(by)
        offerFrom = offerFrom + by
        drawOffers()
        moreOffers()
    end
    A.wheel(frame, 852, 266, 252, OFFERS * OFFER_STEP, scrollOffers)
    ui.offers = {}
    for i = 1, OFFERS do
        local y = 280 + (i - 1) * OFFER_STEP
        local row = A.row(frame, 860, y - 13, 236, OFFER_STEP, function(self)
            if commodity() then
                local want = 0
                for j = 1, self.index do
                    local offer = offers[j]
                    if offer then want = want + offer.quantity - (offer.numOwnerItems or 0) end
                end
                quantity = math.max(1, want)
                ui.amount:SetText(tostring(quantity))
            else
                offerPick = self.index
            end
            drawPanel()
        end, 0.45)
        row.price = A.coins(row, 11):At(136, 13)
        row.right = A.label(row, 232, 13, "", 11, A.MUTED, false, "RIGHT")
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", function(_, delta) scrollOffers(-delta * 3) end)
        row:SetScript("OnEnter", function(self)
            local offer = offers[self.index]
            if offer and offer.itemLink then A.tooltip(self, nil, offer.itemLink) end
        end)
        row:SetScript("OnLeave", GameTooltip_Hide)
        ui.offers[i] = row
    end

    ui.amount = CreateFrame("Frame", nil, frame)
    ui.amount:SetAllPoints()
    A.label(ui.amount, 866, 434, "Quantity", 12, A.MUTED)
    local box = A.field(ui.amount, 984, 434, 100, { numeric = true, letters = 5, changed = function(self, typed)
        if not typed then return end
        quantity = math.max(1, tonumber(self:GetText()) or 1)
        drawPanel()
    end })
    local show = ui.amount
    function show:SetText(value) box:SetText(value) end

    ui.pay = A.label(frame, 866, 470, "You pay", 14, A.CREAM, true)
    ui.price = A.coins(frame, 13):At(1092, 470)
    ui.note = A.label(frame, 977, 490, "", 11, A.MUTED, false, "CENTER", 250)
    ui.buy = A.button(frame, 882, 500, 190, 44, "Buy now", { main = true, size = 16, click = function()
        if not picked then return end
        if commodity() then buyCommodity() else buyItem() end
    end })
    ui.bid = A.button(frame, 912, 562, 130, 30, "", { size = 12, click = placeBid })
end

---------------------------------------------------------------------------
-- What the server says
---------------------------------------------------------------------------
local function fresh()
    return page.frame and page.frame:IsShown()
end

local function listen()
    -- the searched material, once it is among the results, goes on the right with the amount the list still needs
    local function takeWanted()
        if not wanted then return end
        for _, result in ipairs(results) do
            if result.itemKey.itemID == wanted.itemID then
                local want = wanted
                pick(result)
                if picked ~= result then return end -- its name is still on the way
                wanted, shopping = nil, want
                quantity = want.count
                ui.amount:SetText(tostring(quantity))
                drawPanel()
                return
            end
        end
    end
    local function browse()
        results = C_AuctionHouse.GetBrowseResults() or {}
        if fresh() then
            draw()
            takeWanted()
        end
    end
    A.on("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", function()
        searched = true
        browse()
    end)
    -- only what is new: another addon's full scan sends thousands
    A.on("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", function(added)
        for _, result in ipairs(added or {}) do results[#results + 1] = result end
        if fresh() then
            draw()
            takeWanted()
        end
    end)
    A.on("ITEM_KEY_ITEM_INFO_RECEIVED", function()
        if fresh() then
            draw()
            takeWanted()
        end
    end)
    local function answered(match)
        if not picked or not fresh() or not match then return end
        local before = offers[offerPick]
        readOffers()
        -- the picked auction stays picked, wherever it moved
        if not commodity() and before then
            offerPick = 1
            for i, offer in ipairs(offers) do
                if offer.auctionID == before.auctionID then offerPick = i end
            end
        end
        drawPanel()
    end
    local function goods(itemID) answered(picked and commodity() and picked.itemKey.itemID == itemID) end
    local function things(key) answered(picked and not commodity() and key and picked.itemKey.itemID == key.itemID) end
    A.on("COMMODITY_SEARCH_RESULTS_UPDATED", goods)
    A.on("COMMODITY_SEARCH_RESULTS_ADDED", goods)
    A.on("ITEM_SEARCH_RESULTS_UPDATED", things)
    A.on("ITEM_SEARCH_RESULTS_ADDED", things)
    A.on("PLAYER_MONEY", function()
        ui.money:Set(GetMoney())
        if fresh() then drawPanel() end
    end)
    A.on("AUCTION_HOUSE_PURCHASE_COMPLETED", function()
        if picked and fresh() then ask(true) end
    end)

    -- the commodity's price, asked for by our "Buy now"
    A.on("COMMODITY_PRICE_UPDATED", function(_, total)
        local order = purchase
        if not order or order.sent then return end
        local d = order.dialog
        d.price:Set(total)
        -- the game's own guard: more than a twentieth over what was shown is not offered at all
        if total > order.total * 1.05 then
            d.yes:SetOff(true)
            d.act = nil
            d.note:SetText("The price has risen too much. Look again.")
            ask(false)
            return
        end
        d.note:SetText(total > order.total and "The price has gone up." or "")
        if total > GetMoney() then
            d.note:SetText("Not enough gold.")
        else
            d.yes:SetOff(false)
        end
        local left = C_AuctionHouse.GetQuoteDurationRemaining and C_AuctionHouse.GetQuoteDurationRemaining()
        if left and left > 0 then
            C_Timer.After(left, function()
                if purchase ~= order or order.sent then return end
                d.act = nil
                d.yes:SetOff(true)
                d.note:SetText("This price has run out. Look again.")
            end)
        end
    end)
    local function refused(order)
        if not order or not order.dialog then return end
        order.dialog.act = nil
        order.dialog.yes:SetOff(true)
        order.dialog.note:SetText("Not available at this price any more.")
    end
    A.on("COMMODITY_PRICE_UNAVAILABLE", function()
        local order = purchase
        if not order or order.sent then return end
        refused(order)
    end)
    A.on("COMMODITY_PURCHASE_FAILED", function()
        local order = paying
        if not order then return end
        paying = nil
        if purchase == order then purchase = nil end
        refused(order)
    end)
    A.on("COMMODITY_PURCHASE_SUCCEEDED", function()
        local order = paying
        if not order then return end
        paying = nil
        if purchase == order then purchase = nil end
        A.CloseDialog()
        if order.list then
            UI.Shopping.Bought(order.list, order.itemID, order.quantity)
            A.ListsBought()
            -- the amount on the right is what the list still misses, never what was just paid for
            if shopping and shopping.itemID == order.itemID then
                local short = 0
                for _, row in ipairs((UI.Shopping.Rows(order.list))) do
                    if row.id == order.itemID then short = row.short end
                end
                if short > 0 then
                    quantity = short
                    ui.amount:SetText(tostring(short))
                else
                    A.ClearPick()
                end
            end
        end
        if picked then ask(true) end
    end)
end

local function cover(frame)
    local part = CreateFrame("Frame", nil, frame)
    part:SetAllPoints()
    return part
end

function page.build(frame)
    ui.browseLeft, ui.browseMiddle = cover(frame), cover(frame)
    buildLeft(ui.browseLeft)
    buildMiddle(ui.browseMiddle)
    buildRight(frame)
    listen()
end

function page.open()
    ui.money:Set(GetMoney())
    drawCategories()
    -- the list may have changed while the game's own window was up and ours heard nothing
    if searched then results = C_AuctionHouse.GetBrowseResults() or {} end
    draw()
    drawPanel()
    ask(false)
end

-- a name shift-clicked into the search while the window is open
function A.TakeSearch(value)
    if A.Current() ~= "buy" then A.Select("buy") end
    if A.ShowLists then A.ShowLists(false) end
    ui.search:SetText(value or "")
end

-- Another window asks for an item by name (a material in the crafting window). The picked category and the filters
-- would hide it, so they go back to their start. False when our window is not the one on screen.
function A.FindItem(name)
    if not page.frame then return false end
    A.TakeSearch(name)
    if not page.frame:IsVisible() then return false end
    A.ShowLists(false)
    path, filters = {}, { quality = 1, usable = false, upgrades = false }
    ui.low:SetText("")
    ui.high:SetText("")
    ui.quality:SetText(QUALITIES[1])
    for _, words in pairs({ ui.usable, ui.upgrades }) do
        words:SetText("No")
        A.color(words, A.MUTED)
    end
    drawCategories()
    page.search()
    return true
end

function A.BrowseShown(on)
    ui.browseLeft:SetShown(on)
    ui.browseMiddle:SetShown(on)
end

-- nothing on the right: a list row without a search must not leave the last material ready to buy
function A.ClearPick()
    picked, pickedInfo, offers, wanted, shopping = nil, nil, {}, nil, nil
    quantity = 1
    A.CloseDialog()
    draw()
    drawPanel()
end

-- A shopping list's material: searched by its name, without the category and filters, which would hide it.
function A.BuyFor(list, itemID, name, count)
    if name == "..." then return end
    path, filters = {}, { quality = 1, usable = false, upgrades = false }
    ui.search:SetText(name)
    ui.low:SetText("")
    ui.high:SetText("")
    ui.quality:SetText(QUALITIES[1])
    for _, words in pairs({ ui.usable, ui.upgrades }) do
        words:SetText("No")
        A.color(words, A.MUTED)
    end
    drawCategories()
    page.search()
    wanted = { list = list, itemID = itemID, count = count }
end

-- a new visit starts clean
function page.reset()
    results, picked, pickedInfo, offers, searched, shownFrom, purchase = {}, nil, nil, {}, false, 0, nil
    wanted, shopping, paying = nil, nil, nil
    showingFavorites = false
end
