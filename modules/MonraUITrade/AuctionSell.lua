-- The Sell page of our auction window: the item on the left (dragged onto the ring, or right-clicked in the bags),
-- what the same is already on sale for on the right. Posting happens on the click of "Create Auction" only.
local UI = MonraUI.UI
local A = UI.Auction

local ROWS, STEP = 5, 35
local DURATIONS = { "12 hours", "24 hours", "48 hours" }
local page = {}
A.pages.sell = page

local ui = {}
local item, guid -- the item's place in the bags and what stood there when it was taken
local duration, offers, offerFrom, offerPick = 2, {}, 0, nil
local typed -- the player has set a price of their own
local pending -- a post the game asks about first
local hookedPost -- the game's warning popup is hooked once

local function present()
    if not item then return false end
    local ok, valid = pcall(item.IsValid, item)
    if not ok or not valid or not C_Item.DoesItemExist(item) then return false end
    -- another item moved into the same slot is not the one that was priced
    return not guid or not C_Item.GetItemGUID or C_Item.GetItemGUID(item) == guid
end

local function goods()
    return item and C_AuctionHouse.GetItemCommodityStatus(item) == Enum.ItemCommodityStatus.Commodity
end

local function copper()
    return not C_AuctionHouse.SupportsCopperValues or C_AuctionHouse.SupportsCopperValues()
end

---------------------------------------------------------------------------
-- Money fields: gold, silver, copper
---------------------------------------------------------------------------
local function money(frame, y, label, changed)
    local group = CreateFrame("Frame", nil, frame)
    group:SetAllPoints()
    group.label = A.label(group, 28, y, label, 12, A.MUTED)
    local function box(x, width, coin, letters)
        return A.field(group, x, y, width, { numeric = true, coin = coin, letters = letters,
            changed = function(_, byHand) if byHand then changed() end end })
    end
    local gold, silver, bronze = box(140, 60, 3, 6), box(214, 44, 2, 2), box(272, 44, 1, 2)
    bronze.holder:SetShown(copper())
    function group:Get()
        local value = (tonumber(gold:GetText()) or 0) * 10000 + (tonumber(silver:GetText()) or 0) * 100
        return value + (copper() and tonumber(bronze:GetText()) or 0)
    end
    function group:Set(value)
        if not value or value <= 0 then
            gold:SetText("") silver:SetText("") bronze:SetText("")
            return
        end
        gold:SetText(tostring(math.floor(value / 10000)))
        silver:SetText(("%02d"):format(math.floor(value / 100) % 100))
        bronze:SetText(("%02d"):format(value % 100))
    end
    return group
end

local function listKey()
    local key = C_AuctionHouse.GetItemKeyFromItem(item)
    if key and AuctionHouseUtil and AuctionHouseUtil.ConvertItemSellItemKey then
        return AuctionHouseUtil.ConvertItemSellItemKey(key)
    end
    return key
end

local function available()
    return present() and C_AuctionHouse.GetAvailablePostCount(item) or 0
end

local function count()
    return tonumber(ui.quantity:GetText()) or 0
end

