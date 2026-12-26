-- The third page of our auction window: what the player has on sale, and what they bid on.
local UI = MonraUI.UI
local A = UI.Auction

local ROWS, STEP = 10, 42
local page = {}
A.pages.mine = page

local ui = {}
local bids = false
local list, from, picked = {}, 0, nil -- picked: an auction id

local function sorts()
    local order = Enum.AuctionHouseSortOrder
    return { { sortOrder = order.Name, reverseSort = false }, { sortOrder = order.Price, reverseSort = false } }
end

local function ask()
    if bids then
        -- the game's saved list of auctions bid on: the answer replaces it, so it has to be asked about
        C_AuctionHouse.QueryBids(sorts(), _G.g_activeBidAuctionIDs or {})
    else
        C_AuctionHouse.QueryOwnedAuctions(sorts())
    end
end

local function read()
    list = {}
    local n = bids and C_AuctionHouse.GetNumBids() or C_AuctionHouse.GetNumOwnedAuctions()
    for i = 1, n or 0 do
        local r
        if bids then r = C_AuctionHouse.GetBidInfo(i) else r = C_AuctionHouse.GetOwnedAuctionInfo(i) end
        if r then list[#list + 1] = r end
    end
end

local function sold(entry)
    return entry.status == Enum.AuctionStatus.Sold
end

local function found()
    for _, entry in ipairs(list) do
        if entry.auctionID == picked then return entry end
    end
end

local function bidWords(entry)
    if bids then
        local top = entry.bidder == UnitGUID("player")
        return (top and "Yours " or "Outbid ") .. A.short(entry.bidAmount or entry.minBid or 0)
    end
    if sold(entry) then return "Sold" end
    if entry.bidder and entry.bidAmount then return "Bid " .. A.short(entry.bidAmount) end
    return "No bids"
end

local function draw()
    from = math.max(0, math.min(from, #list - ROWS))
    local soldCount = 0
    for _, entry in ipairs(list) do
        if not bids and sold(entry) then soldCount = soldCount + 1 end
    end
    for i = 1, ROWS do
        local row, entry = ui.rows[i], list[i + from]
        row.entry = entry
        row:SetShown(entry ~= nil)
        if entry then
            local about = entry.itemKey and C_AuctionHouse.GetItemKeyInfo(entry.itemKey)
            row.icon:Set(about and about.iconFileID or 134400, about and about.quality)
            row.name:SetText(about and about.itemName or "...")
            A.color(row.name, A.quality(about and about.quality))
            row.qty:SetText(entry.quantity or 1)
            row.price:Set(entry.buyoutAmount)
            row.bid:SetText(bidWords(entry))
            row.time:SetText(not bids and sold(entry) and "" or A.timeLeft(entry.timeLeftSeconds, entry.timeLeft))
            row:SetPicked(entry.auctionID == picked)
        end
    end
    local entry = found()
    if bids then
        ui.count:SetText(("%d bids"):format(#list))
        ui.act:SetLabel("Buy out")
        ui.act:SetOff(not (entry and entry.buyoutAmount and entry.buyoutAmount <= GetMoney()))
    else
        ui.count:SetText(("%d auctions  \194\183  %d sold"):format(#list, soldCount))
        ui.act:SetLabel("Cancel auction")
        local can = entry and not sold(entry)
        if can and C_AuctionHouse.CanCancelAuction then can = C_AuctionHouse.CanCancelAuction(entry.auctionID) end
        ui.act:SetOff(not can)
    end
    ui.qtyHead:SetShown(true)
    ui.bidHead:SetText(bids and "Your bid" or "Bids")
    ui.none:SetShown(#list == 0)
    ui.none:SetText(bids and "You have no bids." or "You have nothing on sale.")
    ui.mine:SetMain(not bids)
    ui.bids:SetMain(bids)
    ui.money:Set(GetMoney())
end

local function act()
    local entry = found()
    if not entry then return end
    local about = entry.itemKey and C_AuctionHouse.GetItemKeyInfo(entry.itemKey)
    local id = entry.auctionID
    local info = { name = about and about.itemName, quality = about and about.quality,
        icon = about and about.iconFileID }
    if bids then
        local price = entry.buyoutAmount
        if not price then return end
        info.title, info.what, info.price, info.yes = "Buy this item?", "You pay", price, "Buy now"
        info.act = function()
            C_AuctionHouse.PlaceBid(id, price)
            A.CloseDialog()
        end
    else
        local cost = C_AuctionHouse.GetCancelCost(id) or 0
        info.title, info.yes, info.no = "Cancel this auction?", "Cancel auction", "Keep it"
        info.what = cost > 0 and "It costs" or ""
        info.price = cost > 0 and cost or nil
        info.note = "The deposit is not returned."
        info.act = function()
            C_AuctionHouse.CancelAuction(id)
            picked = nil
            A.CloseDialog()
        end
    end
    A.Ask(info)
end

local function show(wantBids)
    bids, list, from, picked = wantBids, {}, 0, nil
    A.CloseDialog()
    read()
    draw()
    ask()
end

function page.build(frame)
    ui.mine = A.button(frame, 30, 74, 118, 30, "My auctions", { click = function() show(false) end })
    ui.bids = A.button(frame, 154, 74, 90, 30, "My bids", { click = function() show(true) end })
    ui.count = A.label(frame, A.W - 28, 90, "", 11, A.MUTED, false, "RIGHT")

    local right = A.W - 24
    A.label(frame, 38, 130, "Item", 11, A.MUTED)
    ui.qtyHead = A.label(frame, right - 470, 130, "Qty", 11, A.MUTED, false, "RIGHT")
    A.label(frame, right - 300, 130, "Buyout", 11, A.MUTED, false, "RIGHT")
    ui.bidHead = A.label(frame, right - 190, 130, "Bids", 11, A.MUTED)
    A.label(frame, right - 8, 130, "Time left", 11, A.MUTED, false, "RIGHT")
    A.rule(frame, 30, 142, right - 30)

    local function scroll(by)
        from = from + by
        draw()
    end
    A.wheel(frame, 22, 143, right - 14, ROWS * STEP, scroll)
    ui.rows = {}
    for i = 1, ROWS do
        local y = 161 + (i - 1) * STEP
        local row = A.row(frame, 30, y - 21, right - 30, STEP - 1, function(self)
            picked = self.entry and self.entry.auctionID
            draw()
        end)
        row.icon = A.icon(row, 28):At(8, 7)
        row.name = A.label(row, 48, 21, "", 14, A.TEXT, false, "LEFT", 480)
        row.qty = A.label(row, right - 470 - 30, 21, "", 12, A.TEXT, false, "RIGHT")
        row.price = A.coins(row, 11):At(right - 300 - 30, 21)
        row.bid = A.label(row, right - 190 - 30, 21, "", 12, A.TEXT, false, "LEFT", 110)
        row.time = A.label(row, right - 8 - 30, 21, "", 12, A.TEXT, false, "RIGHT")
        local line = A.box(row, 0, STEP - 1, right - 30, 1, 1, 0.94, 0.82, 0.065)
        line:SetDrawLayer("BORDER")
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", function(_, delta) scroll(-delta * 3) end)
        row:SetScript("OnEnter", function(self)
            local entry = self.entry
            if entry then A.tooltip(self, entry.itemKey, entry.itemLink) end
        end)
        row:SetScript("OnLeave", GameTooltip_Hide)
        ui.rows[i] = row
    end
    ui.none = A.label(frame, A.W / 2, 300, "", 13, A.MUTED, false, "CENTER")

    A.rule(frame, 30, A.H - 92, A.W - 54, 0.27)
    ui.act = A.button(frame, A.W - 214, A.H - 76, 184, 40, "Cancel auction", { main = true, size = 14, click = act })
    A.button(frame, A.W - 340, A.H - 72, 108, 32, "Refresh", { size = 12, click = ask })
    A.label(frame, 30, A.H - 56, "Your gold", 11, A.MUTED)
    ui.money = A.coins(frame, 11):At(230, A.H - 56)

    local function again()
        if not frame:IsShown() then return end
        read()
        draw()
    end
    A.on("OWNED_AUCTIONS_UPDATED", again)
    A.on("BIDS_UPDATED", again)
    A.on("BID_ADDED", again)
    A.on("ITEM_KEY_ITEM_INFO_RECEIVED", again)
    A.on("PLAYER_MONEY", again)
    local function requery()
        if frame:IsShown() then ask() end
    end
    A.on("AUCTION_CANCELED", requery)
    A.on("AUCTION_HOUSE_PURCHASE_COMPLETED", requery)
end

function page.open()
    read()
    draw()
    ask()
end

function page.reset()
    list, from, picked, bids = {}, 0, nil, false
end
