local addonName, ns = ...

local CopyTableSafe = ns.CopyTableSafe
local DEFAULTS = ns.DEFAULTS
local IsSecret = ns.IsSecret
local Theme = ns.Theme
local Categories = ns.CategoryManager
local Data = ns.Data
local Slots = ns.Slots
local Offline = ns.Offline
local BagWindow = ns.BagWindow
local BankWindow = ns.BankWindow
local GuildBankWindow = ns.GuildBankWindow
local Merchant = ns.Merchant
local Slash = ns.Slash
local Integrations = ns.Integrations
local Companions = ns.Companions
local Conflicts = ns.Conflicts
local Panel = ns.Panel

local CHAR_ONLY_KEYS = {
    bankSnapshot      = true,
    mailSnapshot      = true,
    guildSnapshot     = true,
    pinnedItems       = true,
    visualOrder       = true,
    lockedSlots       = true,
    hiddenBags        = true,
    bagPos            = true,
    bankPos           = true,
    bankSnapshotPos   = true,
    guildPos          = true,
    conflictChoices   = true, -- the player's answers about other addons are per character
    conflictSignature = true, -- which conflict chat lines this character has already seen
    newItemsSeen      = true, -- bag counts at the last close, for the new-item marks
}

local function ApplyMissingDefaults(dst, src)
    if type(dst) ~= "table" or type(src) ~= "table" then return end
    for k, v in pairs(src) do
        if dst[k] == nil then
            if type(v) == "table" then
                dst[k] = CopyTableSafe(v)
            else
                dst[k] = v
            end
        end
    end
end

local function InitDatabases()
    local isNewPlayer = type(_G.MonraBagSystemDB) ~= "table"
    if type(_G.MonraBagSystemDB) ~= "table" then
        _G.MonraBagSystemDB = {}
    end
    if type(_G.MonraBagSystemCharDB) ~= "table" then
        _G.MonraBagSystemCharDB = {}
    end

    local adb = _G.MonraBagSystemDB
    local cdb = _G.MonraBagSystemCharDB

    if type(adb.charTemplate) == "table" then
        for k, v in pairs(adb.charTemplate) do
            if not CHAR_ONLY_KEYS[k] and cdb[k] == nil then
                cdb[k] = CopyTableSafe(v)
            end
        end
    end

    ApplyMissingDefaults(cdb, DEFAULTS)

    -- Rev 1: junk icons now fade by default; older profiles saved the previous "off".
    if (cdb.settingsRev or 0) < 1 then
        cdb.desaturateJunk = true
        cdb.settingsRev = 1
    end
    -- Rev 2: larger default tiles; only profiles still on the old default 34 follow.
    if (cdb.settingsRev or 0) < 2 then
        if cdb.slotSize == 34 then cdb.slotSize = DEFAULTS.slotSize end
        cdb.settingsRev = 2
    end
    -- Rev 3: the textured Rustic look with a narrow icon sidebar is the new default; profiles
    -- still on the previous default theme move over (any other theme was a deliberate choice).
    if (cdb.settingsRev or 0) < 3 then
        if cdb.theme == "dark" then cdb.theme = DEFAULTS.theme end
        cdb.sidebarCollapsed = true
        cdb.bankSidebarCollapsed = true
        cdb.settingsRev = 3
    end
    -- Rev 4: windows are translucent by default; only profiles still on the old default 95%
    -- (or its legacy 0-1 form) follow, any other opacity was picked by the player.
    if (cdb.settingsRev or 0) < 4 then
        if cdb.bgOpacity == 95 or cdb.bgOpacity == 0.95 then cdb.bgOpacity = DEFAULTS.bgOpacity end
        cdb.settingsRev = 4
    end
    -- Rev 5: the window texture shows more by default; only profiles still on the old default 50.
    if (cdb.settingsRev or 0) < 5 then
        if cdb.textureStrength == 50 then cdb.textureStrength = DEFAULTS.textureStrength end
        cdb.settingsRev = 5
    end
    -- Rev 6: tighter rows and a more see-through window; only profiles still on the old
    -- defaults (spacing 4, opacity 80) follow, any other value was picked by the player.
    if (cdb.settingsRev or 0) < 6 then
        if cdb.slotSpacing == 4 then cdb.slotSpacing = DEFAULTS.slotSpacing end
        if cdb.bgOpacity == 80 then cdb.bgOpacity = DEFAULTS.bgOpacity end
        cdb.settingsRev = 6
    end

    if type(adb.categoryOrder) ~= "table" then adb.categoryOrder = {} end
    if type(adb.categoryState) ~= "table" then adb.categoryState = {} end
    if type(adb.customCategories) ~= "table" then adb.customCategories = {} end
    if type(adb.itemAssignments) ~= "table" then adb.itemAssignments = {} end
    if type(adb.disabledCategories) ~= "table" then adb.disabledCategories = {} end
    if type(adb.pinnedItems) ~= "table" then adb.pinnedItems = {} end
    -- The setup guide is for new players: profiles from before it existed count as set up.
    if adb.setupDone == nil then adb.setupDone = not isNewPlayer end

    ns.accountDB = adb
    ns.db = cdb
