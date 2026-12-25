local _, ns = ...

local L = ns.L
local DEFAULTS = ns.DEFAULTS
local FifthSlotFamily = ns.FifthSlotFamily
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
local OfflineView = ns.OfflineView
local Search = ns.Search
local BagSorter = ns.BagSorter
local HasBitOverlap = ns.HasBitOverlap
local ScrollSnap = ns.ScrollSnap

local BagWindow = {}
ns.BagWindow = BagWindow

local GetSlotsFn = C_Container.GetContainerNumSlots
local GetFreeSlotsFn = C_Container.GetContainerNumFreeSlots
local GetContainerItemInfoFn = C_Container and C_Container.GetContainerItemInfo
local GetLinkFn = C_Container.GetContainerItemLink
local SortBagsFn = C_Container.SortBags
local SpecialBags = ns.SpecialBags

local _frame
local _header
local _sidebar
local _footer
-- Row-snapping scroll area of the grid (see ScrollSnap); _content is its scroll child.
local _snap
local _content
local _bagsBar
local _bagParents = {}
-- Fixed strip above the scrolling grid: trade offers and pinned items stay in view.
local _sticky
local _stickyParents = {}
local _stickyHeaders = {}
local _buttons = {}
local _previewButtons = {}
local _emptySlots = {}
local _plusButtons = {}
local _sectionHeaders = {}
local _collapsedSections = {}
local _searchQuery = ""
-- Window size when the current search started: results never make the window smaller.
local _searchSize = nil
local _lastScan = nil
local _dirty = true
local _hooksInstalled = false
local _lastGridW = nil
local _lastWinH = nil
-- True while Picture draws a still copy of the window.
local _picture = false

-- The resize grip and the settings slider share these column limits.
local MIN_COLS, MAX_COLS = 6, 18
-- The window never narrows below this many columns, so header and footer keep their room.
local FIT_MIN_COLS = 8
local TEX_BANK_ICON = "Interface\\AddOns\\MonraUIBags\\media\\bank"

-- The live bank at a banker, otherwise the saved Bank Snapshot.
local function ToggleBankView()
    if ns.BankWindow and ns.BankWindow.IsAtBank and ns.BankWindow.IsAtBank() then
        ns.BankWindow.Toggle()
    elseif ns.OfflineView and ns.OfflineView.Toggle then
        ns.OfflineView.Toggle()
    end
end
-- Width fitted to what the views really draw: usedCols / stickyW are measured while
-- rendering; w only grows while the window stays open (reset on close or a new grid
-- width), so a refresh never pulls the edge in under the cursor.
local _fit = { usedCols = 0, stickyW = 0, fullW = nil, w = nil }

local function NoteRowTiles(tiles, cols)
    _fit.usedCols = math.max(_fit.usedCols, math.min(cols, tiles))
end

local function MaxWindowHeight(scale)
    return math.max(360, ((UIParent and UIParent:GetHeight()) or 768) * 0.78 / (scale or 1))
end

-------------------------------------------------------------------------------
--  Cleanup pooled widgets before re-layout
-------------------------------------------------------------------------------

-- With no stashParent the window lays out again at once: the item buttons stay shown until it is
-- done (see Slots.HideStaleButtons), which Refresh calls after the views are drawn.
local function ReleaseGridWidgets(stashParent)
    Select.ClearRegisteredSlots("bags")
    Slots.ReleaseItemButtons(_buttons, stashParent, stashParent == nil)
    for i = #_previewButtons, 1, -1 do
        Slots.ReleaseDisplayButton(_previewButtons[i])
        _previewButtons[i] = nil
    end
    for i = #_emptySlots, 1, -1 do
        Slots.ReleaseEmptySlot(_emptySlots[i])
        _emptySlots[i] = nil
    end
    for i = #_plusButtons, 1, -1 do
        Select.ReleasePlusButton(_plusButtons[i])
        _plusButtons[i] = nil
    end
    for _, hdr in ipairs(_sectionHeaders) do
        hdr:SetCleanupShown(false)
        hdr:Hide()
    end
    for _, hdr in ipairs(_stickyHeaders) do
        hdr:SetCleanupShown(false)
        hdr:Hide()
    end
end

local function AcquireHeaderFrom(pool, parent, idx)
    local h = pool[idx]
    if h then return h end

    h = CreateFrame("Button", nil, parent)
    h:SetHeight(Data.SECTION_HDR_H)
    h:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    Theme.CreateSectionCaption(h)
    local lbl, line = h._label, h._line

    local plusBtn = CreateFrame("Button", nil, h)
    plusBtn:SetSize(14, 14)
    plusBtn:SetPoint("LEFT", lbl, "RIGHT", 6, 0)
    local pTxt = plusBtn:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(pTxt, 12, "")
    pTxt:SetPoint("CENTER")
    pTxt:SetText("+")
    Theme.PaintText(pTxt, "muted", 1)
    plusBtn:SetScript("OnEnter", function(self)
        local ar, ag, ab = Theme.Accent()
        pTxt:SetTextColor(ar, ag, ab, 1)
        ShowWidgetTooltip(self, L("assign_plus_tip"))
    end)
    plusBtn:SetScript("OnLeave", function()
        Theme.PaintText(pTxt, "muted", 1)
        HideWidgetTooltip()
    end)
    plusBtn:Hide()
    h._plusBtn = plusBtn

    -- "Quest Items" only, with Quest Tracker Pro: opens its quest item clean-up window.
    local cleanBtn = CreateFrame("Button", nil, h)
    cleanBtn:SetHeight(16)
    cleanBtn:SetPoint("RIGHT", h, "RIGHT", -2, 0)
    local cTxt = cleanBtn:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(cTxt, 10, "")
    cTxt:SetPoint("CENTER")
    cTxt:SetText(L("qtp_cleanup_btn"))
    Theme.PaintText(cTxt, "muted", 1)
    cleanBtn:SetWidth((cTxt:GetStringWidth() or 50) + 8)
    cleanBtn:SetScript("OnEnter", function(self)
        local ar, ag, ab = Theme.Accent()
        cTxt:SetTextColor(ar, ag, ab, 1)
        ShowWidgetTooltip(self, L("qtp_cleanup_btn"), L("qtp_cleanup_btn_tip"))
    end)
    cleanBtn:SetScript("OnLeave", function()
        Theme.PaintText(cTxt, "muted", 1)
        HideWidgetTooltip()
    end)
    cleanBtn:SetScript("OnClick", function()
        if ns.Companions then ns.Companions.OpenCleanup() end
    end)
    cleanBtn:Hide()
    h._cleanBtn = cleanBtn

    -- The divider line stops short of the clean-up button when it is shown.
    function h:SetCleanupShown(shown)
        cleanBtn:SetShown(shown)
        line:ClearAllPoints()
        line:SetPoint("LEFT", lbl, "RIGHT", 24, 0)
        if shown then
            line:SetPoint("RIGHT", cleanBtn, "LEFT", -6, 0)
        else
            line:SetPoint("RIGHT", h, "RIGHT", -2, 0)
        end
    end
    h:SetCleanupShown(false)

    pool[idx] = h
    return h
end

local function AcquireSectionHeader(idx)
    return AcquireHeaderFrom(_sectionHeaders, _content, idx)
end

local function AcquireStickyHeader(idx)
    return AcquireHeaderFrom(_stickyHeaders, _sticky, idx)
end

-------------------------------------------------------------------------------
--  Equipped Bags bar popup (0..4 + 5th/Reagent bag)
-------------------------------------------------------------------------------

-- Declared ahead: the bar's right-click handler refreshes the bar defined further down.
local UpdateBagsBar

-- True for a character with no bag in any of the four bag slots yet, usually a new one.
local function HasNoBags()
    for bag = 1, 4 do
        if (GetSlotsFn and GetSlotsFn(bag) or 0) > 0 then return false end
    end
    return true
end

-- A pulsing gold frame around a button, pointing a new character at where the first bag goes.
local function CreateHintGlow(owner, pad)
    local glow = CreateFrame("Frame", nil, owner)
    glow:SetPoint("TOPLEFT", owner, "TOPLEFT", -pad, pad)
    glow:SetPoint("BOTTOMRIGHT", owner, "BOTTOMRIGHT", pad, -pad)
    glow:SetFrameLevel(owner:GetFrameLevel() + 6)
    CreateInsetBorder(glow, 2, 1.00, 0.82, 0.25, 1)
    local pulse = glow:CreateAnimationGroup()
    pulse:SetLooping("BOUNCE")
    local fade = pulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0.2)
    fade:SetDuration(0.8)
    glow:SetScript("OnShow", function() pulse:Play() end)
    glow:SetScript("OnHide", function() pulse:Stop() end)
    glow:Hide()
    return glow
end

local _bagsBtnGlow

-- Lights the header's bags button while a bagless character has the bag bar closed.
local function UpdateFirstBagHint()
    local btn = _header and _header._buttons and _header._buttons.bagsBtn
    if not btn then return end
    if not _bagsBtnGlow then _bagsBtnGlow = CreateHintGlow(btn, 2) end
    _bagsBtnGlow:SetShown(HasNoBags() and not (_bagsBar and _bagsBar:IsShown()))
end

