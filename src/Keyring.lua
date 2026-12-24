local _, ns = ...

local L = ns.L
local CreateInsetBorder = ns.CreateInsetBorder
local RegisterEscapeClose = ns.RegisterEscapeClose
local Theme = ns.Theme
local Data = ns.Data
local Slots = ns.Slots
local KeepClearOfBag = ns.KeepClearOfBag

local Keyring = {}
ns.Keyring = Keyring

local TEX_CLOSE = "Interface\\AddOns\\MonraBagSystem\\media\\close"

local KEYRING_BAG_ID = (Enum and Enum.BagIndex and Enum.BagIndex.Keyring) or -1
local GetSlotsFn = C_Container.GetContainerNumSlots
local GetContainerItemInfoFn = C_Container and C_Container.GetContainerItemInfo
local GetLinkFn = C_Container.GetContainerItemLink
local PickupItemFn = C_Container.PickupContainerItem

local _frame
local _bagCarrier
local _buttons = {}
local _previewButtons = {}
local _emptySlots = {}
local _dirty = false

local function HasLockedButtons()
    return InCombatLockdown and InCombatLockdown() and #_buttons > 0
        and _buttons[1].IsProtected and _buttons[1]:IsProtected()
end

local function ReleaseButtons()
    Slots.ReleaseItemButtons(_buttons, _frame)
    for i = #_previewButtons, 1, -1 do
        Slots.ReleaseDisplayButton(_previewButtons[i])
        _previewButtons[i] = nil
    end
    for i = #_emptySlots, 1, -1 do
        Slots.ReleaseEmptySlot(_emptySlots[i])
        _emptySlots[i] = nil
    end
end

local function EnsureFrame()
    if _frame then return _frame end

    local f = CreateFrame("Frame", "MonraBagKeyringFrame", UIParent)
    f:SetSize(220, 180)
    f:SetPoint("CENTER", UIParent, "CENTER", -220, 0)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        KeepClearOfBag(self)
    end)
    f:Hide()

    Theme.ApplyWindowBackground(f)
    Theme.CreateWindowSeam(f)

    local title = f:CreateFontString(nil, "OVERLAY")
    Theme.SetTitleFont(title, 15)
    title:SetPoint("TOPLEFT", 12, -9)
    title:SetText(L("keyring"))
    Theme.PaintText(title, "text", 1)

    local closeBtn = ns.Header.MakeIconButton(f, TEX_CLOSE, 20, function() f:Hide() end, _G.CLOSE)
    closeBtn:SetPoint("TOPRIGHT", -6, -6)

    _bagCarrier = CreateFrame("Frame", nil, f)
    _bagCarrier:SetID(KEYRING_BAG_ID)
    _bagCarrier:SetAllPoints(f)

    f:SetScript("OnShow", function() Keyring.Refresh() end)
    f:SetScript("OnHide", function()
        if not HasLockedButtons() then
            ReleaseButtons()
        else
            _dirty = true
        end
    end)

    ns.RegisterBagCompanion(f)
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

function Keyring.OnCombatEnded()
    if not _frame then return end
    if _frame:IsShown() then
        if _dirty or #_previewButtons > 0 then
            Keyring.Refresh()
        end
    elseif #_buttons > 0 or #_previewButtons > 0 then
        ReleaseButtons()
    end
end

function Keyring.Refresh()
    if not _frame or not _frame:IsShown() then
        _dirty = true
        return
    end
    if HasLockedButtons() then
        _dirty = true
        for _, btn in ipairs(_buttons) do
            Slots.UpdateButtonCombatState(btn)
        end
        return
    end
    local inCombat = InCombatLockdown and InCombatLockdown()
    _dirty = inCombat == true
    ReleaseButtons()

    local numSlots = GetSlotsFn and GetSlotsFn(KEYRING_BAG_ID) or 0
    local slotSize = Data.SLOT_SIZE
    local spacing = Data.SLOT_SPACING
    local cols = 4
    local pad = 12
    local topY = 36

    if numSlots <= 0 then
        _frame:SetSize(200, 96)
        return
    end

    local rows = math.ceil(numSlots / cols)
    _frame:SetSize(pad * 2 + cols * slotSize + (cols - 1) * spacing, topY + pad + rows * slotSize + (rows - 1) * spacing)

    for slot = 1, numSlots do
        local col = (slot - 1) % cols
        local row = math.floor((slot - 1) / cols)
        local x = pad + col * (slotSize + spacing)
        local y = -(topY + row * (slotSize + spacing))

        local info = GetContainerItemInfoFn and GetContainerItemInfoFn(KEYRING_BAG_ID, slot)
        if info and info.itemID then
            local isPreview = inCombat == true
            local btn
            if not isPreview then
                btn = Slots.AcquireItemButton(_bagCarrier, KEYRING_BAG_ID, slot, slotSize)
            end
            if not btn then
                btn = Slots.AcquireDisplayButton(_frame, slotSize)
                isPreview = true
            end
            if btn then
                Slots.PlaceButton(btn, _frame, x, y)
                local link = info.hyperlink or (GetLinkFn and GetLinkFn(KEYRING_BAG_ID, slot))
                Slots.UpdateItemSlot(btn, {
                    bag = KEYRING_BAG_ID,
                    slot = slot,
                    info = info,
                    itemLink = link,
                }, { isBank = false })
                if isPreview then
                    _previewButtons[#_previewButtons + 1] = btn
                else
                    _buttons[#_buttons + 1] = btn
                end
            end
        else
            local empty = Slots.AcquireEmptySlot(_frame, slotSize)
            empty:ClearAllPoints()
            empty:SetPoint("TOPLEFT", _frame, "TOPLEFT", x, y)
            Slots.Meta(empty).onDrop = function()
                if CursorHasItem and CursorHasItem() and PickupItemFn then
                    PickupItemFn(KEYRING_BAG_ID, slot)
                end
            end
            _emptySlots[#_emptySlots + 1] = empty
        end
    end
end

function Keyring.FlashItemID(itemID)
    if not _frame or not _frame:IsShown() then return end
    for _, btn in ipairs(_buttons) do Slots.TriggerFlashIfMatch(btn, itemID) end
    for _, btn in ipairs(_previewButtons) do Slots.TriggerFlashIfMatch(btn, itemID) end
end

function Keyring.Toggle()
    local f = EnsureFrame()
    if f:IsShown() then
        f:Hide()
    else
        local bagFrame = ns.BagWindow and ns.BagWindow.GetFrame and ns.BagWindow.GetFrame()
        if bagFrame and bagFrame:IsShown() then
            f:ClearAllPoints()
            -- Flush against the window's left side, starting under the crest that sticks out of the corner.
            f:SetPoint("TOPRIGHT", bagFrame, "TOPLEFT", 0, -36)
        end
        f:Show()
        KeepClearOfBag(f)
    end
end
