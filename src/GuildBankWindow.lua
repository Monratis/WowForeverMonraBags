-- MonraUIBags: Guild Bank window supporting live vault access,
-- single-character Guild Bank snapshots, item/money logs, tab editing,
-- and Grid or Category view switching.
local _, ns = ...

local L = ns.L
local FormatMoney = ns.FormatMoney
local ShowWidgetTooltip = ns.ShowWidgetTooltip
local HideWidgetTooltip = ns.HideWidgetTooltip
local CreateInsetBorder = ns.CreateInsetBorder
local SetInsetBorderColor = ns.SetInsetBorderColor
local SaveWindowPos = ns.SaveWindowPos
local RestoreWindowPos = ns.RestoreWindowPos
local SettleWindowPos = ns.SettleWindowPos
local RegisterEscapeClose = ns.RegisterEscapeClose
local ShowConfirmPopup = ns.ShowConfirmPopup
local ShowInputPopup = ns.ShowInputPopup
local FormatAge = ns.FormatAge

local Theme = ns.Theme
local Data = ns.Data
local Categories = ns.CategoryManager
local Slots = ns.Slots
local Header = ns.Header
local Footer = ns.Footer
local Offline = ns.Offline
local Search = ns.Search
local ScrollSnap = ns.ScrollSnap
local BagWindow = ns.BagWindow

local GuildBankWindow = {}
ns.GuildBankWindow = GuildBankWindow

local MIN_COLS = 8
local MAX_COLS = 18
local TAB_RAIL_W = 148
local SLOTS_PER_TAB = _G.MAX_GUILDBANK_SLOTS_PER_TAB or 98
local READ_ONLY = { isReadOnly = true }

local PRESET_ICONS = {
    133633, 132762, 134400, 133784, 134941, 134830,
    135349, 134208, 134137, 134071, 133942, 135232,
    135129, 132836, 133471, 134712, 134331, 136052,
}

local _frame
local _blizzStash
local _header
local _footer
local _tabRail
-- Row-snapping scroll area of the grid (see ScrollSnap); _content is its scroll child.
local _snap
local _content
local _logFrame
local _emptyMsg
local _depBtn
local _wdrBtn
local _statusLbl
local _editPopup

local _liveOpen = false
local _currentTab = 1
local _searchQuery = ""
local _lastScan = nil
local _logMode = nil -- nil | "items" | "money"
local _buttons = {}
local _emptySlots = {}
local _headers = {}
local _tabRows = {}
local _buyTabBtn = nil
local _collapsedSections = {}

local function YieldsWindow()
    if BagWindow and BagWindow.YieldsWindow then
        return BagWindow.YieldsWindow()
    end
    local conflicts = ns.Conflicts
    return conflicts ~= nil and conflicts.Yields("bags.window")
end

local function IsCategoryMode()
    return Data.GetSetting("guildGroupByCategory") == true
end

local function ClearGridWidgets(keepPainted)
    Slots.ForgetPooledDisplayPaint()
    for _, btn in ipairs(_buttons) do
        Slots.ReleaseDisplayButton(btn, keepPainted)
    end
    for k in pairs(_buttons) do _buttons[k] = nil end
    for _, empty in ipairs(_emptySlots) do
        Slots.ReleaseEmptySlot(empty)
    end
    for k in pairs(_emptySlots) do _emptySlots[k] = nil end
    for _, hdr in ipairs(_headers) do
        hdr:Hide()
    end
end

local function StashBlizzardGuildBank()
    if not GuildBankFrame or not _blizzStash then return end
    if InCombatLockdown and InCombatLockdown() then return end
    if GuildBankFrame:GetParent() ~= _blizzStash then
        GuildBankFrame:SetParent(_blizzStash)
        GuildBankFrame:SetAlpha(0)
        GuildBankFrame:EnableMouse(false)
    end
end

-------------------------------------------------------------------------------
--  Section Header Pool (for Categories view)
-------------------------------------------------------------------------------

local function AcquireSectionHeader(idx)
    return Theme.AcquireSectionHeader(_headers, _content, idx, Data.SECTION_HDR_H)
end

-------------------------------------------------------------------------------
--  Tab Edit Popup (Name, Icon, Description Text)
-------------------------------------------------------------------------------

