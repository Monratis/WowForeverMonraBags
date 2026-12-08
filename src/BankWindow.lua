local _, ns = ...

local L = ns.L
local FormatMoney = ns.FormatMoney
local CreateInsetBorder = ns.CreateInsetBorder
local SetInsetBorderColor = ns.SetInsetBorderColor
local SaveWindowPos = ns.SaveWindowPos
local RestoreWindowPos = ns.RestoreWindowPos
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
local Search = ns.Search
local BagSorter = ns.BagSorter

local BankWindow = {}
ns.BankWindow = BankWindow

local GetSlotsFn = C_Container.GetContainerNumSlots
local GetFreeSlotsFn = C_Container.GetContainerNumFreeSlots
local GetContainerItemInfoFn = C_Container and C_Container.GetContainerItemInfo
local GetLinkFn = C_Container.GetContainerItemLink
local PickupItemFn = C_Container.PickupContainerItem
local SortBankFn = C_Container.SortBank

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
local _previewButtons = {}
local _emptySlots = {}
local _sectionHeaders = {}
local _collapsedSections = {}
local _searchQuery = ""
local _bankOpen = false
local _dirty = false
local _lastGridW = nil
local _lastWinH = nil
local _lastScan = nil

-- The resize grip and the settings slider share these column limits.
local MIN_COLS, MAX_COLS = 6, 20

-- Ends the banker interaction on the server. Forever has no global CloseBankFrame,
-- so hiding our window alone left the NPC "busy" until the player walked out of range.
local function CloseBankInteraction()
    if C_Bank and C_Bank.CloseBankFrame then
        C_Bank.CloseBankFrame()
    elseif _G.CloseBankFrame then
        _G.CloseBankFrame()
    end
end

local function HasLockedButtons()
    return InCombatLockdown and InCombatLockdown() and #_buttons > 0
        and _buttons[1].IsProtected and _buttons[1]:IsProtected()
end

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

local function ReleaseGridWidgets(stashParent)
    Select.ClearRegisteredSlots("bank")
    Slots.ReleaseItemButtons(_buttons, stashParent)
    for i = #_previewButtons, 1, -1 do
        Slots.ReleaseDisplayButton(_previewButtons[i])
        _previewButtons[i] = nil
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
    local chevron = h:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(chevron, 10, "")
    chevron:SetPoint("LEFT", 2, 0)
    Theme.PaintText(chevron, "muted", 1)
    h._chevron = chevron

    local lbl = h:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(lbl, 11, "")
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
--  Bank bags popup (Forever: bank tabs are bag slots)
--  A bought tab holds nothing until a bag is placed in its slot. Buying the
--  next slot buys the next character tab; PurchaseBankTab is protected, so the
--  click goes to Blizzard's own purchase button laid over the slot.
-------------------------------------------------------------------------------

local BAG_ROW_Y = -10

local function BankBagsAvailable()
    return Enum and Enum.BagIndex and Enum.BagIndex.Characterbanktab ~= nil
        and Enum.BankType ~= nil and C_Bank ~= nil and C_Bank.FetchMaxNumBankTabs ~= nil
end

local function CreateSecureBuyButton(parent)
    local ok, btn = pcall(CreateFrame, "Button", nil, parent, "BankPanelPurchaseButtonScriptTemplate")
    if not ok or not btn then return nil end
    btn:SetAttribute("overrideBankType", Enum.BankType.Character)
    return btn
end

local function EnsureTabsBar()
    if _tabsBar then return _tabsBar end

    local bar = CreateFrame("Frame", "MonraBankTabsBar", _frame)
    bar:SetHeight(56)
    bar:SetPoint("BOTTOMRIGHT", _header, "TOPRIGHT", 0, 6)
    bar:SetFrameStrata("DIALOG")
    bar:Hide()
    -- Keeps the header button lit while the bar is open.
    bar:SetScript("OnShow", function() if _header then _header:UpdateButtons() end end)
    bar:SetScript("OnHide", function() if _header then _header:UpdateButtons() end end)
    Theme.ApplyWindowBackground(bar, 0.96)
    CreateInsetBorder(bar, 1, Theme.Accent())

    bar._bagBtns = {}
    _tabsBar = bar
    return bar
