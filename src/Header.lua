local _, ns = ...

local L = ns.L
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
local TEX_LOGO        = ADDON_MEDIA .. "logo"
local TEX_LOCK_CLOSED = ADDON_MEDIA .. "lock-closed"
local TEX_LOCK_OPEN   = ADDON_MEDIA .. "lock-open"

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
    local lockKey = isBank and "bankWindowLocked" or "windowLocked"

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

    local face = Theme.FontInfo().path
    local title = hdr:CreateFontString(nil, "OVERLAY")
    title:SetFont(face, 13, "")
    title:SetPoint("LEFT", hdr, "LEFT", 12, 0)
    local logo = hdr:CreateTexture(nil, "ARTWORK")
    logo:SetSize(22, 22)
    logo:SetPoint("LEFT", hdr, "LEFT", 8, 0)
    logo:SetTexture(TEX_LOGO)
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
    searchBox:SetFont(face, 11, "")
    Theme.PaintText(searchBox, "text", 1)

    local placeholder = searchWrap:CreateFontString(nil, "OVERLAY")
    placeholder:SetFont(face, 11, "")
    placeholder:SetPoint("LEFT", 7, 0)
    placeholder:SetText(L("search_placeholder"))
    Theme.PaintText(placeholder, "dim", 1)

    local clearBtn = CreateFrame("Button", nil, searchWrap)
    clearBtn:SetSize(16, 16)
    clearBtn:SetPoint("RIGHT", -3, 0)
    clearBtn:Hide()
    local clearTxt = clearBtn:CreateFontString(nil, "OVERLAY")
    clearTxt:SetFont(face, 11, "")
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
    searchBox:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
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

    local lockBtn = MakeIconButton(hdr, TEX_LOCK_OPEN, 22, function(self)
        if ns.db then
            ns.db[lockKey] = not (ns.db[lockKey] == true)
        end
        hdr:UpdateButtons()
        if opts.onLockToggled then opts.onLockToggled(Data.GetSetting(lockKey) == true) end
    end, L("lock_window_tip"))

    local sortBtn = MakeIconButton(hdr, TEX_SORT, 22, function()
        if opts.onSort then opts.onSort() end
    end, L("sort_items"))

    local junkBtn = MakeIconButton(hdr, TEX_COIN, 22, function(_, mouseBtn)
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

    local sellBtn
    if not isBank then
        sellBtn = CreateFrame("Button", nil, hdr)
        sellBtn:SetHeight(22)
        sellBtn:SetWidth(68)
        sellBtn._bg = sellBtn:CreateTexture(nil, "BACKGROUND")
        sellBtn._bg:SetAllPoints(sellBtn)
        sellBtn._bg:SetColorTexture(0.18, 0.14, 0.06, 0.90)
        sellBtn._border = CreateInsetBorder(sellBtn, 1, 0.90, 0.72, 0.22, 0.90)
        local sLbl = sellBtn:CreateFontString(nil, "OVERLAY")
        sLbl:SetFont(face, 10, "")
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

    local bagsBtn = MakeIconButton(hdr, TEX_BAG, 22, function(self)
        if opts.onToggleBagsBar then opts.onToggleBagsBar(self) end
    end, L("show_bags"))

    local keyringBtn
    if not isBank then
        keyringBtn = MakeIconButton(hdr, 134237, 22, function()
            if ns.Keyring and ns.Keyring.Toggle then ns.Keyring.Toggle() end
        end, L("keyring"))
    end

    hdr._buttons = {
        closeBtn = closeBtn,
        lockBtn = lockBtn,
        sortBtn = sortBtn,
        junkBtn = junkBtn,
        sellBtn = sellBtn,
        bagsBtn = bagsBtn,
        keyringBtn = keyringBtn,
    }

    function hdr:UpdateButtons()
        local showLogo = Data.GetSetting("showLogo") ~= false
        logo:SetShown(showLogo)
        title:ClearAllPoints()
        title:SetPoint("LEFT", hdr, "LEFT", showLogo and 36 or 12, 0)

        local locked = Data.GetSetting(lockKey) == true
        lockBtn._icon:SetTexture(locked and TEX_LOCK_CLOSED or TEX_LOCK_OPEN)
        lockBtn._active = locked
        if locked then
            SetInsetBorderColor(lockBtn._border, Theme.Accent())
        else
            Theme.PaintBorder(lockBtn._border, "edge", 0.85)
        end

        local junkActive = Select.GetMode() == "junk"
        junkBtn._active = junkActive
        if junkActive then
            SetInsetBorderColor(junkBtn._border, 0.95, 0.78, 0.22, 1)
        else
            Theme.PaintBorder(junkBtn._border, "edge", 0.85)
        end

        local anchor = closeBtn
        local function Place(btn, shown)
            if not btn then return end
            btn:SetShown(shown)
            if shown then
                btn:ClearAllPoints()
                btn:SetPoint("RIGHT", anchor, "LEFT", -4, 0)
                anchor = btn
            end
        end

        Place(lockBtn, true)
        Place(sortBtn, Data.GetSetting("showSortIcon") ~= false)
        Place(junkBtn, Data.GetSetting("showJunkIcon") ~= false and Categories:IsJunkMarkerEnabled())
        Place(sellBtn, (not isBank) and ns.Merchant and ns.Merchant.IsMerchantOpen and ns.Merchant.IsMerchantOpen() == true)
        Place(bagsBtn, Data.GetSetting("showBagsIcon") ~= false)
        if keyringBtn then
            Place(keyringBtn, Data.GetSetting("showKeyringIcon") == true)
        end

        searchWrap:ClearAllPoints()
        searchWrap:SetPoint("LEFT", title, "RIGHT", 10, 0)
        searchWrap:SetPoint("RIGHT", anchor, "LEFT", -8, 0)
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
