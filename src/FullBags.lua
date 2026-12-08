-- MonraBagSystem: when the game says the inventory is full (looting, quest rewards, buying...), offer an item
-- from the general bags for destruction to make room: the cheapest junk first, then the cheapest other item.
-- "Cheapest" uses Who Won That's value (auction, disenchant or vendor) when it is loaded, else the vendor price.
-- Nothing is destroyed without the green check; pinned, set, quest and refundable items are never offered.
local _, ns = ...

local L = ns.L
local Print = ns.Print
local IsSecret = ns.IsSecret
local FormatMoney = ns.FormatMoney
local Theme = ns.Theme
local Data = ns.Data
local Categories = ns.CategoryManager
local Dialog = ns.Dialog
local ShowWidgetTooltip, HideWidgetTooltip = ns.ShowWidgetTooltip, ns.HideWidgetTooltip

local FullBags = {}
ns.FullBags = FullBags

local GetSlotsFn = C_Container.GetContainerNumSlots
local GetFreeSlotsFn = C_Container.GetContainerNumFreeSlots
local GetContainerItemInfoFn = C_Container.GetContainerItemInfo
local GetLinkFn = C_Container.GetContainerItemLink
local GetPurchaseInfoFn = C_Container.GetContainerItemPurchaseInfo
local GetQuestInfoFn = C_Container.GetContainerItemQuestInfo
local PickupFn = C_Container.PickupContainerItem
local GetItemInfoFn = C_Item.GetItemInfo

local TEX_YES = "Interface\\RaidFrame\\ReadyCheck-Ready"
local TEX_NO = "Interface\\RaidFrame\\ReadyCheck-NotReady"
local TEX_NEXT = "Interface\\ChatFrame\\ChatFrameExpandArrow"
-- After "keep", repeated full-bag errors (looting a whole corpse, spam-clicking a reward) stay quiet a while.
local MUTE_SECONDS = 60

local _win
local _candidates = {}
local _index = 1
local _mutedUntil = 0

-- Bags whose free slots take any item: the backpack and plain bags, never quivers or profession bags.
local function IsGeneralBag(bag)
    local size = GetSlotsFn(bag) or 0
    if size <= 0 then return false end
    local _, family = GetFreeSlotsFn(bag)
    return bag == 0 or (not IsSecret(family) and (family or 0) == 0)
end

local function IsQuestSlot(bag, slot)
    if not GetQuestInfoFn then return false end
    local q = GetQuestInfoFn(bag, slot)
    if not q then return false end
    if IsSecret(q.isQuestItem) or IsSecret(q.questID) then return true end
    return q.isQuestItem == true or q.questID ~= nil
end

local function IsRefundable(bag, slot)
    if not GetPurchaseInfoFn then return false end
    local p = GetPurchaseInfoFn(bag, slot, false)
    return p ~= nil and (p.refundSeconds or 0) > 0
end

-- What a whole stack is worth and where that figure comes from (a Who Won That source or "vendor").
local function StackWorth(link, sellPrice, count)
    local companions = ns.Companions
    local value, source
    if companions and link then value, source = companions.ItemValue(link) end
    if not value then value, source = sellPrice, "vendor" end
    return value * count, source
end

-- Every item the player could reasonably lose: junk first, then the rest, each cheapest whole stack first.
local function CollectCandidates()
    wipe(_candidates)
    local setGear = Categories:GetSetGearLookup() or {}
    local merchant = ns.Merchant
    for bag = 0, 5 do
        if IsGeneralBag(bag) then
            for slot = 1, GetSlotsFn(bag) or 0 do
                local info = GetContainerItemInfoFn(bag, slot)
                if info and info.itemID and not info.isLocked and not info.hasNoValue then
                    local link = info.hyperlink or GetLinkFn(bag, slot)
                    local name, _, quality, _, _, _, _, _, _, _, sellPrice = GetItemInfoFn(link or info.itemID)
                    local keep = not name
                        or Data.IsItemPinned(link, info.itemID)
                        or setGear[bag * 1000 + slot]
                        or IsQuestSlot(bag, slot)
                        or IsRefundable(bag, slot)
                        or (merchant and merchant.QuestNeedsItem(info.itemID))
                    local count = info.stackCount or 1
                    local value, source = 0, nil
                    if not keep then value, source = StackWorth(link, sellPrice or 0, count) end
                    -- An item worth nothing anywhere (a hearthstone, a key) is never the one to lose.
                    if not keep and value > 0 then
                        quality = quality or info.quality or 1
                        _candidates[#_candidates + 1] = {
                            bag = bag, slot = slot, itemID = info.itemID, link = link, name = name,
                            quality = quality, count = count, icon = info.iconFileID,
                            value = value, source = source, vendor = (sellPrice or 0) * count,
                            junk = Categories:IsJunk(info.itemID, quality, bag, slot) == true,
                        }
                    end
                end
            end
        end
    end
    table.sort(_candidates, function(a, b)
        if a.junk ~= b.junk then return a.junk end
        if a.value ~= b.value then return a.value < b.value end
        if a.quality ~= b.quality then return a.quality < b.quality end
        return a.bag * 1000 + a.slot < b.bag * 1000 + b.slot
    end)