end

local function PickupBankBag(self)
    if self._bought and PickupItemFn then
        PickupItemFn(Enum.BagIndex.Characterbanktab, self._bagSlot)
    end
end

local function TabBagIDForSlot(bagSlot)
    if not (Enum and Enum.BagIndex and bagSlot) then return nil end
    return Enum.BagIndex["CharacterBankTab_" .. bagSlot]
        or (Enum.BagIndex.CharacterBankTab_1 and (Enum.BagIndex.CharacterBankTab_1 + bagSlot - 1))
end

-- Declared ahead: the bar's right-click handler refreshes the bar defined further down.
local UpdateTabsBar

local function CreateBagButton(bar)
    local b = CreateFrame("Button", nil, bar)
    b:SetSize(36, 36)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    local tex = b:CreateTexture(nil, "ARTWORK")
    tex:SetAllPoints(b)
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b._icon = tex
    b._border = Theme.PaintBorder(CreateInsetBorder(b, 1), "edge", 0.85)
    local lbl = b:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(lbl, 10, "OUTLINE")
    lbl:SetPoint("BOTTOMRIGHT", -2, 2)
    b._count = lbl
    b:SetScript("OnClick", function(self, btn)
        if Header and Header.ClearActiveSearchFocus then
            Header.ClearActiveSearchFocus(false)
        end
        if btn == "RightButton" and self._bought then
            local tabBagID = TabBagIDForSlot(self._bagSlot)
            if tabBagID and Data.ToggleBagHidden then
                Data.ToggleBagHidden(tabBagID)
                UpdateTabsBar()
                BankWindow.Refresh()
            end
            return
        end
        PickupBankBag(self)
    end)
    b:SetScript("OnDragStart", PickupBankBag)
    b:SetScript("OnReceiveDrag", PickupBankBag)
    b:SetScript("OnEnter", function(self)
        local tabBagID = self._bought and TabBagIDForSlot(self._bagSlot)
        if tabBagID and Slots.HighlightBag then
            Slots.HighlightBag(_buttons, tabBagID)
        end
        if self._hasBag and GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetBagItem(Enum.BagIndex.Characterbanktab, self._bagSlot)
            if GameTooltip.AddLine then
                GameTooltip:AddLine(L("bag_hide_tip"), 0.7, 0.7, 0.7)
            end
            GameTooltip:Show()
        else
            ShowWidgetTooltip(self, self._bought and L("bank_tab_bags") or L("bank_buy_tab"))
        end
    end)
    b:SetScript("OnLeave", function()
        if Slots.HighlightBag then Slots.HighlightBag(_buttons, nil) end
        if GameTooltip then GameTooltip:Hide() end
        HideWidgetTooltip()
    end)
    return b
end

-- Places Blizzard's purchase button over the slot that the next purchase fills.
local function PlaceBuyButton(bar, slotBtn)
    local canBuy = slotBtn and C_Bank.CanPurchaseBankTab and C_Bank.CanPurchaseBankTab(Enum.BankType.Character)
    if not canBuy then
        if bar._buyBtn then bar._buyBtn:Hide() end
        return
    end
    if not bar._buyBtn then
        bar._buyBtn = CreateSecureBuyButton(bar)
        if not bar._buyBtn then return end
        bar._buyBtn:HookScript("OnEnter", function(self)
            local cost = C_Bank.FetchNextPurchasableBankTabData
                and C_Bank.FetchNextPurchasableBankTabData(Enum.BankType.Character)
            local text = L("bank_buy_tab")
            if cost and cost.tabCost and cost.tabCost > 0 then
                text = text .. "\n" .. FormatMoney(cost.tabCost)
            end
            ShowWidgetTooltip(self, text)
        end)
        bar._buyBtn:HookScript("OnLeave", HideWidgetTooltip)
    end
    bar._buyBtn:ClearAllPoints()
    bar._buyBtn:SetAllPoints(slotBtn)
    bar._buyBtn:SetFrameLevel(slotBtn:GetFrameLevel() + 5)
    bar._buyBtn:Show()
