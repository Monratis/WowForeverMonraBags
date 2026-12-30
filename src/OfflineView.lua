local _, ns = ...

local L = ns.L
local CreateInsetBorder = ns.CreateInsetBorder
local SetInsetBorderColor = ns.SetInsetBorderColor
local RegisterEscapeClose = ns.RegisterEscapeClose
local SaveWindowPos = ns.SaveWindowPos
local RestoreWindowPos = ns.RestoreWindowPos
local SettleWindowPos = ns.SettleWindowPos
local KeepClearOfBag = ns.KeepClearOfBag
local ShowWidgetTooltip = ns.ShowWidgetTooltip
local HideWidgetTooltip = ns.HideWidgetTooltip
local Theme = ns.Theme
local Categories = ns.CategoryManager
local Data = ns.Data
local Search = ns.Search
local Slots = ns.Slots
local Header = ns.Header
local Offline = ns.Offline
local ScrollSnap = ns.ScrollSnap

local OfflineView = {}
ns.OfflineView = OfflineView

local ADDON_MEDIA = "Interface\\AddOns\\MonraUIBags\\media\\"
local TEX_CLOSE = ADDON_MEDIA .. "close"
local HEADER_BAR_H = 48
-- Grid top below the window's top edge: the header bar (1 px inset) plus an 8 px gap.
local GRID_TOP = 1 + HEADER_BAR_H + 8

local _frame
-- Row-snapping scroll area of the grid (see ScrollSnap); _content is its scroll child.
local _snap
local _content
local _searchBox
local _searchText = ""
local _titleText
local _ageText
local _footerText
local _modeBtn
local _modeLabel
local _buttons = {}
local _emptySlots = {}
local _sectionHeaders = {}
local _collapsedCats = {}

local function ReleaseWidgets(keepPainted)
    Slots.ForgetPooledDisplayPaint()
    for i = #_buttons, 1, -1 do
        Slots.ReleaseDisplayButton(_buttons[i], keepPainted)
        _buttons[i] = nil
    end
    for i = #_emptySlots, 1, -1 do
        Slots.ReleaseEmptySlot(_emptySlots[i])
        _emptySlots[i] = nil
    end
    for _, h in ipairs(_sectionHeaders) do
        h:Hide()
    end
end

local function AcquireSectionHeader(idx)
    return Theme.AcquireSectionHeader(_sectionHeaders, _content, idx, Data.SECTION_HDR_H)
end

local function ItemMatchesSearch(data, q, catName)
    if not q or q == "" then return true end
    return Search.Matches(data, q, catName, { isReadOnly = true })
end

