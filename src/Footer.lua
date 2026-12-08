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
local VALUE_SOURCES = { "auction", "vendor", "disenchant" }

local function IsKnownSource(source)
    for _, known in ipairs(VALUE_SOURCES) do
        if known == source then return true end
    end
    return false
end

-------------------------------------------------------------------------------
--  Resize grip: the window edge follows the cursor smoothly while the grid
--  reflows only when a whole column is gained or lost; on release the width
--  snaps to the nearest column.
--  opts.resize: minCols, maxCols, minH, step() (column pitch), getCols() (the
--  columns on screen now), getHeight(), maxHeight(), apply(cols, h) (save and
--  lay out), finish().
-------------------------------------------------------------------------------

local function StopGripDrag(grip)
    grip:SetScript("OnUpdate", nil)
    local d = grip._drag
    if not d then return end
    grip._drag = nil
    d.frame._resizing = nil
    grip._resize.finish()
end

local function GripOnUpdate(grip)
    if not IsMouseButtonDown("LeftButton") then
        StopGripDrag(grip)
        return
    end
    local d, cfg = grip._drag, grip._resize
    local cx, cy = GetCursorPosition()
    local es = d.frame:GetEffectiveScale()
    local dx = cx / es - d.x
    dx = math.max((cfg.minCols - d.cols) * d.step, math.min((d.maxCols - d.cols) * d.step, dx))
    local cols = d.cols + math.floor(dx / d.step + 0.5)
    local h = math.floor(d.h + (d.y - cy / es) + 0.5)
    h = math.max(cfg.minH, math.min(d.maxH, h))
    if dx == d.lastDX and h == d.lastH then return end
    d.lastDX, d.lastH = dx, h
    if cols ~= d.lastCols then
        d.lastCols = cols
        cfg.apply(cols, h)
    end
    -- After any re-layout, which sets the snapped size.
    d.frame:SetSize(d.frameW + dx, h)
end

local function StartGripDrag(grip)
    local cfg, frame = grip._resize, grip._window
    local left, top, right, bottom = frame:GetLeft(), frame:GetTop(), frame:GetRight(), frame:GetBottom()
    if not (left and top and right and bottom) then return end
    -- Pin the top-left corner so only the right and bottom edges follow the cursor;
    -- the window's own position handling re-anchors it on release.
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    local cx, cy = GetCursorPosition()
    local es = frame:GetEffectiveScale()
    local screenW = UIParent:GetRight() * UIParent:GetEffectiveScale() / es
    local step = cfg.step()
    local cols = math.max(cfg.minCols, math.min(cfg.maxCols, cfg.getCols()))
    local h = cfg.getHeight()
    grip._drag = {
        frame = frame, step = step, x = cx / es, y = cy / es, cols = cols, h = h,
        frameW = frame:GetWidth(), lastCols = cols, lastDX = 0, lastH = h,
        maxCols = math.min(cfg.maxCols, math.max(cols, cols + math.floor((screenW - right) / step))),
        maxH = math.min(cfg.maxHeight(), math.max(h, h + math.floor(bottom))),
    }
    frame._resizing = true
    grip:SetScript("OnUpdate", GripOnUpdate)
end

-- Breakdown of the bag value: per source, then the most valuable items.
local function ShowValueTooltip(owner)
    if not (GameTooltip and ns.Companions) then return end
    local total, details = ns.Companions.ContainerValue(owner._valueKind)
    if not total then return end
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    GameTooltip:AddLine(L(owner._valueKind == "bank" and "bank_value_title" or "bag_value_title"), 1, 1, 1)
    local function Pair(left, right, r, g, b)
        if GameTooltip.AddDoubleLine then
            GameTooltip:AddDoubleLine(left, right, r, g, b, 1, 1, 1)
        else
            GameTooltip:AddLine(left .. "  " .. right, r, g, b)
        end
    end
    Pair(L("bag_value_total"), FormatMoney(total), 1, 0.82, 0)
    local other = 0
    for source, amount in pairs(details.bySource) do
        if not IsKnownSource(source) then other = other + amount end
    end
    for _, source in ipairs(VALUE_SOURCES) do
        local amount = details.bySource[source]
        if amount and amount > 0 then
            Pair(L("value_src_" .. source), FormatMoney(amount), 0.76, 0.76, 0.78)
        end
    end
    if other > 0 then
        Pair(L("value_src_other"), FormatMoney(other), 0.76, 0.76, 0.78)
    end
    if #details.top > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L("bag_value_top"), 1, 0.82, 0)
        for _, row in ipairs(details.top) do
            Pair(row.link, FormatMoney(row.amount), 1, 1, 1)
        end
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L("bag_value_hint"), 0.6, 0.6, 0.62, true)
    GameTooltip:Show()
