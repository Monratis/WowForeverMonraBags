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

local ADDON_MEDIA = "Interface\\AddOns\\MonraUIBags\\media\\"
local TEX_RESIZE = ADDON_MEDIA .. "resize"
local TEX_SLOT_BG = ADDON_MEDIA .. "slot-bg"
-- Square action button at the footer's left end, framed like an item slot.
local DOCK_SIZE = 28
-- Space between two currencies; a thin divider sits in the middle of it.
local CURRENCY_GAP = 15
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

-------------------------------------------------------------------------------
--  Hunter ammo: a small slot-framed tile in the hunter's class color, beside the
--  docked footer button, with the ammo in use and how much of it is left.
-------------------------------------------------------------------------------

local AMMO_LOW = 200
local AMMO_FALLBACK_ICON = 132382 -- INV_Ammo_Arrow_02
local PROJECTILE_CLASS = (Enum and Enum.ItemClass and Enum.ItemClass.Projectile) or 6

local function IsHunter()
    if not UnitClass then return false end
    local _, class = UnitClass("player")
    return class == "HUNTER"
end

local function HunterColor()
    local c = C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor("HUNTER")
        or (RAID_CLASS_COLORS and RAID_CLASS_COLORS.HUNTER)
    if c and c.r then return c.r, c.g, c.b end
    return 0.67, 0.83, 0.45
end

local function ItemCount(itemID)
    if C_Item and C_Item.GetItemCount then return C_Item.GetItemCount(itemID) or 0 end
    return GetItemCount and GetItemCount(itemID) or 0
end

-- The equipped ammo when the client has an ammo slot, otherwise the projectile with the
-- largest supply in the bags.
local function CurrentAmmo()
    local slot = INVSLOT_AMMO
    local equipped = slot and GetInventoryItemID and GetInventoryItemID("player", slot)
    if equipped then return equipped, ItemCount(equipped) end
    local best, bestCount = nil, 0
    if not (C_Container and C_Container.GetContainerNumSlots and C_Item and C_Item.GetItemInfoInstant) then
        return nil, 0
    end
    local seen = {}
    for bag = 0, 5 do
        for slotID = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slotID)
            local id = info and info.itemID
            if id and not seen[id] then
                seen[id] = true
                if select(6, C_Item.GetItemInfoInstant(id)) == PROJECTILE_CLASS then
                    local n = ItemCount(id)
                    if n > bestCount then best, bestCount = id, n end
                end
            end
        end
    end
    return best, bestCount
end

local function UpdateAmmoTile(tile)
    local id, count = CurrentAmmo()
    tile._itemID = id
    local icon = id and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
    tile._icon:SetTexture(icon or AMMO_FALLBACK_ICON)
    tile._icon:SetDesaturated(count <= 0)
    tile._count:SetText(count > 9999 and "9999+" or tostring(count))
    if count < AMMO_LOW then
        tile._count:SetTextColor(1, 0.25, 0.2, 1)
    else
        tile._count:SetTextColor(1, 1, 1, 1)
    end
end

local function ShowAmmoTooltip(tile)
    if not GameTooltip then return end
    GameTooltip:SetOwner(tile, "ANCHOR_TOP")
    if tile._itemID and GameTooltip.SetItemByID then
        GameTooltip:SetItemByID(tile._itemID)
    else
        GameTooltip:SetText(AMMOSLOT or INVTYPE_AMMO or "Ammo", 1, 1, 1)
    end
    GameTooltip:Show()
end

-- The deposit button and the bag value follow the docked button and the ammo tile, if any.
local function PlaceLeftRun(ftr)
    local first = ftr._depBtn or ftr._valueBtn
    if not first then return end
    local after = ftr._ammo or ftr._dockBtn
    first:ClearAllPoints()
    if after then
        first:SetPoint("LEFT", after, "RIGHT", 10, 0)
    else
        first:SetPoint("LEFT", ftr, "LEFT", 10, 0)
    end
end

-- The right end of what sits at the footer's left, so the currencies stop before it.
local function LeftRunRight(ftr)
    local right = 0
    -- Any of them may be missing, so no ipairs (it would stop at the first nil).
    local widgets = { ftr._dockBtn, ftr._ammo, ftr._depBtn, ftr._valueBtn }
    for i = 1, 4 do
        local w = widgets[i]
        if w and w:IsShown() then right = math.max(right, w:GetRight() or 0) end
    end
    return right
end

function Footer.PlaceAmmoTile(ftr)
    local tile = ftr._ammo
    tile:ClearAllPoints()
    if ftr._dockBtn then
        tile:SetPoint("LEFT", ftr._dockBtn, "RIGHT", 6, 0)
    else
        tile:SetPoint("LEFT", ftr, "LEFT", 6, 0)
    end
    PlaceLeftRun(ftr)
end

