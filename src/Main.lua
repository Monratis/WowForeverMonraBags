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

local CHAR_ONLY_KEYS = { setupTour = true,
    bankSnapshot      = true,
    mailSnapshot      = true,
    guildSnapshot     = true,
    pinnedItems       = true,
    wornGear          = true,
    visualOrder       = true,
    lockedSlots       = true,
    hiddenBags        = true,
    bagPos            = true,
    bankPos           = true,
    bankSnapshotPos   = true,
    guildPos          = true,
    conflictChoices   = true, -- the player's answers about other addons are per character
    conflictSignature = true, -- which conflict chat lines this character has already seen
    conflictAsked     = true,
    conflictTold      = true,
    conflictMigrated  = true,
    conflictMarks     = true, -- what to give back to other addons, as this character found it
    centerStore       = true,
    newItemsSeen      = true, -- bag counts at the last close, for the new-item marks
}

-- Settings that no longer exist; Rev 7, Rev 8, Rev 9 and Rev 10 below clear them from saved profiles.
local REMOVED_KEYS = {
    "barOpacity", "hideReagentSlot", "hideBagBarToggle", "anchorCorner", "usableQuestGlow", "tradeDungeonHighlight",
    "totemRuneBorder", "unusableBorder", "showBagsIcon", "showSortIcon", "showKeyringIcon", "pinnedInOneBag",
    "junkDesaturation", "antiMoneyTaint", "slotCountFormat",
}

-- Rev 8: settings folded into one choice or hard-wired to their default.
local MERGED_KEYS = {
    "qualityBorder", "qualityBorderMin", "questBorder", "setBorder", "materialBorder", "desaturateJunk", "showJunkCoin",
    "autoOpenMerchant", "autoOpenMail", "autoOpenAH", "autoOpenGuildBank", "autoOpenSocketing", "autoOpenCrafting",
    "autoOpenCharacter", "autoCloseCombat", "autoCloseVehicle", "autoCloseMap", "autoSellReport", "autoRepairReport",
    "textureStrength", "windowVignette", "ornateTitles", "slotSpacing", "unusableTint", "colorEmptySlots", "flashFind",
    "hidePinnedInCategories", "pinsPerCharacter", "tooltipExtraCounts",
}

-- Rev 9: settings hard-wired to what suits most players (their saved values are dropped).
local HARDWIRED_KEYS = {
    "holdLayout", "showUncollected", "showNewItemGlow", "separateFifthSlot", "showJunkIcon", "autoSortFirstOpen",
    "routeToSpecialBags", "showPinnedItems", "showRecentItems", "hideEmptyCategories", "mergeDuplicates", "junkLook",
    "autoRepairGuild", "vendorReport", "bankAutoBags", "bankTooltipCount", "qtpQuestBadges", "qtpQuestCategory",
    "qtpBankGlow", "qtpCleanup", "wwtBagValue", "wwtSuggestJunk", "wwtJunkThreshold",
}

-- Rev 10: settings fixed to one value (their saved choice is dropped). The accent now always follows the theme,
-- the window texture belongs to the theme, the item borders and item level are always on and the
-- BoE / WuE tag is never drawn on the tile (it was off by default and crowded the item level).
local FIXED_KEYS = {
    "accent", "accentCustom", "windowTexture", "showEmblems", "slotSize", "bgOpacity", "itemBorders", "showItemLevel",
    "showBindType", "splitSetGear", "fullBagPrompt", "autoCloseBags",
}

-- Rev 11: everything that decides what is sold at a merchant.
local AUTO_SELL_KEYS = {
    "autoSellJunk", "sellGreenGear", "greenSellMargin", "sellBlueGear", "blueSellMargin", "gearPriceMaxAge",
    "sellBoundGear",
}

-- Maps the old switches in one settings table onto the merged settings (an unset old key counts as its old default),
-- then drops them. Used on the profile and on the template new characters start from.
local function MergeSettings(t)
    local everyday = false
    for _, key in ipairs({ "autoOpenMerchant", "autoOpenMail", "autoOpenAH", "autoOpenGuildBank", "autoOpenSocketing" }) do
        everyday = everyday or t[key] ~= false
    end
    local more = t.autoOpenCrafting == true or t.autoOpenCharacter == true
    t.autoOpen = (more and "all") or (everyday and "common") or "off"
    for _, key in ipairs(MERGED_KEYS) do t[key] = nil end