end

function Footer.Create(parent, opts)
    opts = opts or {}
    local isBank = opts.isBank == true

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

    local slotsText = ftr:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(slotsText, 11, "")
    slotsText:SetPoint("LEFT", ftr, "LEFT", 10, 0)
    Theme.PaintText(slotsText, "muted", 1)
    ftr._slotsText = slotsText

    local moneyText = ftr:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(moneyText, 11, "")
    moneyText:SetJustifyH("RIGHT")
    Theme.PaintText(moneyText, "text", 1)
    ftr._moneyText = moneyText

    -- Bank only: sends all depositable reagents into the bank in one click.
    local dep
    if opts.onDepositReagents then
        dep = CreateFrame("Button", nil, ftr)
        dep:SetHeight(20)
        dep:SetPoint("LEFT", slotsText, "RIGHT", 14, 0)
        local depBg = dep:CreateTexture(nil, "BACKGROUND")
        depBg:SetAllPoints(dep)
        Theme.Paint(depBg, "btn", 0.85)
        local depBorder = Theme.PaintBorder(CreateInsetBorder(dep, 1), "edge", 0.85)
        local depLbl = dep:CreateFontString(nil, "OVERLAY")
        Theme.SetFont(depLbl, 11, "")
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

    -- With Who Won That: what this window's containers are worth (hover for the breakdown).
    -- opts.showValue is "bags" or "bank", so each window counts only its own items.
    local valueBtn, valueText
    if opts.showValue then
        valueBtn = CreateFrame("Button", nil, ftr)
        valueBtn._valueKind = opts.showValue
        valueBtn:SetHeight(20)
        valueBtn:SetPoint("LEFT", dep or slotsText, "RIGHT", 14, 0)
        valueText = valueBtn:CreateFontString(nil, "OVERLAY")
        Theme.SetFont(valueText, 11, "")
        valueText:SetPoint("LEFT")
        Theme.PaintText(valueText, "muted", 1)
        valueBtn:SetScript("OnEnter", ShowValueTooltip)
        valueBtn:SetScript("OnLeave", HideWidgetTooltip)
        valueBtn:Hide()
    end
    ftr._valueBtn = valueBtn

    -- Backpack currencies (up to 12, clipped if colliding with left footer text)
    local MAX_CURRENCIES = 12
    ftr._tokens = {}
    local function EnsureCurrencyBtn(idx)
        local tb = ftr._tokens[idx]
        if tb then return tb end
        tb = CreateFrame("Button", nil, ftr)
        tb:SetHeight(20)
        tb:SetWidth(60)
        tb:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        local icon = tb:CreateTexture(nil, "ARTWORK")
        icon:SetSize(14, 14)
        icon:SetPoint("LEFT", 0, 0)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local cnt = tb:CreateFontString(nil, "OVERLAY")
        Theme.SetFont(cnt, 11, "")
        cnt:SetPoint("LEFT", icon, "RIGHT", 3, 0)
        Theme.PaintText(cnt, "text", 1)
        tb._icon = icon
        tb._count = cnt
        tb:Hide()
        tb:SetScript("OnEnter", function(self)
            if GameTooltip and self._index then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                if GameTooltip.SetBackpackToken then
                    GameTooltip:SetBackpackToken(self._index)
                end
                if (not GameTooltip.NumLines or GameTooltip:NumLines() == 0) and self._tooltipName then
                    GameTooltip:AddLine(self._tooltipName .. (self._qty and ("  (" .. self._qty .. ")") or ""), 1, 1, 1)
                end
                if GameTooltip.AddLine then
                    GameTooltip:AddLine(L("currency_tip_hint"), 0.65, 0.72, 0.80, true)
                end
                GameTooltip:Show()
            elseif self._tooltipName then
                ShowWidgetTooltip(self, self._tooltipName .. (self._qty and ("  (" .. self._qty .. ")") or ""), L("currency_tip_hint"))
            end
        end)
        tb:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
            HideWidgetTooltip()
        end)
        tb:SetScript("OnClick", function(self, btn)
            if ns.Header and ns.Header.ClearActiveSearchFocus then
                ns.Header.ClearActiveSearchFocus(false)
            end
            if btn == "RightButton" and self._currencyID and C_CurrencyInfo and C_CurrencyInfo.SetCurrencyBackpack then
                pcall(C_CurrencyInfo.SetCurrencyBackpack, self._currencyID, false)
                ftr:UpdateCurrencies()
                return
            end
            local isMod = (IsModifiedClick and IsModifiedClick("CHATLINK"))
                or (IsShiftKeyDown and IsShiftKeyDown())
            if isMod and self._currencyID then
                local linkFn = C_CurrencyInfo.GetCurrencyLink
                local link = linkFn and linkFn(self._currencyID, self._qty or 0)
                if link and HandleModifiedItemClick then
                    HandleModifiedItemClick(link)
                    return
                end
            end
            if btn == "LeftButton" and ToggleCharacter and not (InCombatLockdown and InCombatLockdown()) then
                ToggleCharacter("TokenFrame")
            end
        end)
        ftr._tokens[idx] = tb
        return tb
    end
    for i = 1, 3 do
        EnsureCurrencyBtn(i)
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

    -- Centred on the footer like the slot count and value; the grip sits lower, in the corner.
    moneyText:SetPoint("RIGHT", ftr, "RIGHT", -26, 0)

    grip._window = parent
    grip._resize = opts.resize
    grip:SetScript("OnMouseDown", function(self, btn)
        if btn == "LeftButton" and self._resize then StartGripDrag(self) end
    end)
    grip:SetScript("OnMouseUp", StopGripDrag)

    function ftr:StopResize()
        StopGripDrag(grip)
    end

    function ftr:UpdateMoney()
        if opts.hideMoney then
            moneyText:SetText("")
            return
        end
        local money = GetMoney and GetMoney() or 0
        moneyText:SetText(FormatMoney(money))
    end

    function ftr:SetMoneyAmount(copper)
        moneyText:SetText(FormatMoney(copper or 0))
    end

    function ftr:UpdateValue()
        if not valueBtn then return end
        local companions = ns.Companions
        local total = Data.GetSetting("wwtBagValue") ~= false and companions
            and companions.ContainerValue(opts.showValue)
        if not total then
            valueBtn:Hide()
            return
        end
        valueText:SetText(L("bag_value", FormatMoney(total)))
        valueBtn:SetWidth((valueText:GetStringWidth() or 80) + 4)
        valueBtn:Show()
    end

    function ftr:UpdateCurrencies()
        for _, tb in ipairs(self._tokens) do tb:Hide() end
        if isBank or opts.hideCurrencies then return end
        if not C_CurrencyInfo or not C_CurrencyInfo.GetBackpackCurrencyInfo then return end

        local anchor = moneyText
        local moneyLeft = moneyText.GetLeft and moneyText:GetLeft()
        local slotsRight = slotsText.GetRight and slotsText:GetRight() or 0
        if valueBtn and valueBtn:IsShown() and valueBtn.GetRight then
            slotsRight = math.max(slotsRight, valueBtn:GetRight() or 0)
        end
        local budgetLeft = (moneyLeft and slotsRight > 0 and moneyLeft > slotsRight) and (slotsRight + 10) or nil
        local cursorX = moneyLeft and (moneyLeft - 10) or nil

        for i = 1, MAX_CURRENCIES do
            local info = C_CurrencyInfo.GetBackpackCurrencyInfo(i)
            if info and info.name and info.quantity then
                local tb = EnsureCurrencyBtn(i)
                tb._index = i
                tb._currencyID = info.currencyTypesID
                tb._icon:SetTexture(info.iconFileID or 134400)
                tb._count:SetText(tostring(info.quantity))
                tb._tooltipName = info.name
                tb._qty = info.quantity
                local w = 20 + math.max(12, tb._count:GetStringWidth() or 24)
                if budgetLeft and cursorX and (cursorX - w) < budgetLeft then
                    break
                end
                tb:SetWidth(w)
                tb:ClearAllPoints()
                tb:SetPoint("RIGHT", anchor, "LEFT", -10, 0)
                tb:Show()
                anchor = tb
                if cursorX then
                    cursorX = cursorX - w - 10
                end
            else
                break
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

    ftr:UpdateMoney()
    return ftr
end