local function deposit()
    if not present() or count() < 1 then return 0 end
    local value
    if goods() then
        value = C_AuctionHouse.CalculateCommodityDeposit(C_Item.GetItemID(item), duration, count())
    else
        value = C_AuctionHouse.CalculateItemDeposit(item, duration, count())
    end
    value = value or 0
    if not copper() then value = math.ceil(value / 100) * 100 end
    return value
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local function drawList()
    offerFrom = math.max(0, math.min(offerFrom, #offers - ROWS))
    local name = item and present() and C_Item.GetItemName(item) or ""
    local quality = item and present() and C_Item.GetItemQuality(item)
    local icon = item and present() and C_Item.GetItemIcon(item)
    for i = 1, ROWS do
        local row, offer = ui.rows[i], offers[i + offerFrom]
        row.index = i + offerFrom
        row:SetShown(offer ~= nil)
        if offer then
            row.icon:Set(icon, quality)
            row.name:SetText(offer.itemLink and offer.itemLink:match("%[(.-)%]") or name)
            A.color(row.name, A.quality(quality))
            row.price:Set(offer.unitPrice or offer.buyoutAmount or offer.bidAmount or offer.minBid)
            local right = offer.unitPrice and ("\195\151" .. offer.quantity)
                or A.timeLeft(offer.timeLeftSeconds, offer.timeLeft)
            row.right:SetText((offer.containsOwnerItem and "yours  " or "") .. right)
            row:SetPicked(row.index == offerPick)
        end
    end
    ui.rightHead:SetText(goods() and "Quantity" or "Time left")
    ui.none:SetShown(#offers == 0)
    ui.none:SetText(item and "Nothing like it is on sale, or the answer is on its way."
        or "Right-click an item in your bags, or drop it on the ring.")
    ui.copy:SetShown(#offers > 0)
end

-- the game posts several of one thing in turn and takes nothing new meanwhile
local function busy()
    local progress = _G.AuctionHouseMultisellProgressFrame
    return progress and progress:IsShown() and true or false
end

local function ready()
    if busy() then return false, "Still posting the last ones." end
    if not present() then return false, "" end
    local n = count()
    if n < 1 or n > available() then return false, "Set how many to sell." end
    local price = ui.price:Get()
    local bid = not goods() and ui.bid:Get() or 0
    if goods() and price <= 0 then return false, "Set a price." end
    if not goods() and price <= 0 and bid <= 0 then return false, "Set a buyout price or a starting bid." end
    if price > 0 and bid >= price then return false, "The bid has to be below the buyout." end
    if deposit() > GetMoney() then return false, "Not enough gold for the deposit." end
    if not C_AuctionHouse.IsThrottledMessageSystemReady() then return false, "" end
    return true, ""
end

-- the game keeps the item it was given, locked in its bag slot, until told otherwise. Not while it is still posting
-- several of them: it lets go of those itself.
local function release(post)
    if post and not post.goods and post.count > 1 then return end
    if A.house.ClearPostItem and not busy() then A.house:ClearPostItem() end
end

local function drawForm()
    if item and not present() then
        release()
        item, guid, offers = nil, nil, {}
        ui.price:Set(nil)
        ui.bid:Set(nil)
        ui.quantity:SetText("")
    end
    local have = item ~= nil
    local quality = have and C_Item.GetItemQuality(item)
    ui.icon:Set(have and C_Item.GetItemIcon(item) or nil, quality)
    ui.name:SetText(have and C_Item.GetItemName(item) or "No item")
    A.color(ui.name, have and A.quality(quality) or A.MUTED)
    local link = have and C_Item.GetItemLink(item)
    local need = link and select(5, C_Item.GetItemInfo(link))
    ui.about:SetText(have and ((need and need > 0 and ("Level " .. need .. "  \194\183  ") or "")
        .. "in bags: " .. available()) or "")
    local stacks = have and goods()
    ui.bid:SetShown(not stacks)
    ui.price.label:SetText(stacks and "Price each" or "Buyout price")
    ui.duration:SetLabel(DURATIONS[duration])
    local fee = deposit()
    ui.deposit:Set(have and fee or nil)
    local total = have and ui.price:Get() * math.max(0, count()) or 0
    ui.total:Set(total > 0 and total or nil)
    local ok, why = ready()
    ui.post:SetOff(not ok)
    ui.why:SetText(why)
    ui.money:Set(GetMoney())
end

local function defaultPrice()
    local link = C_Item.GetItemLink(item)
    local vendor = link and select(11, C_Item.GetItemInfo(link))
    local by = Constants and Constants.AuctionConstants and Constants.AuctionConstants.DEFAULT_AUCTION_PRICE_MULTIPLIER
    local price = (vendor or 0) * (by or 1.5)
    price = math.ceil(price / 100) * 100
    return price
end

local function readOffers()
    offers = {}
    if not present() then return end
    if goods() then
        local id = C_Item.GetItemID(item)
        for i = 1, math.min(200, C_AuctionHouse.GetNumCommoditySearchResults(id)) do
            local r = C_AuctionHouse.GetCommoditySearchResultInfo(id, i)
            if r then offers[#offers + 1] = r end
        end
    else
        local key = listKey()
        if not key then return end
        for i = 1, math.min(200, C_AuctionHouse.GetNumItemSearchResults(key)) do
            local r = C_AuctionHouse.GetItemSearchResultInfo(key, i)
            if r then offers[#offers + 1] = r end
        end
    end
end

-- until the player types a price: the cheapest one on sale, else a sum over what a vendor pays
local function suggest()
    if typed or not present() then return end
    if C_AuctionHouse.ShouldAutoPopulatePrice and not C_AuctionHouse.ShouldAutoPopulatePrice() then return end
    offerPick = nil
    local best
    -- as the game: gear is compared with its own item level, green pieces (their random suffixes) with all
    local level
    if not goods() and C_Item.GetCurrentItemLevel and C_Item.GetItemQuality(item) ~= 2 then
        level = C_Item.GetCurrentItemLevel(item)
    end
    for i, offer in ipairs(offers) do
        local price = offer.unitPrice or offer.buyoutAmount
        local same = not level or not offer.itemKey or offer.itemKey.itemLevel == level
        if same and price and (not best or price < best) then best, offerPick = price, i end
    end
    ui.price:Set(best or defaultPrice())
end

---------------------------------------------------------------------------
-- The item
---------------------------------------------------------------------------
local function take(location)
    pending = nil
    item, guid, offers, offerFrom, offerPick, typed = location, nil, {}, 0, nil, false
    ui.price:Set(nil)
    ui.bid:Set(nil)
    if location then
        guid = C_Item.GetItemGUID and C_Item.GetItemGUID(location) or nil
        -- the stack that was clicked, as the game does; "Max" takes the rest
        local stack = C_Item.GetStackCount and C_Item.GetStackCount(location) or 1
        ui.quantity:SetText(tostring(math.max(1, math.min(stack, available()))))
        readOffers()
        suggest()
    else
        ui.quantity:SetText("")
    end
    drawForm()
    drawList()
end

-- the game was given an item to sell (a right click in the bags, or our ring): it has asked for the offers itself
function A.TakeItem(location)
    if busy() then return end
    if not location or not location:IsValid() or not C_AuctionHouse.IsSellItemValid(location, false) then return end
    if C_AuctionHouse.GetItemCommodityStatus(location) == Enum.ItemCommodityStatus.Unknown then return end
    item, guid = nil, nil -- the page opening must not look up the item before this one
    A.Select("sell")
    take(location)
end

local function fromCursor()
    local location = C_Cursor and C_Cursor.GetCursorItem and C_Cursor.GetCursorItem()
    if not location or not A.house.SetPostItem then return end
    ClearCursor()
    A.house:SetPostItem(location)
end

---------------------------------------------------------------------------
-- Posting
---------------------------------------------------------------------------
local function send(post, confirmed)
    if post.goods then
        local fn = confirmed and C_AuctionHouse.ConfirmPostCommodity or C_AuctionHouse.PostCommodity
        return fn(post.item, post.duration, post.count, post.price)
    end
    local fn = confirmed and C_AuctionHouse.ConfirmPostItem or C_AuctionHouse.PostItem
    return fn(post.item, post.duration, post.count, post.bid, post.price)
end

local function create()
    if not ready() then return end
    local post = { item = item, guid = guid, goods = goods(), duration = duration, count = count() }
    if post.goods then
        post.price = ui.price:Get()
    else
        local price, bid = ui.price:Get(), ui.bid:Get()
        post.price = price > 0 and price or nil
        post.bid = bid > 0 and bid or nil
    end
    pending = nil
    if send(post) then
        pending = post -- the game shows its warning; accepting it calls the hooks below
        -- its Accept first posts whatever the game's own sell frames still wait on: a post declined earlier, there or
        -- in another addon, is kept. It must not go out with this answer.
        for _, key in ipairs({ "CommoditiesSellFrame", "ItemSellFrame" }) do
            local frame = A.house[key]
            if frame and frame.pendingPost then frame.pendingPost = nil end
        end
    else
        take(nil)
        release(post)
    end
end

-- "Are you sure?" is the game's popup: its Accept reaches the game's sell frames, which hold nothing of ours, so we
-- post from there, inside that same click
local function confirmed(kind)
    local post = pending
    if not post or post.goods ~= kind or not (A.window and A.window:IsShown()) then return end
    pending = nil
    if C_Item.GetItemGUID and post.guid and C_Item.GetItemGUID(post.item) ~= post.guid then return end
    send(post, true)
    take(nil)
    release(post)
end

function page.build(frame)
    A.panel(frame, 12, 64, 330, A.H - 74, "RIGHT", 0.54)
    A.caption(frame, 28, 102, 200, "Your item")
    ui.icon = A.roundIcon(frame, 60, 72, true):At(30, 122)
    local slot = CreateFrame("Button", nil, frame)
    A.place(slot, frame, 30, 122, 72, 72)
    slot:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    slot:SetScript("OnReceiveDrag", fromCursor)
    slot:SetScript("OnClick", function(_, mouse)
        if mouse ~= "RightButton" then
            fromCursor()
        else
            take(nil)
            release()
        end
    end)
    slot:SetScript("OnEnter", function(self)
        if present() then A.tooltip(self, nil, C_Item.GetItemLink(item)) end
    end)
    slot:SetScript("OnLeave", GameTooltip_Hide)
    ui.name = A.label(frame, 116, 148, "", 17, A.TEXT, true, "LEFT", 214)
    ui.about = A.label(frame, 116, 170, "", 11, A.MUTED)

    A.label(frame, 28, 228, "Quantity", 12, A.MUTED)
    ui.quantity = A.field(frame, 140, 228, 90, { numeric = true, letters = 5,
        changed = function(_, byHand) if byHand then drawForm() end end })
    A.button(frame, 244, 214, 70, 28, "Max", { size = 12, click = function()
        if not present() then return end
        ui.quantity:SetText(tostring(math.max(1, available())))
        drawForm()
    end })
    local function priced()
        typed, offerPick = true, nil
        drawForm()
        drawList()
    end
    ui.price = money(frame, 272, "Buyout price", priced)
    ui.bid = money(frame, 312, "Starting bid", priced)
    A.label(frame, 28, 358, "Duration", 12, A.MUTED)
    ui.duration = A.button(frame, 140, 343, 176, 30, "", { size = 12, mark = "down", click = function()
        duration = duration % #DURATIONS + 1
        if SetCVar then SetCVar("auctionHouseDurationDropdown", duration) end
        drawForm()
    end })
    A.rule(frame, 28, 394, 290, 0.27)
    A.label(frame, 28, 418, "Deposit", 12, A.MUTED)
    ui.deposit = A.coins(frame, 12):At(318, 418)
    A.label(frame, 28, 446, "Total", 14, A.CREAM, true)
    ui.total = A.coins(frame, 14):At(318, 446)
    ui.post = A.button(frame, 28, 472, 288, 42, "Create Auction", { main = true, size = 16, click = create })
    ui.why = A.label(frame, 172, 530, "", 11, A.MUTED, false, "CENTER", 300)
    A.rule(frame, 28, A.H - 54, 290, 0.27)
    A.label(frame, 28, A.H - 34, "Your gold", 11, A.MUTED)
    ui.money = A.coins(frame, 11):At(318, A.H - 34)

    local right = A.W - 24
    A.caption(frame, 366, 102, 260, "Already on auction")
    A.label(frame, 368, 138, "Item", 11, A.MUTED)
    A.label(frame, right - 150, 138, "Buyout", 11, A.MUTED, false, "RIGHT")
    ui.rightHead = A.label(frame, right - 8, 138, "Time left", 11, A.MUTED, false, "RIGHT")
    A.rule(frame, 360, 150, right - 360)
    local function scroll(by)
        offerFrom = offerFrom + by
        drawList()
    end
    A.wheel(frame, 352, 152, right - 344, ROWS * STEP, scroll)
    ui.rows = {}
    for i = 1, ROWS do
        local y = 169 + (i - 1) * STEP
        local row = A.row(frame, 360, y - 17, right - 360, STEP, function(self)
            local offer = offers[self.index]
            if not offer then return end
            local price = offer.unitPrice or offer.buyoutAmount
            if not price then return end
            offerPick, typed = self.index, true
            ui.price:Set(price)
            drawForm()
            drawList()
        end)
        row.icon = A.icon(row, 28):At(8, 3)
        row.name = A.label(row, 48, 17, "", 14, A.TEXT, false, "LEFT", 420)
        row.price = A.coins(row, 11):At(right - 150 - 360, 17)
        row.right = A.label(row, right - 8 - 360, 17, "", 12, A.TEXT, false, "RIGHT")
        local line = A.box(row, 0, STEP - 1, right - 360, 1, 1, 0.94, 0.82, 0.065)
        line:SetDrawLayer("BORDER")
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", function(_, delta) scroll(-delta * 3) end)
        row:SetScript("OnEnter", function(self)
            local offer = offers[self.index]
            if offer and offer.itemLink then A.tooltip(self, nil, offer.itemLink) end
        end)
        row:SetScript("OnLeave", GameTooltip_Hide)
        ui.rows[i] = row
    end
    ui.none = A.label(frame, (360 + right) / 2, 250, "", 12, A.MUTED, false, "CENTER")
    ui.copy = A.label(frame, 368, 362, "Click a price to copy it into yours", 11, A.MUTED)

    local function shown() return frame:IsShown() end
    local function answered()
        if not shown() or not item then return end
        readOffers()
        suggest()
        drawForm()
        drawList()
    end
    A.on("COMMODITY_SEARCH_RESULTS_UPDATED", answered)
    A.on("COMMODITY_SEARCH_RESULTS_ADDED", answered)
    A.on("ITEM_SEARCH_RESULTS_UPDATED", answered)
    A.on("ITEM_SEARCH_RESULTS_ADDED", answered)
    local function again()
        if not shown() then return end
        drawForm()
        drawList()
    end
    A.on("BAG_UPDATE_DELAYED", again)
    A.on("AUCTION_MULTISELL_START", again)
    A.on("AUCTION_MULTISELL_UPDATE", again)
    A.on("AUCTION_MULTISELL_FAILURE", again)
    A.on("PLAYER_MONEY", again)
    A.on("GET_ITEM_INFO_RECEIVED", again)
    A.on("AUCTION_HOUSE_THROTTLED_SYSTEM_READY", again)
    A.on("AUCTION_HOUSE_THROTTLED_MESSAGE_SENT", again)

    -- The game's "Are you sure?" popup: its Accept runs the game's sell frames first. Hooking those frames (or the
    -- game's window) taints them and breaks controller focus; the global popup click is a safe hook.
    if not hookedPost and hooksecurefunc and type(_G.StaticPopup_OnClick) == "function" then
        hookedPost = true
        hooksecurefunc("StaticPopup_OnClick", function(dialog, index)
            if index ~= 1 or type(dialog) ~= "table" or dialog.which ~= "AUCTION_HOUSE_POST_WARNING" then return end
            if not (A.window and A.window:IsShown()) then return end
            confirmed(true)
            confirmed(false)
        end)
    end
    duration = tonumber(GetCVar and GetCVar("auctionHouseDurationDropdown")) or 2
    if not DURATIONS[duration] then duration = 2 end
end

---------------------------------------------------------------------------
-- Our bags beside the window, with what cannot be auctioned greyed
---------------------------------------------------------------------------
local openedBags

local function sellable(bag, slot)
    local at = ItemLocation:CreateFromBagAndSlot(bag, slot)
    if not at or not C_Item.DoesItemExist(at) then return true end
    -- false: no error on screen for every item asked about
    local ok, valid = pcall(C_AuctionHouse.IsSellItemValid, at, false)
    return not ok or valid ~= false
end

local function showBags()
    local api = _G.MonraBagSystemAPI
    if not (api and api.ShowBags) then return end
    local open = _G.MonraBagFrame and _G.MonraBagFrame:IsShown()
    local ok, bags = api.ShowBags(sellable)
    if not ok then return end
    openedBags = openedBags or not open
    A.Beside(bags)
    -- the bag window has its size only after it is drawn
    C_Timer.After(0, function()
        if A.Current() == "sell" then A.Beside(bags) end
    end)
end

function page.open()
    readOffers()
    drawForm()
    drawList()
    showBags()
end

function page.close()
    -- a warning still asking about a post of ours goes with the page
    if pending then
        pending = nil
        UI.Kit.HidePopup("AUCTION_HOUSE_POST_WARNING")
    end
    local api = _G.MonraBagSystemAPI
    if api and api.ClearBagFilter then api.ClearBagFilter() end
    A.Beside(nil)
end

function page.reset()
    local api = _G.MonraBagSystemAPI
    if openedBags and api and _G.MonraBagFrame and _G.MonraBagFrame:IsShown() then api.ToggleBags() end
    openedBags = nil
    item, guid, offers, offerFrom, offerPick, typed, pending = nil, nil, {}, 0, nil, false, nil
    if ui.price then
        ui.price:Set(nil)
        ui.bid:Set(nil)
        ui.quantity:SetText("")
    end
end
