local _, ns = ...

local L = ns.L
local IsSecret = ns.IsSecret
local CreateInsetBorder = ns.CreateInsetBorder
local SetInsetBorderColor = ns.SetInsetBorderColor
local ShowWidgetTooltip = ns.ShowWidgetTooltip
local HideWidgetTooltip = ns.HideWidgetTooltip
local Theme = ns.Theme
local Categories = ns.CategoryManager
local Data = ns.Data
local Select = ns.Select

local Header = {}
ns.Header = Header

local ADDON_MEDIA = "Interface\\AddOns\\MonraBagSystem\\media\\"
local TEX_CLOSE       = ADDON_MEDIA .. "close"
local TEX_SORT        = ADDON_MEDIA .. "sort"
local TEX_BAG         = ADDON_MEDIA .. "bag-btn"
local TEX_COIN        = ADDON_MEDIA .. "coin"

-------------------------------------------------------------------------------
--  Search Focus Guard (never steal gameplay/skill keystrokes after clicking away)
-------------------------------------------------------------------------------

local _activeBox
local _activeWrap
local _guardFrame
local _worldHooked = false

local function IsWidgetHovered(w)
    if not w or not w.IsVisible or not w:IsVisible() then return false end
    if w.IsMouseOver then
        local ok, over = pcall(w.IsMouseOver, w)
        if ok and not IsSecret(over) and over == true then return true end
    end
    if MouseIsOver then
        local ok, over = pcall(MouseIsOver, w)
        if ok and not IsSecret(over) and over == true then return true end
    end
    if GetCursorPosition and w.GetLeft and w.GetRight and w.GetBottom and w.GetTop then
        local l, r, b, t = w:GetLeft(), w:GetRight(), w:GetBottom(), w:GetTop()
        local cx, cy = GetCursorPosition()
        if l and r and b and t and cx and cy then
            local es = (w.GetEffectiveScale and w:GetEffectiveScale()) or 1
            local ux, uy = cx / es, cy / es
            if ux >= l and ux <= r and uy >= b and uy <= t then
                return true
            end
        end
    end
    return false
end

function Header.ClearActiveSearchFocus(onlyIfOutside)
    local box = _activeBox
    if not box then return end
    if box.HasFocus and not box:HasFocus() then
        _activeBox = nil
        _activeWrap = nil
        return
    end
    if onlyIfOutside and (IsWidgetHovered(_activeWrap) or IsWidgetHovered(box)) then
        return
    end
    if box.ClearFocus then
        box:ClearFocus()
    end
    _activeBox = nil
    _activeWrap = nil
end

local function EnsureSearchGuard()
    if not _guardFrame and CreateFrame then
        local gf = CreateFrame("Frame")
        pcall(gf.RegisterEvent, gf, "GLOBAL_MOUSE_DOWN")
        gf:RegisterEvent("PLAYER_REGEN_DISABLED")
        gf:SetScript("OnEvent", function(_, ev)
            if ev == "PLAYER_REGEN_DISABLED" then
                Header.ClearActiveSearchFocus(false)
            else
                Header.ClearActiveSearchFocus(true)
            end
        end)
        _guardFrame = gf
    end
    if not _worldHooked and WorldFrame and WorldFrame.HookScript then
        _worldHooked = true
        WorldFrame:HookScript("OnMouseDown", function()
            Header.ClearActiveSearchFocus(false)
        end)
    end
end

function Header.RegisterSearchFocusGuard(searchBox, searchWrap, ownerFrame)
    if not searchBox then return end
    EnsureSearchGuard()
    searchBox:SetAutoFocus(false)

    searchBox:HookScript("OnEditFocusGained", function(self)
        _activeBox = self
        _activeWrap = searchWrap or self
    end)
    searchBox:HookScript("OnEditFocusLost", function(self)
        if _activeBox == self then
            _activeBox = nil
            _activeWrap = nil
        end
    end)
    searchBox:HookScript("OnHide", function(self)
        if self.ClearFocus then self:ClearFocus() end
        if _activeBox == self then
            _activeBox = nil
            _activeWrap = nil
        end
    end)
    searchBox:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)
    searchBox:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)

    if ownerFrame and ownerFrame.HookScript then
        ownerFrame:HookScript("OnMouseDown", function()
            if _activeBox == searchBox then
                Header.ClearActiveSearchFocus(true)
            end
        end)
        ownerFrame:HookScript("OnHide", function()
            if searchBox.ClearFocus then searchBox:ClearFocus() end
        end)
    end