local function EnsureBagsBar()
    if _bagsBar then return _bagsBar end

    local bar = CreateFrame("Frame", "MonraBagEquippedBar", _frame)
    bar:SetHeight(54)
    -- Sits on the window's top edge like a tab, in the free middle between the two crests.
    bar:SetPoint("BOTTOM", _frame, "TOP", 0, -1)
    bar:SetFrameStrata("DIALOG")
    bar:Hide()
    -- Keeps the header button lit while the bar is open.
    bar:SetScript("OnShow", function()
        if _header then _header:UpdateButtons() end
        UpdateFirstBagHint()
    end)
    bar:SetScript("OnHide", function()
        if _header then _header:UpdateButtons() end
        UpdateFirstBagHint()
    end)
    Theme.ApplyWindowBackground(bar, 0.96)
    CreateInsetBorder(bar, 1, Theme.Accent())

    local function InteractBagSlot(self)
        if self._bagID == 0 then return end
        local invSlot = C_Container and C_Container.ContainerIDToInventoryID and C_Container.ContainerIDToInventoryID(self._bagID)
        if not invSlot then return end
        if CursorHasItem and CursorHasItem() and PutItemInBag then
            PutItemInBag(invSlot)
        elseif PickupBagFromSlot then
            PickupBagFromSlot(invSlot)
        end
    end

    bar._slots = {}
    for bagID = 0, 5 do
        local b = CreateFrame("Button", nil, bar)
        b:SetSize(36, 36)
        b._bagID = bagID
        local tex = b:CreateTexture(nil, "ARTWORK")
        tex:SetAllPoints(b)
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b._icon = tex
        b._border = Theme.PaintBorder(CreateInsetBorder(b, 1), "edge", 0.85)
        local size = b:CreateFontString(nil, "OVERLAY")
        Theme.SetFont(size, 10, "OUTLINE")
        size:SetPoint("BOTTOMRIGHT", -2, 2)
        b._size = size
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:RegisterForDrag("LeftButton")
        b:SetScript("OnClick", function(self, btn)
            if Header and Header.ClearActiveSearchFocus then
                Header.ClearActiveSearchFocus(false)
            end
            if btn == "RightButton" then
                if Data.ToggleBagHidden then Data.ToggleBagHidden(self._bagID) end
                UpdateBagsBar()
                BagWindow.Refresh()
                return
            end
            InteractBagSlot(self)
        end)
        b:SetScript("OnDragStart", InteractBagSlot)
        b:SetScript("OnReceiveDrag", function(self)
            if self._bagID == 0 then return end
            local invSlot = C_Container and C_Container.ContainerIDToInventoryID and C_Container.ContainerIDToInventoryID(self._bagID)
            if invSlot and CursorHasItem and CursorHasItem() and PutItemInBag then
                PutItemInBag(invSlot)
            end
        end)
        b:SetScript("OnEnter", function(self)
            if Slots.HighlightBag then Slots.HighlightBag(_buttons, self._bagID) end
            if self._glow and self._glow:IsShown() then
                ShowWidgetTooltip(self, L("no_bags_hint"))
                return
            end
            local name = Data.BagDisplayName(self._bagID)
            local num = GetSlotsFn and GetSlotsFn(self._bagID) or 0
            local title = name .. " (" .. num .. ")"
            if Data.IsBagHidden and Data.IsBagHidden(self._bagID) then
                title = title .. " [" .. L("bag_hidden_tag") .. "]"
            end
            ShowWidgetTooltip(self, title, L("bag_hide_tip"))
        end)
        b:SetScript("OnLeave", function()
            if Slots.HighlightBag then Slots.HighlightBag(_buttons, nil) end
            HideWidgetTooltip()
        end)
        if bagID == 1 then b._glow = CreateHintGlow(b, 2) end
        bar._slots[bagID] = b
    end

    -- Stands in for the empty bag slots of a character that has no bag yet.
    local hint = bar:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(hint, 11, "")
    hint:SetWidth(220)
    hint:SetJustifyH("LEFT")
    hint:SetTextColor(1.00, 0.86, 0.45, 1)
    hint:SetText(L("no_bags_hint"))
    hint:Hide()
    bar._hint = hint

    _bagsBar = bar
    return bar
end

function UpdateBagsBar()
    if not _bagsBar or not _bagsBar:IsShown() then return end
    local x = 10
    local count = 0
    -- Without any bag only the backpack and the first, glowing, slot show; the hint explains the rest.
    local noBags = HasNoBags()
    for bagID = 0, 5 do
        local btn = _bagsBar._slots[bagID]
        local num = GetSlotsFn and GetSlotsFn(bagID) or 0
        if btn._glow then btn._glow:SetShown(noBags) end
        if noBags and bagID >= 2 then
            btn:Hide()
        elseif bagID <= 4 or num > 0 or (FifthSlotFamily() or 0) ~= 0 then
            count = count + 1
            if bagID == 0 then
                btn._icon:SetTexture(133633)
            else
                local invSlot = C_Container and C_Container.ContainerIDToInventoryID and C_Container.ContainerIDToInventoryID(bagID)
                local tex = invSlot and GetInventoryItemTexture and GetInventoryItemTexture("player", invSlot)
                btn._icon:SetTexture(tex or 136511)
            end
            local isHidden = Data.IsBagHidden and Data.IsBagHidden(bagID)
            btn._icon:SetDesaturated(isHidden == true)
            btn._icon:SetAlpha(isHidden and 0.42 or 1)
            -- Used slots out of the bag's size; an empty bag slot stays blank.
            local free = num > 0 and GetFreeSlotsFn and GetFreeSlotsFn(bagID) or 0
            btn._size:SetText(num > 0 and ((num - free) .. "/" .. num) or "")
            btn:ClearAllPoints()
            btn:SetPoint("LEFT", _bagsBar, "LEFT", x, 0)
            btn:Show()
            x = x + 42
        else
            btn:Hide()
        end
    end
    local hint = _bagsBar._hint
    hint:SetShown(noBags)
    if noBags then
        hint:ClearAllPoints()
        hint:SetPoint("LEFT", _bagsBar, "LEFT", x + 2, 0)
        x = x + 2 + hint:GetWidth() + 6
    end
    _bagsBar:SetWidth(x + 4)
end

local function ToggleBagsBar()
    local bar = EnsureBagsBar()
    if bar:IsShown() then
        bar:Hide()
    else
        bar:Show()
        UpdateBagsBar()
    end
end

-------------------------------------------------------------------------------
--  Sort runner (supports All Items, OneBag, MultiBag + confirm prompt)
-------------------------------------------------------------------------------

local _sort = {
    active = false,
    pendingRefresh = false,
    token = 0,
    startedAt = 0,
    autoDone = false,
}

local function CanAutoSortNow()
    local conflicts = ns.Conflicts
    if conflicts and conflicts.Yields("bags.window") then return false end
    if (InCombatLockdown and InCombatLockdown()) or Data.IsAnyItemPanelOpen()
        or (CursorHasItem and CursorHasItem()) then
        return false
    end
    return true
end

-- In All Items view, skip Blizzard's full sort when no special/reagent bag can take
-- items from general bags and no partial stacks can consolidate.
local function NeedsAutoSort()
    local view = _sidebar and _sidebar:GetActiveView() or Data.VIEW_ALL
    if view ~= Data.VIEW_ALL then return true end

    local special = SpecialBags() or {}
    local specialFree, specialFamily = {}, {}
    local fifthFam = FifthSlotFamily() or 0
    local fifthFree = 0
    local partialTarget = {}

    local getItemInfo = C_Item.GetItemInfo
    local getItemFamily = C_Item.GetItemFamily

    for bag = 1, 5 do
        local isSpecial = (bag <= 4 and special[bag] == true)
        local isFifth = (bag == 5 and fifthFam ~= 0)
        if isSpecial or isFifth then
            local free, fam = 0, (isFifth and fifthFam or 0)
            if GetFreeSlotsFn then
                free, fam = GetFreeSlotsFn(bag)
            end
            free = free or 0
            fam = fam or (isFifth and fifthFam or 0)
            if isSpecial then
                specialFree[bag] = free
                specialFamily[bag] = fam
            else
                fifthFree = free
            end
            if free == 0 and GetSlotsFn and GetContainerItemInfoFn and getItemInfo then
                local num = GetSlotsFn(bag) or 0
                for slot = 1, num do
                    local info = GetContainerItemInfoFn(bag, slot)
                    if info and info.itemID and (info.stackCount or 1) > 0 then
                        local link = info.hyperlink or (GetLinkFn and GetLinkFn(bag, slot))
                        local maxStack = select(8, getItemInfo(link or info.itemID))
                        if maxStack and (info.stackCount or 1) < maxStack then
                            partialTarget[info.itemID] = bag
                        end
                    end
                end
            end
        end
    end

    local hasSpecialFam = next(specialFamily) ~= nil
    local seenPartial = {}
    for bag = 0, 4 do
        if not special[bag] then
            local num = GetSlotsFn and GetSlotsFn(bag) or 0
            for slot = 1, num do
                local info = GetContainerItemInfoFn and GetContainerItemInfoFn(bag, slot)
                if info and info.itemID then
                    local id = info.itemID
                    if partialTarget[id] then return true end
                    local link = info.hyperlink or (GetLinkFn and GetLinkFn(bag, slot))

                    if hasSpecialFam then
                        local itemFam = getItemFamily and getItemFamily(link or id)
                        if itemFam == nil then return true end
                        for sBag, sFam in pairs(specialFamily) do
                            if (specialFree[sBag] or 0) > 0 and HasBitOverlap(itemFam, sFam) then
                                return true
                            end
                        end
                    end

                    local name, maxStack, isReagent
                    if getItemInfo then
                        local n, _, _, _, _, _, _, ms, _, _, _, _, _, _, _, _, ir = getItemInfo(link or id)
                        name, maxStack, isReagent = n, ms, ir
                    end
                    if fifthFam ~= 0 and fifthFree > 0 then
                        if not name then return true end
                        if isReagent == true then return true end
                        local itemFam = getItemFamily and getItemFamily(link or id)
                        if itemFam and HasBitOverlap(itemFam, fifthFam) then return true end
                    end
                    if maxStack and (info.stackCount or 1) < maxStack then
                        local mKey = (Data.GetItemMergeKey(link) or tostring(id)) .. ":" .. (info.isBound and "1" or "0")
                        if seenPartial[mKey] then return true end
                        seenPartial[mKey] = true
                    end
                end
            end
        end
    end
    return false