end

local function GeneralFreeSlots()
    local free = 0
    for bag = 0, 5 do
        if IsGeneralBag(bag) then free = free + (GetFreeSlotsFn(bag) or 0) end
    end
    return free
end

local function Current()
    return _candidates[_index]
end

local function ShowCandidate()
    local c = Current()
    if not c then
        _win:Hide()
        return
    end
    _win.slot:SetItem(c.icon, c.quality, c.count)
    local r, g, b = ns.QualityColor(c.quality)
    _win.name:SetText(c.name)
    _win.name:SetTextColor(r, g, b, 1)
    local worth = L("fb_worth", FormatMoney(c.value), L("value_src_" .. (c.source or "other")))
    if c.source ~= "vendor" and c.vendor > 0 then
        worth = worth .. "  |  " .. L("fb_value", FormatMoney(c.vendor))
    end
    _win.value:SetText(worth)
    _win.junk:SetShown(c.junk)
    _win.next:SetShown(#_candidates > 1)
    _win.rank:SetText(#_candidates > 1 and L("fb_rank", _index, #_candidates) or "")
end

-- The slot still holds what the popup shows: bags may have changed since it opened.
local function StillThere(c)
    local info = GetContainerItemInfoFn(c.bag, c.slot)
    return info ~= nil and info.itemID == c.itemID and not info.isLocked
end

local function Destroy()
    local c = Current()
    if not (c and StillThere(c)) then
        CollectCandidates()
        _index = 1
        ShowCandidate()
        return
    end
    if CursorHasItem() then ClearCursor() end
    PickupFn(c.bag, c.slot)
    local kind, cursorItemID = GetCursorInfo()
    if kind == "item" and cursorItemID == c.itemID then
        DeleteCursorItem()
        Print(L("fb_destroyed", c.link or c.name))
        _win:Hide()
    else
        ClearCursor()
    end
end

local function Keep()
    _mutedUntil = GetTime() + MUTE_SECONDS
    _win:Hide()
end

local function Build()
    local f = Dialog.NewWindow("MonraBagFullPrompt", 340, 196, L("fb_title"))
    f:SetPoint("TOP", UIParent, "TOP", 0, -180)
    f.close:SetScript("OnClick", Keep)

    f.question = Dialog.Text(f, 12, "muted")
    f.question:SetPoint("TOP", f.title, "BOTTOM", 0, -6)
    f.question:SetJustifyH("CENTER")
    f.question:SetText(L("fb_question"))

    local card = Dialog.Card(f, 300, 60)
    card:SetPoint("TOP", f, "TOP", 0, -64)

    f.slot = Dialog.ItemIcon(card, 44)
    f.slot:SetPoint("LEFT", card, "LEFT", 8, 0)
    f.slot:SetScript("OnEnter", function(self)
        local c = Current()
        if not c then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetBagItem(c.bag, c.slot)
        GameTooltip:Show()
    end)
    f.slot:SetScript("OnLeave", function() GameTooltip:Hide() end)

    f.name = Dialog.Text(card, 13, "text")
    f.name:SetPoint("TOPLEFT", f.slot, "TOPRIGHT", 10, -5)
    f.name:SetPoint("RIGHT", card, "RIGHT", -34, 0)
    f.name:SetWordWrap(false)
    f.value = Dialog.Text(card, 11, "muted")
    f.value:SetPoint("TOPLEFT", f.name, "BOTTOMLEFT", 0, -5)
    f.value:SetPoint("RIGHT", card, "RIGHT", -8, 0)
    f.value:SetWordWrap(false)
    f.rank = Dialog.Text(card, 10, "dim")
    f.rank:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -8, 5)
    f.junk = Dialog.Text(card, 10, "muted")
    f.junk:SetPoint("BOTTOMLEFT", f.slot, "BOTTOMRIGHT", 10, 4)
    f.junk:SetText(L("fb_junk"))
    f.junk:SetTextColor(0.62, 0.62, 0.62, 1)

    f.next = ns.Header.MakeIconButton(card, TEX_NEXT, 22, function()
        _index = _index % #_candidates + 1
        ShowCandidate()
    end, L("fb_next"))
    f.next:SetPoint("TOPRIGHT", card, "TOPRIGHT", -6, -6)

    local function Choice(tex, label, tip, onClick)
        local b = CreateFrame("Button", nil, f)
        b:SetSize(120, 40)
        local plate = b:CreateTexture(nil, "BACKGROUND")
        plate:SetAllPoints(b)
        Theme.Paint(plate, "btn", 0.85)
        local border = Theme.PaintBorder(ns.CreateInsetBorder(b, 1), "edge", 0.80)
        local icon = b:CreateTexture(nil, "ARTWORK")
        icon:SetSize(26, 26)
        icon:SetPoint("LEFT", b, "LEFT", 12, 0)
        icon:SetTexture(tex)
        local text = Dialog.Text(b, 13, "text")
        text:SetPoint("LEFT", icon, "RIGHT", 8, 0)
        text:SetText(label)
        b:SetScript("OnEnter", function(self)
            local r, g, bl = Theme.Accent()
            ns.SetInsetBorderColor(border, r, g, bl, 1)
            ShowWidgetTooltip(self, label, tip)
        end)
        b:SetScript("OnLeave", function()
            Theme.PaintBorder(border, "edge", 0.80)
            HideWidgetTooltip()
        end)
        b:SetScript("OnClick", onClick)
        return b
    end
    f.yes = Choice(TEX_YES, L("fb_destroy"), L("fb_destroy_tip"), Destroy)
    f.yes:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -6, 18)
    f.no = Choice(TEX_NO, L("fb_keep"), L("fb_keep_tip"), Keep)
    f.no:SetPoint("BOTTOMLEFT", f, "BOTTOM", 6, 18)

    f:SetScript("OnHide", function() GameTooltip:Hide() end)
    return f