end

local function UpdateBagRow(bar)
    for _, b in ipairs(bar._bagBtns) do b:Hide() end
    if bar._buyBtn then bar._buyBtn:Hide() end
    if not BankBagsAvailable() then return 0 end

    local maxBags = C_Bank.FetchMaxNumBankTabs(Enum.BankType.Character) or 0
    local bought = C_Bank.FetchPurchasedBankTabData(Enum.BankType.Character) or {}
    local nextBtn
    local n = 0
    -- Slot 1 is the base bank tab; bag slots start at 2.
    for bagSlot = 2, maxBags do
        n = n + 1
        local b = bar._bagBtns[n]
        if not b then
            b = CreateBagButton(bar)
            bar._bagBtns[n] = b
        end
        b._bagSlot = bagSlot
        b._bought = bought[bagSlot] ~= nil
        -- Tabs are bought in order, so the first slot not bought is the next one.
        if not b._bought and not nextBtn then nextBtn = b end
        local info = b._bought and GetContainerItemInfoFn
            and GetContainerItemInfoFn(Enum.BagIndex.Characterbanktab, bagSlot)
        b._hasBag = info ~= nil and info ~= false
        local tabBagID = TabBagIDForSlot(bagSlot)
        local isHidden = b._bought and tabBagID and Data.IsBagHidden and Data.IsBagHidden(tabBagID)
        b._icon:SetTexture((info and info.iconFileID) or "Interface\\PaperDoll\\UI-PaperDoll-Slot-Bag")
        b._icon:SetDesaturated((not b._bought) or isHidden == true)
        b._icon:SetAlpha((not b._bought) and 0.35 or (isHidden and 0.42 or 1))
        if b._hasBag and GetFreeSlotsFn and tabBagID then
            b._count:SetText(tostring(GetFreeSlotsFn(tabBagID) or 0))
        else
            b._count:SetText("")
        end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", bar, "TOPLEFT", 10 + (n - 1) * 42, BAG_ROW_Y)
        b:Show()
    end
    if nextBtn and nextBtn._bagSlot == #bought + 1 then
        PlaceBuyButton(bar, nextBtn)
    end
    return n
end

function UpdateTabsBar()
    if not _tabsBar or not _tabsBar:IsShown() then return end
    local bagCount = UpdateBagRow(_tabsBar)
    _tabsBar:SetWidth(math.max(80, bagCount * 42 + 18))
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

-- A fresh bank has no tab to show; its first tab is free but still has to be
-- "bought" once, through Blizzard's purchase button.
local function UpdateBaseTabPrompt(scan)
    local free = false
    if scan.totalSlots == 0 and #scan.tabs == 0 and BankBagsAvailable() and C_Bank.CanPurchaseBankTab
        and C_Bank.FetchNextPurchasableBankTabData
        and C_Bank.CanPurchaseBankTab(Enum.BankType.Character) then
        local data = C_Bank.FetchNextPurchasableBankTabData(Enum.BankType.Character)
        free = data ~= nil and data.tabCost == 0
    end
    if not free then
        if _frame._basePrompt then _frame._basePrompt:Hide() end
        return
    end
    if not _frame._basePrompt then
        local buy = CreateSecureBuyButton(_frame)
        if not buy then return end
        buy:SetSize(220, 30)
        buy:SetPoint("CENTER", _scroll, "CENTER", 0, 0)
        buy:SetFrameLevel(_scroll:GetFrameLevel() + 10)
        local bg = buy:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(buy)
        bg:SetColorTexture(0.10, 0.30, 0.24, 0.90)
        CreateInsetBorder(buy, 1, Theme.Accent())
        local lbl = buy:CreateFontString(nil, "OVERLAY")
        Theme.SetFont(lbl, 12, "")
        lbl:SetPoint("CENTER")
        lbl:SetText(L("bank_open_base_tab"))
        _frame._basePrompt = buy
    end
    _frame._basePrompt:Show()