end

local function FinishSort(token)
    if token ~= _sort.token then return end
    _sort.active = false
    local needRefresh = _sort.pendingRefresh
    _sort.pendingRefresh = false
    if not (needRefresh and _frame and _frame:IsShown()) then return end
    BagWindow.Refresh()
end

local function ScheduleSortSettle(delay)
    if not (C_Timer and C_Timer.After) then
        FinishSort(_sort.token)
        return
    end
    local token = _sort.token
    C_Timer.After(delay, function()
        FinishSort(token)
    end)
end

local function ExecutePhysicalSort(forceVisualRefresh, settleDelay)
    -- The bag bar runs right to left from the backpack, so "right to left" sorting
    -- fills the backpack first and leaves free slots in the last bags; new loot
    -- then goes the same way so it lands right after the sorted items.
    local fillBackpackFirst = Data.GetSetting("sortToBottom") ~= true
    if C_Container and C_Container.SetSortBagsRightToLeft then
        C_Container.SetSortBagsRightToLeft(fillBackpackFirst)
    elseif SetSortBagsRightToLeft then
        SetSortBagsRightToLeft(fillBackpackFirst)
    end
    if C_Container and C_Container.SetInsertItemsLeftToRight then
        C_Container.SetInsertItemsLeftToRight(not fillBackpackFirst)
    elseif SetInsertItemsLeftToRight then
        SetInsertItemsLeftToRight(not fillBackpackFirst)
    end
    _sort.token = _sort.token + 1
    _sort.active = true
    _sort.pendingRefresh = forceVisualRefresh == true
    _sort.startedAt = GetTime and GetTime() or 0
    if SortBagsFn then
        SortBagsFn()
    end
    -- SortBags moves slots across ticks and emits BAG_UPDATE_DELAYED; coalesce into one redraw.
    ScheduleSortSettle(settleDelay or 0.25)
end

-- Runs Blizzard's own sort once, the first time the bags open after login. It
-- is the one routine that moves ammo into quivers, herbs into herb bags and
-- reagents into the reagent bag, and it costs a single call.
local function MaybeAutoSort()
    if _sort.autoDone then return end
    if not CanAutoSortNow() then return end
    _sort.autoDone = true
    local function RunDeferredAutoSort()
        if not (_frame and _frame:IsShown()) or not CanAutoSortNow() then
            _sort.autoDone = false
            return
        end
        if not NeedsAutoSort() then return end
        ExecutePhysicalSort(false, 0.25)
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(0.08, RunDeferredAutoSort)
    else
        RunDeferredAutoSort()
    end
end

local function ShowBagSortMenu(anchor)
    if BagSorter and BagSorter.ShowSortMenu then
        BagSorter.ShowSortMenu(anchor, BagWindow.Refresh)
    end
end

local function RunSort()
    local hadVisualOrder = false
    local view = _sidebar and _sidebar:GetActiveView() or Data.VIEW_ALL
    if view == Data.VIEW_ALL then
        -- Reset manual category order for visual re-sort + consolidate stacks
        if ns.db and ns.db.visualOrder and next(ns.db.visualOrder) ~= nil then
            hadVisualOrder = true
            for k in pairs(ns.db.visualOrder) do ns.db.visualOrder[k] = nil end
        end
    end
    -- Fill herb, ammo, soul and reagent bags first, so the sort works on the final layout.
    ns.BagRouter.RunNow(function(moved)
        local useClient = (Data.GetSetting("useClientSorter") == true)
            or (Data.HasLockedSlots and Data.HasLockedSlots())
        if useClient and BagSorter and BagSorter.SortBags then
            BagSorter.SortBags(function() BagWindow.Refresh() end)
            return
        end
        local redraw = hadVisualOrder or moved > 0
        ExecutePhysicalSort(redraw, hadVisualOrder and 0.12 or 0.25)
    end)
end

-------------------------------------------------------------------------------
--  Search matching helper
-------------------------------------------------------------------------------

local function MatchesSearch(data, q, catName)
    return Search and Search.Matches(data, q, catName) or false
end

-------------------------------------------------------------------------------
--  Grid Layout Helpers
-------------------------------------------------------------------------------

-- One options table for every tile: UpdateItemSlot reads it right away and keeps none of it.
local _tileOpts = { isBank = false }