local function EnsureFrame()
    if _frame then return _frame end

    local f = CreateFrame("Frame", "MonraBankSnapshotFrame", UIParent)
    f:SetSize(460, 520)
    if not RestoreWindowPos(f, "bankSnapshotPos") then
        f:SetPoint("CENTER", UIParent, "CENTER", -180, 0)
    end
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        self:StartMoving()
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        KeepClearOfBag(self)
        SaveWindowPos(self, "bankSnapshotPos")
    end)
    f:Hide()

    Theme.ApplyWindowBackground(f)
    Theme.CreateWindowSeam(f)

    -- Header bar
    local hdr = CreateFrame("Frame", nil, f)
    -- Own two-line header (title + snapshot age), not the shared two-row Header layout.
    hdr:SetHeight(HEADER_BAR_H)
    hdr:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
    hdr:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)
    local hBg = hdr:CreateTexture(nil, "BACKGROUND")
    hBg:SetAllPoints(hdr)
    Theme.Paint(hBg, "bar", 0.94)
    local hSep = hdr:CreateTexture(nil, "BORDER")
    hSep:SetHeight(1)
    hSep:SetPoint("BOTTOMLEFT", 0, 0)
    hSep:SetPoint("BOTTOMRIGHT", 0, 0)
    Theme.Paint(hSep, "sep", 0.85)
    if ns.Painted.On() then
        hBg:Hide()
        hSep:Hide()
        local rule = ns.Painted.Rule(hdr, 0.66)
        rule:SetPoint("BOTTOMLEFT", 10, 0)
        rule:SetPoint("BOTTOMRIGHT", -10, 0)
    end

    _titleText = hdr:CreateFontString(nil, "OVERLAY")
    Theme.SetTitleFont(_titleText, 17)
    _titleText:SetPoint("TOPLEFT", 12, -8)
    _titleText:SetText(L("bank_snapshot"))
    Theme.PaintText(_titleText, "text", 1)

    _ageText = hdr:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(_ageText, 10, "")
    _ageText:SetPoint("TOPLEFT", _titleText, "BOTTOMLEFT", 0, -3)
    Theme.PaintText(_ageText, "muted", 1)

    -- Close button
    local closeBtn = CreateFrame("Button", nil, hdr)
    closeBtn:SetSize(22, 22)
    closeBtn:SetPoint("TOPRIGHT", -8, -10)
    local cBg = closeBtn:CreateTexture(nil, "BACKGROUND")
    cBg:SetAllPoints(closeBtn)
    Theme.Paint(cBg, "btn", 0.80)
    Theme.PaintBorder(CreateInsetBorder(closeBtn, 1), "edge", 0.85)
    local cTex = closeBtn:CreateTexture(nil, "ARTWORK")
    cTex:SetSize(14, 14)
    cTex:SetPoint("CENTER")
    cTex:SetTexture(TEX_CLOSE)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    -- View toggle button (Categories vs OneBank)
    _modeBtn = CreateFrame("Button", nil, hdr)
    _modeBtn:SetHeight(22)
    _modeBtn:SetWidth(94)
    _modeBtn:SetPoint("RIGHT", closeBtn, "LEFT", -6, 0)
    local mBg = _modeBtn:CreateTexture(nil, "BACKGROUND")
    mBg:SetAllPoints(_modeBtn)
    Theme.Paint(mBg, "btn", 0.85)
    local mBorder = Theme.PaintBorder(CreateInsetBorder(_modeBtn, 1), "edge", 0.85)
    _modeLabel = _modeBtn:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(_modeLabel, 10, "")
    _modeLabel:SetPoint("CENTER")
    Theme.PaintText(_modeLabel, "text", 1)
    _modeBtn:SetScript("OnClick", function()
        if ns.db then
            ns.db.bankGroupByCategory = Data.GetSetting("bankGroupByCategory") == false
        end
        OfflineView.Refresh()
    end)
    _modeBtn:SetScript("OnEnter", function(self)
        local ar, ag, ab = Theme.Accent()
        SetInsetBorderColor(mBorder, ar, ag, ab, 0.95)
        ShowWidgetTooltip(self, L("bank_default_cat"))
    end)
    _modeBtn:SetScript("OnLeave", function()
        Theme.PaintBorder(mBorder, "edge", 0.85)
        HideWidgetTooltip()
    end)

    -- Search box
    local searchWrap = CreateFrame("Frame", nil, hdr)
    searchWrap:SetHeight(22)
    searchWrap:SetPoint("RIGHT", _modeBtn, "LEFT", -8, 0)
    searchWrap:SetWidth(135)
    local sBg = searchWrap:CreateTexture(nil, "BACKGROUND")
    sBg:SetAllPoints(searchWrap)
    Theme.Paint(sBg, "field", 0.92)
    Theme.PaintBorder(CreateInsetBorder(searchWrap, 1), "edge", 0.85)

    _searchBox = CreateFrame("EditBox", nil, searchWrap)
    _searchBox.monraField = true -- the pad keyboard may fill it
    _searchBox:SetPoint("TOPLEFT", 6, -1)
    _searchBox:SetPoint("BOTTOMRIGHT", -6, 1)
    _searchBox:SetAutoFocus(false)
    Theme.SetFont(_searchBox, 11, "")
    Theme.PaintText(_searchBox, "text", 1)
    local ph = searchWrap:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(ph, 11, "")
    ph:SetPoint("LEFT", 6, 0)
    ph:SetText(L("search_placeholder"))
    Theme.PaintText(ph, "dim", 1)
    _searchBox:SetScript("OnTextChanged", function(self)
        _searchText = self:GetText() or ""
        ph:SetShown(_searchText == "" and not self:HasFocus())
        OfflineView.Refresh(true)
    end)
    _searchBox:SetScript("OnEditFocusGained", function() ph:Hide() end)
    _searchBox:SetScript("OnEditFocusLost", function(self)
        ph:SetShown((self:GetText() or "") == "")
    end)
    _searchBox:SetScript("OnEnter", function(self)
        ShowWidgetTooltip(self, _G.SEARCH or "Search", L("search_tip"))
    end)
    _searchBox:SetScript("OnLeave", HideWidgetTooltip)
    Header.RegisterSearchFocusGuard(_searchBox, searchWrap, f)

    -- Scroll grid area
    _snap = ScrollSnap.Create(f, 420)
    _snap.viewport:SetPoint("TOPLEFT", hdr, "BOTTOMLEFT", 10, -8)
    _snap.viewport:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, Data.FOOTER_H + 8)
    _content = _snap.content

    -- Footer bar
    local ftr = CreateFrame("Frame", nil, f)
    ftr:SetHeight(Data.FOOTER_H)
    ftr:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 1, 1)
    ftr:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
    local fBg = ftr:CreateTexture(nil, "BACKGROUND")
    fBg:SetAllPoints(ftr)
    Theme.Paint(fBg, "bar", 0.94)
    local fSep = ftr:CreateTexture(nil, "BORDER")
    fSep:SetHeight(1)
    fSep:SetPoint("TOPLEFT", 0, 0)
    fSep:SetPoint("TOPRIGHT", 0, 0)
    Theme.Paint(fSep, "sep", 0.85)
    if ns.Painted.On() then
        fBg:Hide()
        fSep:Hide()
        local rule = ns.Painted.Rule(ftr, 0.55)
        rule:SetPoint("TOPLEFT", 10, 0)
        rule:SetPoint("TOPRIGHT", -10, 0)
    end

    _footerText = ftr:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(_footerText, 11, "")
    _footerText:SetPoint("LEFT", 12, 0)
    Theme.PaintText(_footerText, "muted", 1)

    -- On the window, not in the scroll child: the clipped scroll area is only as tall as its rows.
    local emptyNotice = f:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(emptyNotice, 12, "")
    emptyNotice:SetPoint("CENTER", _snap.viewport, "CENTER", 0, 10)
    emptyNotice:SetWidth(340)
    emptyNotice:SetJustifyH("CENTER")
    emptyNotice:SetText(L("snapshot_never"))
    Theme.PaintText(emptyNotice, "muted", 1)
    emptyNotice:Hide()
    f._emptyNotice = emptyNotice

    f:SetScript("OnShow", function(self)
        SettleWindowPos(self, "bankSnapshotPos")
        OfflineView.Refresh()
    end)
    f:SetScript("OnHide", function()
        ReleaseWidgets()
        -- Every opening starts without a search, like the other windows.
        if _searchText ~= "" then _searchBox:SetText("") end
        _searchBox:ClearFocus()
    end)

    ns.RegisterBagCompanion(f, function(self) SaveWindowPos(self, "bankSnapshotPos") end)

    RegisterEscapeClose(f)
    Theme.OnRestyle(function()
        Theme.ApplyWindowBackground(f)
    end)

    _frame = f
    return f
