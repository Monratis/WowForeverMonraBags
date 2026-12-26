local _, ns = ...

local L = ns.L
local Data = ns.Data
local Theme = ns.Theme

local Integrations = {}
ns.Integrations = Integrations

local _pawnRegistered = false

function Integrations.RegisterPawn()
    if _pawnRegistered then return end
    if type(PawnRegisterThirdPartyBag) ~= "function" then return end
    _pawnRegistered = true
    PawnRegisterThirdPartyBag("MonraUIBags", {
        -- Pawn calls this when its arrows went stale (new gear worn, scales changed).
        RefreshAll = function()
            ns.Upgrades.Forget()
            if ns.BagWindow and ns.BagWindow.RefreshIfShown then
                ns.BagWindow.RefreshIfShown()
            end
            if ns.BankWindow and ns.BankWindow.RefreshIfShown then
                ns.BankWindow.RefreshIfShown()
            end
        end,
    })
end

-------------------------------------------------------------------------------
--  MonraBagSystemAPI: the public bridge for companion addons
-------------------------------------------------------------------------------

-- Quest Tracker Pro and Who Won That check for it at run time and work the same without it; with it, they leave
-- vendor chores to us, read the bag and bank counts and can follow our accent color.
local function ItemIDOf(item)
    if type(item) == "number" then return item end
    if type(item) ~= "string" or ns.IsSecret(item) then return nil end
    return tonumber(item:match("item:(%d+)"))
end

local GetSlotsFn = C_Container.GetContainerNumSlots
local GetFreeSlotsFn = C_Container.GetContainerNumFreeSlots
local GetContainerItemInfoFn = C_Container and C_Container.GetContainerItemInfo

local function BankItemCounts()
    if not ns.db or Data.GetSetting("bankSnapshotEnabled") == false then return nil end
    local snap = ns.Offline and ns.Offline.GetSnapshot()
    if type(snap) ~= "table" or type(snap.itemCounts) ~= "table" then return nil end
    return snap.itemCounts
end

-- Free and total slots of the general-purpose bags: the backpack and bags 1-4, without profession or other
-- special bags and without the reagent bag.
local function GetFreeSlots()
    if not (GetSlotsFn and GetFreeSlotsFn) then return nil end
    local free, total = 0, 0
    for bag = 0, 4 do
        local size = GetSlotsFn(bag) or 0
        if size > 0 then
            local bagFree, family = GetFreeSlotsFn(bag)
            if ns.IsSecret(bagFree) or ns.IsSecret(family) then return nil end
            if bag == 0 or (family or 0) == 0 then
                free = free + (bagFree or 0)
                total = total + size
            end
        end
    end
    return free, total
end

-- Bag counts of every item, built by one scan on the first question after the bags changed: Who Won That asks per
-- Loot Book row, and a scan per question would walk every bag slot each time.
local _bagCounts

function Integrations.ForgetBagCounts()
    _bagCounts = nil
end

local function BagCounts()
    if _bagCounts then return _bagCounts end
    local counts = {}
    for bag = 0, 5 do
        for slot = 1, (GetSlotsFn and GetSlotsFn(bag) or 0) do
            local info = GetContainerItemInfoFn and GetContainerItemInfoFn(bag, slot)
            local id = info and info.itemID
            if not ns.IsSecret(id) and id then
                counts[id] = (counts[id] or 0) + (tonumber(info.stackCount) or 1)
            end
        end
    end
    _bagCounts = counts
    return counts
end

-- Live count in the bags, and the count from the bank snapshot (nil when there is no snapshot).
local function GetItemCounts(item)
    local id = ItemIDOf(item)
    if not id then return nil end
    local counts = BankItemCounts()
    return BagCounts()[id] or 0, counts and (counts[id] or 0) or nil
end

-- Theme listeners hear only real changes of our accent or theme, which also ends any back-and-forth between
-- addons that follow each other's accent.
local _themeListeners = {}
local _lastThemeKey