end

-------------------------------------------------------------------------------
--  Matches & Slot placement
-------------------------------------------------------------------------------

local function MatchesSearch(data, q, catName)
    return Search and Search.Matches(data, q, catName) or false
end

local function PlaceItemTile(data, x, y, slotSize, catName)
    local parent = GetOrCreateCarrierParent(data.bag)
    local isPreview = (InCombatLockdown and InCombatLockdown()) == true
    local btn
    if not isPreview then
        btn = Slots.AcquireItemButton(parent, data.bag, data.slot, slotSize)
    end
    if not btn then
        btn = Slots.AcquireDisplayButton(_content, slotSize)
        isPreview = true
    end
    if not btn then return end
    btn:ClearAllPoints()
    btn:SetPoint("TOPLEFT", _content, "TOPLEFT", x, y)
    Slots.UpdateItemSlot(btn, data, {
        isBank = true,
        matchesSearch = MatchesSearch(data, _searchQuery, catName),
    })
    Select.RegisterSlot(btn, data, true)
    if isPreview then
        _previewButtons[#_previewButtons + 1] = btn
    else
        _buttons[#_buttons + 1] = btn
    end
end

local function BankBagFamily(bag)
    return GetFreeSlotsFn and select(2, GetFreeSlotsFn(bag)) or 0
end

local function PlaceEmptyTile(bag, slot, x, y, slotSize)
    local empty = Slots.AcquireEmptySlot(_content, slotSize)
    empty:ClearAllPoints()
    empty:SetPoint("TOPLEFT", _content, "TOPLEFT", x, y)
    if Slots.StyleEmptySlot then
        Slots.StyleEmptySlot(empty, BankBagFamily(bag))
    end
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
    Data.ReleaseAllSlotTables("bank")
    local tabs = Offline.GetActiveBankTabs()
    local items = {}
    local slotByKey = {}
    local totalSlots = 0
    local totalFree = 0

    for _, t in ipairs(tabs) do
        local free = 0
        for slot = 1, t.numSlots do
            local info = GetContainerItemInfoFn and GetContainerItemInfoFn(t.bagID, slot)
            if info and info.itemID then
                local link = info.hyperlink or (GetLinkFn and GetLinkFn(t.bagID, slot))
                local entry = Data.AcquireSlotTable("bank")
                entry.bag = t.bagID
                entry.slot = slot
                entry.info = info
                entry.itemLink = link
                entry.pinned = Data.IsItemPinned(link, info.itemID)
                items[#items + 1] = entry
                slotByKey[t.bagID * 1000 + slot] = entry
            else
                free = free + 1
            end
        end
        t.freeSlots = free
        totalSlots = totalSlots + t.numSlots
        totalFree = totalFree + free
    end

    Data.PreCacheSortFields(items)
    local counts, totalItems = Categories:ClassifyAll(items, false)
    local byCategory = {}
    local pinnedItems = {}
    local showPinned = Data.GetSetting("showPinnedItems") ~= false
    local hidePinnedInCats = Data.GetSetting("hidePinnedInCategories") == true
    for _, d in ipairs(items) do
        if showPinned and d.pinned then
            pinnedItems[#pinnedItems + 1] = d
        end
        local skipCat = showPinned and d.pinned and hidePinnedInCats
        local ci = d.categoryIndex
        if ci and not skipCat then
            if not byCategory[ci] then byCategory[ci] = {} end
            byCategory[ci][#byCategory[ci] + 1] = d
        end
    end
    local cats = Categories:GetCategories()
    for ci, cat in ipairs(cats) do
        if cat.isPinned then
            byCategory[ci] = showPinned and pinnedItems or {}
            counts[ci] = showPinned and #pinnedItems or 0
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
    local dc = ns.accountDB and ns.accountDB.disabledCategories
    local selectedCat = _sidebar and _sidebar:GetSelectedCategory()
    local hideEmpty = Data.GetSetting("hideEmptyCategories") ~= false
    local y = 0
    local hdrIdx = 0

    for ci, cat in ipairs(cats) do
        local list = scan.byCategory[ci] or {}
        local isOff = Categories:IsCategoryOff(cat, dc)
        local matchSel = (selectedCat == nil) or (selectedCat == ci)
        local skip = not matchSel or cat.isReagentBag or cat.isSpecialBag
        if cat.isPinned and Data.GetSetting("showPinnedItems") == false then skip = true end
        if cat.isRecent and Data.GetSetting("showRecentItems") == false then skip = true end
        if isOff and selectedCat ~= ci then skip = true end
        if #list == 0 and hideEmpty and selectedCat ~= ci then skip = true end
        if not skip then
            local work = {}
            for i, d in ipairs(list) do work[i] = d end
            table.sort(work, Data.VisualSortCompare)
            local display = Data.MergeDuplicates(work, "bank")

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
                hdr:SetScript("OnClick", function(_, button)
                    if Header and Header.ClearActiveSearchFocus then
                        Header.ClearActiveSearchFocus(false)
                    end
                    if button == "LeftButton" and cat.isEquipSet and cat.equipSetID
                        and IsShiftKeyDown and IsShiftKeyDown()
                        and C_EquipmentSet and C_EquipmentSet.UseEquipmentSet
                        and not (InCombatLockdown and InCombatLockdown()) then
                        C_EquipmentSet.UseEquipmentSet(cat.equipSetID)
                        return
                    end
                    _collapsedSections[ci] = not isCol
                    BankWindow.Refresh()
                end)
                if cat.isEquipSet and cat.equipSetID then
                    hdr:SetScript("OnEnter", function(self)
                        ShowWidgetTooltip(self, cat.name, L("equip_set_shift_tip"))
                    end)
                    hdr:SetScript("OnLeave", HideWidgetTooltip)
                else
                    hdr:SetScript("OnEnter", nil)
                    hdr:SetScript("OnLeave", nil)
                end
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
        if not (Data.IsBagHidden and Data.IsBagHidden(t.bagID)) then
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
        if not (Data.IsBagHidden and Data.IsBagHidden(t.bagID)) then
            hdrIdx = hdrIdx + 1
            local hdr = AcquireSectionHeader(hdrIdx)
            local isCol = _collapsedSections["tab_" .. t.bagID] == true
            hdr._chevron:SetText(isCol and "+" or "-")
            hdr._label:SetText(string.format("%s (%d / %d)", t.name, t.freeSlots or 0, t.numSlots))
            hdr:SetScript("OnEnter", nil)
            hdr:SetScript("OnLeave", nil)
            hdr:ClearAllPoints()
            hdr:SetPoint("TOPLEFT", _content, "TOPLEFT", 0, y)
            hdr:SetPoint("TOPRIGHT", _content, "TOPRIGHT", 0, y)
            hdr:SetScript("OnClick", function()
                if Header and Header.ClearActiveSearchFocus then
                    Header.ClearActiveSearchFocus(false)
                end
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

local function ShowBankSortMenu(anchor)
    if BagSorter and BagSorter.ShowSortMenu then
        BagSorter.ShowSortMenu(anchor, BankWindow.Refresh)
    end
end

local function EnsureFrame()
    if _frame then return _frame end

    _blizzStash = CreateFrame("Frame", nil, UIParent)
    _blizzStash:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", -6000, -6000)
    _blizzStash:SetSize(1, 1)
    _blizzStash:SetAlpha(0)
    _blizzStash:EnableMouse(false)

    local f = CreateFrame("Frame", "MonraBankFrame", UIParent)
    f:SetSize(640, 520)
    if not RestoreWindowPos(f, "bankPos") then
        f:SetPoint("CENTER", UIParent, "CENTER", -160, 0)
    end
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:SetResizable(true)
    f:SetResizeBounds(260, 260)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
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
            f:Hide()
        end,
        onSort = function()
            if not _bankOpen then return end
            if (Data.GetSetting("useClientSorter") == true)
                or (Data.HasLockedSlots and Data.HasLockedSlots()) then
                if BagSorter and BagSorter.SortBank then
                    BagSorter.SortBank(function() BankWindow.Refresh() end)
                end
            elseif SortBankFn then
                SortBankFn(Enum and Enum.BankType and Enum.BankType.Character)
            end
        end,
        onSortRightClick = ShowBankSortMenu,
        onRefresh = function() BankWindow.Refresh() end,
        onSearchChanged = function(txt)
            _searchQuery = txt or ""
            BankWindow.Refresh()
        end,
        onToggleBagsBar = ToggleTabsBar,
        isBagsBarOpen = function() return _tabsBar ~= nil and _tabsBar:IsShown() end,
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
        showValue = "bank",
        resize = {
            minCols = MIN_COLS, maxCols = MAX_COLS, minH = 280,
            step = function() return (Data.GetSetting("slotSize") or 36) + (Data.GetSetting("slotSpacing") or 4) end,
            getCols = function() return Data.GetSetting("bankColumns") or 14 end,
            getHeight = function() return math.floor(f:GetHeight() + 0.5) end,
            maxHeight = function() return 720 end,
            apply = function(cols, h)
                if not ns.db then return end
                ns.db.bankColumns, ns.db.bankHeight = cols, h
                BankWindow.Refresh()
            end,
            finish = function()
                if ns.db then ns.db.bankHeight = math.floor(f:GetHeight() + 0.5) end
                BankWindow.Refresh()
                SaveWindowPos(f, "bankPos")
            end,
        },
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
        if BagSorter and BagSorter.Stop then BagSorter.Stop() end
        _footer:StopResize()
        if _tabsBar then _tabsBar:Hide() end
        if not (BagWindow and BagWindow.IsShown and BagWindow.IsShown()) then
            Select.ExitMode()
        end
        if not HasLockedButtons() then
            ReleaseGridWidgets(_frame)
        else
            _dirty = true
        end
        if _bankOpen then
            CloseBankInteraction()
        end
    end)

    RegisterEscapeClose(f)
    Theme.OnRestyle(function()
        Theme.ApplyWindowBackground(f, Data.GetSetting("bgOpacity"))
    end)

    _frame = f
    return f
end

-------------------------------------------------------------------------------
--  Public Refresh & Events
-------------------------------------------------------------------------------

function BankWindow.UpdateButtonStates()
    if not (_frame and _frame:IsShown() and _bankOpen) then return end
    for _, btn in ipairs(_buttons) do
        Slots.UpdateButtonCooldownAndLock(btn)
    end
    for _, btn in ipairs(_previewButtons) do
        Slots.UpdateButtonCooldownAndLock(btn)
    end
end

function BankWindow.FlashItemID(itemID)
    if not (_frame and _frame:IsShown() and itemID) then return end
    for _, btn in ipairs(_buttons) do
        Slots.TriggerFlashIfMatch(btn, itemID)
    end
    for _, btn in ipairs(_previewButtons) do
        Slots.TriggerFlashIfMatch(btn, itemID)
    end
end

function BankWindow.UpdateButtonLock(bag, slot)
    if _frame and _frame:IsShown() and _bankOpen then
        Slots.UpdateButtonLocks(_buttons, bag, slot)
        Slots.UpdateButtonLocks(_previewButtons, bag, slot)
    end
end

function BankWindow.OnCombatEnded()
    if not _frame then return end
    if _frame:IsShown() and _bankOpen then
        if _dirty or #_previewButtons > 0 then
            BankWindow.Refresh()
        end
    elseif #_buttons > 0 or #_previewButtons > 0 then
        ReleaseGridWidgets(_frame)
    end
end

function BankWindow.Refresh()
    if not _frame or not _frame:IsShown() or not _bankOpen then return end

    local scale = Data.GetSetting("bagScale") or 1.0
    _frame:SetScale(scale)

    local cols = math.max(MIN_COLS, math.min(MAX_COLS, Data.GetSetting("bankColumns") or 14))
    local slotSize = Data.GetSetting("slotSize") or 36
    local spacing = Data.GetSetting("slotSpacing") or 4
    local gridW = cols * slotSize + (cols - 1) * spacing

    -- A grip drag only re-lays out the same items: skip the bank scan so it stays smooth.
    local scan = _frame._resizing and _lastScan
    if not scan then
        scan = ScanBank()
        _lastScan = scan
        Offline.CaptureBankSnapshot()
    end

    if HasLockedButtons() then
        _dirty = true
        _sidebar:Rebuild(scan.counts, scan.totalItems)
        local sbW = _sidebar:GetWidthPx()
        _frame:SetSize(sbW + (_lastGridW or gridW) + 24, _lastWinH or _frame:GetHeight())
        _header:UpdateButtons()
        _footer:UpdateSlotCounts(scan.totalFree, scan.totalSlots)
        _footer:UpdateValue()
        UpdateTabsBar()
        UpdateBaseTabPrompt(scan)
        for _, btn in ipairs(_buttons) do
            Slots.UpdateButtonCombatState(btn)
        end
        return
    end

    _dirty = (InCombatLockdown and InCombatLockdown()) == true
    ReleaseGridWidgets(nil)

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
    local winW = sbW + gridW + 24
    local winH = math.max(280, math.min(720, Data.GetSetting("bankHeight") or 520))
    _lastGridW = gridW
    _lastWinH = winH
    _frame:SetSize(winW, winH)

    local scrollH = math.max(1, winH - Data.HEADER_H - Data.FOOTER_H - 17)
    local maxScroll = math.max(0, _content:GetHeight() - scrollH)
    if _scroll:GetVerticalScroll() > maxScroll then
        _scroll:SetVerticalScroll(maxScroll)
    end

    _header:UpdateButtons()
    _footer:UpdateSlotCounts(scan.totalFree, scan.totalSlots)
    _footer:UpdateValue()
    UpdateTabsBar()
    UpdateBaseTabPrompt(scan)
end

-- Called when a throttled bank value sum catches up.
function BankWindow.UpdateValue()
    if _footer and _frame and _frame:IsShown() then
        _footer:UpdateValue()
    end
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
    -- the bank snapshot is still taken on every visit; only the window is left to the chosen bag addon
    if BagWindow and BagWindow.YieldsWindow and BagWindow.YieldsWindow() then return end
    OfflineView.Hide()

    local f = EnsureFrame()
    if BankFrame then
        _origBankParent = _origBankParent or BankFrame:GetParent() or UIParent
        BankFrame:SetParent(_blizzStash)
        BankFrame:ClearAllPoints()
        BankFrame:SetPoint("TOPLEFT", _blizzStash, "TOPLEFT", 0, 0)
    end

    if _sidebar then
        _sidebar:SetActiveView((Data.GetSetting("bankGroupByCategory") ~= false) and Data.VIEW_ALL or Data.VIEW_MULTIBAG)
    end
    if f:IsShown() then
        BankWindow.Refresh()
    else
        f:Show()
    end

    if Data.GetSetting("bankAutoBags") ~= false and BagWindow and BagWindow.Show then
        if not (BagWindow.IsShown and BagWindow.IsShown()) then
            Data.MarkAutoOpened("bank")
        end
        BagWindow.Show()
    end
end

function BankWindow.OnBankClosed()
    if _bankOpen then
        Offline.CaptureBankSnapshot()
    end
    _bankOpen = false
    Data.SetItemPanelOpen("bank", false)
    local shouldCloseBags = Data.ConsumeAutoOpened("bank") and Data.GetSetting("bankAutoBags") ~= false

    if BankFrame and _origBankParent then
        BankFrame:SetParent(_origBankParent)
    end
    if _frame and _frame:IsShown() then
        _frame:Hide()
    end
    if shouldCloseBags and BagWindow and BagWindow.Hide then
        BagWindow.Hide()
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