end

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
    -- Rev 3: the textured Rustic look with a narrow icon sidebar is the new default; profiles
    -- still on the previous default theme move over (any other theme was a deliberate choice).
    if (cdb.settingsRev or 0) < 3 then
        if cdb.theme == "dark" then cdb.theme = DEFAULTS.theme end
        cdb.sidebarCollapsed = true
        cdb.bankSidebarCollapsed = true
        cdb.settingsRev = 3
    end
    -- Rev 7: settings that were removed (hard-wired to their sensible value or merged into another) are
    -- dropped from profiles and the character template; hiding any bag-bar button now hides the whole bar.
    if (cdb.settingsRev or 0) < 7 then
        if cdb.hideReagentSlot == true or cdb.hideBagBarToggle == true then cdb.hideBagSlots = true end
        for _, key in ipairs(REMOVED_KEYS) do
            cdb[key] = nil
            if type(adb.charTemplate) == "table" then adb.charTemplate[key] = nil end
        end
        cdb.settingsRev = 7
    end
    -- Rev 8: the settings were pruned: switches that belonged together became one choice (item borders, junk look,
    -- auto-open, auto-close, vendor chat reports), the rest went back to their defaults.
    if (cdb.settingsRev or 0) < 8 then
        MergeSettings(cdb)
        if type(adb.charTemplate) == "table" then MergeSettings(adb.charTemplate) end
        cdb.settingsRev = 8
    end
    -- Rev 9: the settings were cut to what players actually change. Recent Items became an ordinary category on
    -- the Categories page (a profile that had it switched off turns the category off); the other removed switches fall back to
    -- one fixed value and are dropped. Hiding the Blizzard bag bar is now on for new profiles, existing ones keep
    -- what they have.
    if (cdb.settingsRev or 0) < 9 then
        if adb.basicCategoriesMigrated and type(adb.disabledCategories) == "table" and cdb.showRecentItems == false then
            adb.disabledCategories["Recent Items"] = true
        end
        for _, key in ipairs(HARDWIRED_KEYS) do
            cdb[key] = nil
            if type(adb.charTemplate) == "table" then adb.charTemplate[key] = nil end
        end
        cdb.settingsRev = 9
    end
    -- Rev 10: the settings were cut a third time: the choices in FIXED_KEYS are fixed to their best value
    -- (a saved choice is dropped), also from the character template new characters start from.
    if (cdb.settingsRev or 0) < 10 then
        for _, key in ipairs(FIXED_KEYS) do
            cdb[key] = nil
            if type(adb.charTemplate) == "table" then adb.charTemplate[key] = nil end
        end
        cdb.settingsRev = 10
    end
    -- Rev 11: everyone starts again from the current auto-sell defaults, once, whatever they had chosen.
    if (cdb.settingsRev or 0) < 11 then
        for _, key in ipairs(AUTO_SELL_KEYS) do
            cdb[key] = DEFAULTS[key]
            if type(adb.charTemplate) == "table" then adb.charTemplate[key] = nil end
        end
        cdb.settingsRev = 11
    end

    if type(adb.categoryOrder) ~= "table" then adb.categoryOrder = {} end
    if type(adb.categoryState) ~= "table" then adb.categoryState = {} end
    if type(adb.customCategories) ~= "table" then adb.customCategories = {} end
    if type(adb.itemAssignments) ~= "table" then adb.itemAssignments = {} end
    if type(adb.disabledCategories) ~= "table" then adb.disabledCategories = {} end
    if type(adb.pinnedItems) ~= "table" then adb.pinnedItems = {} end
    -- Pins are per character; the first load copies the ones older versions kept for the whole account.
    if type(cdb.pinnedItems) ~= "table" then cdb.pinnedItems = CopyTableSafe(adb.pinnedItems) end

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
        icon = "Interface\\AddOns\\MonraUIBags\\icon.tga",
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

-- Events such as TRANSMOG_COLLECTION_UPDATED, SPELLS_CHANGED and BAG_UPDATE_COOLDOWN often come several
-- times in one frame (loot, login, a spell cast): the windows are updated once, on the next frame.
local _refreshQueued, _cooldownsQueued = false, false

local _pendingItemInfoWatched = false

local function SyncPendingItemInfoWatch()
    local want = Categories.HasPendingJunkItems and Categories:HasPendingJunkItems() or false
    if want == _pendingItemInfoWatched then return end
    _pendingItemInfoWatched = want
    if want then
        ns.eventFrame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    else
        ns.eventFrame:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
    end
end

local function RefreshWindows()
    _refreshQueued = false
    BagWindow.RefreshIfShown()
    BankWindow.RefreshIfShown()
    SyncPendingItemInfoWatch()
end

local function QueueWindowRefresh()
    if _refreshQueued then return end
    _refreshQueued = true
    C_Timer.After(0, RefreshWindows)
end

local function UpdateCooldowns()
    _cooldownsQueued = false
    BagWindow.UpdateButtonStates()
    if BankWindow.IsOpen() then BankWindow.UpdateButtonStates() end
end

local function QueueCooldownUpdate()
    if _cooldownsQueued then return end
    _cooldownsQueued = true
    C_Timer.After(0, UpdateCooldowns)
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
eventFrame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
pcall(eventFrame.RegisterEvent, eventFrame, "PLAYER_REGEN_DISABLED")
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

