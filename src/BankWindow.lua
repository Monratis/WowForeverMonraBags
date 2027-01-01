local _, ns = ...

local L = ns.L
local FormatMoney = ns.FormatMoney
local CreateInsetBorder = ns.CreateInsetBorder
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
local ScrollSnap = ns.ScrollSnap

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
-- Row-snapping scroll area of the grid (see ScrollSnap); _content is its scroll child.
local _snap
local _content
local _tabsBar
local _blizzStash
local _origBankParent
local _origBankPoints
local _pendingBankRestore = false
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

local function ReleaseGridWidgets(stashParent, keepPainted)
    Select.ClearRegisteredSlots("bank")
    Slots.ReleaseItemButtons(_buttons, stashParent, stashParent == nil)
    if not keepPainted and Slots.ForgetPooledDisplayPaint then
        Slots.ForgetPooledDisplayPaint()
    end
    for i = #_previewButtons, 1, -1 do
        Slots.ReleaseDisplayButton(_previewButtons[i], keepPainted)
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
    return Theme.AcquireSectionHeader(_sectionHeaders, _content, idx, Data.SECTION_HDR_H)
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
    -- Sits on the window's top edge like a tab, in the free middle between the two crests.
    bar:SetPoint("BOTTOM", _frame, "TOP", 0, -1)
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
    if InCombatLockdown and InCombatLockdown() then return end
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
            if cost and type(cost.tabCost) == "number" and not ns.IsSecret(cost.tabCost) and cost.tabCost > 0 then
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
    if bar._buyBtn and not (InCombatLockdown and InCombatLockdown()) then bar._buyBtn:Hide() end
    if not BankBagsAvailable() then return 0 end

    local okMax, maxBags = pcall(C_Bank.FetchMaxNumBankTabs, Enum.BankType.Character)
    maxBags = (okMax and type(maxBags) == "number" and not ns.IsSecret(maxBags)) and maxBags or 0
    local okBought, bought = pcall(C_Bank.FetchPurchasedBankTabData, Enum.BankType.Character)
    if not okBought or type(bought) ~= "table" then bought = {} end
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
        -- Used slots out of the bag's size, as on the equipped bags bar.
        local num = b._hasBag and GetSlotsFn and tabBagID and GetSlotsFn(tabBagID) or 0
        local free = num > 0 and GetFreeSlotsFn and GetFreeSlotsFn(tabBagID) or 0
        b._count:SetText(num > 0 and ((num - free) .. "/" .. num) or "")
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
    if InCombatLockdown and InCombatLockdown() then return end
    local free = false
    if scan.totalSlots == 0 and #scan.tabs == 0 and BankBagsAvailable() and C_Bank.CanPurchaseBankTab
        and C_Bank.FetchNextPurchasableBankTabData
        and C_Bank.CanPurchaseBankTab(Enum.BankType.Character) then
        local data = C_Bank.FetchNextPurchasableBankTabData(Enum.BankType.Character)
        free = data ~= nil and not ns.IsSecret(data.tabCost) and data.tabCost == 0
    end
    if not free then
        if _frame._basePrompt then _frame._basePrompt:Hide() end
        return
    end
    if not _frame._basePrompt then
        local buy = CreateSecureBuyButton(_frame)
        if not buy then return end
        buy:SetSize(220, 30)
        -- On the viewport, not the scroll frame: a secure button anchored to the scroll frame
        -- would lock its height in combat.
        buy:SetPoint("CENTER", _snap.viewport, "CENTER", 0, 0)
        buy:SetFrameLevel(_snap.scroll:GetFrameLevel() + 10)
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

