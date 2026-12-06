local _, ns = ...

local L = ns.L
local FormatMoney = ns.FormatMoney
local ShowWidgetTooltip = ns.ShowWidgetTooltip
local HideWidgetTooltip = ns.HideWidgetTooltip
local Theme = ns.Theme
local Data = ns.Data
local CreateInsetBorder = ns.CreateInsetBorder
local SetInsetBorderColor = ns.SetInsetBorderColor

local Footer = {}
ns.Footer = Footer

local ADDON_MEDIA = "Interface\\AddOns\\MonraBagSystem\\media\\"
local TEX_RESIZE = ADDON_MEDIA .. "resize"

function Footer.Create(parent, opts)
    opts = opts or {}
    local isBank = opts.isBank == true
    local lockKey = isBank and "bankWindowLocked" or "windowLocked"

    local ftr = CreateFrame("Frame", nil, parent)
    ftr:SetHeight(Data.FOOTER_H)
    ftr:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 1, 1)
    ftr:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -1, 1)

    local bg = ftr:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(ftr)
    Theme.Paint(bg, "bar", 0.94)

    local topSep = ftr:CreateTexture(nil, "BORDER")
    topSep:SetHeight(1)
    topSep:SetPoint("TOPLEFT", ftr, "TOPLEFT", 0, 0)
    topSep:SetPoint("TOPRIGHT", ftr, "TOPRIGHT", 0, 0)
    Theme.Paint(topSep, "sep", 0.85)

    local face = Theme.FontInfo().path

    local slotsText = ftr:CreateFontString(nil, "OVERLAY")
    slotsText:SetFont(face, 11, "")
    slotsText:SetPoint("LEFT", ftr, "LEFT", 10, 0)
    Theme.PaintText(slotsText, "muted", 1)
    ftr._slotsText = slotsText

    local moneyText = ftr:CreateFontString(nil, "OVERLAY")
    moneyText:SetFont(face, 11, "")
    moneyText:SetJustifyH("RIGHT")
    Theme.PaintText(moneyText, "text", 1)
    ftr._moneyText = moneyText

    -- Bank only: sends all depositable reagents into the bank in one click.
    if opts.onDepositReagents then
        local dep = CreateFrame("Button", nil, ftr)
        dep:SetHeight(20)
        dep:SetPoint("LEFT", slotsText, "RIGHT", 14, 0)
        local depBg = dep:CreateTexture(nil, "BACKGROUND")
        depBg:SetAllPoints(dep)
        Theme.Paint(depBg, "btn", 0.85)
        local depBorder = Theme.PaintBorder(CreateInsetBorder(dep, 1), "edge", 0.85)
        local depLbl = dep:CreateFontString(nil, "OVERLAY")
        depLbl:SetFont(face, 11, "")
        depLbl:SetPoint("CENTER")
        depLbl:SetText(L("bank_deposit_reagents"))
        Theme.PaintText(depLbl, "text", 1)
        dep:SetWidth((depLbl:GetStringWidth() or 90) + 16)
        dep:SetScript("OnClick", function() opts.onDepositReagents() end)
        dep:SetScript("OnEnter", function(self)
            SetInsetBorderColor(depBorder, Theme.Accent())
            ShowWidgetTooltip(self, L("bank_deposit_reagents_tip"))
        end)
        dep:SetScript("OnLeave", function()
            Theme.PaintBorder(depBorder, "edge", 0.85)
            HideWidgetTooltip()
        end)
    end

    -- Backpack currencies (up to 3)
    ftr._tokens = {}
    for i = 1, 3 do
        local tb = CreateFrame("Button", nil, ftr)
        tb:SetHeight(20)
        tb:SetWidth(60)
        local icon = tb:CreateTexture(nil, "ARTWORK")
        icon:SetSize(14, 14)
        icon:SetPoint("LEFT", 0, 0)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local cnt = tb:CreateFontString(nil, "OVERLAY")
        cnt:SetFont(face, 11, "")
        cnt:SetPoint("LEFT", icon, "RIGHT", 3, 0)
        Theme.PaintText(cnt, "text", 1)
        tb._icon = icon
        tb._count = cnt
        tb:Hide()
        tb:SetScript("OnEnter", function(self)
            if self._tooltipName then
                ShowWidgetTooltip(self, self._tooltipName .. (self._qty and ("  (" .. self._qty .. ")") or ""))
            end
        end)
        tb:SetScript("OnLeave", HideWidgetTooltip)
        ftr._tokens[i] = tb
    end

    -- Resize grip bottom-right
    local grip = CreateFrame("Button", nil, ftr)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", ftr, "BOTTOMRIGHT", -2, 2)
    local gTex = grip:CreateTexture(nil, "ARTWORK")
    gTex:SetAllPoints(grip)
    gTex:SetTexture(TEX_RESIZE)
    Theme.PaintVertex(gTex, "muted", 0.85)
    ftr._grip = grip

    moneyText:SetPoint("RIGHT", grip, "LEFT", -8, 0)

    grip:SetScript("OnMouseDown", function(_, btn)
        if btn ~= "LeftButton" then return end
        if Data.GetSetting(lockKey) == true then return end
        if opts.onResizeStart then opts.onResizeStart() end
    end)
    grip:SetScript("OnMouseUp", function()
        if opts.onResizeStop then opts.onResizeStop() end
    end)

    function ftr:UpdateLockVisual()
        local locked = Data.GetSetting(lockKey) == true
        grip:SetShown(not locked)
        moneyText:ClearAllPoints()
        if locked then
            moneyText:SetPoint("RIGHT", ftr, "RIGHT", -10, 0)
        else
            moneyText:SetPoint("RIGHT", grip, "LEFT", -8, 0)
        end
    end

    function ftr:UpdateMoney()
        if opts.hideMoney then
            moneyText:SetText("")
            return
        end
        local money = GetMoney and GetMoney() or 0
        moneyText:SetText(FormatMoney(money))
    end

    function ftr:UpdateCurrencies()
        for _, tb in ipairs(self._tokens) do tb:Hide() end
        if isBank or opts.hideCurrencies then return end
        if not C_CurrencyInfo or not C_CurrencyInfo.GetBackpackCurrencyInfo then return end

        local anchor = moneyText
        local maxTokens = 3
        for i = 1, maxTokens do
            local info = C_CurrencyInfo.GetBackpackCurrencyInfo(i)
            local tb = self._tokens[i]
            if info and info.name and info.quantity then
                tb._icon:SetTexture(info.iconFileID or 134400)
                tb._count:SetText(tostring(info.quantity))
                tb._tooltipName = info.name
                tb._qty = info.quantity
                tb:SetWidth(20 + (tb._count:GetStringWidth() or 24))
                tb:ClearAllPoints()
                tb:SetPoint("RIGHT", anchor, "LEFT", -10, 0)
                tb:Show()
                anchor = tb
            end
        end
    end

    function ftr:UpdateSlotCounts(mainFree, mainTotal, reagFree, reagTotal, extraLabel)
        if extraLabel then
            slotsText:SetText(extraLabel)
            return
        end
        local fmt = Data.GetSetting("slotCountFormat") or "free_total"
        if fmt == "none" then
            slotsText:SetText("")
            return
        end

        local function FmtPair(free, total)
            if fmt == "used_total" then
                return string.format("%d / %d", math.max(0, total - free), total)
            elseif fmt == "free" then
                return tostring(free)
            end
            return string.format("%d / %d", free, total)
        end

        local text = FmtPair(mainFree or 0, mainTotal or 0)
        if (reagTotal or 0) > 0 then
            text = text .. "  |cff8892a0" .. L("reagent_bag") .. ": " .. FmtPair(reagFree or 0, reagTotal) .. "|r"
        end
        slotsText:SetText(text)
    end

    ftr:UpdateLockVisual()
    ftr:UpdateMoney()
    return ftr
end
