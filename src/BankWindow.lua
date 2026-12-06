local _, ns = ...

local L = ns.L
local Print = ns.Print
local FormatMoney = ns.FormatMoney
local ShowConfirmPopup = ns.ShowConfirmPopup
local CreateInsetBorder = ns.CreateInsetBorder
local SetInsetBorderColor = ns.SetInsetBorderColor
local SaveWindowPos = ns.SaveWindowPos
local SettleWindowPos = ns.SettleWindowPos
local RegisterEscapeClose = ns.RegisterEscapeClose
local ShowWidgetTooltip = ns.ShowWidgetTooltip
local HideWidgetTooltip = ns.HideWidgetTooltip
local Theme = ns.Theme
local Categories = ns.CategoryManager
local Data = ns.Data
local Slots = ns.Slots
local Select = ns.Select
local Sidebar = ns.Sidebar
local Header = ns.Header
local Footer = ns.Footer
local Offline = ns.Offline
local OfflineView = ns.OfflineView
local BagWindow = ns.BagWindow

local BankWindow = {}
ns.BankWindow = BankWindow

local GetSlotsFn = C_Container and C_Container.GetContainerNumSlots or _G.GetContainerNumSlots
local GetFreeSlotsFn = C_Container and C_Container.GetContainerNumFreeSlots or _G.GetContainerNumFreeSlots
local GetContainerItemInfoFn = C_Container and C_Container.GetContainerItemInfo
local GetLinkFn = C_Container and C_Container.GetContainerItemLink or _G.GetContainerItemLink
local PickupItemFn = C_Container and C_Container.PickupContainerItem or _G.PickupContainerItem
local SortBankFn = C_Container and (C_Container.SortBank or C_Container.SortBankBags) or _G.SortBankBags

local _frame
local _header
local _sidebar
local _footer
local _scroll
local _content
local _tabsBar
local _blizzStash
local _origBankParent
local _bankParents = {}
local _buttons = {}
local _emptySlots = {}
local _sectionHeaders = {}
local _collapsedSections = {}
local _searchQuery = ""
local _bankOpen = false
local _selectedTabBagID = nil

local function GetOrCreateCarrierParent(bagID)
    local p = _bankParents[bagID]
    if p then return p end
    -- Parented to the scroll child so slots are clipped and receive mouse-wheel scrolling.
    p = CreateFrame("Frame", nil, _content)
    p:SetID(bagID)
    p:SetAllPoints(_content)
    _bankParents[bagID] = p
    return p
end

local function ReleaseGridWidgets()
    for i = #_buttons, 1, -1 do
        Slots.ReleaseItemButton(_buttons[i], _frame)
        _buttons[i] = nil
    end
    for i = #_emptySlots, 1, -1 do
        Slots.ReleaseEmptySlot(_emptySlots[i])
        _emptySlots[i] = nil
    end
    for _, hdr in ipairs(_sectionHeaders) do
        hdr:Hide()
    end
end

local function AcquireSectionHeader(idx)
    local h = _sectionHeaders[idx]
    if h then return h end

    h = CreateFrame("Button", nil, _content)
    h:SetHeight(22)
    local face = Theme.FontInfo().path
    local chevron = h:CreateFontString(nil, "OVERLAY")
    chevron:SetFont(face, 10, "")
    chevron:SetPoint("LEFT", 2, 0)
    Theme.PaintText(chevron, "muted", 1)
    h._chevron = chevron

    local lbl = h:CreateFontString(nil, "OVERLAY")
    lbl:SetFont(face, 11, "")
    lbl:SetPoint("LEFT", chevron, "RIGHT", 6, 0)
    Theme.PaintText(lbl, "text", 1)
    h._label = lbl

    local line = h:CreateTexture(nil, "BORDER")
    line:SetHeight(1)
    line:SetPoint("LEFT", lbl, "RIGHT", 8, 0)
    line:SetPoint("RIGHT", h, "RIGHT", -2, 0)
    Theme.Paint(line, "edge", 0.75)
    h._line = line

    _sectionHeaders[idx] = h
    return h
end

-------------------------------------------------------------------------------
--  Bank Tabs Bar popup (Forever CharacterBankTab_1..9 + Purchase tab)
-------------------------------------------------------------------------------

