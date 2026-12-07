local _, ns = ...

local L = ns.L
local Data = ns.Data

local Integrations = {}
ns.Integrations = Integrations

local _pawnRegistered = false

local function IsAddOnLoadedCompat(name)
    if C_AddOns and C_AddOns.IsAddOnLoaded then
        return C_AddOns.IsAddOnLoaded(name)
    elseif IsAddOnLoaded then
        return IsAddOnLoaded(name)
    end
    return false
end

function Integrations.RegisterPawn()
    if _pawnRegistered then return end
    if type(PawnRegisterThirdPartyBag) ~= "function" then return end
    _pawnRegistered = true
    PawnRegisterThirdPartyBag("MonraBagSystem", {
        RefreshAll = function()
            if ns.BagWindow and ns.BagWindow.RefreshIfShown then
                ns.BagWindow.RefreshIfShown()
            end
            if ns.BankWindow and ns.BankWindow.RefreshIfShown then
                ns.BankWindow.RefreshIfShown()
            end
        end,
    })
end

function Integrations.Describe()
    return {
        {
            name = "EllesmereUI",
            category = L("int_hdr_ui"),
            description = L("int_feat_ui"),
            loaded = IsAddOnLoadedCompat("EllesmereUI"),
        },
        {
            name = "Pawn",
            category = L("int_hdr_items"),
            description = L("int_feat_upgrade"),
            loaded = IsAddOnLoadedCompat("Pawn"),
        },
        {
            name = "TradeSkillMaster",
            category = L("int_hdr_prices"),
            description = L("int_feat_price"),
            loaded = IsAddOnLoadedCompat("TradeSkillMaster"),
        },
    }
end

function Integrations.OnMailShow()
    Data.SetItemPanelOpen("mail", true)
    if Data.GetSetting("autoOpenMail") ~= false and ns.BagWindow and ns.BagWindow.Show then
        if not (ns.BagWindow.IsShown and ns.BagWindow.IsShown()) then
            Data.MarkAutoOpened("mail")
        end
        ns.BagWindow.Show()
    elseif ns.BagWindow and ns.BagWindow.RefreshIfShown then
        ns.BagWindow.RefreshIfShown()
    end
end

function Integrations.OnMailClosed()
    Data.SetItemPanelOpen("mail", false)
    local shouldClose = Data.ConsumeAutoOpened("mail") and Data.GetSetting("autoOpenMail") ~= false
    if shouldClose and ns.BagWindow and ns.BagWindow.Hide then
        ns.BagWindow.Hide()
    elseif ns.BagWindow and ns.BagWindow.RefreshIfShown then
        ns.BagWindow.RefreshIfShown()
    end
end

function Integrations.OnAuctionHouseShow()
    Data.SetItemPanelOpen("ah", true)
    if Data.GetSetting("autoOpenAH") ~= false and ns.BagWindow and ns.BagWindow.Show then
        if not (ns.BagWindow.IsShown and ns.BagWindow.IsShown()) then
            Data.MarkAutoOpened("ah")
        end
        ns.BagWindow.Show()
    elseif ns.BagWindow and ns.BagWindow.RefreshIfShown then
        ns.BagWindow.RefreshIfShown()
    end
end

function Integrations.OnAuctionHouseClosed()
    Data.SetItemPanelOpen("ah", false)
    local shouldClose = Data.ConsumeAutoOpened("ah") and Data.GetSetting("autoOpenAH") ~= false
    if shouldClose and ns.BagWindow and ns.BagWindow.Hide then
        ns.BagWindow.Hide()
    elseif ns.BagWindow and ns.BagWindow.RefreshIfShown then
        ns.BagWindow.RefreshIfShown()
    end
end

function Integrations.OnTradeShow()
    Data.SetItemPanelOpen("trade", true)
    if ns.BagWindow and ns.BagWindow.RefreshIfShown then
        ns.BagWindow.RefreshIfShown()
    end
end

function Integrations.OnTradeClosed()
    Data.SetItemPanelOpen("trade", false)
    if ns.BagWindow and ns.BagWindow.RefreshIfShown then
        ns.BagWindow.RefreshIfShown()
    end
end
