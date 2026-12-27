local _, ns = ...

local L = ns.L
local CreateInsetBorder = ns.CreateInsetBorder
local SetInsetBorderColor = ns.SetInsetBorderColor
local ShowWidgetTooltip = ns.ShowWidgetTooltip
local HideWidgetTooltip = ns.HideWidgetTooltip
local Theme = ns.Theme
local Categories = ns.CategoryManager
local Data = ns.Data

local Selector = {}
ns.Select = Selector

local _mode = "none" -- "none" | "pin" | "junk" | "assign" | "sortlock"
local _targetCatIdx = nil
local _registeredSlots = { bags = {}, bank = {} } -- scoped lists of { btn, data, isBank }
local _overlay
local _banner
local _bannerText
local _hoverBox
local _plusPool = {}

local function NotifyRefresh()
    if ns.BagWindow and ns.BagWindow.RefreshIfShown then
        ns.BagWindow.RefreshIfShown()
    end
    if ns.BankWindow and ns.BankWindow.RefreshIfShown then
        ns.BankWindow.RefreshIfShown()
    end
end

-- Every window refresh registers each tile again: the entry tables are reused, not remade.
local _freeEntries = {}

local function ReleaseEntries(list)
    if not list then return end
    for i = #list, 1, -1 do
        local entry = list[i]
        entry.btn, entry.data = nil, nil
        _freeEntries[#_freeEntries + 1] = entry
        list[i] = nil
    end
end

function Selector.ClearRegisteredSlots(scope)
    if scope then
        ReleaseEntries(_registeredSlots[scope])
        return
    end
    for _, list in pairs(_registeredSlots) do
        ReleaseEntries(list)
    end
end

function Selector.RegisterSlot(btn, data, isBank)
    if not btn or not data or not data.info then return end
    local list = _registeredSlots[isBank and "bank" or "bags"]
    local entry = _freeEntries[#_freeEntries] or {}
    _freeEntries[#_freeEntries] = nil
    entry.btn, entry.data, entry.isBank = btn, data, isBank == true
    list[#list + 1] = entry
end

function Selector.GetMode()
    return _mode, _targetCatIdx
end

function Selector.IsActive()
    return _mode ~= "none"
end

-------------------------------------------------------------------------------
--  Hit-testing live slot buttons under cursor (bags + open bank)
-------------------------------------------------------------------------------

local function GetScaledCursorPos()
    local scale = UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
    if not GetCursorPosition then return 0, 0 end
    local cx, cy = GetCursorPosition()
    return (cx or 0) / scale, (cy or 0) / scale
end

local function IsPointInFrame(frame, ux, uy)
    if not frame or not frame.IsVisible or not frame:IsVisible() then return false end
    local l, r, b, t = frame:GetLeft(), frame:GetRight(), frame:GetBottom(), frame:GetTop()
    if not (l and r and b and t) then return false end
    local fScale = frame:GetEffectiveScale() or 1
    local uScale = (UIParent and UIParent:GetEffectiveScale()) or 1
    local ratio = fScale / uScale
    l, r, b, t = l * ratio, r * ratio, b * ratio, t * ratio
    return ux >= l and ux <= r and uy >= b and uy <= t
end

local SLOT_SCOPES = { "bags", "bank" }

local function FindSlotUnderCursor()
    local ux, uy = GetScaledCursorPos()
    for _, scope in ipairs(SLOT_SCOPES) do
        for _, entry in ipairs(_registeredSlots[scope]) do
            if IsPointInFrame(entry.btn, ux, uy) then
                return entry.btn, entry.data, entry.isBank
            end
        end
    end
    return nil, nil, false
end

local function IsCursorInsideOpenWindows()
    local ux, uy = GetScaledCursorPos()
    local bagFrame = ns.BagWindow and ns.BagWindow.GetFrame and ns.BagWindow.GetFrame()
    if IsPointInFrame(bagFrame, ux, uy) then return true end
    local bankFrame = ns.BankWindow and ns.BankWindow.GetFrame and ns.BankWindow.GetFrame()
    if IsPointInFrame(bankFrame, ux, uy) then return true end
    return false
end

-------------------------------------------------------------------------------
--  Handle item click in selection mode
-------------------------------------------------------------------------------

local function ApplyActionToSlot(data)
    local info = data and data.info
    if not info or not info.itemID then return end
    local itemID = info.itemID
    local link = data.itemLink or info.hyperlink

    if _mode == "pin" then
        Data.TogglePin(link, itemID)
        NotifyRefresh()
    elseif _mode == "junk" then
        Categories:ToggleJunk(itemID)
        NotifyRefresh()
    elseif _mode == "sortlock" then
        if data and data.bag ~= nil and data.slot ~= nil then
            Data.ToggleSlotLocked(data.bag, data.slot)
            NotifyRefresh()
        end
    elseif _mode == "assign" and _targetCatIdx then
        local cat = Categories:GetCategories()[_targetCatIdx]
        if cat then
            local assignments = ns.accountDB and ns.accountDB.itemAssignments
            local manual = assignments and assignments[itemID]
            if manual == cat._defaultName then
                Categories:UnassignItem(itemID)
            else
                Categories:AssignItem(itemID, cat._defaultName)
            end
            NotifyRefresh()
        end
    end
end

-- The pad's buttons never pass through the overlay, so they hand their slot over directly.
function Selector.ApplyToButton(btn)
    if _mode == "none" then return end
    for _, scope in ipairs(SLOT_SCOPES) do
        for _, entry in ipairs(_registeredSlots[scope]) do
            if entry.btn == btn then
                ApplyActionToSlot(entry.data)
                return
            end
        end
    end
end

-------------------------------------------------------------------------------
--  Overlay banner & hover box
-------------------------------------------------------------------------------

local function EnsureOverlay()
    if _overlay then return _overlay end

    local ov = CreateFrame("Button", "MonraBagSelectOverlay", UIParent)
    ov:SetAllPoints(UIParent)
    ov:SetFrameStrata("FULLSCREEN_DIALOG")
    ov:SetFrameLevel(100)
    ov:EnableMouse(true)
    ov:EnableKeyboard(true)
    ov:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    ov:Hide()
    -- Keys reach the game from the first press; a fight can start before the overlay has seen one.
    ov:SetScript("OnShow", function(self)
        if self.SetPropagateKeyboardInput and not InCombatLockdown() then
            self:SetPropagateKeyboardInput(true)
        end
    end)

    local banner = CreateFrame("Frame", nil, ov)
    banner:SetSize(420, 34)
    banner:SetPoint("TOP", UIParent, "TOP", 0, -48)
    Theme.ApplyWindowBackground(banner, 0.94)
    local bBorder = CreateInsetBorder(banner, 1, Theme.Accent())

    local text = banner:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(text, 12, "")
    text:SetPoint("CENTER", banner, "CENTER", 0, 0)
    Theme.PaintText(text, "text", 1)

    local hover = CreateFrame("Frame", nil, ov)
    hover:SetFrameStrata("FULLSCREEN_DIALOG")
    hover:SetFrameLevel(105)
    hover:Hide()
    local hBg = hover:CreateTexture(nil, "ARTWORK")
    hBg:SetAllPoints(hover)
    hBg:SetColorTexture(0.05, 0.82, 0.62, 0.25)
    local hBorder = CreateInsetBorder(hover, 2, Theme.Accent())
    hover._bg = hBg
    hover._border = hBorder

    ov:SetScript("OnClick", function(_, mouseBtn)
        if mouseBtn == "RightButton" then
            Selector.ExitMode()
            return
        end
        local btn, data = FindSlotUnderCursor()
        if btn and data then
            ApplyActionToSlot(data)
            return
        end
        if not IsCursorInsideOpenWindows() then
            Selector.ExitMode()
        end
    end)

    ov:SetScript("OnKeyDown", function(self, key)
        local inCombat = InCombatLockdown and InCombatLockdown()
        if key == "ESCAPE" then
            if self.SetPropagateKeyboardInput and not inCombat then
                self:SetPropagateKeyboardInput(false)
            end
            Selector.ExitMode()
        elseif self.SetPropagateKeyboardInput and not inCombat then
            self:SetPropagateKeyboardInput(true)
        end
    end)

    -- Runs every frame while the mode is on: only re-anchor and repaint when the hovered tile or the mode changes.
    local hoveredBtn, hoveredMode
    ov:SetScript("OnHide", function() hoveredBtn, hoveredMode = nil, nil end)
    ov:SetScript("OnUpdate", function()
        local btn, data = FindSlotUnderCursor()
        if not (btn and data) then btn = nil end
        if btn == hoveredBtn and _mode == hoveredMode then return end
        hoveredBtn, hoveredMode = btn, _mode
        if btn then
            hover:ClearAllPoints()
            hover:SetAllPoints(btn)
            if _mode == "junk" then
                hBg:SetColorTexture(0.95, 0.78, 0.22, 0.30)
                SetInsetBorderColor(hBorder, 0.95, 0.78, 0.22, 1)
            elseif _mode == "sortlock" then
                hBg:SetColorTexture(0.95, 0.55, 0.18, 0.28)
                SetInsetBorderColor(hBorder, 0.95, 0.55, 0.18, 1)
            else
                local ar, ag, ab = Theme.Accent()
                hBg:SetColorTexture(ar, ag, ab, 0.28)
                SetInsetBorderColor(hBorder, ar, ag, ab, 1)
            end
            hover:Show()
        else
            hover:Hide()
        end
    end)

    Theme.OnRestyle(function()
        hoveredBtn = nil -- repaint the hover box in the new accent on the next frame
        if _mode == "junk" then
            SetInsetBorderColor(bBorder, 0.95, 0.78, 0.22, 0.95)
        elseif _mode == "sortlock" then
            SetInsetBorderColor(bBorder, 0.95, 0.55, 0.18, 0.95)
        else
            SetInsetBorderColor(bBorder, Theme.Accent())
        end
    end)

    _overlay = ov
    _banner = banner
    _banner._border = bBorder
    _bannerText = text
    _hoverBox = hover
    return ov
end

-- The hint is one long line in some languages: the banner grows to hold it instead of letting it spill out.
local function SetBannerText(msg)
    _bannerText:SetText(msg)
    _banner:SetWidth(math.max(420, math.ceil(_bannerText:GetStringWidth()) + 40))
end

function Selector.ExitMode()
    if _mode == "none" then return end
    _mode = "none"
    _targetCatIdx = nil
    if _hoverBox then _hoverBox:Hide() end
    if _overlay then _overlay:Hide() end
    NotifyRefresh()
end

-- The overlay takes the mouse and the keyboard, so it has no place in a fight.
local function BlockedByCombat()
    if not InCombatLockdown() then return false end
    ns.Print(_G.ERR_NOT_IN_COMBAT or "")
    return true
end

function Selector.EnterPinSelectMode()
    if _mode == "pin" then
        Selector.ExitMode()
        return
    end
    if BlockedByCombat() then return end
    local ov = EnsureOverlay()
    _mode = "pin"
    _targetCatIdx = nil
    SetBannerText(L(ns.Pad and ns.Pad.IsActive() and "pad_pin_hint" or "pin_hint"))
    SetInsetBorderColor(_banner._border, Theme.Accent())
    ov:Show()
    NotifyRefresh()
end

function Selector.EnterJunkMarkMode()
    if _mode == "junk" then
        Selector.ExitMode()
        return
    end
    if BlockedByCombat() then return end
    local ov = EnsureOverlay()
    _mode = "junk"
    _targetCatIdx = nil
    SetBannerText(L("junk_mode_active"))
    SetInsetBorderColor(_banner._border, 0.95, 0.78, 0.22, 0.95)
    ov:Show()
    NotifyRefresh()
end

function Selector.EnterSortLockMode()
    if _mode == "sortlock" then
        Selector.ExitMode()
        return
    end
    if BlockedByCombat() then return end
    local ov = EnsureOverlay()
    _mode = "sortlock"
    _targetCatIdx = nil
    SetBannerText(L("sort_lock_mode"))
    SetInsetBorderColor(_banner._border, 0.95, 0.55, 0.18, 0.95)
    ov:Show()
    NotifyRefresh()
end

function Selector.EnterAssignSelectMode(categoryIndex)
    if _mode == "assign" and _targetCatIdx == categoryIndex then
        Selector.ExitMode()
        return
    end
    local cat = Categories:GetCategories()[categoryIndex]
    if not cat then return end
    if cat.isJunk then
        Selector.EnterJunkMarkMode()
        return
    end
    if cat.isPinned then
        Selector.EnterPinSelectMode()
        return
    end
    if BlockedByCombat() then return end
    local ov = EnsureOverlay()
    _mode = "assign"
    _targetCatIdx = categoryIndex
    SetBannerText(L("assign_plus_tip") .. ": " .. cat.name)
    SetInsetBorderColor(_banner._border, Theme.Accent())
    ov:Show()
    NotifyRefresh()
end

-------------------------------------------------------------------------------
--  Cursor drop onto Pin / Junk / Custom Category
-------------------------------------------------------------------------------

function Selector.HandleCursorDropOnCategory(categoryIndex)
    if not CursorHasItem or not CursorHasItem() then return false end
    local infoType, itemID, itemLink = GetCursorInfo()
    if infoType ~= "item" or not itemID then return false end

    local cat = Categories:GetCategories()[categoryIndex]
    if not cat then return false end

    if cat.isPinned then
        if not Data.IsItemPinned(itemLink, itemID) then
            Data.TogglePin(itemLink, itemID)
        end
    elseif cat.isJunk then
        Categories:AssignItem(itemID, Categories.JUNK_KEY)
    elseif Categories:CanAssignToCategory(categoryIndex) then
        Categories:AssignItem(itemID, cat._defaultName)
    else
        return false
    end

    if ClearCursor then ClearCursor() end
    NotifyRefresh()
    return true
end

-------------------------------------------------------------------------------
--  Plus (+) slot button pool for Pin and Category sections
-------------------------------------------------------------------------------

function Selector.AcquirePlusButton(parent, size, kind, categoryIndex)
    local btn = table.remove(_plusPool)
    if not btn then
        btn = CreateFrame("Button", nil, parent)
        local bg = btn:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(btn)
        Theme.Paint(bg, "btn", 0.70)
        btn._bg = bg
        btn._border = Theme.PaintBorder(CreateInsetBorder(btn, 1), "edge2", 0.80)

        local label = btn:CreateFontString(nil, "OVERLAY")
        label:SetPoint("CENTER", 0, 1)
        btn._label = label

        btn:SetScript("OnEnter", function(self)
            local ar, ag, ab = Theme.Accent()
            SetInsetBorderColor(self._border, ar, ag, ab, 0.95)
            self._label:SetTextColor(ar, ag, ab, 1)
            local tip = self._kind == "pin" and L("pin_plus_tip") or L("assign_plus_tip")
            ShowWidgetTooltip(self, tip)
        end)
        btn:SetScript("OnLeave", function(self)
            Theme.PaintBorder(self._border, "edge2", 0.80)
            Theme.PaintText(self._label, "muted", 0.95)
            HideWidgetTooltip()
        end)
        btn:SetScript("OnClick", function(self)
            if CursorHasItem and CursorHasItem() then
                if self._kind == "pin" then
                    local infoType, itemID, itemLink = GetCursorInfo()
                    if infoType == "item" and itemID then
                        if not Data.IsItemPinned(itemLink, itemID) then
                            Data.TogglePin(itemLink, itemID)
                        end
                        if ClearCursor then ClearCursor() end
                        NotifyRefresh()
                        return
                    end
                elseif self._catIdx and Selector.HandleCursorDropOnCategory(self._catIdx) then
                    return
                end
            end
            if self._kind == "pin" then
                Selector.EnterPinSelectMode()
            elseif self._catIdx then
                Selector.EnterAssignSelectMode(self._catIdx)
            end
        end)
        btn:SetScript("OnReceiveDrag", function(self)
            if self._kind == "pin" then
                local infoType, itemID, itemLink = GetCursorInfo()
                if infoType == "item" and itemID then
                    if not Data.IsItemPinned(itemLink, itemID) then
                        Data.TogglePin(itemLink, itemID)
                    end
                    if ClearCursor then ClearCursor() end
                    NotifyRefresh()
                end
            elseif self._catIdx then
                Selector.HandleCursorDropOnCategory(self._catIdx)
            end
        end)
    end

    if btn:GetParent() ~= parent then btn:SetParent(parent) end
    btn:SetSize(size, size)
    btn._kind = kind
    btn._catIdx = categoryIndex
    Theme.SetFont(btn._label, math.max(14, math.floor(size * 0.48)), "OUTLINE")
    btn._label:SetText("+")
    Theme.PaintText(btn._label, "muted", 0.95)
    Theme.PaintBorder(btn._border, "edge2", 0.80)
    btn:Show()
    return btn
end

function Selector.ReleasePlusButton(btn)
    if not btn then return end
    btn:Hide()
    btn:ClearAllPoints()
    btn._catIdx = nil
    _plusPool[#_plusPool + 1] = btn
end
