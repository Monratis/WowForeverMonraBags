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
            if id and not ns.IsSecret(id) then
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

-------------------------------------------------------------------------------
--  "Integrations" settings page (Esc > Options > AddOns > MonraBagSystem > Integrations)
-------------------------------------------------------------------------------

-- Lists the optional addons, what each one adds, whether it is active now, and a link to its download page.
-- The game cannot open a browser, so a link opens a box with the address ready to copy.
local CURSE = "https://www.curseforge.com/wow/addons/"
local ROW_H, HEADER_H = 26, 24

local function Global(name)
    return function()
        local value = _G[name]
        return type(value) == "table" or type(value) == "function"
    end
end

-- Grouped by what they add. folder = the addon's folder (to tell "installed but turned off" from "missing"),
-- active = whether MonraBagSystem can use it right now.
local GROUPS = {
    { header = "int_hdr_companions", icon = "Interface\\GossipFrame\\AvailableQuestIcon", entries = {
        { name = "Quest Tracker Pro", folder = "QuestTrackerPro", feature = "int_feat_qtp",
            active = Global("QuestTrackerProAPI"), url = CURSE .. "qtp" },
        { name = "Who Won That", folder = "WhoWonThat", feature = "int_feat_wwt",
            active = Global("WhoWonThatAPI"), url = CURSE .. "who-won-that" },
    } },
    { header = "int_hdr_items", feature = "int_feat_upgrade", icon = "Interface\\Icons\\INV_Chest_Plate06", entries = {
        { name = "Pawn", folder = "Pawn", active = Global("PawnRegisterThirdPartyBag"), url = CURSE .. "pawn" },
    } },
    { header = "int_hdr_prices", feature = "int_feat_price", icon = "Interface\\Icons\\INV_Misc_Coin_01", entries = {
        { name = "TradeSkillMaster", folder = "TradeSkillMaster", active = Global("TSM_API"),
            url = CURSE .. "tradeskill-master" },
        { name = "Auctionator", folder = "Auctionator", active = Global("Auctionator"), url = CURSE .. "auctionator" },
    } },
    { header = "int_hdr_ui", feature = "int_feat_ui", icon = "Interface\\Icons\\INV_Misc_Gear_01", entries = {
        { name = "EllesmereUI", folder = "EllesmereUI", active = Global("EllesmereUI"), url = CURSE .. "ellesmereui" },
        { name = "ElvUI", folder = "ElvUI", active = Global("ElvUI"), url = "https://tukui.org/elvui" },
        { name = "Tukui", folder = "Tukui", active = Global("Tukui"), url = "https://tukui.org/tukui" },
    } },
}

-- "active", "off" (installed but not loaded) or "missing".
local function Status(entry)
    local ok, active = pcall(entry.active)
    if ok and active then
        return "active"
    end
    local getInfo = (C_AddOns and C_AddOns.GetAddOnInfo) or GetAddOnInfo
    if getInfo then
        local found, name, _, _, _, reason = pcall(getInfo, entry.folder)
        if found and type(name) == "string" and reason ~= "MISSING" then
            return "off"
        end
    end
    return "missing"
end

local STATUS_COLOR = { active = "good", off = "caution", missing = "dim" }

local function StatusText(status)
    return ns.CODES[STATUS_COLOR[status]] .. L("int_" .. status) .. "|r"
end

-- The addon's own icon when it is installed, otherwise the group's.
local function IconOf(entry, fallback)
    local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    if getMeta then
        local ok, icon = pcall(getMeta, entry.folder, "IconTexture")
        if ok and type(icon) == "string" and icon ~= "" then
            return icon
        end
    end
    return fallback
end

local function LinkBoxOf(dialog)
    return dialog.editBox or (dialog.GetEditBox and dialog:GetEditBox())
end

local function FillLinkBox(dialog, url)
    local box = dialog and LinkBoxOf(dialog)
    if not box then return end
    box:SetText(url or "")
    box:HighlightText()
    box:SetFocus()
end