end

local function MakeIconButton(parent, texPath, size, onClick, tipText)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(size or 22, size or 22)

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(btn)
    Theme.Paint(bg, "btn", 0.80)
    btn._bg = bg

    local border = Theme.PaintBorder(CreateInsetBorder(btn, 1), "edge", 0.85)
    btn._border = border

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetSize((size or 22) - 8, (size or 22) - 8)
    icon:SetPoint("CENTER")
    icon:SetTexture(texPath)
    Theme.PaintVertex(icon, "text", 0.95)
    btn._icon = icon

    btn:SetScript("OnEnter", function(self)
        local ar, ag, ab = Theme.Accent()
        SetInsetBorderColor(self._border, ar, ag, ab, 0.95)
        self._icon:SetVertexColor(ar, ag, ab, 1)
        local tip = type(tipText) == "function" and tipText() or tipText
        if tip then ShowWidgetTooltip(self, tip) end
    end)
    btn:SetScript("OnLeave", function(self)
        if self._active then
            local ar, ag, ab = Theme.Accent()
            SetInsetBorderColor(self._border, ar, ag, ab, 0.90)
        else
            Theme.PaintBorder(self._border, "edge", 0.85)
        end
        Theme.PaintVertex(self._icon, "text", 0.95)
        HideWidgetTooltip()
    end)
    btn:SetScript("OnClick", onClick)
    return btn
end