local function EnsureEditPopup()
    if _editPopup then return _editPopup end

    local p = CreateFrame("Frame", "MonraGuildTabEditPopup", _frame)
    p:SetSize(270, 292)
    p:SetPoint("CENTER", _frame, "CENTER", 0, 0)
    p:SetFrameStrata("DIALOG")
    p:SetFrameLevel((_frame:GetFrameLevel() or 20) + 30)
    p:EnableMouse(true)
    -- Solid, so the tiles behind never ghost through the form.
    Theme.ApplyWindowBackground(p, 1)
    CreateInsetBorder(p, 1, Theme.Accent())

    local title = p:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(title, 12, "")
    title:SetPoint("TOPLEFT", 12, -10)
    title:SetText(L("guild_edit_tab"))
    Theme.PaintText(title, "text", 1)

    local closeBtn = ns.Header.MakeIconButton(p, "Interface\\AddOns\\MonraUIBags\\media\\close", 20,
        function() p:Hide() end, _G.CLOSE)
    closeBtn:SetPoint("TOPRIGHT", -6, -6)
    closeBtn.padSkip = true -- B closes; the pad must not start on the cross

    local nameLbl = p:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(nameLbl, 10, "")
    nameLbl:SetPoint("TOPLEFT", 12, -32)
    nameLbl:SetText(NAME or "Name")
    Theme.PaintText(nameLbl, "muted", 1)

    local nameWrap = CreateFrame("Frame", nil, p)
    nameWrap:SetSize(246, 24)
    nameWrap:SetPoint("TOPLEFT", 12, -46)
    local nameBg = nameWrap:CreateTexture(nil, "BACKGROUND")
    nameBg:SetAllPoints(nameWrap)
    Theme.Paint(nameBg, "field", 0.9)
    Theme.PaintBorder(CreateInsetBorder(nameWrap, 1), "edge", 0.85)

    local nameBox = CreateFrame("EditBox", nil, nameWrap)
    nameBox.monraField = true -- the pad keyboard may fill it
    nameBox:SetPoint("TOPLEFT", 6, -2)
    nameBox:SetPoint("BOTTOMRIGHT", -6, 2)
    nameBox:SetAutoFocus(false)
    nameBox:SetJustifyH("LEFT")
    Theme.SetFont(nameBox, 11, "")
    Theme.PaintText(nameBox, "text", 1)
    if nameBox.SetMaxLetters then nameBox:SetMaxLetters(24) end
    nameBox:SetScript("OnEscapePressed", function() p:Hide() end)
    p._nameBox = nameBox

    local iconGrid = CreateFrame("Frame", nil, p)
    iconGrid:SetSize(246, 84)
    iconGrid:SetPoint("TOPLEFT", 12, -76)
    p._iconBtns = {}
    for i, texID in ipairs(PRESET_ICONS) do
        local col = (i - 1) % 6
        local row = math.floor((i - 1) / 6)
        local ib = CreateFrame("Button", nil, iconGrid)
        ib:SetSize(34, 24)
        ib:SetPoint("TOPLEFT", col * 41, -row * 28)
        local tex = ib:CreateTexture(nil, "ARTWORK")
        tex:SetSize(22, 22)
        tex:SetPoint("CENTER")
        tex:SetTexture(texID)
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local brd = Theme.PaintBorder(CreateInsetBorder(ib, 1), "edge", 0.7)
        ib._texID = texID
        ib._brd = brd
        ib:SetScript("OnClick", function()
            p._selectedIcon = texID
            for _, other in ipairs(p._iconBtns) do
                if other._texID == texID then
                    SetInsetBorderColor(other._brd, Theme.Accent())
                else
                    Theme.PaintBorder(other._brd, "edge", 0.7)
                end
            end
        end)
        p._iconBtns[i] = ib
    end

    local descLbl = p:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(descLbl, 10, "")
    descLbl:SetPoint("TOPLEFT", 12, -166)
    descLbl:SetText(L("guild_tab_desc"))
    Theme.PaintText(descLbl, "muted", 1)

    local descWrap = CreateFrame("Frame", nil, p)
    descWrap:SetSize(246, 70)
    descWrap:SetPoint("TOPLEFT", 12, -182)
    local descBg = descWrap:CreateTexture(nil, "BACKGROUND")
    descBg:SetAllPoints(descWrap)
    Theme.Paint(descBg, "field", 0.9)
    Theme.PaintBorder(CreateInsetBorder(descWrap, 1), "edge", 0.85)

    local descBox = CreateFrame("EditBox", nil, descWrap)
    descBox.monraField = true -- the pad keyboard may fill it
    descBox:SetPoint("TOPLEFT", 6, -6)
    descBox:SetPoint("BOTTOMRIGHT", -6, 6)
    if descBox.SetMultiLine then descBox:SetMultiLine(true) end
    descBox:SetAutoFocus(false)
    descBox:SetJustifyH("LEFT")
    descBox:SetJustifyV("TOP")
    if descBox.SetMaxLetters then descBox:SetMaxLetters(500) end
    Theme.SetFont(descBox, 11, "")
    Theme.PaintText(descBox, "text", 1)
    descBox:SetScript("OnEscapePressed", function() p:Hide() end)
    p._descBox = descBox

    local saveBtn = CreateFrame("Button", nil, p)
    saveBtn:SetSize(90, 22)
    saveBtn:SetPoint("BOTTOMRIGHT", -12, 10)
    local sBg = saveBtn:CreateTexture(nil, "BACKGROUND")
    sBg:SetAllPoints(saveBtn)
    Theme.Paint(sBg, "btn", 0.9)
    Theme.PaintBorder(CreateInsetBorder(saveBtn, 1), "edge", 0.9)
    local sLbl = saveBtn:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(sLbl, 11, "")
    sLbl:SetPoint("CENTER")
    sLbl:SetText(SAVE or "Save")
    Theme.PaintText(sLbl, "text", 1)
    saveBtn:SetScript("OnClick", function()
        local tab = p._tabIndex
        if _liveOpen and tab then
            local name = p._nameBox:GetText() or ""
            local icon = p._selectedIcon
            if SetGuildBankTabInfo and name ~= "" and icon then
                pcall(SetGuildBankTabInfo, tab, name, icon)
            end
            -- only an edited text: saving an untouched box before the text arrived would erase it
            local desc = p._descBox:GetText() or ""
            if SetGuildBankText and desc ~= p._loadedDesc then
                pcall(SetGuildBankText, tab, desc)
            end
        end
        p:Hide()
        GuildBankWindow.Refresh()
    end)

    local cancelBtn = CreateFrame("Button", nil, p)
    cancelBtn:SetSize(80, 22)
    cancelBtn:SetPoint("RIGHT", saveBtn, "LEFT", -8, 0)
    local cBg = cancelBtn:CreateTexture(nil, "BACKGROUND")
    cBg:SetAllPoints(cancelBtn)
    Theme.Paint(cBg, "btn", 0.8)
    Theme.PaintBorder(CreateInsetBorder(cancelBtn, 1), "edge", 0.75)
    local cLbl = cancelBtn:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(cLbl, 11, "")
    cLbl:SetPoint("CENTER")
    cLbl:SetText(CANCEL or "Cancel")
    Theme.PaintText(cLbl, "muted", 1)
    cancelBtn:SetScript("OnClick", function() p:Hide() end)

    p:Hide()
    _editPopup = p
    return p
end

local function LoadTabDescription(p)
    p._descBox:SetText(GetGuildBankText and GetGuildBankText(p._tabIndex) or "")
    p._loadedDesc = p._descBox:GetText()
end

local function ShowEditTabPopup(tabIndex)
    if not _liveOpen then return end
    local p = EnsureEditPopup()
    p._tabIndex = tabIndex
    local name, icon
    if GetGuildBankTabInfo then name, icon = GetGuildBankTabInfo(tabIndex) end
    p._nameBox:SetText(name or "")
    p._selectedIcon = icon or PRESET_ICONS[1]
    for _, ib in ipairs(p._iconBtns) do
        if ib._texID == p._selectedIcon then
            SetInsetBorderColor(ib._brd, Theme.Accent())
        else
            Theme.PaintBorder(ib._brd, "edge", 0.7)
        end
    end
    if QueryGuildBankText then pcall(QueryGuildBankText, tabIndex) end
    LoadTabDescription(p)
    p:Show()
