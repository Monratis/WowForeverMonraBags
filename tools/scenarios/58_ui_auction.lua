-- Our auction window: it stands aside for other addons (their page, their own window, a controller), hears nothing
-- while closed, closes the visit only when the player closes it, and pays or posts nothing without its question.
local sim = require("modules")
local widget, _, made = sim.widgets()

local calls = { bid = {}, post = {}, confirm = {}, closed = 0 }
local gamepad, timers, attach = false, {}, nil
local registered = {}

local function frame()
    local w = widget()
    w.alpha, w.scale, w.hooks = 1, 1, {}
    function w:SetAlpha(a) self.alpha = a end
    function w:GetAlpha() return self.alpha end
    function w:SetScale(s) self.scale = s end
    function w:GetScale() return self.scale end
    function w:HookScript(name, fn) self.hooks[name] = fn end
    function w:Show()
        local was = self.shown
        self.shown = true
        if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
    end
    function w:Hide()
        local was = self.shown
        self.shown = false
        if was and self.scripts.OnHide then self.scripts.OnHide(self) end
    end
    function w:SetShown(on) if on then self:Show() else self:Hide() end end
    function w:GetText() return self.words or "" end
    function w:GetChildren() end
    function w:CreateLine() return widget() end
    function w:Click() if self.scripts.OnClick then self.scripts.OnClick(self, "LeftButton") end end
    function w:RegisterEvent(event) registered[event] = true end
    function w:UnregisterAllEvents() registered = {} end
    w.events_frame = true
    return w
end