-- Only hunters get the tile; it keeps itself up to date while the window is open.
function Footer.CreateAmmoTile(ftr)
    if ftr._ammo or not IsHunter() then return end
    local tile = CreateFrame("Button", nil, ftr)
    tile:SetSize(DOCK_SIZE, DOCK_SIZE)
    local plate = tile:CreateTexture(nil, "BACKGROUND")
    plate:SetAllPoints(tile)
    plate:SetTexture(TEX_SLOT_BG)
    local icon = tile:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 2, -2)
    icon:SetPoint("BOTTOMRIGHT", -2, 2)
    tile._icon = icon
    -- The class color marks it as the hunter's own slot.
    local r, g, b = HunterColor()
    SetInsetBorderColor(CreateInsetBorder(tile, 1), r, g, b, 1)
    local glow = tile:CreateTexture(nil, "OVERLAY")
    glow:SetPoint("TOPLEFT", -3, 3)
    glow:SetPoint("BOTTOMRIGHT", 3, -3)
    glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    glow:SetBlendMode("ADD")
    glow:SetVertexColor(r, g, b, 0.35)
    glow:Hide()
    tile._glow = glow
    local count = tile:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(count, 10, "OUTLINE")
    count:SetPoint("BOTTOMRIGHT", tile, "BOTTOMRIGHT", -1, 2)
    tile._count = count
    tile:SetScript("OnEnter", function(self)
        self._glow:Show()
        ShowAmmoTooltip(self)
    end)
    tile:SetScript("OnLeave", function(self)
        self._glow:Hide()
        if GameTooltip then GameTooltip:Hide() end
    end)
    for _, ev in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "UNIT_INVENTORY_CHANGED" }) do
        pcall(tile.RegisterEvent, tile, ev)
    end
    tile:SetScript("OnEvent", function(self, ev, unit)
        if ev == "UNIT_INVENTORY_CHANGED" and unit ~= "player" then return end
        if self:IsVisible() then UpdateAmmoTile(self) end
    end)
    tile:SetScript("OnShow", UpdateAmmoTile)
    ftr._ammo = tile
    Footer.PlaceAmmoTile(ftr)
    UpdateAmmoTile(tile)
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

    -- A darker strip than the grid above it, deepest at the bottom edge.
    local shade = ftr:CreateTexture(nil, "BACKGROUND", nil, 1)
    shade:SetAllPoints(ftr)
    Theme.Shade(shade, "VERTICAL", 0.50, 0.25)

    local topSep = Theme.CreateFadeLine(ftr, "edge2", 0.95)
    topSep:SetHeight(1)
    topSep:SetPoint("TOPLEFT", ftr, "TOPLEFT", 0, 0)
    topSep:SetPoint("TOPRIGHT", ftr, "TOPRIGHT", 0, 0)
    if ns.Painted.On() then
        bg:Hide()
        shade:Hide()
        topSep:Hide()
        local rule = ns.Painted.Rule(ftr, 0.55)
        rule:SetPoint("TOPLEFT", ftr, "TOPLEFT", 4, 0)
        rule:SetPoint("TOPRIGHT", ftr, "TOPRIGHT", -24, 0)
    end

    -- Slot usage ("38 / 80") sits in the bottom-right corner, just left of the resize grip,
    -- with the money and the currencies to its left.
    local slotsText = ftr:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(slotsText, 11, "")
    slotsText:SetJustifyH("RIGHT")
    slotsText:SetPoint("RIGHT", ftr, "RIGHT", -26, 0)
    Theme.PaintText(slotsText, "muted", 1)
    ftr._slotsText = slotsText

    local moneyText = ftr:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(moneyText, 11, "")
    moneyText:SetJustifyH("RIGHT")
    moneyText:SetPoint("RIGHT", slotsText, "LEFT", -CURRENCY_GAP, 0)
    Theme.PaintText(moneyText, "text", 1)
    ftr._moneyText = moneyText

    -- The same thin divider as between the currencies, shown only while both sides have text.
    -- Without a count (guild bank) the money takes the corner itself.
    local slotsSep = ftr:CreateTexture(nil, "ARTWORK")
    slotsSep:SetSize(1, 12)
    slotsSep:SetPoint("CENTER", slotsText, "LEFT", -math.floor(CURRENCY_GAP / 2), 0)
    Theme.Paint(slotsSep, "muted", 0.45)
    local function UpdateSlotsSep()
        local hasSlots = (slotsText:GetText() or "") ~= ""
        slotsSep:SetShown(hasSlots and (moneyText:GetText() or "") ~= "")
        if hasSlots then
            moneyText:SetPoint("RIGHT", slotsText, "LEFT", -CURRENCY_GAP, 0)
        else
            moneyText:SetPoint("RIGHT", slotsText, "RIGHT", 0, 0)
        end
    end

    -- Bank only: sends all depositable reagents into the bank in one click.
    local dep
    if opts.onDepositReagents then
        dep = CreateFrame("Button", nil, ftr)
        dep:SetHeight(20)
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
    ftr._depBtn = dep

    -- With Who Won That: what this window's containers are worth (hover for the breakdown).
    -- opts.showValue is "bags" or "bank", so each window counts only its own items.
    local valueBtn, valueText
    if opts.showValue then
        valueBtn = CreateFrame("Button", nil, ftr)
        valueBtn._valueKind = opts.showValue
        valueBtn:SetHeight(20)
        if dep then valueBtn:SetPoint("LEFT", dep, "RIGHT", 14, 0) end
        valueText = valueBtn:CreateFontString(nil, "OVERLAY")
        Theme.SetFont(valueText, 11, "")
        valueText:SetPoint("LEFT")
        Theme.PaintText(valueText, "muted", 1)
        valueBtn:SetScript("OnEnter", ShowValueTooltip)
        valueBtn:SetScript("OnLeave", HideWidgetTooltip)
        valueBtn:Hide()
    end
    ftr._valueBtn = valueBtn
    PlaceLeftRun(ftr)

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
        -- Thin divider between this currency and the next amount on its right.
        local sep = tb:CreateTexture(nil, "ARTWORK")
        sep:SetSize(1, 12)
        sep:SetPoint("CENTER", tb, "RIGHT", math.floor(CURRENCY_GAP / 2), 0)
        Theme.Paint(sep, "muted", 0.45)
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

    grip._window = parent
    grip._resize = opts.resize
    grip:SetScript("OnMouseDown", function(self, btn)
        if btn == "LeftButton" and self._resize then StartGripDrag(self) end
    end)
    grip:SetScript("OnMouseUp", StopGripDrag)

    -- The footer starts right of the window's sidebar column, which runs down to the bottom edge.
    function ftr:AttachSidebar(sb)
        self:SetPoint("BOTTOMLEFT", sb, "BOTTOMRIGHT", 0, 0)
    end

    -- Moves a header action button to the footer's left end and frames it like an item slot.
    function ftr:DockSlotButton(btn)
        if not btn then return end
        btn._docked = true
        btn:SetParent(self)
        btn:ClearAllPoints()
        btn:SetSize(DOCK_SIZE, DOCK_SIZE)
        btn:SetPoint("LEFT", self, "LEFT", 6, 0)
        local plate = btn:CreateTexture(nil, "BACKGROUND", nil, -1)
        plate:SetAllPoints(btn)
        plate:SetTexture(TEX_SLOT_BG)
        btn._restBorder = 0.85
        Theme.PaintBorder(btn._border, "edge", btn._restBorder)
        btn._icon:SetSize(DOCK_SIZE - 10, DOCK_SIZE - 10)
        self._dockBtn = btn
        if self._ammo then
            Footer.PlaceAmmoTile(self)
        else
            PlaceLeftRun(self)
        end
    end

    -- Checked again on every show: the class can be unknown while the window is built at login.
    function ftr:EnableAmmo()
        Footer.CreateAmmoTile(self)
        self:HookScript("OnShow", Footer.CreateAmmoTile)
    end

    function ftr:StopResize()
        StopGripDrag(grip)
    end

    local function SetMoneyText(text)
        moneyText:SetText(text)
        UpdateSlotsSep()
    end

    local function SetSlotsText(text)
        slotsText:SetText(text)
        UpdateSlotsSep()
    end

    function ftr:UpdateMoney()
        if opts.hideMoney then
            SetMoneyText("")
            return
        end
        local money = GetMoney and GetMoney() or 0
        SetMoneyText(FormatMoney(money))
    end

    function ftr:SetMoneyAmount(copper)
        SetMoneyText(FormatMoney(copper or 0))
    end

    function ftr:UpdateValue()
        if not valueBtn then return end
        local companions = ns.Companions
        local total = companions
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
        local leftRight = LeftRunRight(self)
        local budgetLeft = (moneyLeft and leftRight > 0 and moneyLeft > leftRight) and (leftRight + 10) or nil
        local cursorX = moneyLeft and (moneyLeft - CURRENCY_GAP) or nil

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
                tb:SetPoint("RIGHT", anchor, "LEFT", -CURRENCY_GAP, 0)
                tb:Show()
                anchor = tb
                if cursorX then
                    cursorX = cursorX - w - CURRENCY_GAP
                end
            else
                break
            end
        end
    end

    function ftr:UpdateSlotCounts(mainFree, mainTotal, reagFree, reagTotal, extraLabel)
        if extraLabel then
            SetSlotsText(extraLabel)
            return
        end
        local function FmtPair(free, total)
            return string.format("%d / %d", math.max(0, total - free), total)
        end

        local text = FmtPair(mainFree or 0, mainTotal or 0)
        if (reagTotal or 0) > 0 then
            text = text .. "  |cff8892a0" .. L("reagent_bag") .. ": " .. FmtPair(reagFree or 0, reagTotal) .. "|r"
        end
        SetSlotsText(text)
    end

    ftr:UpdateMoney()
    return ftr
end