end

local function PlaceEmptyTile(x, y, slotSize)
    local empty = Slots.AcquireEmptySlot(_content, slotSize)
    empty:ClearAllPoints()
    empty:SetPoint("TOPLEFT", _content, "TOPLEFT", x, y)
    _emptySlots[#_emptySlots + 1] = empty
end

-- The snapshot's free slots as one block under the categories, like the live bank window.
local function DrawFreeSlots(snap, cols, slotSize, spacing, y, hdrIdx)
    local n = 0
    for _, tab in ipairs(snap.tabs) do
        for slot = 1, (tab.numSlots or 0) do
            local saved = tab.items and tab.items[slot]
            if not (saved and saved.itemID) then n = n + 1 end
        end
    end
    if n == 0 then return y end

    local hdr = AcquireSectionHeader(hdrIdx)
    local isCol = _collapsedCats.free == true
    hdr._chevron:SetCollapsed(isCol)
    hdr._label:SetText(L("free_slots_title", n))
    hdr:ClearAllPoints()
    hdr:SetPoint("TOPLEFT", _content, "TOPLEFT", 0, y)
    hdr:SetPoint("TOPRIGHT", _content, "TOPRIGHT", 0, y)
    hdr:SetScript("OnClick", function()
        _collapsedCats.free = not isCol
        OfflineView.Refresh()
    end)
    hdr:Show()
    _snap:Mark(y)
    y = y - Data.SECTION_STEP
    if isCol then return y end

    for i = 1, n do
        local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
        PlaceEmptyTile(col * (slotSize + spacing), y - row * (slotSize + spacing), slotSize)
    end
    local rows = math.ceil(n / cols)
    _snap:MarkRows(y, rows, slotSize + spacing)
    return y - rows * (slotSize + spacing) - Data.SECTION_GAP
end

-- `keepTiles`: only the search text changed, so tiles are dimmed and moved, not painted again.
function OfflineView.Refresh(keepTiles)
    if not _frame or not _frame:IsShown() then return end
    local relayout = keepTiles == true
    ReleaseWidgets(relayout)
    Data.ReleaseAllSlotTables("offline")

    local ownScale = Data.GetSetting("bagScale") or 1.0
    ns.SetWindowScale(_frame, ownScale)

    local snap = Offline.GetSnapshot()
    local slotSize = Data.SLOT_SIZE
    local spacing = Data.SLOT_SPACING
    local cols = math.max(6, math.min(20, Data.GetSetting("bankColumns") or 14))
    local gridW = cols * slotSize + (cols - 1) * spacing
    local winW = gridW + 24
    local winH = math.max(280, math.min(720, Data.GetSetting("bankHeight") or 520))

    _frame:SetSize(winW, winH)
    ns.SetWindowScale(_frame, ownScale) -- the new size may no longer fit the screen
    _content:SetWidth(gridW)

    local groupByCat = Data.GetSetting("bankGroupByCategory") ~= false
    _modeLabel:SetText(groupByCat and L("snapshot_view_cats") or L("snapshot_view_one"))
    _ageText:SetText(Offline.FormatSnapshotAge())

    local viewH = winH - GRID_TOP - Data.FOOTER_H - 8
    _snap:Begin()
    if not snap or not snap.tabs or #snap.tabs == 0 then
        _frame._emptyNotice:Show()
        _footerText:SetText(L("snapshot_readonly"))
        _snap:Finish(0, viewH)
        return
    end
    _frame._emptyNotice:Hide()

    -- Collect flat entries
    local entries = {}
    for _, tab in ipairs(snap.tabs) do
        for slot = 1, (tab.numSlots or 0) do
            local saved = tab.items and tab.items[slot]
            if saved and saved.itemID then
                entries[#entries + 1] = {
                    bag = tab.bagID,
                    slot = slot,
                    info = saved,
                    itemLink = saved.itemLink,
                    pinned = Data.IsItemPinned(saved.itemLink, saved.itemID),
                }
            end
        end
    end

    Data.PreCacheSortFields(entries)
    local y = 0

    if groupByCat then
        local counts = Categories:ClassifyAll(entries, false, true)
        local byCategory = {}
        for _, e in ipairs(entries) do
            local ci = e.categoryIndex
            if ci then
                if not byCategory[ci] then byCategory[ci] = {} end
                byCategory[ci][#byCategory[ci] + 1] = e
            end
        end

        local cats = Categories:GetCategories()
        local headerIdx = 0
        for ci, cat in ipairs(cats) do
            local list = byCategory[ci]
            if list and #list > 0 then
                table.sort(list, Data.VisualSortCompare)
                local merged = Data.MergeDuplicates(list, "offline")
                local anyMatch = (_searchText == "")
                if not anyMatch then
                    for _, d in ipairs(merged) do
                        if ItemMatchesSearch(d, _searchText, cat.name) then
                            anyMatch = true
                            break
                        end
                    end
                end
                if anyMatch then
                    headerIdx = headerIdx + 1
                    local hdr = AcquireSectionHeader(headerIdx)
                    local isCol = _collapsedCats[ci] == true
                    hdr._chevron:SetCollapsed(isCol)
                    hdr._label:SetText(cat.name .. " (" .. tostring(counts[ci] or #list) .. ")")
                    hdr:ClearAllPoints()
                    hdr:SetPoint("TOPLEFT", _content, "TOPLEFT", 0, y)
                    hdr:SetPoint("TOPRIGHT", _content, "TOPRIGHT", 0, y)
                    hdr:SetScript("OnClick", function()
                        _collapsedCats[ci] = not isCol
                        OfflineView.Refresh()
                    end)
                    hdr:Show()
                    _snap:Mark(y)
                    y = y - Data.SECTION_STEP

                    if not isCol then
                        for idx, data in ipairs(merged) do
                            local col = (idx - 1) % cols
                            local row = math.floor((idx - 1) / cols)
                            local btn = Slots.AcquireDisplayButton(_content, slotSize, data.bag, data.slot)
                            btn:ClearAllPoints()
                            btn:SetPoint("TOPLEFT", _content, "TOPLEFT", col * (slotSize + spacing), y - row * (slotSize + spacing))
                            Slots.UpdateItemSlot(btn, data, {
                                isReadOnly = true,
                                isBank = true,
                                relayout = relayout,
                                matchesSearch = ItemMatchesSearch(data, _searchText, cat.name),
                            })
                            _buttons[#_buttons + 1] = btn
                        end
                        local rows = math.ceil(#merged / cols)
                        _snap:MarkRows(y, rows, slotSize + spacing)
                        y = y - rows * (slotSize + spacing) - Data.SECTION_GAP
                    end
                end
            end
        end
        if _searchText == "" then
            y = DrawFreeSlots(snap, cols, slotSize, spacing, y, headerIdx + 1)
        end
    else
        local slotCursor = 0
        local headerIdx = 0
        for _, tab in ipairs(snap.tabs) do
            headerIdx = headerIdx + 1
            local hdr = AcquireSectionHeader(headerIdx)
            hdr._chevron:SetCollapsed(false)
            hdr._label:SetText(string.format("%s (%d / %d)", tab.name, (tab.numSlots or 0) - (tab.freeSlots or 0), tab.numSlots or 0))
            hdr:ClearAllPoints()
            hdr:SetPoint("TOPLEFT", _content, "TOPLEFT", 0, y)
            hdr:SetPoint("TOPRIGHT", _content, "TOPRIGHT", 0, y)
            hdr:SetScript("OnClick", nil)
            hdr:Show()
            _snap:Mark(y)
            y = y - Data.SECTION_STEP

            for slot = 1, (tab.numSlots or 0) do
                local col = (slot - 1) % cols
                local row = math.floor((slot - 1) / cols)
                local x = col * (slotSize + spacing)
                local yy = y - row * (slotSize + spacing)
                local saved = tab.items and tab.items[slot]
                if saved and saved.itemID then
                    slotCursor = slotCursor + 1
                    local data = {
                        bag = tab.bagID,
                        slot = slot,
                        info = saved,
                        itemLink = saved.itemLink,
                        pinned = Data.IsItemPinned(saved.itemLink, saved.itemID),
                    }
                    Data.PreCacheSortFields({ data })
                    local btn = Slots.AcquireDisplayButton(_content, slotSize, data.bag, data.slot)
                    btn:ClearAllPoints()
                    btn:SetPoint("TOPLEFT", _content, "TOPLEFT", x, yy)
                    Slots.UpdateItemSlot(btn, data, {
                        isReadOnly = true,
                        isBank = true,
                        relayout = relayout,
                        matchesSearch = ItemMatchesSearch(data, _searchText),
                    })
                    _buttons[#_buttons + 1] = btn
                else
                    PlaceEmptyTile(x, yy, slotSize)
                end
            end
            local rows = math.ceil((tab.numSlots or 0) / cols)
            _snap:MarkRows(y, rows, slotSize + spacing)
            y = y - rows * (slotSize + spacing) - Data.SECTION_GAP
        end
    end

    _snap:Finish(math.abs(y) + 8, viewH)
    _footerText:SetText(string.format("%s  (%d / %d)", L("snapshot_readonly"), snap.usedSlots or 0, snap.totalSlots or 0))
end

function OfflineView.FlashItemID(itemID)
    if not _frame or not _frame:IsShown() then return end
    for _, btn in ipairs(_buttons) do
        Slots.TriggerFlashIfMatch(btn, itemID)
    end
end

function OfflineView.GetSearchBox()
    return _searchBox
end

function OfflineView.IsShown()
    return _frame ~= nil and _frame:IsShown()
end

function OfflineView.RefreshIfShown()
    if OfflineView.IsShown() then
        OfflineView.Refresh()
    end
end

-- Runs after Refresh, which sets the final size and scale the overlap check needs.
local function ShowBesideBag(f)
    f:Show()
    OfflineView.Refresh()
    if KeepClearOfBag(f) then SaveWindowPos(f, "bankSnapshotPos") end
end

function OfflineView.Show()
    ShowBesideBag(EnsureFrame())
end

function OfflineView.Hide()
    if _frame then _frame:Hide() end
end

function OfflineView.Toggle()
    local f = EnsureFrame()
    if f:IsShown() then
        f:Hide()
    else
        ShowBesideBag(f)
    end
end

if MonraScale then
    MonraScale.OnChanged(function() OfflineView.Refresh() end)
end
