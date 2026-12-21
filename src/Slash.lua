local _, ns = ...

local L = ns.L
local Print = ns.Print

local Slash = {}
ns.Slash = Slash

local function Trim(s)
    return (s or ""):gsub("^%s+", ""):gsub("%s+$", "")
end

function Slash.ResetPositions()
    if ns.db then
        ns.db.bagPos = nil
        ns.db.bankPos = nil
        ns.db.bankSnapshotPos = nil
        ns.db.bagColumns = ns.DEFAULTS.bagColumns
        ns.db.bagHeight = ns.DEFAULTS.bagHeight
        ns.db.bankColumns = ns.DEFAULTS.bankColumns
        ns.db.bankHeight = ns.DEFAULTS.bankHeight
    end
    if ns.BagWindow and ns.BagWindow.GetFrame then
        local bf = ns.BagWindow.GetFrame()
        if bf then
            bf:ClearAllPoints()
            bf:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -40, 72)
        end
        ns.BagWindow.RefreshIfShown()
    end
    if ns.BankWindow and ns.BankWindow.GetFrame then
        local bkf = ns.BankWindow.GetFrame()
        if bkf then
            bkf:ClearAllPoints()
            bkf:SetPoint("CENTER", UIParent, "CENTER", -160, 0)
        end
        ns.BankWindow.RefreshIfShown()
    end
    if ns.OfflineView and ns.OfflineView.RefreshIfShown then
        ns.OfflineView.RefreshIfShown()
    end
    Print(L("reset_pos_done"))
end

-- Temporary: says which condition of the trade highlight fails in the live game.
local function TradeDebug()
    local lines = {}
    local function Add(line) lines[#lines + 1] = line end
    local _, class = UnitClass("player")
    local inInstance, instanceType = IsInInstance()
    Add(("class=%s instance=%s/%s infoType=%s"):format(tostring(class), tostring(inInstance),
        tostring(instanceType), tostring(select(2, GetInstanceInfo()))))
    Add(("tradePanel=%s TradeFrame=%s"):format(tostring(ns.Data.IsItemPanelOpen("trade")),
        tostring(TradeFrame and TradeFrame:IsShown())))
    for bag = 0, 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local link = info and info.hyperlink
            local classID, subClassID
            if link then classID, subClassID = select(6, C_Item.GetItemInfoInstant(link)) end
            if classID == 0 then
                local data = { bag = bag, slot = slot, info = info, itemLink = link }
                Add(("%d:%d [%s] id=%s sub=%s bound=%s match=%s"):format(bag, slot, link:match("%[(.-)%]") or "?", tostring(info.itemID),
                    tostring(subClassID), tostring(info.isBound),
                    tostring(ns.Data.GetTradeHighlightColor(data, false, false) ~= nil)))
            end
        end
    end
    local buttons, glows, visible = 0, 0, 0
    local f = EnumerateFrames()
    while f do
        local m = not f:IsForbidden() and f:IsVisible() and ns.Slots.Meta(f)
        if m and m.overlay then
            buttons = buttons + 1
            if m.overlay.tradeGlow:IsShown() then glows = glows + 1 end
            if m.overlay.tradeGlow:IsVisible() then visible = visible + 1 end
        end
        f = EnumerateFrames(f)
    end
    Add(("buttons=%d glowShown=%d glowVisible=%d"):format(buttons, glows, visible))
    ns.GearReport.Show(table.concat(lines, "\n"))
end

function Slash.HandleCommand(msg)
    local cmd = Trim(msg):lower()
    if cmd == "" then
        if ns.BagWindow and ns.BagWindow.Toggle then
            ns.BagWindow.Toggle()
        end
    elseif cmd == "bank" or cmd == "snapshot" then
        if ns.BankWindow and ns.BankWindow.Toggle then
            ns.BankWindow.Toggle()
        elseif ns.OfflineView and ns.OfflineView.Toggle then
            ns.OfflineView.Toggle()
        end
    elseif cmd == "guild" or cmd == "gbank" or cmd == "vault" then
        if ns.GuildBankWindow and ns.GuildBankWindow.Toggle then
            ns.GuildBankWindow.Toggle()
        end
    elseif cmd == "options" or cmd == "opts" or cmd == "config" or cmd == "settings" then
        if ns.Panel and ns.Panel.Open then
            ns.Panel.Open()
        end
    elseif cmd == "sell" or cmd == "junk" then
        if ns.Merchant and ns.Merchant.IsMerchantOpen and ns.Merchant.IsMerchantOpen() then
            ns.Merchant.SellJunk(false, true)
        else
            Print(L("slash_sell_no_merchant"))
        end
    elseif cmd == "tradedebug" then
        TradeDebug()
    elseif cmd == "gearcheck" or cmd == "gear" then
        ns.GearReport.Show()
    elseif cmd == "setup" or cmd == "guide" then
        ns.Setup.Show()
    elseif cmd == "reset" then
        Slash.ResetPositions()
    elseif cmd == "reset categories" then
        ns.CategoryManager:ResetCategories()
        Print(L("cats_reset_done"))
        ns.Panel.RefreshAllUI()
    elseif cmd == "clear" then
        ns.Offline.ClearSnapshot()
    elseif cmd == "conflicts" then
        ns.Conflicts.OpenCenter()
    elseif cmd == "conflicts list" then
        ns.Conflicts.PrintList()
    elseif cmd == "conflicts reset" then
        ns.Conflicts.Reset()
    else
        Print(L("slash_help_hdr"))
        Print("  " .. L("slash_help_toggle"))
        Print("  " .. L("slash_help_bank"))
        Print("  " .. L("slash_help_guild"))
        Print("  " .. L("slash_help_options"))
        Print("  " .. L("slash_help_sell"))
        Print("  " .. L("slash_help_gearcheck"))
        Print("  " .. L("slash_help_setup"))
        Print("  " .. L("slash_help_reset"))
        Print("  " .. L("slash_help_reset_cats"))
        Print("  " .. L("slash_help_clear"))
        Print("  " .. L("slash_help_conflicts"))
        Print("  " .. L("slash_help_help"))
    end
end

function Slash.Init()
    SLASH_MONRABAGSYSTEM1 = "/eb"
    SLASH_MONRABAGSYSTEM2 = "/easybags"
    SlashCmdList.MONRABAGSYSTEM = Slash.HandleCommand

    _G.BINDING_HEADER_MONRABAGSYSTEM = L("addon_name")
    _G.BINDING_NAME_MONRABAGSYSTEM_TOGGLE_BAGS = L("bind_toggle_bags")
    _G.BINDING_NAME_MONRABAGSYSTEM_TOGGLE_BANK = L("bind_toggle_bank")
    _G.BINDING_NAME_MONRABAGSYSTEM_TOGGLE_GUILD = L("bind_toggle_guild")
    _G.BINDING_NAME_MONRABAGSYSTEM_TOGGLE_KEYRING = L("bind_toggle_keyring")
    _G.BINDING_NAME_MONRABAGSYSTEM_OPEN_OPTIONS = L("bind_open_options")
end