-- A box with the link selected, so Ctrl+C copies it. Typing cannot change the address.
local function ShowLink(name, url)
    if not (StaticPopupDialogs and StaticPopup_Show) then return end
    StaticPopupDialogs.MONRABAG_LINK = StaticPopupDialogs.MONRABAG_LINK or {
        text = "%s\n\n" .. L("int_copy"),
        button1 = _G.CLOSE or _G.OKAY or "Close",
        hasEditBox = 1, editBoxWidth = 340, timeout = 0, whileDead = 1, hideOnEscape = 1,
        OnShow = function(self)
            FillLinkBox(self, self.data)
        end,
        EditBoxOnTextChanged = function(box)
            local data = box:GetParent().data
            if data and box:GetText() ~= data then
                box:SetText(data)
                box:HighlightText()
            end
        end,
        EditBoxOnEnterPressed = function(box)
            box:GetParent():Hide()
        end,
        EditBoxOnEscapePressed = function(box)
            box:GetParent():Hide()
        end,
    }
    -- some game versions hand the data over only after OnShow ran, so the address is filled in here as well
    local dialog = StaticPopup_Show("MONRABAG_LINK", name, nil, url)
    if dialog then
        dialog.data = url
        FillLinkBox(dialog, url)
    end
end

local function MakeRow(page, entry, group, y, stripe)
    local row = CreateFrame("Frame", nil, page)
    row:SetHeight(ROW_H)
    row:SetPoint("TOPLEFT", page, "TOPLEFT", 12, -y)
    row:SetPoint("TOPRIGHT", page, "TOPRIGHT", -12, -y)
    if stripe then
        local bg = row:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(1, 1, 1, 0.04)
    end
    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("LEFT", 4, 0)
    icon:SetTexture(IconOf(entry, group.icon))
    local name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    name:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    name:SetWidth(140)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    name:SetText(entry.name)
    local link = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    link:SetSize(96, 20)
    link:SetPoint("RIGHT", -2, 0)
    link:SetText(entry.url:find("curseforge", 1, true) and "CurseForge" or "tukui.org")
    link:SetScript("OnClick", function()
        ShowLink(entry.name, entry.url)
    end)
    local status = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("RIGHT", link, "LEFT", -10, 0)
    status:SetWidth(120)
    status:SetJustifyH("RIGHT")
    local feature = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    feature:SetPoint("LEFT", name, "RIGHT", 8, 0)
    feature:SetPoint("RIGHT", status, "LEFT", -8, 0)
    feature:SetJustifyH("LEFT")
    feature:SetWordWrap(false)
    feature:SetText(L(entry.feature or group.feature))
    row.Refresh = function()
        status:SetText(StatusText(Status(entry)))
    end
    return row
end

-- "Handled conflicts": a one-line summary of all our addons' conflicts and a button to the shared "Who does what"
-- window, where the player sees the rows and answers. Counted again each time the page opens.
local function AddConflictSection(page, y)
    local header = page:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    header:SetPoint("TOPLEFT", page, "TOPLEFT", 14, -(y + 6))
    header:SetText(L("conf_title"))
    y = y + HEADER_H
    local button = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    button:SetSize(150, 22)
    button:SetPoint("TOPRIGHT", page, "TOPRIGHT", -14, -(y + 2))
    button:SetText(L("conf_btn_open"))
    button:SetScript("OnClick", function() ns.Conflicts.OpenCenter() end)
    local summary = page:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    summary:SetPoint("TOPLEFT", page, "TOPLEFT", 18, -(y + 6))
    summary:SetPoint("RIGHT", button, "LEFT", -10, 0)
    summary:SetJustifyH("LEFT")
    return function()
        summary:SetText(L("conf_summary", ns.Conflicts.Counts()))
    end
end