function Header.Create(parent, opts)
    opts = opts or {}
    local isBank = opts.isBank == true

    local hdr = CreateFrame("Frame", nil, parent)
    hdr:SetHeight(Data.HEADER_H)
    hdr:SetPoint("TOPLEFT", parent, "TOPLEFT", 1, -1)
    hdr:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -1, -1)

    local bg = hdr:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(hdr)
    Theme.Paint(bg, "bar", 0.94)
    hdr._bg = bg

    local bottomSep = hdr:CreateTexture(nil, "BORDER")
    bottomSep:SetHeight(1)
    bottomSep:SetPoint("BOTTOMLEFT", hdr, "BOTTOMLEFT", 0, 0)
    bottomSep:SetPoint("BOTTOMRIGHT", hdr, "BOTTOMRIGHT", 0, 0)
    Theme.Paint(bottomSep, "sep", 0.85)

    local title = hdr:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(title, 13, "")
    title:SetPoint("LEFT", hdr, "LEFT", 12, 0)
    title:SetText(opts.title or (isBank and L("bank") or L("inventory")))
    Theme.PaintText(title, "text", 1)
    hdr._title = title

    -- Search box
    local searchWrap = CreateFrame("Frame", nil, hdr)
    searchWrap:SetHeight(22)
    searchWrap:SetPoint("LEFT", title, "RIGHT", 12, 0)
    searchWrap:SetWidth(150)
    local sBg = searchWrap:CreateTexture(nil, "BACKGROUND")
    sBg:SetAllPoints(searchWrap)
    Theme.Paint(sBg, "field", 0.92)
    local sBorder = Theme.PaintBorder(CreateInsetBorder(searchWrap, 1), "edge", 0.85)

    local searchBox = CreateFrame("EditBox", nil, searchWrap)
    searchBox:SetPoint("TOPLEFT", 7, -1)
    searchBox:SetPoint("BOTTOMRIGHT", -20, 1)
    searchBox:SetAutoFocus(false)
    Theme.SetFont(searchBox, 11, "")
    Theme.PaintText(searchBox, "text", 1)

    local placeholder = searchWrap:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(placeholder, 11, "")
    placeholder:SetPoint("LEFT", 7, 0)
    placeholder:SetText(L("search_placeholder"))
    Theme.PaintText(placeholder, "dim", 1)

    local clearBtn = CreateFrame("Button", nil, searchWrap)
    clearBtn:SetSize(16, 16)
    clearBtn:SetPoint("RIGHT", -3, 0)
    clearBtn:Hide()
    local clearTxt = clearBtn:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(clearTxt, 11, "")
    clearTxt:SetPoint("CENTER")
    clearTxt:SetText("x")
    Theme.PaintText(clearTxt, "muted", 1)

    searchBox:SetScript("OnTextChanged", function(self)
        local txt = self:GetText() or ""
        placeholder:SetShown(txt == "" and not self:HasFocus())
        clearBtn:SetShown(txt ~= "")
        if opts.onSearchChanged then opts.onSearchChanged(txt) end
    end)
    searchBox:SetScript("OnEditFocusGained", function()
        placeholder:Hide()
        local ar, ag, ab = Theme.Accent()
        SetInsetBorderColor(sBorder, ar, ag, ab, 0.95)
    end)
    searchBox:SetScript("OnEditFocusLost", function(self)
        placeholder:SetShown((self:GetText() or "") == "")
        Theme.PaintBorder(sBorder, "edge", 0.85)
    end)
    searchBox:SetScript("OnEnter", function(self)
        ShowWidgetTooltip(self, _G.SEARCH or "Search", L("search_tip"))
    end)
    searchBox:SetScript("OnLeave", HideWidgetTooltip)
    Header.RegisterSearchFocusGuard(searchBox, searchWrap, parent)
    clearBtn:SetScript("OnClick", function()
        searchBox:SetText("")
        searchBox:ClearFocus()
    end)

    hdr._searchWrap = searchWrap
    hdr._searchBox = searchBox

    -- Right-aligned action buttons
    local closeBtn = MakeIconButton(hdr, TEX_CLOSE, 22, function()
        if opts.onClose then opts.onClose() else parent:Hide() end
    end, CLOSE or "Close")
    closeBtn:SetPoint("RIGHT", hdr, "RIGHT", -8, 0)

    local sortBtn
    if opts.hideSort ~= true then
        sortBtn = MakeIconButton(hdr, TEX_SORT, 22, function(self, mouseBtn)
            if mouseBtn == "RightButton" and opts.onSortRightClick then
                opts.onSortRightClick(self)
            elseif opts.onSort then
                opts.onSort(mouseBtn)
            end
        end, function()
            return opts.onSortRightClick and L("sort_btn_tip") or L("sort_items")
        end)
        sortBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end

    local junkBtn
    if opts.hideJunk ~= true then
        junkBtn = MakeIconButton(hdr, TEX_COIN, 22, function(_, mouseBtn)
            if CursorHasItem and CursorHasItem() then
                local infoType, itemID = GetCursorInfo()
                if infoType == "item" and itemID then
                    Categories:ToggleJunk(itemID)
                    if ClearCursor then ClearCursor() end
                    if opts.onRefresh then opts.onRefresh() end
                    return
                end
            end
            if mouseBtn == "RightButton" then
                if ns.Merchant and ns.Merchant.IsMerchantOpen and ns.Merchant.IsMerchantOpen() then
                    ns.Merchant.SellJunk()
                    return
                end
            end
            Select.EnterJunkMarkMode()
        end, L("junk_coin_tip"))
        junkBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end

    local sellBtn
    if not isBank and opts.hideSell ~= true then
        sellBtn = CreateFrame("Button", nil, hdr)
        sellBtn:SetHeight(22)
        sellBtn:SetWidth(68)
        sellBtn._bg = sellBtn:CreateTexture(nil, "BACKGROUND")
        sellBtn._bg:SetAllPoints(sellBtn)
        sellBtn._bg:SetColorTexture(0.18, 0.14, 0.06, 0.90)
        sellBtn._border = CreateInsetBorder(sellBtn, 1, 0.90, 0.72, 0.22, 0.90)
        local sLbl = sellBtn:CreateFontString(nil, "OVERLAY")
        Theme.SetFont(sLbl, 10, "")
        sLbl:SetPoint("CENTER")
        sLbl:SetText(L("sell_junk"))
        sLbl:SetTextColor(0.98, 0.84, 0.32, 1)
        sellBtn:SetScript("OnEnter", function(self)
            ShowWidgetTooltip(self, L("sell_junk_tip"))
        end)
        sellBtn:SetScript("OnLeave", HideWidgetTooltip)
        sellBtn:SetScript("OnClick", function()
            if ns.Merchant and ns.Merchant.SellJunk then
                ns.Merchant.SellJunk()
            end
        end)
        sellBtn:Hide()
    end

    local bagsBtn
    if opts.hideBagsBtn ~= true then
        bagsBtn = MakeIconButton(hdr, TEX_BAG, 22, function(self)
            if opts.onToggleBagsBar then opts.onToggleBagsBar(self) end
        end, L("show_bags"))
    end

    local keyringBtn
    if not isBank and opts.hideKeyring ~= true then
        keyringBtn = MakeIconButton(hdr, 134237, 22, function()
            if ns.Keyring and ns.Keyring.Toggle then ns.Keyring.Toggle() end
        end, L("keyring"))
    end

    local extraBtns = {}
    if type(opts.extraButtons) == "table" then
        for _, spec in ipairs(opts.extraButtons) do
            local eb = MakeIconButton(hdr, spec.icon, 22, function(self, mb)
                if spec.onClick then spec.onClick(self, mb) end
            end, spec.tip)
            eb._spec = spec
            extraBtns[#extraBtns + 1] = eb
        end
    end

    hdr._buttons = {
        closeBtn = closeBtn,
        sortBtn = sortBtn,
        junkBtn = junkBtn,
        sellBtn = sellBtn,
        bagsBtn = bagsBtn,
        keyringBtn = keyringBtn,
        extraBtns = extraBtns,
    }

    function hdr:UpdateButtons()
        if bagsBtn then
            local bagsOpen = opts.isBagsBarOpen ~= nil and opts.isBagsBarOpen() == true
            bagsBtn._active = bagsOpen
            if bagsOpen then
                SetInsetBorderColor(bagsBtn._border, Theme.Accent())
            else
                Theme.PaintBorder(bagsBtn._border, "edge", 0.85)
            end
        end

        if junkBtn then
            local junkActive = Select.GetMode() == "junk"
            junkBtn._active = junkActive
            if junkActive then
                SetInsetBorderColor(junkBtn._border, 0.95, 0.78, 0.22, 1)
            else
                Theme.PaintBorder(junkBtn._border, "edge", 0.85)
            end
        end

        if sortBtn then
            local lockActive = Select.GetMode() == "sortlock"
            sortBtn._active = lockActive
            if lockActive then
                SetInsetBorderColor(sortBtn._border, Theme.Accent())
            else
                Theme.PaintBorder(sortBtn._border, "edge", 0.85)
            end
        end

        local anchor = closeBtn
        local rightWidth = 8 + (closeBtn:GetWidth() or 22)
        local function Place(btn, shown)
            if not btn then return end
            btn:SetShown(shown)
            if shown then
                btn:ClearAllPoints()
                btn:SetPoint("RIGHT", anchor, "LEFT", -4, 0)
                anchor = btn
                rightWidth = rightWidth + 4 + (btn:GetWidth() or 22)
            end
        end

        if sortBtn then Place(sortBtn, Data.GetSetting("showSortIcon") ~= false) end
        if junkBtn then Place(junkBtn, Data.GetSetting("showJunkIcon") ~= false and Categories:IsJunkMarkerEnabled()) end
        if sellBtn then Place(sellBtn, (not isBank) and ns.Merchant and ns.Merchant.IsMerchantOpen and ns.Merchant.IsMerchantOpen() == true) end
        if bagsBtn then Place(bagsBtn, Data.GetSetting("showBagsIcon") ~= false) end
        if keyringBtn then
            Place(keyringBtn, Data.GetSetting("showKeyringIcon") == true)
        end
        for _, eb in ipairs(extraBtns) do
            local sp = eb._spec
            local isAct = sp and sp.isActive and sp.isActive() == true
            eb._active = isAct
            if isAct then
                SetInsetBorderColor(eb._border, Theme.Accent())
            else
                Theme.PaintBorder(eb._border, "edge", 0.85)
            end
            local showIt = not (sp and sp.isShown) or sp.isShown() == true
            Place(eb, showIt)
        end

        local titleW = title:GetStringWidth() or 60
        local hdrW = parent:GetWidth() or 500
        local availW = hdrW - (12 + titleW + 10) - rightWidth - 8
        searchWrap:ClearAllPoints()
        searchWrap:SetPoint("LEFT", title, "RIGHT", 10, 0)
        searchWrap:SetWidth(math.max(48, math.min(120, availW)))
    end

    function hdr:SetTitle(txt)
        title:SetText(txt)
    end

    function hdr:ClearSearch()
        searchBox:SetText("")
        searchBox:ClearFocus()
    end

    function hdr:GetSearchText()
        return searchBox:GetText() or ""
    end

    hdr:UpdateButtons()
    return hdr
end