end

-------------------------------------------------------------------------------
--  Tab Metadata & Left Rail
-------------------------------------------------------------------------------

local function GetTabsMetadata()
    local tabs = {}
    if _liveOpen and GetNumGuildBankTabs and GetGuildBankTabInfo then
        local count = GetNumGuildBankTabs() or 0
        for tab = 1, count do
            local name, icon, isViewable, canDeposit, numWithdrawals, remaining = GetGuildBankTabInfo(tab)
            tabs[#tabs + 1] = {
                tabIndex = tab,
                name = (name and name ~= "") and name or L("guild_tab_n", tab),
                icon = icon or 133633,
                isViewable = isViewable == true,
                canDeposit = canDeposit == true,
                numWithdrawals = numWithdrawals or 0,
                remaining = remaining,
            }
        end
        return tabs
    end

    local snap = Offline.GetGuildSnapshot and Offline.GetGuildSnapshot()
    if snap and snap.tabs then
        for i, t in ipairs(snap.tabs) do
            tabs[#tabs + 1] = {
                tabIndex = t.tabIndex or i,
                name = t.name or L("guild_tab_n", i),
                icon = t.icon or 133633,
                isViewable = t.isViewable ~= false,
            }
        end
    end
    return tabs
end

local function CanEditTab(tabIndex)
    if not _liveOpen then return false end
    if IsGuildLeader and IsGuildLeader() then return true end
    return CanEditGuildBankTabInfo and CanEditGuildBankTabInfo(tabIndex) == true
end