local function NotifyThemeListeners()
    local r, g, b = Theme.Accent()
    local key = string.format("%.3f:%.3f:%.3f:%s", r, g, b, tostring(ns.db and ns.db.theme))
    if key == _lastThemeKey then return end
    local first = _lastThemeKey == nil
    _lastThemeKey = key
    if first then return end
    for _, fn in ipairs(_themeListeners) do
        pcall(fn)
    end
end
Theme.OnRestyle("companion-theme", NotifyThemeListeners)

_G.MonraBagSystemAPI = {
    version = 2,
    -- True while our auto-sell (junk) / auto-repair runs at vendors, so another addon can skip its own.
    SellsJunk = function()
        return ns.db ~= nil and Data.GetSetting("autoSellJunk") == true
    end,
    Repairs = function()
        return ns.db ~= nil and Data.GetSetting("autoRepair") == true
    end,
    IsItemPinned = function(item)
        local id = ItemIDOf(item)
        if not (ns.db and id) then return false end
        return Data.IsItemPinned(type(item) == "string" and item or nil, id) == true
    end,
    IsJunk = function(item, quality)
        local id = ItemIDOf(item)
        if not (ns.db and id and ns.CategoryManager) then return false end
        return ns.CategoryManager:IsJunk(id, quality) == true
    end,
    -- { [itemID] = count } from the last bank visit (a copy), or nil when there is no snapshot.
    GetBankCounts = function()
        local counts = BankItemCounts()
        if not counts then return nil end
        local copy = {}
        for id, count in pairs(counts) do copy[id] = count end
        return copy
    end,
    -- Our bag window beside another window, with everything keep(bag, slot) turns down greyed; nil ends it.
    -- False when the bag window is not ours to show (another bag addon, the Gamepad UI style).
    ShowBags = function(keep)
        if not (ns.BagWindow and ns.BagWindow.Show) or ns.BagWindow.YieldsWindow() then return false end
        ns.Slots.SetFilter(keep)
        ns.BagWindow.Show()
        ns.BagWindow.Refresh()
        return true, ns.BagWindow.GetFrame()
    end,
    ClearBagFilter = function()
        if ns.Slots.SetFilter(nil) then ns.BagWindow.RefreshIfShown() end
    end,
    ToggleBags = function()
        if ns.BagWindow and ns.BagWindow.Toggle then ns.BagWindow.Toggle() end
    end,
    ToggleBank = function()
        if ns.BankWindow and ns.BankWindow.IsAtBank and ns.BankWindow.IsAtBank() and ns.BankWindow.Toggle then
            ns.BankWindow.Toggle()
        elseif ns.OfflineView and ns.OfflineView.Toggle then
            ns.OfflineView.Toggle()
        end
    end,
    ToggleGuildBank = function()
        if ns.GuildBankWindow and ns.GuildBankWindow.Toggle then ns.GuildBankWindow.Toggle() end
    end,
    ToggleKeyring = function()
        if ns.Keyring and ns.Keyring.Toggle then ns.Keyring.Toggle() end
    end,
    OpenOptions = function()
        if ns.Panel and ns.Panel.Open then ns.Panel.Open() end
    end,
    -- True when our own "In Bank: X" tooltip line is on, so a companion can skip its own bank count line.
    ShowsBankCountTooltip = function()
        local off = ns.Offline
        return ns.db ~= nil and type(off) == "table" and type(off.ShowsBankCountTooltip) == "function"
            and off.ShowsBankCountTooltip() == true
    end,
    GetFreeSlots = GetFreeSlots,
    GetItemCounts = GetItemCounts,
    GetTheme = function()
        local r, g, b = Theme.Accent()
        return { accent = { r, g, b, 1 } }
    end,
    OnThemeChanged = function(fn)
        if type(fn) == "function" then
            _themeListeners[#_themeListeners + 1] = fn
        end
    end,
    -- Conflict handling (contract protocol 1): the duplicate features handled right now, as a new array of
    -- { feature, owner, off, auto, note } (auto = false when the player made the choice).
    conflictProtocol = 1,
    GetHandledConflicts = function()
        return ns.Conflicts.Entries()
    end,
}

local function HandleAutoPanelShow(panelKey, markItemPanel)
    if markItemPanel then
        Data.SetItemPanelOpen(panelKey, true)
    end
    if Data.AutoOpenEnabled(panelKey) and ns.BagWindow and ns.BagWindow.Show then
        if not (ns.BagWindow.IsShown and ns.BagWindow.IsShown()) then
            Data.MarkAutoOpened(panelKey)
        end
        ns.BagWindow.Show()
    elseif markItemPanel and ns.BagWindow and ns.BagWindow.RefreshIfShown then
        ns.BagWindow.RefreshIfShown()
    end
end

local function HandleAutoPanelClosed(panelKey, markItemPanel)
    if markItemPanel then
        Data.SetItemPanelOpen(panelKey, false)
    end
    local shouldClose = Data.ConsumeAutoOpened(panelKey) and Data.AutoOpenEnabled(panelKey)
    if shouldClose and ns.BagWindow and ns.BagWindow.Hide then
        ns.BagWindow.Hide()
    elseif markItemPanel and ns.BagWindow and ns.BagWindow.RefreshIfShown then
        ns.BagWindow.RefreshIfShown()
    end
end

function Integrations.OnMailShow()
    HandleAutoPanelShow("mail", true)
end

function Integrations.OnMailClosed()
    HandleAutoPanelClosed("mail", true)
end

function Integrations.OnAuctionHouseShow()
    HandleAutoPanelShow("ah", true)
end

function Integrations.OnAuctionHouseClosed()
    HandleAutoPanelClosed("ah", true)
end

function Integrations.OnGuildBankShow()
    HandleAutoPanelShow("guildbank", true)
end

function Integrations.OnGuildBankClosed()
    HandleAutoPanelClosed("guildbank", true)
end

function Integrations.OnCraftingShow()
    HandleAutoPanelShow("crafting", false)
end

function Integrations.OnCraftingClosed()
    HandleAutoPanelClosed("crafting", false)
end

function Integrations.OnSocketingShow()
    HandleAutoPanelShow("socketing", true)
end

function Integrations.OnSocketingClosed()
    HandleAutoPanelClosed("socketing", true)
end

function Integrations.OnCharacterShow()
    HandleAutoPanelShow("character", false)
end

function Integrations.OnCharacterClosed()
    HandleAutoPanelClosed("character", false)
end

local _extPanelHooksDone = false

function Integrations.InitExtendedPanelHooks()
    if _extPanelHooksDone then return end
    _extPanelHooksDone = true

    local cf = _G.CharacterFrame
    if cf and cf.HookScript then
        cf:HookScript("OnShow", function() Integrations.OnCharacterShow() end)
        cf:HookScript("OnHide", function() Integrations.OnCharacterClosed() end)
    end
end

local _tradeFrameHooked = false

function Integrations.InitTradeHooks()
    if _tradeFrameHooked then return end
    local tf = _G.TradeFrame
    if not tf or not tf.HookScript then return end
    _tradeFrameHooked = true
    tf:HookScript("OnShow", function()
        Integrations.OnTradeShow()
    end)
    tf:HookScript("OnHide", function()
        Integrations.OnTradeClosed()
    end)
    if tf.IsShown and tf:IsShown() then
        Integrations.OnTradeShow()
    end
end

local _tradeRefreshPending = false

-- TRADE_SHOW, the TradeFrame hook and the interaction-manager event all arrive for one
-- trade; redraw the bags once on the next frame, after TradeFrame has settled.
local function QueueTradeRefresh()
    if not (ns.BagWindow and ns.BagWindow.RefreshIfShown) then return end
    if not (C_Timer and C_Timer.After) then
        ns.BagWindow.RefreshIfShown()
        return
    end
    if _tradeRefreshPending then return end
    _tradeRefreshPending = true
    C_Timer.After(0, function()
        _tradeRefreshPending = false
        ns.BagWindow.RefreshIfShown()
    end)
end

function Integrations.OnTradeShow()
    Integrations.InitTradeHooks()
    Data.SetItemPanelOpen("trade", true)
    QueueTradeRefresh()
end

function Integrations.OnTradeClosed()
    Integrations.InitTradeHooks()
    Data.SetItemPanelOpen("trade", false)
    QueueTradeRefresh()
end