-- inSticky places the tile in the fixed strip above the scrolling grid.
local function PlaceItemTile(data, x, y, slotSize, catName, inSticky)
    local host = inSticky and _sticky or _content
    local parent = (inSticky and _stickyParents or _bagParents)[data.bag]
    if not parent then return end
    -- Combat only runs out of ready buttons; then a read-only tile stands in until it ends.
    local isPreview = false
    -- A still picture takes no secure buttons.
    local btn = not _picture and Slots.AcquireItemButton(parent, data.bag, data.slot, slotSize)
    if not btn then
        btn = Slots.AcquireDisplayButton(host, slotSize)
        isPreview = true
    end
    if not btn then return end
    Slots.PlaceButton(btn, host, x, y)
    _tileOpts.matchesSearch = MatchesSearch(data, _searchQuery, catName)
    Slots.UpdateItemSlot(btn, data, _tileOpts)
    if not _picture then Select.RegisterSlot(btn, data, false) end
    if isPreview then
        _previewButtons[#_previewButtons + 1] = btn
    else
        _buttons[#_buttons + 1] = btn
    end
end

local function BagFamily(bag)
    if bag == 0 then return 0 end
    if bag == 5 then
        local fifthFam = FifthSlotFamily and FifthSlotFamily() or 0
        if fifthFam ~= 0 then return fifthFam end
    end
    return GetFreeSlotsFn and select(2, GetFreeSlotsFn(bag)) or 0
end

local function PlaceEmptyTile(bag, slot, x, y, slotSize)
    local empty = Slots.AcquireEmptySlot(_content, slotSize)
    empty:ClearAllPoints()
    empty:SetPoint("TOPLEFT", _content, "TOPLEFT", x, y)
    if Slots.StyleEmptySlot then
        Slots.StyleEmptySlot(empty, BagFamily(bag))
    end
    Slots.SetEmptySlotTarget(empty, bag, slot)
    _emptySlots[#_emptySlots + 1] = empty
end

-------------------------------------------------------------------------------
--  Render views (All Items / OneBag / MultiBag)
-------------------------------------------------------------------------------

-- The free slots of the general bags as one block of empty plates, so the All Items view
-- reads as one full inventory grid; dropping an item on a plate puts it in that slot.
local function DrawFreeSlots(scan, cols, slotSize, spacing, y, hdrIdx)
    local taken = {}
    for _, d in ipairs(scan.allItems) do
        taken[d.bag * 1000 + d.slot] = true
    end
    local free = {}
    for bag = 0, 5 do
        if not (Data.IsBagHidden and Data.IsBagHidden(bag)) then
            -- Bags made for one kind of item are summarised in their section header instead.
            local general = bag == 0 or BagFamily(bag) == 0
            for slot = 1, general and scan.capPerBag[bag] or 0 do
                if not taken[bag * 1000 + slot] then free[#free + 1] = { bag, slot } end
            end
        end
    end
    local n = #free
    if n == 0 then return y end

    local hdr = AcquireSectionHeader(hdrIdx)
    local isCol = _collapsedSections.free == true
    hdr._chevron:SetCollapsed(isCol)
    hdr._label:SetText(L("free_slots_title", n))
    hdr._plusBtn:Hide()
    hdr:SetCleanupShown(false)
    hdr:SetScript("OnReceiveDrag", nil)
    hdr:SetScript("OnClick", function()
        _collapsedSections.free = not isCol
        BagWindow.Refresh()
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
    NoteRowTiles(n, cols)
    _snap:MarkRows(y, math.ceil(n / cols), slotSize + spacing)
    return y - math.ceil(n / cols) * (slotSize + spacing) - Data.SECTION_GAP
end

-- Free slots of the bags a section stands for (special bags, reagent bag), or nil for
-- every other section.
local function SectionFreeSlots(scan, cat)
    local free
    if cat.isSpecialBag then
        for bag = 1, 4 do
            if scan.specialBags and scan.specialBags[bag] and not (Data.IsBagHidden and Data.IsBagHidden(bag)) then
                free = (free or 0) + (scan.freePerBag[bag] or 0)
            end
        end
    elseif cat.isReagentBag and (scan.capPerBag[5] or 0) > 0 and not (Data.IsBagHidden and Data.IsBagHidden(5)) then
        free = scan.freePerBag[5] or 0
    end
    return free
end

local function RenderAllItemsView(scan, cols, slotSize, spacing, tradeKeys)
    local cats = Categories:GetCategories()
    local dc = ns.accountDB and ns.accountDB.disabledCategories
    local selectedCat = _sidebar and _sidebar:GetSelectedCategory()
    -- A category turned off in Settings while selected: show everything instead of nothing.
    if selectedCat and Categories:IsCategoryOff(cats[selectedCat], dc) then selectedCat = nil end
    local y = 0
    local hdrIdx = 0

    for ci, cat in ipairs(cats) do
        local matchesSelected = (selectedCat == nil) or (selectedCat == ci)
        local list = scan.byCategory[ci] or {}
        local isOff = Categories:IsCategoryOff(cat, dc)
        local isPinnedCat = cat.isPinned == true

        -- Pinned items live in the fixed strip above the grid.
        local skip = not matchesSelected or isPinnedCat
        if isOff then skip = true end
        if #list == 0 and not isPinnedCat and not cat.isUserCreated and selectedCat ~= ci then skip = true end

        if not skip then
            local work = {}
            for _, item in ipairs(list) do
                if not tradeKeys[item.bag * 1000 + item.slot] then work[#work + 1] = item end
            end
            table.sort(work, Data.VisualSortCompare)
            Data.ApplySavedOrder(ci, work)
            local displayList = Data.MergeDuplicates(work)

            -- If searching and no items match in this category, skip unless Pinned with items
            local anyMatch = (_searchQuery == "")
            if not anyMatch then
                for _, d in ipairs(displayList) do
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
                local free = SectionFreeSlots(scan, cat)
                hdr._label:SetText(cat.name .. " (" .. tostring(#displayList) .. ")"
                    .. (free and (" - " .. L("free_slots", free)) or ""))
                hdr:ClearAllPoints()
                hdr:SetPoint("TOPLEFT", _content, "TOPLEFT", 0, y)
                hdr:SetPoint("TOPRIGHT", _content, "TOPRIGHT", 0, y)

                -- Junk too: quest items no quest needs any more are sorted there.
                hdr:SetCleanupShown((cat._defaultName == "Quest Items" or cat.isJunk)
                    and ns.Companions ~= nil and ns.Companions.CanOpenCleanup())

                -- Custom categories get a '+' tile in their grid instead, so the caption skips it.
                local canPlus = (cat.isJunk or Categories:CanAssignToCategory(ci)) and not cat.isUserCreated
                hdr._plusBtn:SetShown(canPlus and not isCol)
                if canPlus then
                    hdr._plusBtn:SetScript("OnClick", function()
                        Select.EnterAssignSelectMode(ci)
                    end)
                end

                hdr:SetScript("OnClick", function(_, button)
                    if Header and Header.ClearActiveSearchFocus then
                        Header.ClearActiveSearchFocus(false)
                    end
                    if CursorHasItem and CursorHasItem() then
                        if Select.HandleCursorDropOnCategory(ci) then return end
                    end
                    _collapsedSections[key] = not isCol
                    BagWindow.Refresh()
                end)
                hdr:SetScript("OnReceiveDrag", function()
                    Select.HandleCursorDropOnCategory(ci)
                end)
                hdr:Show()
                _snap:Mark(y)
                y = y - Data.SECTION_STEP

                if not isCol then
                    local tileCount = #displayList
                    for idx, data in ipairs(displayList) do
                        local col = (idx - 1) % cols
                        local row = math.floor((idx - 1) / cols)
                        PlaceItemTile(data, col * (slotSize + spacing), y - row * (slotSize + spacing), slotSize, cat.name)
                    end

                    -- Append '+' interactive tile for custom categories
                    if cat.isUserCreated then
                        local pIdx = tileCount + 1
                        local col = (pIdx - 1) % cols
                        local row = math.floor((pIdx - 1) / cols)
                        local plus = Select.AcquirePlusButton(_content, slotSize, "assign", ci)
                        plus:ClearAllPoints()
                        plus:SetPoint("TOPLEFT", _content, "TOPLEFT", col * (slotSize + spacing), y - row * (slotSize + spacing))
                        _plusButtons[#_plusButtons + 1] = plus
                        tileCount = pIdx
                    end

                    NoteRowTiles(tileCount, cols)
                    local rows = math.max(1, math.ceil(tileCount / cols))
                    _snap:MarkRows(y, rows, slotSize + spacing)
                    y = y - rows * (slotSize + spacing) - Data.SECTION_GAP
                end
            end
        end
    end

    if selectedCat == nil and _searchQuery == "" then
        -- As wide as the sections above, so the free plates never widen the fitted window.
        local freeCols = math.max(math.min(cols, FIT_MIN_COLS), _fit.usedCols)
        y = DrawFreeSlots(scan, freeCols, slotSize, spacing, y, hdrIdx + 1)
    end
    return math.abs(y)
end

-- Mage water/food or Warlock healthstones the trade highlight marks, keyed by bag*1000+slot.
local function CollectTradeOffers(scan)
    local list, keys = {}, {}
    if not Data.IsItemPanelOpen("trade") then return list, keys end
    for _, d in ipairs(scan.allItems) do
        if Data.GetTradeHighlightColor(d, false, false) then
            list[#list + 1] = d
            keys[d.bag * 1000 + d.slot] = true
        end
    end
    return list, keys
end

local function PinnedCategoryIndex()
    for ci, c in ipairs(Categories:GetCategories()) do
        if c.isPinned then return ci, c.name end
    end
    return nil, L("cat_pinned")
end

-- One section of the fixed strip. Never collapses: the strip exists so these stay in view.
local function DrawStickySection(hdrIdx, y, title, items, tileSize, cols, spacing, pinCi, withPlus)
    local hdr = AcquireStickyHeader(hdrIdx)
    hdr._chevron:SetCollapsed(false)
    hdr._label:SetText(title .. " (" .. tostring(#items) .. ")")
    -- The '+' tile below already starts pinning; a second '+' in the caption would only repeat it.
    hdr._plusBtn:Hide()
    local function DropOnPinned()
        if pinCi and CursorHasItem and CursorHasItem() then Select.HandleCursorDropOnCategory(pinCi) end
    end
    hdr:SetScript("OnClick", DropOnPinned)
    hdr:SetScript("OnReceiveDrag", DropOnPinned)
    hdr:ClearAllPoints()
    hdr:SetPoint("TOPLEFT", _sticky, "TOPLEFT", 0, y)
    hdr:SetPoint("TOPRIGHT", _sticky, "TOPRIGHT", 0, y)
    hdr:Show()
    y = y - Data.SECTION_STEP

    local tileCount = #items
    for idx, data in ipairs(items) do
        local col = (idx - 1) % cols
        local row = math.floor((idx - 1) / cols)
        PlaceItemTile(data, col * (tileSize + spacing), y - row * (tileSize + spacing), tileSize, title, true)
    end
    if withPlus then
        tileCount = tileCount + 1
        local col = (tileCount - 1) % cols
        local row = math.floor((tileCount - 1) / cols)
        local plus = Select.AcquirePlusButton(_sticky, tileSize, "pin", pinCi)
        plus:ClearAllPoints()
        plus:SetPoint("TOPLEFT", _sticky, "TOPLEFT", col * (tileSize + spacing), y - row * (tileSize + spacing))
        _plusButtons[#_plusButtons + 1] = plus
    end
    local shownCols = math.min(cols, tileCount)
    _fit.stickyW = math.max(_fit.stickyW, shownCols * (tileSize + spacing) - spacing)
    local rows = math.max(1, math.ceil(tileCount / cols))
    return y - rows * (tileSize + spacing) - Data.SECTION_GAP
end

-- Trade offers first, then pinned items, just a little larger than the grid tiles.
-- Returns the strip height (0 when there is nothing to show).
local function RenderStickyStrip(scan, view, gridW, slotSize, spacing, tradeList, tradeKeys)
    local tileSize = math.min(56, slotSize + 4)
    local cols = math.max(1, math.floor((gridW + spacing) / (tileSize + spacing)))
    local y, hdrIdx = 0, 0

    if #tradeList > 0 then
        local work = {}
        for i, d in ipairs(tradeList) do work[i] = d end
        table.sort(work, Data.VisualSortCompare)
        hdrIdx = hdrIdx + 1
        y = DrawStickySection(hdrIdx, y, L("trade_offers"), Data.MergeDuplicates(work), tileSize, cols, spacing,
            nil, false)
    end

    local plainOneBag = view == Data.VIEW_ONEBAG and Data.GetSetting("oneBagPlain") == true
    if not plainOneBag then
        local work = {}
        for _, d in ipairs(scan.pinnedItems or {}) do
            if not tradeKeys[d.bag * 1000 + d.slot] then work[#work + 1] = d end
        end
        -- Outside All Items there is no '+' tile, so an empty section would be noise.
        if #work > 0 or view == Data.VIEW_ALL then
            table.sort(work, Data.VisualSortCompare)
            local pinCi, pinTitle = PinnedCategoryIndex()
            if pinCi then Data.ApplySavedOrder(pinCi, work) end
            local withPlus = pinCi ~= nil and view == Data.VIEW_ALL
            hdrIdx = hdrIdx + 1
            y = DrawStickySection(hdrIdx, y, pinTitle, Data.MergeDuplicates(work), tileSize, cols, spacing,
                pinCi, withPlus)
        end
    end
    return math.abs(y)
end

local function RenderOneBagView(scan, cols, slotSize, spacing)
    local slotByKey = {}
    for _, d in ipairs(scan.allItems) do
        slotByKey[d.bag * 1000 + d.slot] = d
    end

    -- Merges identical stacks inside one range. The merged tile stays at the
    -- position of its first stack; the absorbed slots are left out of the grid.
    local function MergedByKey(bags)
        local ordered = {}
        for _, bag in ipairs(bags) do
            if not (Data.IsBagHidden and Data.IsBagHidden(bag)) then
                for slot = 1, scan.capPerBag[bag] or 0 do
                    local data = slotByKey[bag * 1000 + slot]
                    if data then ordered[#ordered + 1] = data end
                end
            end
        end
        local byKey = {}
        for _, data in ipairs(Data.MergeDuplicates(ordered)) do
            byKey[data.bag * 1000 + data.slot] = data
        end
        return byKey
    end

    local function DrawBagRange(bags, startY)
        local cursor = 0
        local shown = MergedByKey(bags)
        for _, bag in ipairs(bags) do
            if not (Data.IsBagHidden and Data.IsBagHidden(bag)) then
                local num = scan.capPerBag[bag] or 0
                for slot = 1, num do
                    local key = bag * 1000 + slot
                    local isItem = slotByKey[key] ~= nil
                    local data = shown[key]
                    if data or not isItem then
                        cursor = cursor + 1
                        local col = (cursor - 1) % cols
                        local row = math.floor((cursor - 1) / cols)
                        local x = col * (slotSize + spacing)
                        local yy = startY - row * (slotSize + spacing)
                        if data then
                            PlaceItemTile(data, x, yy, slotSize, nil)
                        else
                            PlaceEmptyTile(bag, slot, x, yy, slotSize)
                        end
                    end
                end
            end
        end
        NoteRowTiles(cursor, cols)
        local rows = math.max(1, math.ceil(cursor / cols))
        _snap:MarkRows(startY, rows, slotSize + spacing)
        return startY - rows * (slotSize + spacing) - Data.SECTION_GAP
    end

    local hdrIdx = 0
    local y = 0

    local function DrawSection(bags, title)
        if title then
            hdrIdx = hdrIdx + 1
            local hdr = AcquireSectionHeader(hdrIdx)
            hdr._chevron:SetCollapsed(false)
            hdr._label:SetText(title)
            hdr._plusBtn:Hide()
            -- Headers are pooled; drop the collapse handlers of other views.
            hdr:SetScript("OnClick", nil)
            hdr:SetScript("OnReceiveDrag", nil)
            hdr:ClearAllPoints()
            hdr:SetPoint("TOPLEFT", _content, "TOPLEFT", 0, y)
            hdr:SetPoint("TOPRIGHT", _content, "TOPRIGHT", 0, y)
            hdr:Show()
            _snap:Mark(y)
            y = y - Data.SECTION_STEP
        end
        y = DrawBagRange(bags, y)
    end

    -- Plain OneBag: every shown bag in bag order as one grid, like the game's combined bag.
    if Data.GetSetting("oneBagPlain") == true then
        local all = {}
        for bag = 0, 5 do
            if (scan.capPerBag[bag] or 0) > 0 and not (Data.IsBagHidden and Data.IsBagHidden(bag)) then
                all[#all + 1] = bag
            end
        end
        if #all > 0 then DrawSection(all, nil) end
        return math.abs(y)
    end

    -- Quivers, ammo pouches and profession bags always get a section of their
    -- own, so what belongs in them is never mixed into the general grid.
    local special = scan.specialBags or {}
    local main = {}
    if not (Data.IsBagHidden and Data.IsBagHidden(0)) then main[#main + 1] = 0 end
    for bag = 1, 4 do
        if not special[bag] and not (Data.IsBagHidden and Data.IsBagHidden(bag)) then
            main[#main + 1] = bag
        end
    end
    if not (Data.IsBagHidden and Data.IsBagHidden(5)) then
        main[#main + 1] = 5
    end
    if #main > 0 then
        DrawSection(main, nil)
    end

    for bag = 1, 4 do
        if special[bag] and (scan.capPerBag[bag] or 0) > 0
            and not (Data.IsBagHidden and Data.IsBagHidden(bag)) then
            DrawSection({ bag }, Data.BagDisplayName(bag))
        end
    end
    return math.abs(y)
end

local function RenderMultiBagView(scan, cols, slotSize, spacing)
    local slotByKey = {}
    for _, d in ipairs(scan.allItems) do
        slotByKey[d.bag * 1000 + d.slot] = d
    end

    local y = 0
    local hdrIdx = 0
    for bag = 0, 5 do
        local num = scan.capPerBag[bag] or 0
        if num > 0 and not (Data.IsBagHidden and Data.IsBagHidden(bag)) then
            hdrIdx = hdrIdx + 1
            local hdr = AcquireSectionHeader(hdrIdx)
            local isCol = _collapsedSections["bag_" .. bag] == true
            local free = scan.freePerBag[bag] or 0
            hdr._chevron:SetCollapsed(isCol)
            -- Used / total, the same way round as the count above the grid.
            hdr._label:SetText(string.format("%s (%d / %d)", Data.BagDisplayName(bag), num - free, num))
            hdr._plusBtn:Hide()
            hdr:SetScript("OnReceiveDrag", nil)
            hdr:ClearAllPoints()
            hdr:SetPoint("TOPLEFT", _content, "TOPLEFT", 0, y)
            hdr:SetPoint("TOPRIGHT", _content, "TOPRIGHT", 0, y)
            hdr:SetScript("OnClick", function()
                if Header and Header.ClearActiveSearchFocus then
                    Header.ClearActiveSearchFocus(false)
                end
                _collapsedSections["bag_" .. bag] = not isCol
                BagWindow.Refresh()
            end)
            hdr:Show()
            _snap:Mark(y)
            y = y - Data.SECTION_STEP

            if not isCol then
                for slot = 1, num do
                    local col = (slot - 1) % cols
                    local row = math.floor((slot - 1) / cols)
                    local x = col * (slotSize + spacing)
                    local yy = y - row * (slotSize + spacing)
                    local data = slotByKey[bag * 1000 + slot]
                    if data then
                        PlaceItemTile(data, x, yy, slotSize, nil)
                    else
                        PlaceEmptyTile(bag, slot, x, yy, slotSize)
                    end
                end
                NoteRowTiles(num, cols)
                local rows = math.ceil(num / cols)
                _snap:MarkRows(y, rows, slotSize + spacing)
                y = y - rows * (slotSize + spacing) - Data.SECTION_GAP
            end
        end
    end
    return math.abs(y)
end

-------------------------------------------------------------------------------
--  Ensure main Bag frame & layout
-------------------------------------------------------------------------------

local function EnsureFrame()
    if _frame then return _frame end

    Data.Metrics(Theme.Canvas())
    local f = CreateFrame("Frame", "MonraBagFrame", UIParent)
    f:SetSize(640, 520)
    if not RestoreWindowPos(f, "bagPos") then
        f:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -40, 72)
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
        SaveWindowPos(self, "bagPos")
        ns.KeepCompanionsClearOfBag()
    end)
    f:Hide()

    Theme.ApplyWindowBackground(f)
    Theme.CreateWindowSeam(f)

    -- Create secure bag parent ID carriers
    for bagID = 0, 5 do
        local carrier = CreateFrame("Frame", nil, f)
        carrier:SetID(bagID)
        carrier:SetAllPoints(f)
        _bagParents[bagID] = carrier
    end

    _header = Header.Create(f, {
        isBank = false,
        title = L("inventory"),
        onClose = function() f:Hide() end,
        onSort = RunSort,
        onSortRightClick = ShowBagSortMenu,
        onRefresh = function() BagWindow.Refresh() end,
        onSearchChanged = function(txt)
            _searchQuery = txt or ""
            BagWindow.Refresh(true)
        end,
        onToggleBagsBar = ToggleBagsBar,
        isBagsBarOpen = function() return _bagsBar ~= nil and _bagsBar:IsShown() end,
    })

    _footer = Footer.Create(f, {
        isBank = false,
        showValue = "bags",
        resize = {
            minCols = MIN_COLS, maxCols = MAX_COLS, minH = 280,
            step = function() return (Data.SLOT_SIZE) + (Data.SLOT_SPACING) end,
            -- The fitted window can show fewer columns than saved: start from what is on screen.
            getCols = function()
                local spacing = Data.SLOT_SPACING
                local pitch = (Data.SLOT_SIZE) + spacing
                return math.floor(((_lastGridW or 0) + spacing) / pitch + 0.5)
            end,
            getHeight = function() return math.floor(f:GetHeight() + 0.5) end,
            maxHeight = function() return MaxWindowHeight(f:GetScale()) end,
            apply = function(cols, h)
                if not ns.db then return end
                ns.db.bagColumns, ns.db.bagHeight = cols, h
                BagWindow.Refresh()
            end,
            finish = function()
                if ns.db then ns.db.bagHeight = math.floor(f:GetHeight() + 0.5) end
                BagWindow.Refresh()
                SaveWindowPos(f, "bagPos")
                ns.KeepCompanionsClearOfBag()
            end,
        },
    })

    _sidebar = Sidebar.Create(f, {
        collapsedKey = "sidebarCollapsed",
        isBank = false,
        onViewChanged = function() BagWindow.Refresh() end,
        onSelectCategory = function() BagWindow.Refresh() end,
        onRefresh = function() BagWindow.Refresh() end,
    })

    _header:AttachSidebar(_sidebar)
    _footer:AttachSidebar(_sidebar)
    -- The footer's slot-framed button opens the bank (or its snapshot away from a banker).
    local bankBtn = ns.Header.MakeIconButton(f, TEX_BANK_ICON, 22, ToggleBankView, L("bank"))
    _footer:DockSlotButton(bankBtn)
    _footer:EnableAmmo()

    _sticky = CreateFrame("Frame", nil, f)
    _sticky:SetPoint("TOPLEFT", _sidebar, "TOPRIGHT", 10, -Data.GridTopInset())
    _sticky:SetSize(380, 1)
    _sticky:Hide()
    for bagID = 0, 5 do
        local carrier = CreateFrame("Frame", nil, _sticky)
        carrier:SetID(bagID)
        carrier:SetAllPoints(_sticky)
        _stickyParents[bagID] = carrier
    end

    _snap = ScrollSnap.Create(f, 380)
    _snap.viewport:SetPoint("TOPLEFT", _sidebar, "TOPRIGHT", 10, -Data.GridTopInset())
    _snap.viewport:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, Data.FOOTER_H + 8)
    _content = _snap.content
    -- Item buttons must live under the scroll child to be clipped and scrolled with the wheel.
    for _, carrier in pairs(_bagParents) do
        carrier:SetParent(_content)
        carrier:ClearAllPoints()
        carrier:SetAllPoints(_content)
    end

    -- Hold defer while mouse hovers bag slots so items don't jump under cursor
    f:HookScript("OnEnter", function()
        Data.Hold.Set("bags")
    end)
    f:HookScript("OnLeave", function(self)
        if MouseIsOver and not MouseIsOver(self) then
            Data.Hold.Release()
        end
    end)

    f:SetScript("OnShow", function(self)
        Data.BeginBagViewing()
        SettleWindowPos(self, "bagPos")
        MaybeAutoSort()
        if Data.HasPanelStateChangedSincePaint() or _dirty then
            BagWindow.Refresh()
        else
            _header:UpdateButtons()
            _footer:UpdateMoney()
            _footer:UpdateCurrencies()
            _footer:UpdateValue()
        end
        ns.KeepCompanionsClearOfBag()
    end)

    f:SetScript("OnHide", function()
        -- Every opening starts without a search. The window is hidden by now, so clearing it
        -- only marks the grid for a refresh on the next opening.
        _header:ClearSearch()
        Data.MarkAllItemsSeen()
        _footer:StopResize()
        _fit.w = nil
        Data.ClearUnmergedLinks()
        Data.ClearAutoOpened()
        Sidebar.CloseMenus()
        if not (ns.BankWindow and ns.BankWindow.IsOpen and ns.BankWindow.IsOpen()) then
            Select.ExitMode()
        end
        if _bagsBar then _bagsBar:Hide() end
        Data.Hold.Release()
        if BagSorter and BagSorter.Stop then BagSorter.Stop() end
        _sort.active = false
        _sort.pendingRefresh = false
        _sort.token = _sort.token + 1
        _dirty = true
        ReleaseGridWidgets(_frame)
    end)

    RegisterEscapeClose(f)
    Theme.OnRestyle(function()
        Theme.ApplyWindowBackground(f)
    end)

    _frame = f
    return f
end

-------------------------------------------------------------------------------
--  Public Refresh & Controls
-------------------------------------------------------------------------------

function BagWindow.UpdateButtonStates()
    if not (_frame and _frame:IsShown()) then return end
    for _, btn in ipairs(_buttons) do
        Slots.UpdateButtonCooldown(btn)
    end
    for _, btn in ipairs(_previewButtons) do
        Slots.UpdateButtonCooldown(btn)
    end
end

function BagWindow.UpdateButtonLock(bag, slot)
    if _frame and _frame:IsShown() then
        Slots.UpdateButtonLocks(_buttons, bag, slot)
        Slots.UpdateButtonLocks(_previewButtons, bag, slot)
    end
end

-- An open window only needs a new layout when combat left it dirty (bags changed, or read-only
-- preview tiles stand in for secure buttons); a fight with nothing changed costs no rebuild.
function BagWindow.OnCombatEnded()
    if not _frame then return end
    if _frame:IsShown() then
        if _dirty or #_previewButtons > 0 then BagWindow.Refresh() end
    elseif #_buttons > 0 or #_previewButtons > 0 then
        ReleaseGridWidgets(_frame)
    end
end

-- The configured grid narrowed to the widest row the views drew, but never below
-- FIT_MIN_COLS. A grip drag shows the full grid and keeps that width until the
-- window closes, so letting go never pulls the edge back in.
local function FittedGridW(gridW, cols, slotSize, spacing)
    if _frame._resizing then
        _fit.fullW, _fit.w = gridW, gridW
        return gridW
    end
    local usedCols = math.max(math.min(cols, FIT_MIN_COLS), _fit.usedCols)
    local w = math.min(gridW, math.max(usedCols * (slotSize + spacing) - spacing, _fit.stickyW))
    if _fit.fullW ~= gridW or not _fit.w then
        _fit.fullW, _fit.w = gridW, w
    elseif w > _fit.w then
        _fit.w = w
    end
    return _fit.w
end

-- `keepTiles`: only the search text changed, so the items are the ones already on screen.
function BagWindow.Refresh(keepTiles)
    if not _frame or not _frame:IsShown() then
        _dirty = true
        return
    end

    local ownScale = Data.GetSetting("bagScale") or 1.0
    local scale = ns.SetWindowScale(_frame, ownScale)

    local cols = math.max(MIN_COLS, math.min(MAX_COLS, Data.GetSetting("bagColumns") or 12))
    local slotSize = Data.SLOT_SIZE
    local spacing = Data.SLOT_SPACING
    local gridW = cols * slotSize + (cols - 1) * spacing

    -- A grip drag or typing in the search box lays out the same items: skip the bag scan and
    -- the repaint so both stay smooth. A dirty window has to start over.
    local relayout = _frame._resizing or (keepTiles == true and not _dirty)
    _tileOpts.relayout = relayout
    local scan = (relayout and _lastScan) or Data.ScanBags({ onlyReagent = false })
    _lastScan = scan
    -- A bigger bag equipped since the last refresh needs its buttons made before a fight starts.
    Slots.PreWarmItemButtons(Data.ButtonPoolTarget(), _frame)

    local inCombat = InCombatLockdown and InCombatLockdown()
    -- Stay dirty while showing read-only combat preview tiles so PLAYER_REGEN_ENABLED
    -- replaces them with secure ContainerFrameItemButtonTemplate slots.
    _dirty = inCombat == true
    ReleaseGridWidgets(nil)

    _sidebar:Rebuild(scan.counts, scan.totalItems)
    local sbW = _sidebar:GetWidthPx()

    _content:SetWidth(gridW)
    _sticky:SetWidth(gridW)

    local view = _sidebar:GetActiveView() or Data.VIEW_ALL
    local tradeList, tradeKeys = CollectTradeOffers(scan)
    _fit.usedCols, _fit.stickyW = 0, 0
    local stickyH = RenderStickyStrip(scan, view, gridW, slotSize, spacing, tradeList, tradeKeys)
    -- A huge pinned list may not fit even in the tallest window: clip it so one grid row stays.
    local maxStickyH = MaxWindowHeight(scale) - Data.HEADER_H - Data.FOOTER_H - 22 - 24 - (slotSize + spacing)
    _sticky:SetClipsChildren(stickyH > maxStickyH)
    stickyH = math.max(0, math.min(stickyH, maxStickyH))
    _sticky:SetHeight(math.max(1, stickyH))
    _sticky:SetShown(stickyH > 0)
    _snap.viewport:SetPoint("TOPLEFT", _sidebar, "TOPRIGHT", 10, -Data.GridTopInset() - stickyH)

    local contentH
    _snap:Begin()
    if view == Data.VIEW_ONEBAG then
        contentH = RenderOneBagView(scan, cols, slotSize, spacing)
    elseif view == Data.VIEW_MULTIBAG then
        contentH = RenderMultiBagView(scan, cols, slotSize, spacing)
    else
        contentH = RenderAllItemsView(scan, cols, slotSize, spacing, tradeKeys)
    end

    local fitW = FittedGridW(gridW, cols, slotSize, spacing)
    if _searchQuery == "" then
        _searchSize = nil
    elseif not _searchSize and _lastGridW and _lastWinH then
        _searchSize = { w = _lastGridW, h = _lastWinH }
    end
    -- A grip drag is the player sizing the window by hand: that size wins and becomes the floor.
    local holdSearchSize = _searchSize ~= nil and not _frame._resizing
    if holdSearchSize then fitW = math.min(gridW, math.max(fitW, _searchSize.w)) end
    _content:SetWidth(fitW)
    _sticky:SetWidth(fitW)

    local winW = sbW + fitW + 24
    local maxH = MaxWindowHeight(scale)
    local winH
    if Data.GetSetting("autoSize") == true then
        local desiredH = Data.HEADER_H + Data.FOOTER_H + stickyH + contentH + 22
        winH = math.max(280, math.min(maxH, desiredH))
    else
        winH = math.max(280, math.min(maxH, Data.GetSetting("bagHeight") or 520))
    end
    -- Grow the window so the whole fixed strip fits with at least two grid rows below it.
    local stickyFitH = Data.HEADER_H + Data.FOOTER_H + stickyH + 24 + 2 * (slotSize + spacing) + 22
    winH = math.max(winH, math.min(maxH, stickyFitH))
    if holdSearchSize then
        winH = math.min(maxH, math.max(winH, _searchSize.h))
    elseif _searchSize then
        _searchSize.w, _searchSize.h = fitW, winH
    end
    _lastGridW = fitW
    _lastWinH = winH
    _frame:SetSize(winW, winH)
    ns.SetWindowScale(_frame, ownScale) -- the new size may no longer fit the screen
    -- A wider or taller window must not grow over the bank.
    ns.KeepCompanionsClearOfBag()
    -- Keeps the view on a whole row inside the new content after sections collapse, items
    -- leave, or the window changes height.
    _snap:Finish(contentH, ScrollSnap.GridViewHeight(winH, stickyH))
    Slots.HideStaleButtons()

    _header:UpdateButtons()
    if _header._sub then
        local used, all = 0, 0
        for bag, n in pairs(scan.capPerBag or {}) do
            all, used = all + n, used + n - (scan.freePerBag[bag] or 0)
        end
        _header._sub:SetText(L("slots_used", used, all))
    end
    _footer:UpdateMoney()
    _footer:UpdateCurrencies()
    _footer:UpdateSlotCounts(scan.mainFree, scan.mainTotal, scan.reagFree, scan.reagTotal)
    _footer:UpdateValue()
    UpdateBagsBar()
    UpdateFirstBagHint()
end

-------------------------------------------------------------------------------
--  A still picture of the window (the settings cards)
-------------------------------------------------------------------------------

local function IgnoreMouse(frame)
    if frame.EnableMouse then frame:EnableMouse(false) end
    if frame.EnableMouseWheel then frame:EnableMouseWheel(false) end
    for _, child in ipairs({ frame:GetChildren() }) do IgnoreMouse(child) end
end

local function Nothing() end

-- The window's own header, sidebar, footer and view renderers, drawn into `f`; returns its size.
local function DrawPicture(f, view)
    Theme.ApplyWindowBackground(f)
    Theme.CreateWindowSeam(f)
    local header = Header.Create(f, {
        isBank = false, title = L("inventory"), onClose = Nothing, onSort = Nothing, onSortRightClick = Nothing,
        onRefresh = Nothing, onSearchChanged = Nothing, onToggleBagsBar = Nothing,
        isBagsBarOpen = function() return false end,
    })
    local footer = Footer.Create(f, {
        isBank = false, showValue = "bags",
        resize = { minCols = MIN_COLS, maxCols = MAX_COLS, minH = 280, step = Nothing, getCols = Nothing,
            getHeight = Nothing, maxHeight = Nothing, apply = Nothing, finish = Nothing },
    })
    _sidebar = Sidebar.Create(f, {
        collapsedKey = "sidebarCollapsed", isBank = false,
        onViewChanged = Nothing, onSelectCategory = Nothing, onRefresh = Nothing,
    })
    header:AttachSidebar(_sidebar)
    footer:AttachSidebar(_sidebar)
    footer:DockSlotButton(ns.Header.MakeIconButton(f, TEX_BANK_ICON, 22, Nothing, L("bank")))
    footer:EnableAmmo()

    _sticky = CreateFrame("Frame", nil, f)
    _sticky:SetPoint("TOPLEFT", _sidebar, "TOPRIGHT", 10, -Data.GridTopInset())
    _snap = ScrollSnap.Create(f, 380)
    _content = _snap.content
    for bagID = 0, 5 do
        local carrier = CreateFrame("Frame", nil, _content)
        carrier:SetID(bagID)
        carrier:SetAllPoints(_content)
        _bagParents[bagID] = carrier
        local stickyCarrier = CreateFrame("Frame", nil, _sticky)
        stickyCarrier:SetID(bagID)
        stickyCarrier:SetAllPoints(_sticky)
        _stickyParents[bagID] = stickyCarrier
    end

    local cols = math.max(MIN_COLS, math.min(MAX_COLS, Data.GetSetting("bagColumns") or 12))
    local slotSize, spacing = Data.SLOT_SIZE, Data.SLOT_SPACING
    local gridW = cols * slotSize + (cols - 1) * spacing
    _tileOpts.relayout = false
    local scan = Data.ScanBags({ onlyReagent = false, scope = "picture" })
    _sidebar:SetActiveView(view)
    _sidebar:Rebuild(scan.counts, scan.totalItems)
    _content:SetWidth(gridW)
    _sticky:SetWidth(gridW)

    local stickyH = RenderStickyStrip(scan, view, gridW, slotSize, spacing, {}, {})
    _sticky:SetHeight(math.max(1, stickyH))
    _sticky:SetShown(stickyH > 0)
    _snap.viewport:SetPoint("TOPLEFT", _sidebar, "TOPRIGHT", 10, -Data.GridTopInset() - stickyH)
    _snap.viewport:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, Data.FOOTER_H + 8)

    _snap:Begin()
    local contentH
    if view == Data.VIEW_ONEBAG then
        contentH = RenderOneBagView(scan, cols, slotSize, spacing)
    elseif view == Data.VIEW_MULTIBAG then
        contentH = RenderMultiBagView(scan, cols, slotSize, spacing)
    else
        contentH = RenderAllItemsView(scan, cols, slotSize, spacing, {})
    end
    local fitW = FittedGridW(gridW, cols, slotSize, spacing)
    _content:SetWidth(fitW)
    _sticky:SetWidth(fitW)

    local w = _sidebar:GetWidthPx() + fitW + 24
    local h = math.max(280, math.min(MaxWindowHeight(1), Data.HEADER_H + Data.FOOTER_H + stickyH + contentH + 22))
    f:SetSize(w, h)
    _snap:Finish(contentH, ScrollSnap.GridViewHeight(h, stickyH))
    header:UpdateButtons()
    footer:UpdateMoney()
    footer:UpdateCurrencies()
    footer:UpdateSlotCounts(scan.mainFree, scan.mainTotal, scan.reagFree, scan.reagTotal)
    footer:UpdateValue()
    return w, h
end

-- A still copy of the bag window in `parent`, scaled to `width`, showing the player's bags. opts: view (a
-- Data.VIEW_*), plain (OneBag without its sections), theme (a theme to keep; nil follows the current one),
-- maxHeight (the picture shrinks to stay under it).
-- Returns the frame and its height as seen by `parent`.
function BagWindow.Picture(parent, width, opts)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(640, 520)

    -- The renderers draw into the module's window state: lend it a fresh one, then give it back.
    local live = { _frame, _content, _sticky, _snap, _sidebar, _bagParents, _stickyParents, _stickyHeaders,
        _sectionHeaders, _buttons, _previewButtons, _emptySlots, _plusButtons, _collapsedSections, _searchQuery,
        _fit }
    _frame, _bagParents, _stickyParents, _stickyHeaders, _sectionHeaders = f, {}, {}, {}, {}
    _buttons, _previewButtons, _emptySlots, _plusButtons, _collapsedSections = {}, {}, {}, {}, {}
    _searchQuery, _fit = "", { usedCols = 0, stickyW = 0 }
    local plainWas = ns.db and ns.db.oneBagPlain
    if ns.db then ns.db.oneBagPlain = opts.plain == true end
    _picture = true

    local w, h
    local function Draw() w, h = DrawPicture(f, opts.view) end
    local ok, err
    if opts.theme then
        ok, err = pcall(Theme.Frozen, opts.theme, Draw)
    else
        ok, err = pcall(Draw)
    end

    _picture = false
    if ns.db then ns.db.oneBagPlain = plainWas end
    _frame, _content, _sticky, _snap, _sidebar, _bagParents, _stickyParents, _stickyHeaders, _sectionHeaders,
        _buttons, _previewButtons, _emptySlots, _plusButtons, _collapsedSections, _searchQuery, _fit =
        (unpack or table.unpack)(live, 1, 16)
    if not ok then error(err, 0) end

    IgnoreMouse(f)
    local scale = math.min(width / w, (opts.maxHeight or h) / h)
    f:SetScale(scale)
    return f, h * scale
end

-- A bag value summed later than the last refresh (the sum is throttled) lands here.
function BagWindow.UpdateValue()
    if _footer and _frame and _frame:IsShown() then
        _footer:UpdateValue()
    end
end

-- Gold and currencies only change the footer: no bag scan or grid layout. A closed window
-- shows fresh values anyway, because every opening refreshes it.
function BagWindow.UpdateMoney()
    if _footer and _frame and _frame:IsShown() then
        _footer:UpdateMoney()
    end
end

function BagWindow.UpdateCurrencies()
    if _footer and _frame and _frame:IsShown() then
        _footer:UpdateCurrencies()
    end
end

function BagWindow.RefreshIfShown()
    if _frame and _frame:IsShown() then
        BagWindow.Refresh()
    else
        _dirty = true
    end
end

-- Same as the header Sort button.
function BagWindow.Sort()
    RunSort()
end

function BagWindow.IsSorting()
    return _sort.active == true or (BagSorter and BagSorter.IsSorting and BagSorter.IsSorting()) == true
end

function BagWindow.FlashItemID(itemID)
    if not (_frame and _frame:IsShown() and itemID) then return end
    for _, btn in ipairs(_buttons) do
        Slots.TriggerFlashIfMatch(btn, itemID)
    end
    for _, btn in ipairs(_previewButtons) do
        Slots.TriggerFlashIfMatch(btn, itemID)
    end
end

-- Switches the open (or next) bag window to a view, as the sidebar's view buttons do.
function BagWindow.SetView(view)
    if _sidebar then _sidebar:SetActiveView(view) end
    BagWindow.RefreshIfShown()
end

function BagWindow.GetFrame()
    return _frame
end

-- The shown section titles, top to bottom: where LB / RB jump with a controller (Gamepad.lua).
function BagWindow.SectionHeaders()
    local shown = {}
    for _, header in ipairs(_sectionHeaders) do
        if header:IsShown() then shown[#shown + 1] = header end
    end
    return shown
end

function BagWindow.FocusSearch()
    if _header then _header:FocusSearch() end
end

function BagWindow.SearchHasFocus()
    return _header ~= nil and _header._searchBox:HasFocus() == true
end

function BagWindow.ClearSearchFocus()
    if _header then _header._searchBox:ClearFocus() end
end

function BagWindow.IsShown()
    return _frame ~= nil and _frame:IsShown()
end

-- True while the player gave the bag window to another bag addon (see Conflicts.lua) or is using the Gamepad UI style:
-- the bag key and vendors, mailboxes and the bank then leave our window closed and keep Blizzard's stock bags active.
local function YieldsWindow()
    if ns.IsPadStyle() then return true end
    local conflicts = ns.Conflicts
    return conflicts ~= nil and conflicts.Yields("bags.window")
end
BagWindow.YieldsWindow = YieldsWindow

function BagWindow.Show()
    if YieldsWindow() then return end
    local f = EnsureFrame()
    if f:IsShown() then
        if _dirty or Data.HasPanelStateChangedSincePaint() then
            BagWindow.Refresh()
        end
    else
        _dirty = true
        if ns.Upgrades then ns.Upgrades.Forget() end
        f:Show()
    end
end

function BagWindow.Hide()
    if _frame then _frame:Hide() end
end

-- Shown over the game's own bags for a controller (Gamepad.lua): those stay the ones that are open.
function BagWindow.ShowForPad()
    local f = EnsureFrame()
    _dirty = true
    f:Show()
    return f
end

function BagWindow.Toggle()
    local f = EnsureFrame()
    if f:IsShown() then
        f:Hide()
    else
        _dirty = true
        f:Show()
        if ns.IsPadStyle() and ns.Pad then ns.Pad.Open() end
    end
end

-------------------------------------------------------------------------------
--  Blizzard Bag Hooks & Init
-------------------------------------------------------------------------------

-- Stock bag frames are parked under a hidden parent instead of calling :Hide()
-- or hooking them: writing to Blizzard frames taints and they re-show themselves.
local _blizzHidden
local _originalParents = {}
-- Set when parking or restoring had to wait for the end of combat.
local _syncPending = false

local function StockBagFrames()
    local list = { ContainerFrameCombinedBags }
    for i = 1, 13 do list[#list + 1] = _G["ContainerFrame" .. i] end
    return list
end

local function ParkBlizzardContainers()
    if InCombatLockdown and InCombatLockdown() then
        _syncPending = true
        return
    end
    if not _blizzHidden then
        _blizzHidden = CreateFrame("Frame")
        _blizzHidden:Hide()
        _blizzHidden:SetAllPoints(UIParent)
    end
    for _, frame in pairs(StockBagFrames()) do
        local parent = frame:GetParent()
        if parent ~= _blizzHidden then
            _originalParents[frame] = parent
            frame:SetParent(_blizzHidden)
        end
    end
end

-- Gives the stock frames back their own parents once another bag addon owns the bags.
local function RestoreBlizzardContainers()
    if not next(_originalParents) then return end
    if InCombatLockdown and InCombatLockdown() then
        _syncPending = true
        return
    end
    for frame, parent in pairs(_originalParents) do
        if frame:GetParent() == _blizzHidden then frame:SetParent(parent) end
        _originalParents[frame] = nil
    end
end

local function IsHeldBag(id)
    return type(id) == "number" and id >= 0 and id <= 5
end

local KEYRING_BAG_ID = (Enum and Enum.BagIndex and Enum.BagIndex.Keyring) or -1

-- Parks or restores the stock bag frames to match who owns the bags right now.
function BagWindow.SyncBlizzardBags()
    _syncPending = false
    if YieldsWindow() then
        RestoreBlizzardContainers()
    else
        ParkBlizzardContainers()
    end
end

-- Parking can be skipped (combat at login) or undone by another addon, so it is
-- checked again after every stock open, which covers the keyring too.
local function ReparkAfterStockOpen()
    if not YieldsWindow() then ParkBlizzardContainers() end
end

function BagWindow.OnCombatEndedSync()
    if _syncPending then BagWindow.SyncBlizzardBags() end
end

ns.OnPadStyleChanged(function(isPad)
    if isPad and BagWindow.IsShown() then BagWindow.Hide() end
    if isPad and ns.Select and ns.Select.ExitMode then ns.Select.ExitMode() end
    BagWindow.SyncBlizzardBags()
    if ns.BagBar and ns.BagBar.Apply then ns.BagBar.Apply() end
end)

local _lastKeyringToggle = 0

-- The stock keyring button and keybind open our keyring window instead of Blizzard's.
local function ToggleOwnKeyring()
    local now = GetTime()
    if now == _lastKeyringToggle or YieldsWindow() then return end
    _lastKeyringToggle = now
    ParkBlizzardContainers()
    if ns.Keyring and ns.Keyring.Toggle then ns.Keyring.Toggle() end
end

-- One keypress can reach several stock entry points in the same frame
-- (ToggleAllBags, ToggleBackpack, ToggleBag, C_Container variants), so only the
-- first toggle per frame counts.
local _lastToggleTime = 0

local function DebouncedToggle()
    local now = GetTime()
    if now == _lastToggleTime or YieldsWindow() then return end
    _lastToggleTime = now
    ParkBlizzardContainers()
    BagWindow.Toggle()
end

local function InstallBagHooks()
    if not YieldsWindow() then ParkBlizzardContainers() end

    if ToggleAllBags then hooksecurefunc("ToggleAllBags", DebouncedToggle) end
    if ToggleBackpack then hooksecurefunc("ToggleBackpack", DebouncedToggle) end
    if ToggleBag then
        hooksecurefunc("ToggleBag", function(id)
            if IsHeldBag(id) then
                DebouncedToggle()
            elseif id == KEYRING_BAG_ID then
                ToggleOwnKeyring()
            end
        end)
    end
    if ContainerFrame_GenerateFrame then
        hooksecurefunc("ContainerFrame_GenerateFrame", ReparkAfterStockOpen)
    end
    if OpenAllBags then
        hooksecurefunc("OpenAllBags", function()
            -- Respect the "open bags automatically" setting when Blizzard panels invoke OpenAllBags.
            if not BagWindow.IsShown() and _lastToggleTime ~= GetTime() and Data.IsOpenAllBagsAllowed() then
                BagWindow.Show()
            end
            if not YieldsWindow() then ParkBlizzardContainers() end
        end)
    end
    if CloseAllBags then
        hooksecurefunc("CloseAllBags", function()
            if _lastToggleTime ~= GetTime() and (Data.HasAnyAutoOpened() or Data.IsOpenAllBagsAllowed()) then
                BagWindow.Hide()
            end
        end)
    end
    if C_Container and C_Container.ToggleAllBags then
        hooksecurefunc(C_Container, "ToggleAllBags", DebouncedToggle)
    end
end

function BagWindow.Init()
    -- Hooks first: the keybind must keep working even if building the window fails.
    if not _hooksInstalled then
        _hooksInstalled = true
        InstallBagHooks()
    end

    EnsureFrame()
    Slots.PreWarmItemButtons(Data.ButtonPoolTarget(), _frame)
    Data.TakeRecentBaseline()

    Data.Hold.OnRelease(function(dirtyBags)
        if dirtyBags and _frame and _frame:IsShown() then
            BagWindow.Refresh()
        end
    end)
end

function BagWindow.OnBagsUpdated()
    Data.UpdateItemMarks()
    _dirty = true
    if _frame and _frame:IsShown() then
        if _sort.active and C_Timer and C_Timer.After then
            _sort.pendingRefresh = true
            local elapsed = (GetTime and GetTime() or 0) - (_sort.startedAt or 0)
            _sort.token = _sort.token + 1
            if elapsed < 0.60 then
                ScheduleSortSettle(0.12)
            else
                FinishSort(_sort.token)
            end
        else
            BagWindow.Refresh()
        end
    end
    if ns.Keyring and ns.Keyring.Refresh then
        ns.Keyring.Refresh()
    end
end

if MonraScale then
    MonraScale.OnChanged(function() BagWindow.Refresh() end)
end