local env
env = sim.environment({
    CreateFrame = function(kind, name)
        local f = frame()
        if name then env[name] = f end
        return f
    end,
    UIParent = frame(), UISpecialFrames = {}, GameTooltip = widget(),
    GetLocale = function() return "enUS" end,
    STANDARD_TEXT_FONT = "font",
    CreateColor = function() return {} end,
    GetMoney = function() return 1000000 end,
    unpack = table.unpack,
    IsModifiedClick = function() return false end,
    C_GamePad = { IsEnabled = function() return gamepad end },
    C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end },
    hooksecurefunc = function(object, name, fn)
        if type(object) == "string" then
            local global, hook = object, name
            local before = env[global] or function() end
            env[global] = function(...)
                local out = { before(...) }
                hook(...)
                return table.unpack(out)
            end
            return
        end
        local before = object[name]
        object[name] = function(...)
            local out = { before(...) }
            fn(...)
            return table.unpack(out)
        end
    end,
    StaticPopup_OnClick = function() end,
    Enum = {
        AuctionHouseSortOrder = { Name = 1, Price = 2, Level = 3, Buyout = 4, Bid = 5 },
        AuctionHouseFilter = { PoorQuality = 1, CommonQuality = 2, UncommonQuality = 3, RareQuality = 4,
            EpicQuality = 5, LegendaryQuality = 6, ArtifactQuality = 7, UsableOnly = 8 },
        ItemCommodityStatus = { Unknown = 0, Item = 1, Commodity = 2 },
        AuctionStatus = { Sold = 1 },
    },
    C_Item = {
        DoesItemExist = function() return true end, GetItemGUID = function(at) return at.guid end,
        GetItemName = function() return "Blade" end, GetItemQuality = function() return 2 end,
        GetItemIcon = function() return 1 end, GetItemLink = function() return "item:1" end,
        GetItemInfo = function() return nil end, GetItemInfoInstant = function() return 1 end,
    },
    C_AuctionHouse = {
        CloseAuctionHouse = function() calls.closed = calls.closed + 1 end,
        GetItemKeyInfo = function() return { itemName = "Blade", quality = 2, iconFileID = 1 } end,
        GetBrowseResults = function()
            return { { itemKey = { itemID = 7, itemLevel = 1, itemSuffix = 0 }, minPrice = 500, totalQuantity = 1 } }
        end,
        HasFullBrowseResults = function() return true end,
        SendBrowseQuery = function() end, SendSearchQuery = function() end,
        GetNumItemSearchResults = function() return 1 end,
        GetItemSearchResultInfo = function()
            return { auctionID = 42, buyoutAmount = 500, minBid = 300, quantity = 1, timeLeft = 2 }
        end,
        PlaceBid = function(id, price) calls.bid[#calls.bid + 1] = { id, price } end,
        IsSellItemValid = function(at) return at.slot ~= 2 end,
        GetItemCommodityStatus = function() return 1 end,
        GetItemKeyFromItem = function() return { itemID = 7 } end,
        GetAvailablePostCount = function() return 1 end,
        CalculateItemDeposit = function() return 100 end,
        IsThrottledMessageSystemReady = function() return true end,
        PostItem = function(...) calls.post[#calls.post + 1] = { ... } return true end,
        ConfirmPostItem = function(...) calls.confirm[#calls.confirm + 1] = { ... } end,
    },
})

local UI = {
    Module = function(_, fn) attach = fn end,
    Skin = { When = function(_, fn) fn() end },
    DB = function() return {} end,
    Kit = { HidePopup = function() end },
}
env.MonraUI = { UI = UI }
UI.EscapeCloses = function() end -- (Style.lua)

-- our bags: what the sell page asks them to grey
local bags = { keep = nil, shown = false }
env.MonraBagFrame = frame()
env.MonraBagFrame.shown = false
env.MonraBagSystemAPI = {
    ShowBags = function(keep) bags.keep, bags.shown = keep, true env.MonraBagFrame.shown = true
        return true, env.MonraBagFrame end,
    ClearBagFilter = function() bags.keep = nil end,
    ToggleBags = function() env.MonraBagFrame.shown = false end,
}
env.ItemLocation = { CreateFromBagAndSlot = function(_, bag, slot) return { bag = bag, slot = slot } end }

local house = frame()
house.Tabs = {}
house.shown = true
local function sellFrame()
    return { ConfirmPost = function() end, GetItem = function(self) return self.item end }
end
house.ItemSellFrame = sellFrame()
house.CommoditiesSellFrame = sellFrame()
house.SetDisplayMode = function(self, mode) self.displayMode = mode end
house.GetDisplayMode = function(self) return self.displayMode end
house.SetPostItem = function(self, location)
    self.ItemSellFrame.item, self.CommoditiesSellFrame.item = location, location
end
house.SearchBar = { SearchBox = { text = "", GetText = function(self) return self.text end } }
house.SetSearchText = function(self, text) self.searchText = text; self.SearchBar.SearchBox.text = text or "" end
local released = 0
house.ClearPostItem = function(self)
    released = released + 1
    self.ItemSellFrame.item, self.CommoditiesSellFrame.item = nil, nil
end
env.AuctionHouseFrame = house

sim.load("modules/MonraUI/Painted.lua", env)
for _, name in ipairs({ "AuctionKit", "AuctionWindow", "AuctionBuy", "AuctionSell", "AuctionMine" }) do
    sim.load("modules/MonraUITrade/" .. name .. ".lua", env)
end

-- another addon keeps the game's window out of sight for its own: left alone
house.scale = 0.001
attach()
local A = UI.Auction
assert(not env.MonraAuctionFrame, "an already hidden game window belongs to someone else")
house.scale = 1
-- a controller on: ours opens all the same (the steps below run with it still on)
gamepad = true

A.Open()
local window = env.MonraAuctionFrame
assert(window and window.shown and house.alpha == 0 and house.shown, "ours opens, the game's stays open unseen")
local watcher = env.MonraAuctionWatch
assert(watcher and watcher.scripts.OnUpdate, "the game's window is watched on a timer")
local function watch() watcher.scripts.OnUpdate(watcher, 0.3) end

A.Select("sell")
watch()
assert(A.Current() == "sell", "the first look at an empty search box does not leave the sell page")
house:SetSearchText("Copper Ore")
watch()
assert(A.Current() == "buy", "a new search text opens the buy page")
house:SetSearchText("")
watch()

house:SetPoint("TOPLEFT", env.UIParent, "TOPLEFT", 16, -116) -- a panel opened beside it
assert(house.point[4] == 16)
watch()
while #timers > 0 do table.remove(timers, 1)() end
assert(house.point[4] == -10000 and #timers == 0, "the game window is out of sight again, once")

-- the game's own page changes are not another addon's
house:SetDisplayMode({ "BrowseResultsFrame" })
watch()
assert(window.shown, "a page of the game's leaves ours up")

-- another addon opens its page: ours stands aside, the visit goes on, nothing is heard
house:SetDisplayMode({})
watch()
assert(not window.shown and house.alpha == 1 and house.scale == 1, "another addon's page is shown as it was")
assert(calls.closed == 0, "standing aside does not end the visit")
assert(next(registered) == nil, "a closed window hears nothing")

local function fire(event, ...)
    for _, w in ipairs(made) do
        if w.scripts.OnEvent then w.scripts.OnEvent(w, event, ...) end
    end
end
local function button(label)
    local found
    for _, w in ipairs(made) do
        local words = rawget(w, "words")
        if type(words) == "table" and words.words == label and w.scripts.OnClick and w.off == nil then found = w end
    end
    return found
end

A.Open()
assert(window.shown)
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
for _, w in ipairs(made) do
    if rawget(w, "result") then w:Click() break end
end
fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 7 })

-- paying takes the click and then the answer to the question
local buy = assert(button("Buy now"), "a Buy now button")
buy:Click()
assert(#calls.bid == 0, "no money moves before the question is answered")
local yes
for _, w in ipairs(made) do
    local words = rawget(w, "words")
    if w ~= buy and type(words) == "table" and words.words == "Buy now" and w.scripts.OnClick then yes = w end
end
yes:Click()
yes:Click()
assert(#calls.bid == 1 and calls.bid[1][1] == 42 and calls.bid[1][2] == 500, "one answer, one purchase at that price")

-- selling: the game asks first; its Accept posts once, and only while the same item stands
local function item(guid) return { guid = guid, IsValid = function() return true end } end
-- a post declined earlier in the game's window still waits there: our warning's Accept must not send it
house.CommoditiesSellFrame.pendingPost = { "declined" }
house:SetPostItem(item("a"))
watch()
assert(A.Current() == "sell", "an item from the bags turns to the sell page")
local page = A.pages.sell
assert(page.frame.shown)
assert(env.MonraBagFrame.shown and bags.keep, "the bags open beside the sell page")
assert(bags.keep(0, 1) == true and bags.keep(0, 2) == false, "only what can be auctioned keeps its colour")
A.Select("buy")
assert(not bags.keep, "leaving the sell page ends the greying")
A.Select("sell")
fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 7 })
local create = assert(button("Create Auction"), "a Create Auction button")
create:Click()
assert(#calls.post == 1 and #calls.confirm == 0, "the game's warning comes first")
assert(house.CommoditiesSellFrame.pendingPost == nil, "the game's older post does not ride along")
local function acceptWarning()
    env.StaticPopup_OnClick({ which = "AUCTION_HOUSE_POST_WARNING" }, 1)
end
acceptWarning()
acceptWarning()
assert(#calls.confirm == 1, "its Accept posts once")
assert(released > 0, "the game lets go of the posted item")
house:SetPostItem(item("b"))
watch()
create:Click()
house:SetPostItem(item("c"))
watch()
acceptWarning()
assert(#calls.confirm == 1, "a changed item is not posted on an old answer")

-- leaving the page forgets a post that was asked about
create:Click()
A.Select("buy")
acceptWarning()
assert(#calls.confirm == 1, "nothing is posted for a page that was left")

-- the player closes ours: the visit ends
window:Hide()
assert(calls.closed == 1, "closing our window closes the auction house")
house.hooks.OnHide(house)
assert(not bags.keep and not env.MonraBagFrame.shown, "bags the sell page opened close with the visit")
assert(house.alpha == 1 and house.scale == 1, "the game's window is as it was")
