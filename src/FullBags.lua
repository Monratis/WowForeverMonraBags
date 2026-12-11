-- MonraBagSystem: when the game says the inventory is full (looting, quest rewards, buying...), offer an item
-- from the general bags for destruction to make room: the cheapest junk first, then the cheapest other item.
-- "Cheapest" uses Who Won That's value (auction, disenchant or vendor) when it is loaded, else the vendor price.
-- Nothing is destroyed without the green check; pinned, set, quest and refundable items and
-- profession tools (Mining Pick, Philosopher's Stone, enchanting rods, fishing poles...) are never offered.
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

local TEX_ARROW = "Interface\\AddOns\\MonraBagSystem\\media\\arrow-left"
local SEP = "  \194\183  "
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

-- Reusable profession tools: a recipe or gathering node needs them in the bags, and losing one means a trip
-- back to a trainer or a rare drop, whatever little it sells for.
local PROFESSION_TOOL_IDS = {
    [2901] = true,  -- Mining Pick
    [5956] = true,  -- Blacksmith Hammer
    [7005] = true,  -- Skinning Knife
    [6219] = true,  -- Arclight Spanner
    [10498] = true, -- Gyromatic Micro-Adjustor
    [9149] = true,  -- Philosopher's Stone
    [13503] = true, -- Alchemist's Stone
    [15846] = true, -- Salt Shaker
    [19901] = true, -- Zulian Slicer (skinning)
    [20815] = true, -- Jeweler's Kit
    [40772] = true, -- Gnomish Army Knife
    [6218] = true,  -- Runed Copper Rod
    [6339] = true,  -- Runed Silver Rod
    [11130] = true, -- Runed Golden Rod
    [11145] = true, -- Runed Truesilver Rod
    [16207] = true, -- Runed Arcanite Rod
    [22461] = true, -- Runed Fel Iron Rod
    [22462] = true, -- Runed Adamantite Rod
    [22463] = true, -- Runed Eternium Rod
    [44452] = true, -- Runed Titanium Rod
}

local IC = Enum and Enum.ItemClass or {}
local IC_KEY = IC.Key or 13
local IC_PROFESSION = IC.Profession or 19
local IC_WEAPON = IC.Weapon or 2
local WEAPON_SUB_FISHINGPOLE = (Enum and Enum.ItemWeaponSubclass and Enum.ItemWeaponSubclass.Fishingpole) or 20

-- Tools for professions (the known list, profession equipment, fishing poles) and keys are never offered.
local function IsProfessionTool(itemID)
    if PROFESSION_TOOL_IDS[itemID] then return true end
    local _, _, _, _, _, classID, subClassID = C_Item.GetItemInfoInstant(itemID)
    if classID == IC_KEY or classID == IC_PROFESSION then return true end
    return classID == IC_WEAPON and subClassID == WEAPON_SUB_FISHINGPOLE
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
                        or IsProfessionTool(info.itemID)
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
                            junk = Categories:IsJunk(info.itemID, quality, bag, slot, link) == true,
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
    _win.value:SetText(L("fb_worth", FormatMoney(c.value), L("value_src_" .. (c.source or "other"))))
    local notes = {}
    if c.junk then notes[#notes + 1] = L("fb_junk") end
    if c.source ~= "vendor" and c.vendor > 0 and c.vendor ~= c.value then
        notes[#notes + 1] = L("fb_value", FormatMoney(c.vendor))
    end
    _win.note:SetText(table.concat(notes, SEP))
    local many = #_candidates > 1
    _win.prev:SetShown(many)
    _win.next:SetShown(many)
    _win.rank:SetText(many and L("fb_rank", _index, #_candidates) or "")
end

local function Step(delta)
    _index = (_index - 1 + delta) % #_candidates + 1
    ShowCandidate()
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

-- A themed dialog button that also explains itself in a tooltip.
local function Choice(parent, label, tip, onClick)
    local b = Dialog.Button(parent, label, 132, onClick)
    b:SetHeight(28)
    b:HookScript("OnEnter", function(self) ShowWidgetTooltip(self, label, tip) end)
    b:HookScript("OnLeave", HideWidgetTooltip)
    return b
end

local function Build()
    local f = Dialog.NewWindow("MonraBagFullPrompt", 344, 192, L("fb_title"))
    f:SetPoint("TOP", UIParent, "TOP", 0, -180)
    f.close:SetScript("OnClick", Keep)

    f.question = Dialog.Text(f, 12, "muted")
    f.question:SetPoint("TOP", f.title, "BOTTOM", 0, -6)
    f.question:SetJustifyH("CENTER")
    f.question:SetText(L("fb_question"))

    local card = Dialog.Card(f, 312, 64)
    card:SetPoint("TOP", f, "TOP", 0, -66)

    f.slot = Dialog.ItemIcon(card, 46)
    f.slot:SetPoint("LEFT", card, "LEFT", 9, 0)
    f.slot:SetScript("OnEnter", function(self)
        local c = Current()
        if not c then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetBagItem(c.bag, c.slot)
        GameTooltip:Show()
    end)
    f.slot:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Browsing: arrows with the position between them, in the bottom right corner of the card.
    f.next = ns.Header.MakeIconButton(card, TEX_ARROW, 18, function() Step(1) end, L("fb_next"))
    f.next:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -5, 4)
    f.next._icon:SetTexCoord(1, 0, 0, 1)
    f.rank = Dialog.Text(card, 10, "dim")
    f.rank:SetPoint("RIGHT", f.next, "LEFT", -2, 0)
    f.prev = ns.Header.MakeIconButton(card, TEX_ARROW, 18, function() Step(-1) end, L("fb_prev"))
    f.prev:SetPoint("RIGHT", f.rank, "LEFT", -2, 0)

    f.name = Dialog.Text(card, 13, "text")
    f.name:SetPoint("TOPLEFT", f.slot, "TOPRIGHT", 10, -1)
    f.name:SetPoint("RIGHT", card, "RIGHT", -8, 0)
    f.name:SetWordWrap(false)
    f.value = Dialog.Text(card, 11, "muted")
    f.value:SetPoint("TOPLEFT", f.name, "BOTTOMLEFT", 0, -4)
    f.value:SetPoint("RIGHT", card, "RIGHT", -8, 0)
    f.value:SetWordWrap(false)
    f.note = Dialog.Text(card, 10, "dim")
    f.note:SetPoint("TOPLEFT", f.value, "BOTTOMLEFT", 0, -3)
    f.note:SetPoint("RIGHT", f.prev, "LEFT", -6, 0)
    f.note:SetWordWrap(false)

    f.yes = Choice(f, L("fb_destroy"), L("fb_destroy_tip"), Destroy)
    f.yes:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -5, 18)
    f.no = Choice(f, L("fb_keep"), L("fb_keep_tip"), Keep)
    f.no:SetPoint("BOTTOMLEFT", f, "BOTTOM", 5, 18)

    f:SetScript("OnHide", function() GameTooltip:Hide() end)
    return f
end

local function IsInventoryFullError(errorType, message)
    if IsSecret(errorType) or IsSecret(message) then return false end
    if _G.LE_GAME_ERR_INV_FULL and errorType == _G.LE_GAME_ERR_INV_FULL then return true end
    return _G.ERR_INV_FULL ~= nil and message == _G.ERR_INV_FULL
end

local function OnInventoryFull()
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