local function AcquireTabRow(idx)
    local r = _tabRows[idx]
    if r then return r end

    r = CreateFrame("Button", nil, _tabRail)
    r:SetHeight(30)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(r)
    hl:SetColorTexture(1, 1, 1, 0.06)

    local activeBg = r:CreateTexture(nil, "BACKGROUND")
    activeBg:SetAllPoints(r)
    Theme.Paint(activeBg, "accent", 0.14)
    r._activeBg = activeBg

    local bar = r:CreateTexture(nil, "ARTWORK")
    bar:SetWidth(2)
    bar:SetPoint("TOPLEFT", 0, -2)
    bar:SetPoint("BOTTOMLEFT", 0, 2)
    Theme.Paint(bar, "accent", 1)
    r._bar = bar

    local icon = r:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("LEFT", 8, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r._icon = icon

    local lbl = r:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(lbl, 11, "")
    lbl:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    lbl:SetPoint("RIGHT", -6, 0)
    lbl:SetJustifyH("LEFT")
    lbl:SetWordWrap(false)
    r._lbl = lbl

    _tabRows[idx] = r
    return r
end

local function RenderTabRail(tabs)
    for _, row in ipairs(_tabRows) do row:Hide() end
    if _buyTabBtn then _buyTabBtn:Hide() end

    if #tabs > 0 and (_currentTab < 1 or _currentTab > #tabs) then
        _currentTab = tabs[1].tabIndex or 1
    end

    local y = -8
    for i, t in ipairs(tabs) do
        local row = AcquireTabRow(i)
        local isAct = (t.tabIndex == _currentTab) and (_logMode == nil)
        row:SetPoint("TOPLEFT", _tabRail, "TOPLEFT", 6, y)
        row:SetPoint("TOPRIGHT", _tabRail, "TOPRIGHT", -6, y)
        row._activeBg:SetShown(isAct)
        row._bar:SetShown(isAct)
        row._icon:SetTexture(t.icon or 133633)
        row._icon:SetDesaturated(not t.isViewable)
        row._icon:SetAlpha(t.isViewable and 1 or 0.4)
        row._lbl:SetText(t.name)
        if not t.isViewable then
            Theme.PaintText(row._lbl, "muted", 0.65)
        elseif isAct then
            Theme.PaintText(row._lbl, "text", 1)
        else
            Theme.PaintText(row._lbl, "muted", 1)
        end

        row:SetScript("OnClick", function(_, mouseBtn)
            if Header and Header.ClearActiveSearchFocus then
                Header.ClearActiveSearchFocus(false)
            end
            if mouseBtn == "RightButton" and CanEditTab(t.tabIndex) then
                ShowEditTabPopup(t.tabIndex)
                return
            end
            _currentTab = t.tabIndex
            _logMode = nil
            if _liveOpen then
                if SetCurrentGuildBankTab then SetCurrentGuildBankTab(t.tabIndex) end
                if QueryGuildBankTab then QueryGuildBankTab(t.tabIndex) end
            end
            GuildBankWindow.Refresh()
        end)

        row:SetScript("OnEnter", function(self)
            local sub = nil
            if not t.isViewable then
                sub = L("guild_tab_locked")
            elseif _liveOpen then
                local rem = t.remaining
                local wStr
                if rem == nil or rem < 0 or (t.numWithdrawals and t.numWithdrawals < 0) then
                    wStr = L("guild_unlimited")
                else
                    wStr = tostring(rem)
                end
                sub = L("guild_remaining_withdrawals", wStr)
                if CanEditTab(t.tabIndex) then
                    sub = sub .. "\n" .. L("guild_edit_tab_hint")
                end
            end
            ShowWidgetTooltip(self, t.name, sub)
        end)
        row:SetScript("OnLeave", HideWidgetTooltip)
        row:Show()
        y = y - 34
    end

    -- Buy new guild bank tab button when leader has tabs left to purchase
    if _liveOpen and GetGuildBankTabCost and BuyGuildBankTab and IsGuildLeader and IsGuildLeader() then
        local cost = GetGuildBankTabCost() or 0
        if cost > 0 then
            if not _buyTabBtn then
                local b = CreateFrame("Button", nil, _tabRail)
                b:SetHeight(24)
                local bg = b:CreateTexture(nil, "BACKGROUND")
                bg:SetAllPoints(b)
                Theme.Paint(bg, "btn", 0.85)
                Theme.PaintBorder(CreateInsetBorder(b, 1), "edge", 0.85)
                local lbl = b:CreateFontString(nil, "OVERLAY")
                Theme.SetFont(lbl, 10, "")
                lbl:SetPoint("CENTER")
                lbl:SetJustifyH("CENTER")
                Theme.PaintText(lbl, "accent", 1)
                b._lbl = lbl
                _buyTabBtn = b
            end
            _buyTabBtn:SetPoint("TOPLEFT", _tabRail, "TOPLEFT", 8, y - 4)
            _buyTabBtn:SetPoint("TOPRIGHT", _tabRail, "TOPRIGHT", -8, y - 4)
            _buyTabBtn._lbl:SetText(L("guild_buy_tab", FormatMoney(cost)))
            _buyTabBtn:SetScript("OnClick", function()
                ShowConfirmPopup({
                    message = L("guild_buy_tab", FormatMoney(cost)),
                    onConfirm = function(confirmed)
                        if confirmed and BuyGuildBankTab then
                            BuyGuildBankTab()
                        end
                    end,
                })
            end)
            _buyTabBtn:Show()
        end
    end
end

-------------------------------------------------------------------------------
--  Scanning Current Guild Tab & Placing Slots
-------------------------------------------------------------------------------

local function ScanCurrentTab()
    Data.ReleaseAllSlotTables("guild")
    local items = {}
    local slotByNum = {}

    if _liveOpen and GetGuildBankItemInfo then
        local name, isViewable
        if GetGuildBankTabInfo then
            name, _, isViewable = GetGuildBankTabInfo(_currentTab)
        end
        if not name or not isViewable then
            return { items = items, slotByNum = slotByNum, locked = true }
        end
        for slot = 1, SLOTS_PER_TAB do
            local texture, count, locked, _, quality = GetGuildBankItemInfo(_currentTab, slot)
            if texture then
                local link = GetGuildBankItemLink and GetGuildBankItemLink(_currentTab, slot)
                local itemID = link and C_Item.GetItemInfoInstant(link)
                if itemID then
                    local entry = Data.AcquireSlotTable("guild")
                    entry.bag = nil
                    entry.guildTab = _currentTab
                    entry.slot = slot
                    entry.itemLink = link
                    entry.info = {
                        itemID = itemID,
                        hyperlink = link,
                        stackCount = count or 1,
                        quality = quality or 1,
                        iconFileID = texture,
                        isLocked = locked == true,
                    }
                    items[#items + 1] = entry
                    slotByNum[slot] = entry
                end
            end
        end
    else
        local snap = Offline.GetGuildSnapshot and Offline.GetGuildSnapshot()
        local tabSnap = snap and snap.tabs and snap.tabs[_currentTab]
        if not tabSnap or tabSnap.isViewable == false then
            return { items = items, slotByNum = slotByNum, locked = true }
        end
        for slot, saved in pairs(tabSnap.items or {}) do
            if saved.itemID then
                local entry = Data.AcquireSlotTable("guild")
                entry.bag = nil
                entry.guildTab = _currentTab
                entry.slot = slot
                entry.itemLink = saved.itemLink
                entry.info = {
                    itemID = saved.itemID,
                    hyperlink = saved.itemLink,
                    stackCount = saved.stackCount or 1,
                    quality = saved.quality or 1,
                    iconFileID = saved.iconFileID,
                    isLocked = false,
                }
                items[#items + 1] = entry
                slotByNum[slot] = entry
            end
        end
    end

    Data.PreCacheSortFields(items)
    -- Guild items carry no player bag: classification must not run bag-based rules
    -- (reagent bag, special bags, set gear slots, quest-start checks) against tab numbers.
    Categories:ClassifyAll(items, false, true)
    return { items = items, slotByNum = slotByNum, locked = false }
end

-- True while a refresh only moves or dims the tiles already painted (grip drag, search).
local _relayout = false

local function PlaceGuildSlotTile(data, x, y, slotSize, catName)
    local btn = Slots.AcquireDisplayButton(_content, slotSize, nil, data.slot)
    if not btn then return end
    btn:ClearAllPoints()
    btn:SetPoint("TOPLEFT", _content, "TOPLEFT", x, y)

    -- Guild tab numbers (1..8) overlap player bag IDs, so guild entries have no bag and the
    -- slot stays read-only; live interactions go through the custom hooks below.
    Slots.UpdateItemSlot(btn, data, {
        isReadOnly = true,
        relayout = _relayout,
        matchesSearch = Search.Matches(data, _searchQuery, catName, READ_ONLY),
    })

    local m = Slots.Meta(btn)
    local tab = _currentTab
    local slot = data.slot
    local link = data.itemLink

    if _liveOpen then
        m.customOnEnter = function(self)
            if GameTooltip and GameTooltip.SetGuildBankItem then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetGuildBankItem(tab, slot)
                GameTooltip:Show()
            elseif GameTooltip and link then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetHyperlink(link)
                GameTooltip:Show()
            end
        end
        m.customOnClick = function(_, _, mouseBtn)
            -- middle click pins, as on every other tile
            if mouseBtn == "MiddleButton" then return false end
            if mouseBtn == "RightButton" then
                if AutoStoreGuildBankItem then
                    AutoStoreGuildBankItem(tab, slot)
                end
                return true
            end
            local isMod = (IsModifiedClick and IsModifiedClick("CHATLINK"))
                or (IsShiftKeyDown and IsShiftKeyDown())
            if isMod and link and HandleModifiedItemClick and HandleModifiedItemClick(link) then
                return true
            end
            if PickupGuildBankItem then
                PickupGuildBankItem(tab, slot)
            end
            return true
        end
        m.customOnDrag = function()
            if PickupGuildBankItem then PickupGuildBankItem(tab, slot) end
        end
        m.customOnReceiveDrag = function()
            if PickupGuildBankItem then PickupGuildBankItem(tab, slot) end
        end
    end

    _buttons[#_buttons + 1] = btn
end

local function PlaceEmptyGuildSlot(slot, x, y, slotSize)
    local empty = Slots.AcquireEmptySlot(_content, slotSize)
    empty:ClearAllPoints()
    empty:SetPoint("TOPLEFT", _content, "TOPLEFT", x, y)
    if Slots.StyleEmptySlot then
        Slots.StyleEmptySlot(empty, 0)
    end
    local tab = _currentTab
    Slots.Meta(empty).onDrop = function()
        if _liveOpen and CursorHasItem and CursorHasItem() and PickupGuildBankItem then
            PickupGuildBankItem(tab, slot)
        end
    end
    _emptySlots[#_emptySlots + 1] = empty
end

-------------------------------------------------------------------------------
--  Views: Tab Grid, Category Grid & Logs
-------------------------------------------------------------------------------

local function RenderTabGrid(scan, cols, slotSize, spacing)
    for slot = 1, SLOTS_PER_TAB do
        local col = (slot - 1) % cols
        local row = math.floor((slot - 1) / cols)
        local x = col * (slotSize + spacing)
        local y = -(row * (slotSize + spacing))
        local data = scan.slotByNum[slot]
        if data then
            PlaceGuildSlotTile(data, x, y, slotSize, nil)
        else
            PlaceEmptyGuildSlot(slot, x, y, slotSize)
        end
    end
    local rows = math.ceil(SLOTS_PER_TAB / cols)
    _snap:MarkRows(0, rows, slotSize + spacing)
    return rows * (slotSize + spacing) + 8
end

local function RenderCategoryGrid(scan, cols, slotSize, spacing)
    local cats = Categories:GetCategories()
    local byCat = {}
    for _, entry in ipairs(scan.items) do
        local ci = entry.categoryIndex
        if ci then
            if not byCat[ci] then byCat[ci] = {} end
            byCat[ci][#byCat[ci] + 1] = entry
        end
    end

    local y = 0
    local hdrIdx = 0
    for ci, cat in ipairs(cats) do
        local list = byCat[ci]
        if list and #list > 0 then
            table.sort(list, Data.VisualSortCompare)
            local display = Data.MergeDuplicates(list, "guild")

            local anyMatch = (_searchQuery == "")
            if not anyMatch then
                for _, d in ipairs(display) do
                    if Search.Matches(d, _searchQuery, cat.name, READ_ONLY) then
                        anyMatch = true
                        break
                    end
                end
            end

            if anyMatch then
                hdrIdx = hdrIdx + 1
                local hdr = AcquireSectionHeader(hdrIdx)
                local isCol = _collapsedSections[ci] == true
                hdr._chevron:SetCollapsed(isCol)
                hdr._label:SetText(cat.name .. " (" .. tostring(#list) .. ")")
                hdr:ClearAllPoints()
                hdr:SetPoint("TOPLEFT", _content, "TOPLEFT", 0, y)
                hdr:SetPoint("TOPRIGHT", _content, "TOPRIGHT", 0, y)
                hdr:SetScript("OnClick", function()
                    if Header and Header.ClearActiveSearchFocus then
                        Header.ClearActiveSearchFocus(false)
                    end
                    _collapsedSections[ci] = not isCol
                    GuildBankWindow.Refresh()
                end)
                hdr:Show()
                _snap:Mark(y)
                y = y - Data.SECTION_STEP

                if not isCol then
                    for idx, data in ipairs(display) do
                        local col = (idx - 1) % cols
                        local row = math.floor((idx - 1) / cols)
                        PlaceGuildSlotTile(data, col * (slotSize + spacing), y - row * (slotSize + spacing), slotSize, cat.name)
                    end
                    local rows = math.ceil(#display / cols)
                    _snap:MarkRows(y, rows, slotSize + spacing)
                    y = y - rows * (slotSize + spacing) - Data.SECTION_GAP
                end
            end
        end
    end
    return math.abs(y)
end

-- "[3 days ago] ", with the game's own words for the time passed
local function LogAge(year, month, day, hour)
    return "|cff7b8698[" .. L("guild_log_ago", TimeUtil.GetRecentTimeDate(year, month, day, hour)) .. "]|r "
end

local function RenderLogView()
    if not _logFrame then return end
    if _logFrame.Clear then _logFrame:Clear() end
    _logFrame._lines = {}
    if not _liveOpen then return end

    local function PushLogLine(msg)
        _logFrame._lines[#_logFrame._lines + 1] = msg
        if _logFrame.AddMessage then
            _logFrame:AddMessage(msg)
        end
    end

    if _logMode == "items" and GetNumGuildBankTransactions and GetGuildBankTransaction then
        local num = GetNumGuildBankTransactions(_currentTab) or 0
        for i = 1, num do
            local txType, name, link, count, tab1, tab2, year, month, day, hour =
                GetGuildBankTransaction(_currentTab, i)
            if txType and name then
                local age = LogAge(year, month, day, hour)
                local itemStr = link or UNKNOWN or "Item"
                if (count or 1) > 1 then
                    itemStr = itemStr .. " x" .. tostring(count)
                end
                local msg
                if txType == "deposit" then
                    msg = age .. "|cff3cd070+ " .. name .. "|r -> " .. itemStr
                elseif txType == "withdraw" then
                    msg = age .. "|cfff05858- " .. name .. "|r <- " .. itemStr
                elseif txType == "move" then
                    msg = age .. "|cffe0c060~ " .. name .. "|r " .. itemStr
                        .. " (" .. tostring(tab1 or "?") .. " -> " .. tostring(tab2 or "?") .. ")"
                else
                    msg = age .. name .. ": " .. itemStr
                end
                PushLogLine(msg)
            end
        end
    elseif _logMode == "money" and GetNumGuildBankMoneyTransactions and GetGuildBankMoneyTransaction then
        local num = GetNumGuildBankMoneyTransactions() or 0
        for i = 1, num do
            local txType, name, amount, year, month, day, hour = GetGuildBankMoneyTransaction(i)
            if txType and name then
                local age = LogAge(year, month, day, hour)
                local moneyStr = FormatMoney(amount or 0)
                if txType == "deposit" then
                    PushLogLine(age .. "|cff3cd070+ " .. name .. "|r " .. moneyStr)
                elseif txType == "withdraw" then
                    PushLogLine(age .. "|cfff05858- " .. name .. "|r " .. moneyStr)
                elseif txType == "repair" then
                    PushLogLine(age .. "|cfff09840" .. name .. " (" .. L("guild_log_repair") .. ")|r " .. moneyStr)
                else
                    PushLogLine(age .. name .. ": " .. moneyStr)
                end
            end
        end
    end
end

-------------------------------------------------------------------------------
--  Footer Money / Gold Actions
-------------------------------------------------------------------------------

local COPPER_PER = { g = 10000, s = 100, c = 1 }

-- A bare number is gold; "1g 50s 20c" names the units. Anything else is 0: money is never moved on a guess.
local function ParseGoldCopper(txt)
    if not txt then return 0 end
    local s = txt:lower():gsub(",", "."):gsub("%s+", " "):match("^ ?(.-) ?$")
    local plain = tonumber(s)
    local total = 0
    if plain then
        total = plain * COPPER_PER.g
    else
        local rest = s:gsub("(%d*%.?%d+) ?([gsc])", function(num, unit)
            total = total + (tonumber(num) or 0) * COPPER_PER[unit]
            return ""
        end)
        if rest:match("%S") then return 0 end
    end
    if total <= 0 then return 0 end
    return math.floor(total + 0.5)
end

local function UpdateFooterControls()
    if not _footer then return end
    local money = 0
    if _liveOpen and GetGuildBankMoney then
        money = GetGuildBankMoney() or 0
    else
        local snap = Offline.GetGuildSnapshot and Offline.GetGuildSnapshot()
        money = snap and snap.money or 0
    end
    _footer:SetMoneyAmount(money)
    _footer:UpdateSlotCounts(0, 0, 0, 0, "")

    if _depBtn then
        _depBtn:SetShown(_liveOpen)
    end
    if _wdrBtn then
        local canW = _liveOpen and CanWithdrawGuildBankMoney and CanWithdrawGuildBankMoney() == true
        _wdrBtn:SetShown(canW)
    end
    if _statusLbl then
        if _liveOpen then
            _statusLbl:SetText("")
        else
            local snap = Offline.GetGuildSnapshot and Offline.GetGuildSnapshot()
            if snap and snap.timestamp and snap.timestamp > 0 then
                local age = FormatAge(snap.timestamp)
                _statusLbl:SetText((snap.guildName and (snap.guildName .. "  •  ") or "") .. L("snapshot_updated", age))
            else
                _statusLbl:SetText("")
            end
        end
    end
end

-------------------------------------------------------------------------------
--  Ensure Frame
-------------------------------------------------------------------------------

local function MakeFooterBtn(parent, label, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(20)
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(b)
    Theme.Paint(bg, "btn", 0.88)
    local brd = Theme.PaintBorder(CreateInsetBorder(b, 1), "edge", 0.85)
    local lbl = b:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(lbl, 11, "")
    lbl:SetPoint("CENTER")
    lbl:SetText(label)
    Theme.PaintText(lbl, "text", 1)
    b:SetWidth((lbl:GetStringWidth() or 54) + 16)
    b:SetScript("OnEnter", function() SetInsetBorderColor(brd, Theme.Accent()) end)
    b:SetScript("OnLeave", function() Theme.PaintBorder(brd, "edge", 0.85) end)
    b:SetScript("OnClick", function()
        if Header and Header.ClearActiveSearchFocus then
            Header.ClearActiveSearchFocus(false)
        end
        onClick()
    end)
    return b
end

local function EnsureFrame()
    if _frame then return _frame end

    Data.Metrics(Theme.Canvas())
    _blizzStash = CreateFrame("Frame", nil, UIParent)
    _blizzStash:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", -6000, -6000)
    _blizzStash:SetSize(1, 1)
    _blizzStash:SetAlpha(0)
    _blizzStash:EnableMouse(false)

    local f = CreateFrame("Frame", "MonraGuildBankFrame", UIParent)
    f:SetSize(740, 480)
    if not RestoreWindowPos(f, "guildPos") then
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    end
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:SetResizable(true)
    f:SetResizeBounds(440, 300)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SaveWindowPos(self, "guildPos")
        ns.KeepCompanionsClearOfBag()
    end)
    f:Hide()

    Theme.ApplyWindowBackground(f)
    Theme.CreateWindowSeam(f)

    _header = Header.Create(f, {
        isBank = true,
        title = L("guild_bank"),
        hideSort = true,
        hideJunk = true,
        hideSell = true,
        hideKeyring = true,
        hideBagsBtn = true,
        onClose = function() f:Hide() end,
        onRefresh = function()
            if _liveOpen then
                if _logMode == "items" and QueryGuildBankLog then
                    QueryGuildBankLog(_currentTab)
                elseif _logMode == "money" and QueryGuildBankLog then
                    QueryGuildBankLog((_G.MAX_GUILDBANK_TABS or 8) + 1)
                elseif QueryGuildBankTab then
                    QueryGuildBankTab(_currentTab)
                end
            end
            GuildBankWindow.Refresh()
        end,
        onSearchChanged = function(txt)
            _searchQuery = txt or ""
            GuildBankWindow.Refresh(true)
        end,
        extraButtons = {
            {
                icon = 133633,
                tip = L("guild_view_cats"),
                isActive = function() return IsCategoryMode() end,
                onClick = function()
                    if ns.db then
                        ns.db.guildGroupByCategory = not IsCategoryMode()
                    end
                    _logMode = nil
                    GuildBankWindow.Refresh()
                end,
            },
            {
                icon = 134941,
                tip = L("guild_item_log"),
                isShown = function() return _liveOpen end,
                isActive = function() return _logMode == "items" end,
                onClick = function()
                    _logMode = (_logMode == "items") and nil or "items"
                    if _logMode == "items" and QueryGuildBankLog then
                        QueryGuildBankLog(_currentTab)
                    end
                    GuildBankWindow.Refresh()
                end,
            },
            {
                icon = 133784,
                tip = L("guild_money_log"),
                isShown = function() return _liveOpen end,
                isActive = function() return _logMode == "money" end,
                onClick = function()
                    _logMode = (_logMode == "money") and nil or "money"
                    if _logMode == "money" and QueryGuildBankLog then
                        QueryGuildBankLog((_G.MAX_GUILDBANK_TABS or 8) + 1)
                    end
                    GuildBankWindow.Refresh()
                end,
            },
        },
    })

    _tabRail = CreateFrame("Frame", nil, f)
    _tabRail:SetWidth(TAB_RAIL_W)
    -- Like the bag sidebar: a dark column from under the title row down to the bottom edge.
    _tabRail:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -Data.TITLE_ROW_H)
    _tabRail:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 1, 1)
    _tabRail:SetFrameLevel(f:GetFrameLevel() + 4)
    local railBg = _tabRail:CreateTexture(nil, "BACKGROUND")
    railBg:SetAllPoints(_tabRail)
    Theme.Paint(railBg, "bar", 0.72)
    local railShade = _tabRail:CreateTexture(nil, "BACKGROUND", nil, 1)
    railShade:SetAllPoints(_tabRail)
    Theme.Shade(railShade, "HORIZONTAL", 0.60, 0.35)
    local railSep = _tabRail:CreateTexture(nil, "BORDER")
    railSep:SetWidth(1)
    railSep:SetPoint("TOPRIGHT")
    railSep:SetPoint("BOTTOMRIGHT")
    Theme.Paint(railSep, "sep", 0.75)

    _snap = ScrollSnap.Create(f, 480)
    _snap.viewport:SetPoint("TOPLEFT", _tabRail, "TOPRIGHT", 10, -Data.GridTopInset())
    _snap.viewport:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, Data.FOOTER_H + 8)
    _content = _snap.content

    local log = CreateFrame("ScrollingMessageFrame", nil, f)
    log:SetPoint("TOPLEFT", _tabRail, "TOPRIGHT", 12, -Data.GridTopInset() - 2)
    log:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, Data.FOOTER_H + 10)
    if log.SetMaxLines then log:SetMaxLines(200) end
    if log.SetFading then log:SetFading(false) end
    log:SetJustifyH("LEFT")
    if log.SetInsertMode then log:SetInsertMode("BOTTOM") end
    Theme.SetFont(log, 11, "")
    log:EnableMouseWheel(true)
    log:SetScript("OnMouseWheel", function(self, delta)
        if delta > 0 then
            if self.ScrollUp then self:ScrollUp() end
        else
            if self.ScrollDown then self:ScrollDown() end
        end
    end)
    log:Hide()
    _logFrame = log

    _emptyMsg = f:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(_emptyMsg, 12, "")
    _emptyMsg:SetPoint("CENTER", _snap.viewport, "CENTER", 0, 0)
    Theme.PaintText(_emptyMsg, "muted", 1)
    _emptyMsg:Hide()

    _footer = Footer.Create(f, {
        isBank = true,
        hideMoney = true,
        hideCurrencies = true,
        resize = {
            minCols = MIN_COLS, maxCols = MAX_COLS, minH = 300,
            step = function() return (Data.SLOT_SIZE) + (Data.SLOT_SPACING) end,
            getCols = function() return Data.GetSetting("guildColumns") or 14 end,
            getHeight = function() return math.floor(f:GetHeight() + 0.5) end,
            maxHeight = function() return 760 end,
            apply = function(cols, h)
                if not ns.db then return end
                ns.db.guildColumns, ns.db.guildHeight = cols, h
                GuildBankWindow.Refresh()
            end,
            finish = function()
                if ns.db then ns.db.guildHeight = math.floor(f:GetHeight() + 0.5) end
                GuildBankWindow.Refresh()
                SaveWindowPos(f, "guildPos")
                ns.KeepCompanionsClearOfBag()
            end,
        },
    })
    _header:AttachSidebar(_tabRail)
    _footer:AttachSidebar(_tabRail)

    _depBtn = MakeFooterBtn(_footer, L("guild_deposit_gold"), function()
        ShowInputPopup({
            message = L("guild_deposit_prompt"),
            onConfirm = function(txt)
                local copper = ParseGoldCopper(txt)
                if copper > 0 and DepositGuildBankMoney then
                    DepositGuildBankMoney(copper)
                end
            end,
        })
    end)
    _depBtn:SetPoint("LEFT", _footer, "LEFT", 12, 0)
    _depBtn:Hide()

    _wdrBtn = MakeFooterBtn(_footer, L("guild_withdraw_gold"), function()
        -- negative means no daily limit; 0 means the limit is used up
        local cap = GetGuildBankWithdrawMoney and GetGuildBankWithdrawMoney() or -1
        local capText = cap >= 0 and FormatMoney(cap) or L("guild_unlimited")
        ShowInputPopup({
            message = L("guild_withdraw_prompt", capText),
            onConfirm = function(txt)
                local copper = ParseGoldCopper(txt)
                if copper > 0 and WithdrawGuildBankMoney then
                    WithdrawGuildBankMoney(copper)
                end
            end,
        })
    end)
    _wdrBtn:SetPoint("LEFT", _depBtn, "RIGHT", 6, 0)
    _wdrBtn:Hide()

    _statusLbl = _footer:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(_statusLbl, 10, "")
    _statusLbl:SetPoint("LEFT", _footer, "LEFT", 12, 0)
    Theme.PaintText(_statusLbl, "muted", 1)

    f:SetScript("OnShow", function(self)
        SettleWindowPos(self, "guildPos")
        GuildBankWindow.Refresh()
    end)

    f:SetScript("OnHide", function()
        -- Every opening starts without a search.
        _header:ClearSearch()
        if _editPopup then _editPopup:Hide() end
        _footer:StopResize()
        ClearGridWidgets()
        -- Forever has no global CloseGuildBankFrame; without clearing the interaction the
        -- guild vault could not be reopened until the player walked out of range.
        if _liveOpen then
            local pim = C_PlayerInteractionManager
            local pit = Enum and Enum.PlayerInteractionType
            if pim and pim.ClearInteraction and pit and pit.GuildBanker then
                pim.ClearInteraction(pit.GuildBanker)
            elseif _G.CloseGuildBankFrame then
                _G.CloseGuildBankFrame()
            end
        end
    end)

    ns.RegisterBagCompanion(f, function(self) SaveWindowPos(self, "guildPos") end)
    if MonraScale then
        MonraScale.Register(f, { apply = function()
            if not (InCombatLockdown() and f:IsProtected()) then ns.SetWindowScale(f, 1)
                ns.KeepCompanionsClearOfBag() -- (which had it shrunk beside the bags)
            end
        end })
    end

    RegisterEscapeClose(f)
    Theme.OnRestyle(function()
        Theme.ApplyWindowBackground(f)
    end)

    _frame = f
    return f
end

-------------------------------------------------------------------------------
--  Public API
-------------------------------------------------------------------------------

-- `keepTiles`: only the search text changed, so the items are the ones already on screen.
function GuildBankWindow.Refresh(keepTiles)
    if not (_frame and _frame:IsShown()) then return end

    _relayout = _frame._resizing == true or keepTiles == true
    if not _relayout then _lastScan = nil end
    ClearGridWidgets(_relayout)
    _header._title:SetText(_liveOpen and L("guild_bank") or L("guild_bank_snapshot"))
    _header:UpdateButtons()

    local tabs = GetTabsMetadata()
    RenderTabRail(tabs)
    UpdateFooterControls()

    local cols = math.max(MIN_COLS, math.min(MAX_COLS, Data.GetSetting("guildColumns") or 14))
    local slotSize = Data.SLOT_SIZE
    local spacing = Data.SLOT_SPACING
    local gridW = cols * slotSize + (cols - 1) * spacing
    local winW = math.max(440, TAB_RAIL_W + 24 + gridW + 16)
    local winH = math.max(300, math.min(760, Data.GetSetting("guildHeight") or 480))
    _frame:SetSize(winW, winH)
    _content:SetWidth(gridW)
    ns.KeepCompanionsClearOfBag()

    if _logMode and _liveOpen then
        _snap.scroll:Hide()
        _emptyMsg:Hide()
        _logFrame:Show()
        RenderLogView()
        return
    end

    _logFrame:Hide()

    if not _liveOpen and not (Offline.GetGuildSnapshot and Offline.GetGuildSnapshot()) then
        _snap.scroll:Hide()
        local inGuild = IsInGuild and IsInGuild()
        _emptyMsg:SetText(inGuild and L("guild_no_snapshot") or L("guild_no_guild"))
        _emptyMsg:Show()
        return
    end

    -- Reading and sorting a whole tab again is wasted work when only the layout changes.
    local scan = _lastScan or ScanCurrentTab()
    _lastScan = scan
    if scan.locked and #tabs > 0 then
        _snap.scroll:Hide()
        _emptyMsg:SetText(L("guild_tab_locked"))
        _emptyMsg:Show()
        return
    end

    _emptyMsg:Hide()
    _snap.scroll:Show()

    local contentH
    _snap:Begin()
    if IsCategoryMode() then
        contentH = RenderCategoryGrid(scan, cols, slotSize, spacing)
    else
        contentH = RenderTabGrid(scan, cols, slotSize, spacing)
    end
    _snap:Finish(contentH, ScrollSnap.GridViewHeight(winH))
end

function GuildBankWindow.RefreshIfShown()
    if _frame and _frame:IsShown() then
        GuildBankWindow.Refresh()
    end
end

function GuildBankWindow.FlashItemID(itemID)
    if not (_frame and _frame:IsShown() and itemID) then return end
    for _, btn in ipairs(_buttons) do
        Slots.TriggerFlashIfMatch(btn, itemID)
    end
end

function GuildBankWindow.IsOpen()
    return _frame ~= nil and _frame:IsShown()
end

function GuildBankWindow.IsLive()
    return _liveOpen == true
end

function GuildBankWindow.GetFrame()
    return _frame
end

function GuildBankWindow.OnGuildBankOpened()
    -- with a controller the bag key stays the game's, but the guild bank is ours when the player uses our pad window
    local pad = ns.IsPadStyle() and ns.PadWindowOn()
        and not (ns.Conflicts and ns.Conflicts.Yields("bags.window"))
    if not pad and YieldsWindow() then return end
    -- GUILDBANKFRAME_OPENED and the GuildBanker interaction both report the same visit.
    if _liveOpen and _frame and _frame:IsShown() then
        StashBlizzardGuildBank()
        return
    end
    _liveOpen = true
    _logMode = nil
    local f = EnsureFrame()
    StashBlizzardGuildBank()
    -- Blizzard_GuildBankUI can load after this event; stash its frame once it exists.
    C_Timer.After(0, StashBlizzardGuildBank)
    if GetCurrentGuildBankTab then
        local cur = GetCurrentGuildBankTab()
        if cur and cur >= 1 then _currentTab = cur end
    end
    if Offline.CaptureGuildSnapshot then
        Offline.CaptureGuildSnapshot()
    end
    f:Show()
    if pad and ns.Pad then
        -- the bags come with it, and leave with it when they were not up before
        if Data.AutoOpenEnabled("guildbank") and not BagWindow.IsShown() then Data.MarkAutoOpened("guildbank") end
        ns.Pad.Open()
    end
end

local _updateQueued = false

local function SyncGuildBank(tabChanged)
    _updateQueued = false
    if _liveOpen and Offline.CaptureGuildSnapshot then
        Offline.CaptureGuildSnapshot(tabChanged)
    end
    -- the queried tab text may only be here now
    local p = _editPopup
    if p and p:IsShown() and p._descBox:GetText() == p._loadedDesc then
        LoadTabDescription(p)
    end
    GuildBankWindow.RefreshIfShown()
end

-- Opening the guild bank or switching tabs sends several guild bank events in a row, and each one
-- would rescan all tabs (up to 6 x 98 slots) and redraw the window: one pass per frame is enough.
function GuildBankWindow.OnGuildBankUpdated(tabChanged)
    if _liveOpen then StashBlizzardGuildBank() end
    if _updateQueued then return end
    if not (C_Timer and C_Timer.After) then
        SyncGuildBank(tabChanged)
        return
    end
    _updateQueued = true
    C_Timer.After(0, function() SyncGuildBank(tabChanged) end)
end

function GuildBankWindow.OnGuildBankClosed()
    _liveOpen = false
    _logMode = nil
    if _frame and _frame:IsShown() then
        _frame:Hide()
    end
end

function GuildBankWindow.ShowSnapshot()
    _liveOpen = false
    _logMode = nil
    local f = EnsureFrame()
    f:Show()
end

function GuildBankWindow.Toggle()
    local f = EnsureFrame()
    if f:IsShown() then
        f:Hide()
    else
        f:Show()
    end
end