local function BuildPage()
    local page = CreateFrame("Frame")
    local title = page:CreateFontString(nil, "ARTWORK", "GameFontHighlightHuge")
    title:SetPoint("TOPLEFT", 12, -14)
    title:SetText(L("int_title"))
    local intro = page:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    intro:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    intro:SetPoint("RIGHT", page, "RIGHT", -12, 0)
    intro:SetJustifyH("LEFT")
    intro:SetText(L("int_intro"))
    local rows = {}
    local y = 76
    for _, group in ipairs(GROUPS) do
        local header = page:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        header:SetPoint("TOPLEFT", page, "TOPLEFT", 14, -(y + 6))
        header:SetText(L(group.header))
        y = y + HEADER_H
        for i, entry in ipairs(group.entries) do
            rows[#rows + 1] = MakeRow(page, entry, group, y, i % 2 == 1)
            y = y + ROW_H
        end
        y = y + 6
    end
    local refreshConflicts = AddConflictSection(page, y)
    -- statuses are read each time the page opens: an addon may have been turned on or off since
    page:SetScript("OnShow", function()
        for _, row in ipairs(rows) do
            row.Refresh()
        end
        refreshConflicts()
    end)
    page:Hide()
    return page
end

-- Adds the page under the addon's settings category (Panel.Init calls this while building the panel).
function Integrations.RegisterPage(category)
    if not (category and Settings and Settings.RegisterCanvasLayoutSubcategory) then return end
    Settings.RegisterCanvasLayoutSubcategory(category, BuildPage(), L("int_title"))
end

Integrations.GROUPS = GROUPS
Integrations.Status = Status
Integrations.BuildPage = BuildPage

local function HandleAutoPanelShow(panelKey, settingKey, defaultOn, markItemPanel)
    if markItemPanel then
        Data.SetItemPanelOpen(panelKey, true)
    end
    local enabled = defaultOn and (Data.GetSetting(settingKey) ~= false) or (Data.GetSetting(settingKey) == true)
    if enabled and ns.BagWindow and ns.BagWindow.Show then
        if not (ns.BagWindow.IsShown and ns.BagWindow.IsShown()) then
            Data.MarkAutoOpened(panelKey)
        end
        ns.BagWindow.Show()
    elseif markItemPanel and ns.BagWindow and ns.BagWindow.RefreshIfShown then
        ns.BagWindow.RefreshIfShown()
    end
end

local function HandleAutoPanelClosed(panelKey, settingKey, defaultOn, markItemPanel)
    if markItemPanel then
        Data.SetItemPanelOpen(panelKey, false)
    end
    local enabled = defaultOn and (Data.GetSetting(settingKey) ~= false) or (Data.GetSetting(settingKey) == true)
    local shouldClose = Data.ConsumeAutoOpened(panelKey) and enabled
    if shouldClose and ns.BagWindow and ns.BagWindow.Hide then
        ns.BagWindow.Hide()
    elseif markItemPanel and ns.BagWindow and ns.BagWindow.RefreshIfShown then
        ns.BagWindow.RefreshIfShown()
    end
end

function Integrations.OnMailShow()
    HandleAutoPanelShow("mail", "autoOpenMail", true, true)
end

function Integrations.OnMailClosed()
    HandleAutoPanelClosed("mail", "autoOpenMail", true, true)
end

function Integrations.OnAuctionHouseShow()
    HandleAutoPanelShow("ah", "autoOpenAH", true, true)
end

function Integrations.OnAuctionHouseClosed()
    HandleAutoPanelClosed("ah", "autoOpenAH", true, true)
end

function Integrations.OnGuildBankShow()
    HandleAutoPanelShow("guildbank", "autoOpenGuildBank", true, true)
end

function Integrations.OnGuildBankClosed()
    HandleAutoPanelClosed("guildbank", "autoOpenGuildBank", true, true)
end

function Integrations.OnCraftingShow()
    HandleAutoPanelShow("crafting", "autoOpenCrafting", false, false)
end

function Integrations.OnCraftingClosed()
    HandleAutoPanelClosed("crafting", "autoOpenCrafting", false, false)
end

function Integrations.OnSocketingShow()
    HandleAutoPanelShow("socketing", "autoOpenSocketing", true, true)
end

function Integrations.OnSocketingClosed()
    HandleAutoPanelClosed("socketing", "autoOpenSocketing", true, true)
end

function Integrations.OnCharacterShow()
    HandleAutoPanelShow("character", "autoOpenCharacter", false, false)
end

function Integrations.OnCharacterClosed()
    HandleAutoPanelClosed("character", "autoOpenCharacter", false, false)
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

    local wm = _G.WorldMapFrame
    if wm and wm.HookScript then
        wm:HookScript("OnShow", function()
            if Data.GetSetting("autoCloseMap") == true and ns.BagWindow and ns.BagWindow.Hide
                and not (InCombatLockdown and InCombatLockdown()) then
                ns.BagWindow.Hide()
            end
        end)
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