local function EnsureTabsBar()
    if _tabsBar then return _tabsBar end

    local bar = CreateFrame("Frame", "MonraBankTabsBar", _frame)
    bar:SetHeight(54)
    bar:SetPoint("BOTTOMRIGHT", _header, "TOPRIGHT", 0, 6)
    bar:SetFrameStrata("DIALOG")
    bar:Hide()
    Theme.ApplyWindowBackground(bar, 0.96)
    CreateInsetBorder(bar, 1, Theme.Accent())

    bar._tabBtns = {}
    _tabsBar = bar
    return bar
end

-- Asks for confirmation first (like Blizzard's bank), then buys the next character bank tab.
local function PurchaseBankTab()
    if not (C_Bank and C_Bank.PurchaseBankTab and Enum and Enum.BankType) then return end
    local bankType = Enum.BankType.Character
    local nextTab = C_Bank.FetchNextPurchasableBankTabData and C_Bank.FetchNextPurchasableBankTabData(bankType)
    if nextTab and nextTab.canAfford == false then
        Print(L("bank_tab_cant_afford"))
        return
    end
    local message = (nextTab and nextTab.purchasePromptBody) or L("bank_buy_tab")
    if nextTab and nextTab.tabCost then
        message = message .. "\n" .. FormatMoney(nextTab.tabCost)
    end
    ShowConfirmPopup({
        message = message,
        confirmText = nextTab and nextTab.purchasePromptConfirmation or nil,
        onConfirm = function()
            local ok, err = pcall(C_Bank.PurchaseBankTab, bankType)
            if not ok then Print(L("bank_tab_buy_failed", tostring(err))) end
        end,
    })
end

local function UpdateTabsBar()
    if not _tabsBar or not _tabsBar:IsShown() then return end
    for _, b in ipairs(_tabsBar._tabBtns) do b:Hide() end

    local tabs = Offline.GetActiveBankTabs()
    local face = Theme.FontInfo().path
    local x = 10
    for i, t in ipairs(tabs) do
        local b = _tabsBar._tabBtns[i]
        if not b then
            b = CreateFrame("Button", nil, _tabsBar)
            b:SetSize(36, 36)
            local tex = b:CreateTexture(nil, "ARTWORK")
            tex:SetAllPoints(b)
            tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            b._icon = tex
            b._border = Theme.PaintBorder(CreateInsetBorder(b, 1), "edge", 0.85)
            local lbl = b:CreateFontString(nil, "OVERLAY")
            lbl:SetFont(face, 10, "OUTLINE")
            lbl:SetPoint("BOTTOMRIGHT", -2, 2)
            b._lbl = lbl
            _tabsBar._tabBtns[i] = b
        end
        b._icon:SetTexture(t.icon or 133633)
        b._lbl:SetText(tostring(t.tabIndex))
        if _selectedTabBagID == t.bagID then
            SetInsetBorderColor(b._border, Theme.Accent())
        else
            Theme.PaintBorder(b._border, "edge", 0.85)
        end
        b:ClearAllPoints()
        b:SetPoint("LEFT", _tabsBar, "LEFT", x, 0)
        b:SetScript("OnClick", function()
            if _selectedTabBagID == t.bagID then
                _selectedTabBagID = nil
            else
                _selectedTabBagID = t.bagID
            end
            UpdateTabsBar()
            BankWindow.Refresh()
        end)
        b:SetScript("OnEnter", function(self)
            local free = GetFreeSlotsFn and GetFreeSlotsFn(t.bagID) or 0
            ShowWidgetTooltip(self, string.format("%s (%d / %d)", t.name, t.numSlots - free, t.numSlots))
        end)
        b:SetScript("OnLeave", HideWidgetTooltip)
        b:Show()
        x = x + 42
    end

    -- Buy Bank Tab button when available
    if C_Bank and C_Bank.CanPurchaseBankTab and Enum and Enum.BankType
        and C_Bank.CanPurchaseBankTab(Enum.BankType.Character) then
        local buyIdx = #tabs + 1
        local b = _tabsBar._tabBtns[buyIdx]
        if not b then
            b = CreateFrame("Button", nil, _tabsBar)
            b:SetSize(36, 36)
            b._border = CreateInsetBorder(b, 1, 0.95, 0.78, 0.22, 0.90)
            local lbl = b:CreateFontString(nil, "OVERLAY")
            lbl:SetFont(face, 16, "OUTLINE")
            lbl:SetPoint("CENTER")
            lbl:SetText("+")
            lbl:SetTextColor(0.95, 0.78, 0.22, 1)
            _tabsBar._tabBtns[buyIdx] = b
        end
        b:ClearAllPoints()
        b:SetPoint("LEFT", _tabsBar, "LEFT", x, 0)
        b:SetScript("OnClick", PurchaseBankTab)
        b:SetScript("OnEnter", function(self)
            ShowWidgetTooltip(self, L("bank_buy_tab"))
        end)
        b:SetScript("OnLeave", HideWidgetTooltip)
        b:Show()
        x = x + 42
    end

    _tabsBar:SetWidth(math.max(80, x + 4))
end

local function ToggleTabsBar()
    local bar = EnsureTabsBar()
    if bar:IsShown() then
        bar:Hide()
    else
        bar:Show()
        UpdateTabsBar()
    end
end

-------------------------------------------------------------------------------
--  Matches & Slot placement
-------------------------------------------------------------------------------

local function MatchesSearch(data, q, catName)
    if not q or q == "" then return true end
    local name = (data._sortName or ""):lower()
    if name == "" and data.itemLink then
        name = (data.itemLink:match("%[(.-)%]") or ""):lower()
    end
    if name:find(q, 1, true) then return true end
    if catName and catName:lower():find(q, 1, true) then return true end
    return false
end

local function PlaceItemTile(data, x, y, slotSize, catName)
    local parent = GetOrCreateCarrierParent(data.bag)
    local btn = Slots.AcquireItemButton(parent, data.bag, data.slot, slotSize)
    if not btn then return end
    btn:ClearAllPoints()
    btn:SetPoint("TOPLEFT", _content, "TOPLEFT", x, y)
    Slots.UpdateItemSlot(btn, data, {
        isBank = true,
        matchesSearch = MatchesSearch(data, _searchQuery, catName),
    })
    Select.RegisterSlot(btn, data, true)
    _buttons[#_buttons + 1] = btn
end

local function PlaceEmptyTile(bag, slot, x, y, slotSize)
    local empty = Slots.AcquireEmptySlot(_content, slotSize)
    empty:ClearAllPoints()
    empty:SetPoint("TOPLEFT", _content, "TOPLEFT", x, y)
    Slots.Meta(empty).onDrop = function()
        if CursorHasItem and CursorHasItem() and PickupItemFn then
            PickupItemFn(bag, slot)
        end
    end
    _emptySlots[#_emptySlots + 1] = empty
end

-------------------------------------------------------------------------------
--  Scan active Bank tabs & Render views
-------------------------------------------------------------------------------

local function ScanBank()
    local tabs = Offline.GetActiveBankTabs()
    local items = {}
    local slotByKey = {}
    local totalSlots = 0
    local totalFree = 0

    for _, t in ipairs(tabs) do
        local include = (_selectedTabBagID == nil) or (_selectedTabBagID == t.bagID)
        local free = 0
        for slot = 1, t.numSlots do
            local info = GetContainerItemInfoFn and GetContainerItemInfoFn(t.bagID, slot)
            if info and info.itemID then
                if include then
                    local link = info.hyperlink or (GetLinkFn and GetLinkFn(t.bagID, slot))
                    local entry = Data.AcquireSlotTable()
                    entry.bag = t.bagID
                    entry.slot = slot
                    entry.info = info
                    entry.itemLink = link
                    entry.pinned = Data.IsItemPinned(link, info.itemID)
                    items[#items + 1] = entry
                    slotByKey[t.bagID * 1000 + slot] = entry
                end
            else
                free = free + 1
            end
        end
        t.freeSlots = free
        if include then
            totalSlots = totalSlots + t.numSlots
            totalFree = totalFree + free
        end
    end

    Data.PreCacheSortFields(items)
    local counts, totalItems = Categories:ClassifyAll(items, false)
    local byCategory = {}
    for _, d in ipairs(items) do
        local ci = d.categoryIndex
        if ci then
            if not byCategory[ci] then byCategory[ci] = {} end
            byCategory[ci][#byCategory[ci] + 1] = d
        end
    end

    return {
        tabs       = tabs,
        items      = items,
        slotByKey  = slotByKey,
        byCategory = byCategory,
        counts     = counts,
        totalItems = totalItems,
        totalFree  = totalFree,
        totalSlots = totalSlots,
    }
end

local function RenderAllItemsView(scan, cols, slotSize, spacing)
    local cats = Categories:GetCategories()
    local selectedCat = _sidebar and _sidebar:GetSelectedCategory()
    local hideEmpty = Data.GetSetting("hideEmptyCategories") ~= false
    local y = 0
    local hdrIdx = 0

    for ci, cat in ipairs(cats) do
        local list = scan.byCategory[ci] or {}
        local matchSel = (selectedCat == nil) or (selectedCat == ci)
        if matchSel and (#list > 0 or not hideEmpty or selectedCat == ci) and not cat.isReagentBag and not cat.isSpecialBag then
            local work = {}
            for i, d in ipairs(list) do work[i] = d end
            table.sort(work, Data.VisualSortCompare)
            local display = Data.MergeDuplicates(work)

            local anyMatch = (_searchQuery == "")
            if not anyMatch then
                for _, d in ipairs(display) do
                    if MatchesSearch(d, _searchQuery, cat.name) then
                        anyMatch = true
                        break
                    end
                end
            end

            if anyMatch or selectedCat == ci then
                hdrIdx = hdrIdx + 1
                local hdr = AcquireSectionHeader(hdrIdx)
                local isCol = _collapsedSections[ci] == true
                hdr._chevron:SetText(isCol and "+" or "-")
                hdr._label:SetText(cat.name .. " (" .. tostring(#list) .. ")")
                hdr:ClearAllPoints()
                hdr:SetPoint("TOPLEFT", _content, "TOPLEFT", 0, y)
                hdr:SetPoint("TOPRIGHT", _content, "TOPRIGHT", 0, y)
                hdr:SetScript("OnClick", function()
                    _collapsedSections[ci] = not isCol
                    BankWindow.Refresh()
                end)
                hdr:Show()
                y = y - 24

                if not isCol then
                    for idx, data in ipairs(display) do
                        local col = (idx - 1) % cols
                        local row = math.floor((idx - 1) / cols)
                        PlaceItemTile(data, col * (slotSize + spacing), y - row * (slotSize + spacing), slotSize, cat.name)
                    end
                    local rows = math.max(1, math.ceil(#display / cols))
                    y = y - rows * (slotSize + spacing) - 8
                end
            end
        end
    end
    return math.abs(y)
end

local function RenderOneBankView(scan, cols, slotSize, spacing)
    local cursor = 0
    for _, t in ipairs(scan.tabs) do
        if _selectedTabBagID == nil or _selectedTabBagID == t.bagID then
            for slot = 1, t.numSlots do
                cursor = cursor + 1
                local col = (cursor - 1) % cols
                local row = math.floor((cursor - 1) / cols)
                local x = col * (slotSize + spacing)
                local yy = -(row * (slotSize + spacing))
                local data = scan.slotByKey[t.bagID * 1000 + slot]
                if data then
                    PlaceItemTile(data, x, yy, slotSize, nil)
                else
                    PlaceEmptyTile(t.bagID, slot, x, yy, slotSize)
                end
            end
        end
    end
    local rows = math.max(1, math.ceil(cursor / cols))
    return rows * (slotSize + spacing) + 8
end

local function RenderTabsView(scan, cols, slotSize, spacing)
    local y = 0
    local hdrIdx = 0
    for _, t in ipairs(scan.tabs) do
        if _selectedTabBagID == nil or _selectedTabBagID == t.bagID then
            hdrIdx = hdrIdx + 1
            local hdr = AcquireSectionHeader(hdrIdx)
            local isCol = _collapsedSections["tab_" .. t.bagID] == true
            hdr._chevron:SetText(isCol and "+" or "-")
            hdr._label:SetText(string.format("%s (%d / %d)", t.name, t.freeSlots or 0, t.numSlots))
            hdr:ClearAllPoints()
            hdr:SetPoint("TOPLEFT", _content, "TOPLEFT", 0, y)
            hdr:SetPoint("TOPRIGHT", _content, "TOPRIGHT", 0, y)
            hdr:SetScript("OnClick", function()
                _collapsedSections["tab_" .. t.bagID] = not isCol
                BankWindow.Refresh()
            end)
            hdr:Show()
            y = y - 24

            if not isCol then
                for slot = 1, t.numSlots do
                    local col = (slot - 1) % cols
                    local row = math.floor((slot - 1) / cols)
                    local x = col * (slotSize + spacing)
                    local yy = y - row * (slotSize + spacing)
                    local data = scan.slotByKey[t.bagID * 1000 + slot]
                    if data then
                        PlaceItemTile(data, x, yy, slotSize, nil)
                    else
                        PlaceEmptyTile(t.bagID, slot, x, yy, slotSize)
                    end
                end
                local rows = math.ceil(t.numSlots / cols)
                y = y - rows * (slotSize + spacing) - 8
            end
        end
    end
    return math.abs(y)
end

-------------------------------------------------------------------------------
--  Ensure Bank Window Frame
-------------------------------------------------------------------------------

local function EnsureFrame()
    if _frame then return _frame end

    _blizzStash = CreateFrame("Frame", nil, UIParent)
    _blizzStash:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", -6000, -6000)
    _blizzStash:SetSize(1, 1)
    _blizzStash:SetAlpha(0)
    _blizzStash:EnableMouse(false)

    local f = CreateFrame("Frame", "MonraBankFrame", UIParent)
    f:SetSize(640, 520)
    f:SetPoint("CENTER", UIParent, "CENTER", -160, 0)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:SetResizable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        if Data.GetSetting("bankWindowLocked") == true then return end
        self:StartMoving()
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SaveWindowPos(self, "bankPos")
    end)
    f:Hide()

    Theme.ApplyWindowBackground(f, Data.GetSetting("bgOpacity"))

    _header = Header.Create(f, {
        isBank = true,
        title = L("bank"),
        onClose = function()
            if CloseBankFrame then CloseBankFrame() end
            f:Hide()
        end,
        onSort = function()
            if SortBankFn then
                SortBankFn(Enum and Enum.BankType and Enum.BankType.Character)
            end
        end,
        onRefresh = function() BankWindow.Refresh() end,
        onSearchChanged = function(txt)
            _searchQuery = (txt or ""):lower()
            BankWindow.Refresh()
        end,
        onLockToggled = function()
            if _footer then _footer:UpdateLockVisual() end
        end,
        onToggleBagsBar = ToggleTabsBar,
    })

    _footer = Footer.Create(f, {
        isBank = true,
        onDepositReagents = function()
            if C_Bank and C_Bank.AutoDepositItemsIntoBank and Enum and Enum.BankType then
                C_Bank.AutoDepositItemsIntoBank(Enum.BankType.Character)
            end
        end,
        hideMoney = true,
        hideCurrencies = true,
        onResizeStart = function()
            f._resizing = true
            f:StartSizing("BOTTOMRIGHT")
        end,
        onResizeStop = function()
            f._resizing = nil
            f:StopMovingOrSizing()
            local sbW = _sidebar and _sidebar:GetWidthPx() or Data.SIDEBAR_W_EXPANDED
            local slotSize = Data.GetSetting("slotSize") or 36
            local spacing = Data.GetSetting("slotSpacing") or 4
            local availW = f:GetWidth() - sbW - 24
            local newCols = math.max(6, math.min(20, math.floor((availW + spacing) / (slotSize + spacing) + 0.5)))
            if ns.db then
                ns.db.bankColumns = newCols
                ns.db.bankHeight = math.max(260, math.min(720, math.floor(f:GetHeight() + 0.5)))
            end
            BankWindow.Refresh()
        end,
    })

    _sidebar = Sidebar.Create(f, {
        collapsedKey = "bankSidebarCollapsed",
        isBank = true,
        onViewChanged = function() BankWindow.Refresh() end,
        onSelectCategory = function() BankWindow.Refresh() end,
        onRefresh = function() BankWindow.Refresh() end,
    })

    _scroll = CreateFrame("ScrollFrame", nil, f)
    _scroll:SetPoint("TOPLEFT", _sidebar, "TOPRIGHT", 10, -8)
    _scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, Data.FOOTER_H + 8)
    _scroll:EnableMouseWheel(true)

    _content = CreateFrame("Frame", nil, _scroll)
    _content:SetSize(400, 1)
    _scroll:SetScrollChild(_content)
    _scroll:SetScript("OnMouseWheel", function(self, delta)
        local maxScroll = math.max(0, _content:GetHeight() - self:GetHeight())
        local nextVal = math.max(0, math.min(maxScroll, self:GetVerticalScroll() - delta * 30))
        self:SetVerticalScroll(nextVal)
    end)

    f:SetScript("OnShow", function(self)
        SettleWindowPos(self, "bankPos")
        BankWindow.Refresh()
    end)

    f:SetScript("OnHide", function()
        if _tabsBar then _tabsBar:Hide() end
        ReleaseGridWidgets()
        if _bankOpen and CloseBankFrame then
            CloseBankFrame()
        end
    end)

    RegisterEscapeClose("MonraBankFrame")
    Theme.OnRestyle(function()
        Theme.ApplyWindowBackground(f, Data.GetSetting("bgOpacity"))
    end)

    _frame = f
    return f
end

-------------------------------------------------------------------------------
--  Public Refresh & Events
-------------------------------------------------------------------------------

function BankWindow.Refresh()
    if not _frame or not _frame:IsShown() or not _bankOpen then return end
    ReleaseGridWidgets()

    local scale = Data.GetSetting("bagScale") or 1.0
    _frame:SetScale(scale)

    local cols = math.max(6, Data.GetSetting("bankColumns") or 12)
    local slotSize = Data.GetSetting("slotSize") or 36
    local spacing = Data.GetSetting("slotSpacing") or 4
    local gridW = cols * slotSize + (cols - 1) * spacing

    local scan = ScanBank()
    Offline.CaptureBankSnapshot()

    _sidebar:Rebuild(scan.counts, scan.totalItems)
    local sbW = _sidebar:GetWidthPx()
    _content:SetWidth(gridW)

    local view = _sidebar:GetActiveView() or (Data.GetSetting("bankGroupByCategory") ~= false and Data.VIEW_ALL or Data.VIEW_MULTIBAG)
    local contentH
    if view == Data.VIEW_ONEBAG then
        contentH = RenderOneBankView(scan, cols, slotSize, spacing)
    elseif view == Data.VIEW_MULTIBAG then
        contentH = RenderTabsView(scan, cols, slotSize, spacing)
    else
        contentH = RenderAllItemsView(scan, cols, slotSize, spacing)
    end

    _content:SetHeight(math.max(40, contentH))
    -- Keep the view inside the new content after sections collapse or items leave.
    local maxScroll = math.max(0, _content:GetHeight() - _scroll:GetHeight())
    if _scroll:GetVerticalScroll() > maxScroll then
        _scroll:SetVerticalScroll(maxScroll)
    end
    local winW = sbW + gridW + 24
    local winH = math.max(280, math.min(720, Data.GetSetting("bankHeight") or 520))
    if not _frame._resizing then
        _frame:SetSize(winW, winH)
    end

    _header:UpdateButtons()
    _footer:UpdateLockVisual()
    _footer:UpdateSlotCounts(scan.totalFree, scan.totalSlots)
    UpdateTabsBar()
end

function BankWindow.RefreshIfShown()
    if _frame and _frame:IsShown() and _bankOpen then
        BankWindow.Refresh()
    end
end

function BankWindow.IsOpen()
    return _bankOpen
end

function BankWindow.IsAtBank()
    return _bankOpen
end

function BankWindow.GetFrame()
    return _frame
end

function BankWindow.OnBankOpened()
    _bankOpen = true
    Data.SetItemPanelOpen("bank", true)
    OfflineView.Hide()

    local f = EnsureFrame()
    if BankFrame then
        _origBankParent = _origBankParent or BankFrame:GetParent() or UIParent
        BankFrame:SetParent(_blizzStash)
        BankFrame:ClearAllPoints()
        BankFrame:SetPoint("TOPLEFT", _blizzStash, "TOPLEFT", 0, 0)
    end

    f:Show()
    BankWindow.Refresh()

    if Data.GetSetting("bankAutoBags") ~= false and BagWindow and BagWindow.Show then
        BagWindow.Show()
    end
end

function BankWindow.OnBankClosed()
    if _bankOpen then
        Offline.CaptureBankSnapshot()
    end
    _bankOpen = false
    Data.SetItemPanelOpen("bank", false)

    if BankFrame and _origBankParent then
        BankFrame:SetParent(_origBankParent)
    end
    if _frame and _frame:IsShown() then
        _frame:Hide()
    end
end

function BankWindow.Toggle()
    if _bankOpen then
        local f = EnsureFrame()
        if f:IsShown() then
            f:Hide()
        else
            f:Show()
        end
    else
        OfflineView.Toggle()
    end
end

function BankWindow.HandleBagRightClick(bag, slot)
    if not _bankOpen then return false end
    -- Keep bag items unmerged cleanly while bank is open; Blizzard OnClick natively deposits
    -- because BankFrame stays shown inside _blizzStash. Refresh updates live snapshot.
    if C_Timer and C_Timer.After then
        C_Timer.After(0.05, function()
            BankWindow.RefreshIfShown()
            if BagWindow and BagWindow.RefreshIfShown then BagWindow.RefreshIfShown() end
        end)
    end
    return true
end