-- One options table for every tile: UpdateItemSlot reads it right away and keeps none of it.
local _tileOpts = { isBank = true }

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
    Slots.PlaceButton(btn, _content, x, y)
    _tileOpts.matchesSearch = MatchesSearch(data, _searchQuery, catName)
    Slots.UpdateItemSlot(btn, data, _tileOpts)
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
    Slots.SetEmptySlotTarget(empty, bag, slot)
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
        if Data.IsBagHidden and Data.IsBagHidden(t.bagID) then
            t.freeSlots = 0
        else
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
    end

    Data.PreCacheSortFields(items)
    local counts, totalItems = Categories:ClassifyAll(items, false)
    local byCategory = {}
    local pinnedItems = {}
    for _, d in ipairs(items) do
        if d.pinned then
            pinnedItems[#pinnedItems + 1] = d
        end
        local skipCat = d.pinned
        local ci = d.categoryIndex
        if ci and skipCat and counts[ci] and counts[ci] > 0 then
            counts[ci] = counts[ci] - 1
        elseif ci and not skipCat then
            if not byCategory[ci] then byCategory[ci] = {} end
            byCategory[ci][#byCategory[ci] + 1] = d
        end
    end
    local cats = Categories:GetCategories()
    for ci, cat in ipairs(cats) do
        if cat.isPinned then
            byCategory[ci] = pinnedItems
            counts[ci] = #pinnedItems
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

-- Every free bank slot as one block of empty plates under the categories, so the All Items
-- view shows how much room is left; dropping an item on a plate puts it in that slot.
local function DrawFreeSlots(scan, cols, slotSize, spacing, y, hdrIdx)
    local free = {}
    for _, t in ipairs(scan.tabs) do
        if not (Data.IsBagHidden and Data.IsBagHidden(t.bagID)) then
            for slot = 1, t.numSlots do
                if not scan.slotByKey[t.bagID * 1000 + slot] then free[#free + 1] = { t.bagID, slot } end
            end
        end
    end
    if #free == 0 then return y end

    local hdr = AcquireSectionHeader(hdrIdx)
    local isCol = _collapsedSections.free == true
    hdr._chevron:SetCollapsed(isCol)
    hdr._label:SetText(L("free_slots_title", #free))
    hdr:SetScript("OnClick", function()
        _collapsedSections.free = not isCol
        BankWindow.Refresh()
    end)
    hdr:ClearAllPoints()
    hdr:SetPoint("TOPLEFT", _content, "TOPLEFT", 0, y)
    hdr:SetPoint("TOPRIGHT", _content, "TOPRIGHT", 0, y)
    hdr:Show()
    _snap:Mark(y)
    y = y - Data.SECTION_STEP
    if isCol then return y end

    for i, tile in ipairs(free) do
        local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
        PlaceEmptyTile(tile[1], tile[2], col * (slotSize + spacing), y - row * (slotSize + spacing), slotSize)
    end
    local rows = math.ceil(#free / cols)
    _snap:MarkRows(y, rows, slotSize + spacing)
    return y - rows * (slotSize + spacing) - Data.SECTION_GAP
end

local function RenderAllItemsView(scan, cols, slotSize, spacing)
    local cats = Categories:GetCategories()
    local dc = ns.accountDB and ns.accountDB.disabledCategories
    local selectedCat = _sidebar and _sidebar:GetSelectedCategory()
    -- A category turned off in Settings while selected: show everything instead of nothing.
    if selectedCat and Categories:IsCategoryOff(cats[selectedCat], dc) then selectedCat = nil end
    local y = 0
    local hdrIdx = 0

    for ci, cat in ipairs(cats) do
        local list = scan.byCategory[ci] or {}
        local isOff = Categories:IsCategoryOff(cat, dc)
        local matchSel = (selectedCat == nil) or (selectedCat == ci)
        local skip = not matchSel or cat.isReagentBag or cat.isSpecialBag
        if isOff then skip = true end
        if #list == 0 and selectedCat ~= ci then skip = true end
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
                -- by name: a position would hand the state to another section once they are reordered
                local key = cat._defaultName or cat.name
                local isCol = _collapsedSections[key] == true
                hdr._chevron:SetCollapsed(isCol)
                hdr._label:SetText(cat.name .. " (" .. tostring(#list) .. ")")
                hdr:ClearAllPoints()
                hdr:SetPoint("TOPLEFT", _content, "TOPLEFT", 0, y)
                hdr:SetPoint("TOPRIGHT", _content, "TOPRIGHT", 0, y)
                hdr:SetScript("OnClick", function(_, button)
                    if Header and Header.ClearActiveSearchFocus then
                        Header.ClearActiveSearchFocus(false)
                    end
                    _collapsedSections[key] = not isCol
                    BankWindow.Refresh()
                end)
                hdr:Show()
                _snap:Mark(y)
                y = y - Data.SECTION_STEP

                if not isCol then
                    for idx, data in ipairs(display) do
                        local col = (idx - 1) % cols
                        local row = math.floor((idx - 1) / cols)
                        PlaceItemTile(data, col * (slotSize + spacing), y - row * (slotSize + spacing), slotSize, cat.name)
                    end
                    local rows = math.max(1, math.ceil(#display / cols))
                    _snap:MarkRows(y, rows, slotSize + spacing)
                    y = y - rows * (slotSize + spacing) - Data.SECTION_GAP
                end
            end
        end
    end
    if selectedCat == nil and _searchQuery == "" then
        y = DrawFreeSlots(scan, cols, slotSize, spacing, y, hdrIdx + 1)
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
    _snap:MarkRows(0, rows, slotSize + spacing)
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
            hdr._chevron:SetCollapsed(isCol)
            -- Used / total, the same way round as the count above the grid and the bank snapshot.
            hdr._label:SetText(string.format("%s (%d / %d)", t.name, t.numSlots - (t.freeSlots or 0), t.numSlots))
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
            _snap:Mark(y)
            y = y - Data.SECTION_STEP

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
                _snap:MarkRows(y, rows, slotSize + spacing)
                y = y - rows * (slotSize + spacing) - Data.SECTION_GAP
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

    Data.Metrics(Theme.Canvas())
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
        ns.KeepCompanionsClearOfBag()
    end)
    f:Hide()

    Theme.ApplyWindowBackground(f)
    Theme.CreateWindowSeam(f)

    _header = Header.Create(f, {
        isBank = true,
        title = L("bank"),
        onClose = function()
            f:Hide()
        end,
        onSort = function()
            if not _bankOpen or (InCombatLockdown and InCombatLockdown()) then return end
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
            BankWindow.Refresh(true)
        end,
        onToggleBagsBar = ToggleTabsBar,
        isBagsBarOpen = function() return _tabsBar ~= nil and _tabsBar:IsShown() end,
    })

    _footer = Footer.Create(f, {
        isBank = true,
        onDepositReagents = function()
            if not _bankOpen or (InCombatLockdown and InCombatLockdown()) then return end
            if C_Bank and C_Bank.AutoDepositItemsIntoBank and Enum and Enum.BankType then
                C_Bank.AutoDepositItemsIntoBank(Enum.BankType.Character)
            end
        end,
        hideMoney = true,
        hideCurrencies = true,
        showValue = "bank",
        resize = {
            minCols = MIN_COLS, maxCols = MAX_COLS, minH = 280,
            step = function() return (Data.SLOT_SIZE) + (Data.SLOT_SPACING) end,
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
                ns.KeepCompanionsClearOfBag()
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

    _header:AttachSidebar(_sidebar)
    _footer:AttachSidebar(_sidebar)

    _snap = ScrollSnap.Create(f, 400)
    _snap.viewport:SetPoint("TOPLEFT", _sidebar, "TOPRIGHT", 10, -Data.GridTopInset())
    _snap.viewport:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, Data.FOOTER_H + 8)
    _content = _snap.content

    f:SetScript("OnShow", function(self)
        SettleWindowPos(self, "bankPos")
        BankWindow.Refresh()
    end)

    f:SetScript("OnHide", function()
        -- Every opening starts without a search.
        _header:ClearSearch()
        if BagSorter and BagSorter.Stop then BagSorter.Stop() end
        _footer:StopResize()
        if _tabsBar then _tabsBar:Hide() end
        if not (BagWindow and BagWindow.IsShown and BagWindow.IsShown()) then
            Select.ExitMode()
        end
        if not Slots.HasLockedButtons(_buttons) then
            ReleaseGridWidgets(_frame)
        else
            _dirty = true
        end
        if _bankOpen then
            CloseBankInteraction()
        end
    end)

    ns.RegisterBagCompanion(f, function(self) SaveWindowPos(self, "bankPos") end)

    RegisterEscapeClose(f)
    Theme.OnRestyle(function()
        Theme.ApplyWindowBackground(f)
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
        Slots.UpdateButtonCooldown(btn)
    end
    for _, btn in ipairs(_previewButtons) do
        Slots.UpdateButtonCooldown(btn)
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
    if _pendingBankRestore and not _bankOpen and _origBankParent and CanReparentBankFrame() then
        _pendingBankRestore = false
        BankFrame:SetParent(_origBankParent)
        RestoreBankPoints()
    end
    if not _frame then return end
    if _frame:IsShown() and _bankOpen then
        if _dirty or #_previewButtons > 0 then
            BankWindow.Refresh()
        end
    elseif #_buttons > 0 or #_previewButtons > 0 then
        ReleaseGridWidgets(_frame)
    end
end

-- `keepTiles`: only the search text changed, so the items are the ones already on screen.
function BankWindow.Refresh(keepTiles)
    if not _frame or not _frame:IsShown() or not _bankOpen then return end

    local ownScale = Data.GetSetting("bagScale") or 1.0
    ns.SetWindowScale(_frame, ownScale)

    local cols = math.max(MIN_COLS, math.min(MAX_COLS, Data.GetSetting("bankColumns") or 14))
    local slotSize = Data.SLOT_SIZE
    local spacing = Data.SLOT_SPACING
    local gridW = cols * slotSize + (cols - 1) * spacing

    -- A grip drag or typing in the search box lays out the same items: skip the bank scan and
    -- the repaint so both stay smooth. A dirty window has to start over.
    local relayout = _frame._resizing or (keepTiles == true and not _dirty)
    _tileOpts.relayout = relayout
    local scan = relayout and _lastScan
    if not scan then
        scan = ScanBank()
        _lastScan = scan
        Offline.CaptureBankSnapshot()
    end

    if Slots.HasLockedButtons(_buttons) then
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
    ReleaseGridWidgets(nil, relayout)

    _sidebar:Rebuild(scan.counts, scan.totalItems)
    local sbW = _sidebar:GetWidthPx()
    _content:SetWidth(gridW)

    local view = _sidebar:GetActiveView() or (Data.GetSetting("bankGroupByCategory") ~= false and Data.VIEW_ALL or Data.VIEW_MULTIBAG)
    local contentH
    _snap:Begin()
    if view == Data.VIEW_ONEBAG then
        contentH = RenderOneBankView(scan, cols, slotSize, spacing)
    elseif view == Data.VIEW_MULTIBAG then
        contentH = RenderTabsView(scan, cols, slotSize, spacing)
    else
        contentH = RenderAllItemsView(scan, cols, slotSize, spacing)
    end
    Slots.HideStaleButtons()

    local winW = sbW + gridW + 24
    local winH = math.max(280, math.min(720, Data.GetSetting("bankHeight") or 520))
    _lastGridW = gridW
    _lastWinH = winH
    _frame:SetSize(winW, winH)
    ns.SetWindowScale(_frame, ownScale) -- the new size may no longer fit the screen
    _snap:Finish(contentH, ScrollSnap.GridViewHeight(winH))

    _header:UpdateButtons()
    _footer:UpdateSlotCounts(scan.totalFree, scan.totalSlots)
    _footer:UpdateValue()
    UpdateTabsBar()
    UpdateBaseTabPrompt(scan)
    ns.KeepCompanionsClearOfBag()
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

local _syncQueued = false

local function SyncBank()
    _syncQueued = false
    if not _bankOpen then return end
    if _frame and _frame:IsShown() then
        -- Refreshing the window also saves the snapshot.
        BankWindow.Refresh()
    else
        Offline.CaptureBankSnapshot()
    end
end

-- The game sends one bank event per changed slot (a bank sort or a stack split sends dozens in one
-- frame) and BAG_UPDATE_DELAYED on top: one refresh and one snapshot per frame is enough.
function BankWindow.QueueSync()
    if not _bankOpen or _syncQueued then return end
    if not (C_Timer and C_Timer.After) then
        SyncBank()
        return
    end
    _syncQueued = true
    C_Timer.After(0, SyncBank)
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

local function SaveBankPoints()
    if not (BankFrame and BankFrame.GetNumPoints and BankFrame.GetPoint) then return end
    local pts = {}
    for i = 1, BankFrame:GetNumPoints() do
        local pt, rel, relPt, x, y = BankFrame:GetPoint(i)
        if pt then
            pts[#pts + 1] = { pt, rel, relPt, x, y }
        end
    end
    _origBankPoints = pts
end

local function RestoreBankPoints()
    if not (BankFrame and _origBankPoints and #_origBankPoints > 0) then return end
    BankFrame:ClearAllPoints()
    for _, p in ipairs(_origBankPoints) do
        BankFrame:SetPoint(p[1], p[2], p[3], p[4], p[5])
    end
end

local function CanReparentBankFrame()
    if not BankFrame then return false end
    return not (InCombatLockdown and InCombatLockdown() and BankFrame.IsProtected and BankFrame:IsProtected())
end

function BankWindow.OnBankOpened()
    _bankOpen = true
    _pendingBankRestore = false
    Data.SetItemPanelOpen("bank", true)
    -- the bank snapshot is still taken on every visit; only the window is left to the chosen bag addon
    -- with a controller the bag key stays the game's, but the bank is ours when the player uses our pad window
    local pad = ns.IsPadStyle() and ns.PadWindowOn()
        and not (ns.Conflicts and ns.Conflicts.Yields("bags.window"))
    if not pad and BagWindow and BagWindow.YieldsWindow and BagWindow.YieldsWindow() then
        Offline.CaptureBankSnapshot()
        return
    end
    OfflineView.Hide()

    local f = EnsureFrame()
    if CanReparentBankFrame() then
        if not _origBankParent then
            _origBankParent = BankFrame:GetParent() or UIParent
            SaveBankPoints()
        end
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

    if BagWindow and BagWindow.Show then
        if not (BagWindow.IsShown and BagWindow.IsShown()) then
            Data.MarkAutoOpened("bank")
        end
        BagWindow.Show()
    end
    if pad and ns.Pad then
        ns.Pad.Open()
    end
end

function BankWindow.OnBankClosed()
    if _bankOpen then
        Offline.CaptureBankSnapshot()
    end
    _bankOpen = false
    _lastScan = nil
    Data.SetItemPanelOpen("bank", false)
    local shouldCloseBags = Data.ConsumeAutoOpened("bank")

    if _origBankParent then
        if CanReparentBankFrame() then
            BankFrame:SetParent(_origBankParent)
            RestoreBankPoints()
        else
            _pendingBankRestore = true
        end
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

if MonraScale then
    MonraScale.OnChanged(function() BankWindow.Refresh() end)
end