end

local function SaveCharTemplate()
    if not ns.accountDB or not ns.db then return end
    local tmpl = {}
    for k, v in pairs(ns.db) do
        if not CHAR_ONLY_KEYS[k] then
            tmpl[k] = CopyTableSafe(v)
        end
    end
    ns.accountDB.charTemplate = tmpl
end

-------------------------------------------------------------------------------
--  Event Dispatcher
-------------------------------------------------------------------------------

local _compartmentRegistered = false
local function RegisterAddonCompartment()
    if _compartmentRegistered then return end
    local ac = _G.AddonCompartmentFrame
    if not (ac and ac.RegisterAddon) then return end
    _compartmentRegistered = true
    local L = ns.L
    ac:RegisterAddon({
        text = L("addon_name"),
        icon = "Interface\\AddOns\\MonraBagSystem\\icon.tga",
        notCheckable = true,
        func = function(_, menuInputData)
            local btn = menuInputData and menuInputData.buttonName
            if btn == "RightButton" then
                if Panel and Panel.Open then Panel.Open() end
            else
                if BagWindow and BagWindow.Toggle then BagWindow.Toggle() end
            end
        end,
    })
end

local eventFrame = CreateFrame("Frame")
ns.eventFrame = eventFrame

eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("PLAYER_LOGOUT")
eventFrame:RegisterEvent("BAG_UPDATE_DELAYED")
eventFrame:RegisterEvent("BAG_UPDATE_COOLDOWN")
eventFrame:RegisterEvent("ITEM_LOCK_CHANGED")
eventFrame:RegisterEvent("PLAYER_MONEY")
eventFrame:RegisterEvent("CURRENCY_DISPLAY_UPDATE")
eventFrame:RegisterEvent("EQUIPMENT_SETS_CHANGED")
eventFrame:RegisterEvent("SPELLS_CHANGED")
eventFrame:RegisterEvent("PLAYER_LEVEL_UP")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
pcall(eventFrame.RegisterEvent, eventFrame, "PLAYER_REGEN_DISABLED")
pcall(eventFrame.RegisterEvent, eventFrame, "UNIT_ENTERED_VEHICLE")
eventFrame:RegisterEvent("MERCHANT_SHOW")
eventFrame:RegisterEvent("MERCHANT_CLOSED")
eventFrame:RegisterEvent("BANKFRAME_OPENED")
eventFrame:RegisterEvent("BANKFRAME_CLOSED")
eventFrame:RegisterEvent("PLAYERBANKSLOTS_CHANGED")
eventFrame:RegisterEvent("BANK_TABS_CHANGED")
eventFrame:RegisterEvent("BANK_TAB_SETTINGS_UPDATED")
eventFrame:RegisterEvent("MAIL_SHOW")
pcall(eventFrame.RegisterEvent, eventFrame, "MAIL_INBOX_UPDATE")
eventFrame:RegisterEvent("MAIL_CLOSED")
eventFrame:RegisterEvent("TRADE_SHOW")
eventFrame:RegisterEvent("TRADE_CLOSED")
pcall(eventFrame.RegisterEvent, eventFrame, "TRADE_SKILL_SHOW")
pcall(eventFrame.RegisterEvent, eventFrame, "TRADE_SKILL_CLOSE")
pcall(eventFrame.RegisterEvent, eventFrame, "SOCKET_INFO_UPDATE")
pcall(eventFrame.RegisterEvent, eventFrame, "SOCKET_INFO_CLOSE")
pcall(eventFrame.RegisterEvent, eventFrame, "GUILDBANKFRAME_OPENED")
pcall(eventFrame.RegisterEvent, eventFrame, "GUILDBANKFRAME_CLOSED")
pcall(eventFrame.RegisterEvent, eventFrame, "GUILDBANKBAGSLOTS_CHANGED")
pcall(eventFrame.RegisterEvent, eventFrame, "GUILDBANK_UPDATE_TABS")
pcall(eventFrame.RegisterEvent, eventFrame, "GUILDBANK_UPDATE_MONEY")
pcall(eventFrame.RegisterEvent, eventFrame, "GUILDBANKLOG_UPDATE")
pcall(eventFrame.RegisterEvent, eventFrame, "GUILDBANK_UPDATE_TEXT")
pcall(eventFrame.RegisterEvent, eventFrame, "TRANSMOG_COLLECTION_UPDATED")
pcall(eventFrame.RegisterEvent, eventFrame, "PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
pcall(eventFrame.RegisterEvent, eventFrame, "PLAYER_INTERACTION_MANAGER_FRAME_HIDE")
eventFrame:RegisterEvent("AUCTION_HOUSE_SHOW")
eventFrame:RegisterEvent("AUCTION_HOUSE_CLOSED")

local function OnEvent(_, event, arg1, arg2)
    if event == "ADDON_LOADED" then
        if not IsSecret(arg1) and arg1 == addonName then
            InitDatabases()
            Categories:InitCategories()
            Theme.Restyle()
            Offline.InitTooltipHook()
        elseif not IsSecret(arg1) and arg1 == "Pawn" then
            Integrations.RegisterPawn()
        end
    elseif event == "PLAYER_LOGIN" then
        Companions.Init()
        BagWindow.Init()
        Panel.Init()
        Slash.Init()
        Integrations.RegisterPawn()
        Integrations.InitTradeHooks()
        Integrations.InitExtendedPanelHooks()
        RegisterAddonCompartment()
        Conflicts.OnLogin()
        Theme.Restyle()
        if not ns.accountDB.setupDone then ns.Setup.ShowSoon() end
    elseif event == "PLAYER_LOGOUT" then
        if BankWindow.IsOpen() then
            Offline.CaptureBankSnapshot()
        end
        Categories:SaveState()
        SaveCharTemplate()
    elseif event == "BAG_UPDATE_DELAYED" then
        Companions.OnBagsChanged()
        Integrations.ForgetBagCounts()
        BagWindow.OnBagsUpdated()
        ns.BagRouter.Queue()
        if BankWindow.IsOpen() then
            BankWindow.RefreshIfShown()
            Offline.CaptureBankSnapshot()
        end
    elseif event == "BAG_UPDATE_COOLDOWN" then
        if BagWindow.UpdateButtonStates then
            BagWindow.UpdateButtonStates()
        end
        if BankWindow.IsOpen() and BankWindow.UpdateButtonStates then
            BankWindow.UpdateButtonStates()
        end
    elseif event == "ITEM_LOCK_CHANGED" then
        local bagArg = not IsSecret(arg1) and type(arg1) == "number" and arg1 or nil
        local slotArg = not IsSecret(arg2) and type(arg2) == "number" and arg2 or nil
        if BagWindow.UpdateButtonLock then
            BagWindow.UpdateButtonLock(bagArg, slotArg)
        elseif BagWindow.UpdateButtonStates then
            BagWindow.UpdateButtonStates()
        end
        if BankWindow.IsOpen() then
            if BankWindow.UpdateButtonLock then
                BankWindow.UpdateButtonLock(bagArg, slotArg)
            elseif BankWindow.UpdateButtonStates then
                BankWindow.UpdateButtonStates()
            end
        end
    elseif event == "PLAYERBANKSLOTS_CHANGED" or event == "BANK_TABS_CHANGED"
        or event == "BANK_TAB_SETTINGS_UPDATED" then
        if BankWindow.IsOpen() then
            BankWindow.RefreshIfShown()
            Offline.CaptureBankSnapshot()
        end
    elseif event == "PLAYER_MONEY" then
        BagWindow.UpdateMoney()
    elseif event == "CURRENCY_DISPLAY_UPDATE" then
        BagWindow.UpdateCurrencies()
    elseif event == "EQUIPMENT_SETS_CHANGED" then
        Categories:OnEquipmentSetsChanged()
        BagWindow.RefreshIfShown()
        BankWindow.RefreshIfShown()
    elseif event == "SPELLS_CHANGED" or event == "PLAYER_LEVEL_UP" then
        Data.ClearUnusableCache()
        BagWindow.RefreshIfShown()
        BankWindow.RefreshIfShown()
    elseif event == "PLAYER_REGEN_ENABLED" then
        Slots.FlushPendingPreWarm(BagWindow.GetFrame())
        if BagWindow.OnCombatEnded then BagWindow.OnCombatEnded() end
        BagWindow.RefreshIfShown()
        if BankWindow.OnCombatEnded then BankWindow.OnCombatEnded() end
        if BankWindow.IsOpen() then BankWindow.RefreshIfShown() end
        if ns.Keyring and ns.Keyring.OnCombatEnded then ns.Keyring.OnCombatEnded() end
        ns.BagRouter.Queue()
    elseif event == "PLAYER_REGEN_DISABLED" then
        if ns.Header and ns.Header.ClearActiveSearchFocus then
            ns.Header.ClearActiveSearchFocus(false)
        end
        if ns.BagSorter and ns.BagSorter.Stop then ns.BagSorter.Stop() end
        if Data.GetSetting("autoCloseCombat") == true and BagWindow.Hide then
            BagWindow.Hide()
        end
        if BagWindow.OnCombatStarted then BagWindow.OnCombatStarted() end
    elseif event == "UNIT_ENTERED_VEHICLE" then
        if not IsSecret(arg1) and arg1 == "player"
            and Data.GetSetting("autoCloseVehicle") == true
            and BagWindow.Hide and not (InCombatLockdown and InCombatLockdown()) then
            BagWindow.Hide()
        end
    elseif event == "TRANSMOG_COLLECTION_UPDATED" then
        if Data.ClearTransmogCache then Data.ClearTransmogCache() end
        BagWindow.RefreshIfShown()
        BankWindow.RefreshIfShown()
    elseif event == "MERCHANT_SHOW" then
        Merchant.OnMerchantShow()
    elseif event == "MERCHANT_CLOSED" then
        Merchant.OnMerchantClosed()
    elseif event == "BANKFRAME_OPENED" then
        BankWindow.OnBankOpened()
    elseif event == "BANKFRAME_CLOSED" then
        BankWindow.OnBankClosed()
    elseif event == "MAIL_SHOW" then
        Integrations.OnMailShow()
        if Offline.CaptureMailSnapshot then Offline.CaptureMailSnapshot() end
    elseif event == "MAIL_INBOX_UPDATE" then
        if Offline.CaptureMailSnapshot then Offline.CaptureMailSnapshot() end
    elseif event == "MAIL_CLOSED" then
        Integrations.OnMailClosed()
    elseif event == "TRADE_SHOW" then
        Integrations.OnTradeShow()
    elseif event == "TRADE_CLOSED" then
        Integrations.OnTradeClosed()
    elseif event == "TRADE_SKILL_SHOW" then
        Integrations.OnCraftingShow()
    elseif event == "TRADE_SKILL_CLOSE" then
        Integrations.OnCraftingClosed()
    elseif event == "SOCKET_INFO_UPDATE" then
        Integrations.OnSocketingShow()
    elseif event == "SOCKET_INFO_CLOSE" then
        Integrations.OnSocketingClosed()
    elseif event == "GUILDBANKFRAME_OPENED" then
        if GuildBankWindow and GuildBankWindow.OnGuildBankOpened then
            GuildBankWindow.OnGuildBankOpened()
        end
        Integrations.OnGuildBankShow()
    elseif event == "GUILDBANKFRAME_CLOSED" then
        if GuildBankWindow and GuildBankWindow.OnGuildBankClosed then
            GuildBankWindow.OnGuildBankClosed()
        end
        Integrations.OnGuildBankClosed()
    elseif event == "GUILDBANKBAGSLOTS_CHANGED" or event == "GUILDBANK_UPDATE_TABS"
        or event == "GUILDBANK_UPDATE_MONEY" or event == "GUILDBANKLOG_UPDATE"
        or event == "GUILDBANK_UPDATE_TEXT" then
        if GuildBankWindow and GuildBankWindow.OnGuildBankUpdated then
            GuildBankWindow.OnGuildBankUpdated()
        end
    elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" then
        local pit = Enum and Enum.PlayerInteractionType
        if pit and not IsSecret(arg1) then
            if arg1 == pit.TradePartner then
                Integrations.OnTradeShow()
            elseif pit.GuildBanker and arg1 == pit.GuildBanker then
                if GuildBankWindow and GuildBankWindow.OnGuildBankOpened then
                    GuildBankWindow.OnGuildBankOpened()
                end
                Integrations.OnGuildBankShow()
            elseif (pit.Transmogrifier and arg1 == pit.Transmogrifier)
                or (pit.ItemUpgrade and arg1 == pit.ItemUpgrade)
                or (pit.ItemInteraction and arg1 == pit.ItemInteraction) then
                Integrations.OnSocketingShow()
            elseif (pit.Professions and arg1 == pit.Professions)
                or (pit.ProfessionsCraftingOrder and arg1 == pit.ProfessionsCraftingOrder) then
                Integrations.OnCraftingShow()
            end
        end
    elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" then
        local pit = Enum and Enum.PlayerInteractionType
        if pit and not IsSecret(arg1) then
            if arg1 == pit.TradePartner then
                Integrations.OnTradeClosed()
            elseif pit.GuildBanker and arg1 == pit.GuildBanker then
                if GuildBankWindow and GuildBankWindow.OnGuildBankClosed then
                    GuildBankWindow.OnGuildBankClosed()
                end
                Integrations.OnGuildBankClosed()
            elseif (pit.Transmogrifier and arg1 == pit.Transmogrifier)
                or (pit.ItemUpgrade and arg1 == pit.ItemUpgrade)
                or (pit.ItemInteraction and arg1 == pit.ItemInteraction) then
                Integrations.OnSocketingClosed()
            elseif (pit.Professions and arg1 == pit.Professions)
                or (pit.ProfessionsCraftingOrder and arg1 == pit.ProfessionsCraftingOrder) then
                Integrations.OnCraftingClosed()
            end
        end
    elseif event == "AUCTION_HOUSE_SHOW" then
        Integrations.OnAuctionHouseShow()
    elseif event == "AUCTION_HOUSE_CLOSED" then
        Integrations.OnAuctionHouseClosed()
    end
end

eventFrame:SetScript("OnEvent", OnEvent)