end

local function IsInventoryFullError(errorType, message)
    if IsSecret(errorType) or IsSecret(message) then return false end
    if _G.LE_GAME_ERR_INV_FULL and errorType == _G.LE_GAME_ERR_INV_FULL then return true end
    return _G.ERR_INV_FULL ~= nil and message == _G.ERR_INV_FULL
end

local function OnInventoryFull()
    if Data.GetSetting("fullBagPrompt") == false then return end
    if _win and _win:IsShown() then return end
    if GetTime() < _mutedUntil then return end
    CollectCandidates()
    if #_candidates == 0 then return end
    _index = 1
    _win = _win or Build()
    ShowCandidate()
    _win:Show()
end

-- Bags changed under an open prompt: room was made some other way, or the item moved.
local function OnBagsChanged()
    if not (_win and _win:IsShown()) then return end
    if GeneralFreeSlots() > 0 then
        _win:Hide()
        return
    end
    local shown = Current()
    CollectCandidates()
    _index = 1
    for i, c in ipairs(_candidates) do
        if shown and c.bag == shown.bag and c.slot == shown.slot and c.itemID == shown.itemID then
            _index = i
            break
        end
    end
    ShowCandidate()
end

local events = CreateFrame("Frame")
pcall(events.RegisterEvent, events, "UI_ERROR_MESSAGE")
events:RegisterEvent("BAG_UPDATE_DELAYED")
events:SetScript("OnEvent", function(_, event, errorType, message)
    if event == "UI_ERROR_MESSAGE" then
        if IsInventoryFullError(errorType, message) then OnInventoryFull() end
    else
        OnBagsChanged()
    end
end)