-- The saved settings must be attached before anything reads or writes them. ADDON_LOADED does it; on some clients
-- that event never reaches this addon, so login does it then. Only a failure is worth a chat line.
local _loaded

local function LoadSettings()
    InitDatabases()
    Categories:InitCategories()
    Theme.Restyle()
    Offline.InitTooltipHook()
end

local function OnEvent(_, event, arg1, arg2)
    if event == "ADDON_LOADED" then
        if not IsSecret(arg1) and arg1 == addonName then
            _loaded = pcall(LoadSettings)
        elseif not IsSecret(arg1) and arg1 == "Pawn" then
            Integrations.RegisterPawn()
        elseif not IsSecret(arg1) and arg1 == "GearQuestForever" then
            ns.Upgrades.HookGearQuest()
            ns.Upgrades.HookQuestTracker()
        end
    elseif event == "PLAYER_LOGIN" then
        if not (_loaded and ns.db) then
            local ok, err = pcall(LoadSettings)
            if not ok then ns.Print("saved settings could not be loaded: " .. tostring(err)) end
        end
        Companions.Init()
        Categories:RecordWornGear()
        if Categories.SetPendingJunkCallback then
            Categories:SetPendingJunkCallback(SyncPendingItemInfoWatch)
        end
        BagWindow.Init()
        Panel.Init()
        Slash.Init()
        Integrations.RegisterPawn()
        ns.Upgrades.HookGearQuest()
        ns.Upgrades.HookQuestTracker()
        Integrations.InitTradeHooks()
        Integrations.InitExtendedPanelHooks()
        RegisterAddonCompartment()
        Conflicts.OnLogin()
        Theme.Restyle()
        if ns.Setup.IsDue() then ns.Setup.ShowSoon() end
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
        BankWindow.QueueSync()
    elseif event == "BAG_UPDATE_COOLDOWN" then
        QueueCooldownUpdate()
    elseif event == "ITEM_LOCK_CHANGED" then
        local bagArg = not IsSecret(arg1) and type(arg1) == "number" and arg1 or nil
        local slotArg = not IsSecret(arg2) and type(arg2) == "number" and arg2 or nil
        BagWindow.UpdateButtonLock(bagArg, slotArg)
        if BankWindow.IsOpen() then BankWindow.UpdateButtonLock(bagArg, slotArg) end
    elseif event == "PLAYERBANKSLOTS_CHANGED" or event == "BANK_TABS_CHANGED"
        or event == "BANK_TAB_SETTINGS_UPDATED" then
        BankWindow.QueueSync()
    elseif event == "PLAYER_MONEY" then
        BagWindow.UpdateMoney()
    elseif event == "CURRENCY_DISPLAY_UPDATE" then
        BagWindow.UpdateCurrencies()
    elseif event == "EQUIPMENT_SETS_CHANGED" then
        if Categories.InvalidateSetLookup then Categories:InvalidateSetLookup() end
        QueueWindowRefresh()
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        local itemID = not IsSecret(arg1) and type(arg1) == "number" and arg1 or nil
        local ok = itemID and Categories.ConsumePendingJunkItem and Categories:ConsumePendingJunkItem(itemID, arg2)
        SyncPendingItemInfoWatch()
        if ok then
            QueueWindowRefresh()
        end
    elseif event == "SPELLS_CHANGED" then
        Data.ClearProficiencyCache()
        QueueWindowRefresh()
    elseif event == "PLAYER_LEVEL_UP" then
        Data.ClearUnusableCache()
        ns.Upgrades.Forget()
        QueueWindowRefresh()
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        -- Worn gear is what Pawn compares against, so every bag answer may have changed.
        ns.Upgrades.Forget()
        Categories:RecordWornGear()
        QueueWindowRefresh()
    elseif event == "PLAYER_REGEN_ENABLED" then
        Slots.FlushPendingPreWarm(BagWindow.GetFrame())
        BagWindow.OnCombatEnded()
        BagWindow.OnCombatEndedSync()
        BankWindow.OnCombatEnded()
        if ns.Keyring and ns.Keyring.OnCombatEnded then ns.Keyring.OnCombatEnded() end
        -- A window that could not be moved during the fight may still cover the bags.
        ns.KeepCompanionsClearOfBag()
        ns.BagRouter.Queue()
    elseif event == "PLAYER_REGEN_DISABLED" then
        if ns.Header and ns.Header.ClearActiveSearchFocus then
            ns.Header.ClearActiveSearchFocus(false)
        end
        if ns.BagSorter and ns.BagSorter.Stop then ns.BagSorter.Stop() end
        -- Its overlay covers the screen and takes the keys.
        ns.Select.ExitMode()
    elseif event == "TRANSMOG_COLLECTION_UPDATED" then
        Data.ClearTransmogCache()
        QueueWindowRefresh()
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
