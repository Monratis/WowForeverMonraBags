local _, ns = ...

local L = ns.L
local Print = ns.Print
local IsSecret = ns.IsSecret
local FormatMoney = ns.FormatMoney
local SpecialBags = ns.SpecialBags
local FifthSlotFamily = ns.FifthSlotFamily
local Categories = ns.CategoryManager
local Data = ns.Data
local GearSell = ns.GearSell

local Merchant = {}
ns.Merchant = Merchant

local GetSlotsFn = C_Container.GetContainerNumSlots
local GetContainerItemInfoFn = C_Container and C_Container.GetContainerItemInfo
local GetLinkFn = C_Container.GetContainerItemLink
local GetPurchaseInfoFn = C_Container and C_Container.GetContainerItemPurchaseInfo
local UseItemFn = C_Container.UseContainerItem
local GetItemInfoFn = C_Item.GetItemInfo

local _merchantOpen = false
local _pendingTopUpRepair = false

function Merchant.IsMerchantOpen()
    return _merchantOpen
end

-- With Quest Tracker Pro installed, an item marked as junk is still kept when a quest in the log needs it
-- or it starts a quest the character can still take (the same rule Who Won That uses for its auto rolls).
local function QuestNeedsItem(itemID)
    local qtp = _G.QuestTrackerProAPI
    if type(qtp) ~= "table" or type(qtp.GetItemQuestInfo) ~= "function" then return false end
    if type(qtp.IsReady) == "function" and qtp.IsReady() ~= true then return false end
    local ok, info = pcall(qtp.GetItemQuestInfo, itemID)
    if not ok or type(info) ~= "table" then return false end
    if type(info.neededBySelf) == "table" and #info.neededBySelf > 0 then return true end
    local starts = info.startsQuest
    return type(starts) == "table" and starts.fits == true and starts.status ~= "done"
end
Merchant.QuestNeedsItem = QuestNeedsItem

-- Our auto-sell / auto-repair run when switched on here, unless the player gave that chore to another addon
-- (see Conflicts.lua); /eb sell still works by hand either way.
local function Runs(setting, feature)
    if Data.GetSetting(setting) ~= true then return false end
    local conflicts = ns.Conflicts
    return not (conflicts and conflicts.Yields(feature))
end

-- The price rules lean on other addons' data. A failure there is reported, but must not stop the sweep: junk
-- in the later slots still has to be sold.
local function SellsByPrice(info, link, bag, slot)
    local ok, sell = pcall(GearSell.ShouldSell, info, link, bag, slot)
    if not ok then
        geterrorhandler()(sell)
        return false
    end
    return sell
end

-------------------------------------------------------------------------------
--  Safe SellJunk sweep (respects pins, sets, special bags, refundable items)
-------------------------------------------------------------------------------

local function IsRefundable(bag, slot)
    if not GetPurchaseInfoFn then return false end
    local purchase = GetPurchaseInfoFn(bag, slot, false)
    if not purchase then return false end
    if IsSecret(purchase.refundSeconds) then return true end
    return type(purchase.refundSeconds) == "number" and purchase.refundSeconds > 0
end

local function IsSlotInEquipmentSet(bag, slot, setGear)
    if setGear[bag * 1000 + slot] then return true end
    if C_Container and C_Container.GetContainerItemEquipmentSetInfo then
        local inSet = C_Container.GetContainerItemEquipmentSetInfo(bag, slot)
        if IsSecret(inSet) or inSet then return true end
    end
    return false
end

local function SlotStartsQuest(bag, slot)
    if not (C_Container and C_Container.GetContainerItemQuestInfo) then return false end
    local q = C_Container.GetContainerItemQuestInfo(bag, slot)
    if not q then return false end
    if IsSecret(q.questID) or IsSecret(q.isActive) then return true end
    return q.questID ~= nil
end

-- What may be sold from one slot: nil when it is not junk; false when it is junk that has to stay; else the entry
-- and whether it is sure junk (gray, or marked by the player).
local function Judge(bag, slot, setGear, sellGear)
    local info = GetContainerItemInfoFn and GetContainerItemInfoFn(bag, slot)
    if not (info and info.itemID) then return nil end
    if IsSecret(info.itemID) or IsSecret(info.isLocked) or info.isLocked then return nil end
    local itemID = info.itemID
    local link = (not IsSecret(info.hyperlink) and info.hyperlink) or (GetLinkFn and GetLinkFn(bag, slot))
    if IsSecret(link) then link = nil end
    local isJunk = Categories:IsJunk(itemID, info.quality, bag, slot, link)
    local isGear = not isJunk and sellGear and SellsByPrice(info, link, bag, slot)
    if not (isJunk or isGear) then return nil end

    -- An unopened container still has its loot inside.
    if IsSecret(info.hasNoValue) or IsSecret(info.hasLoot) or IsSecret(info.stackCount)
        or Data.IsItemPinned(link, itemID) or IsSlotInEquipmentSet(bag, slot, setGear)
        or info.hasNoValue or info.hasLoot
        or QuestNeedsItem(itemID) or SlotStartsQuest(bag, slot) or IsRefundable(bag, slot) then
        return false
    end
    local query = link or itemID
    if not query or not GetItemInfoFn then return false end
    local name, _, quality, _, _, _, _, _, _, _, price = GetItemInfoFn(query)
    if IsSecret(price) or type(price) ~= "number" or price <= 0 then return false end
    if IsSecret(name) then name = nil end
    if IsSecret(quality) then quality = nil end
    local slotQuality = not IsSecret(info.quality) and info.quality or nil

    local count = (type(info.stackCount) == "number" and info.stackCount > 0) and info.stackCount or 1
    local entry = {
        bag = bag, slot = slot, itemID = itemID, link = link, name = name or link, count = count,
        copper = price * count, quality = slotQuality or quality, icon = info.iconFileID,
    }
    return entry, not isGear and Categories:IsSureJunk(itemID, slotQuality, link)
end

-- Every junk piece in the bags: what is surely junk (gray items and what the player marked by hand), what only
-- a rule calls junk (white junk, gear by price, leftover quest items), and how many junk pieces have to stay.
function Merchant.Scan()
    local specialSet = SpecialBags() or {}
    local setGear = Categories:GetSetGearLookup() or {}
    local isFifthReagent = FifthSlotFamily and (FifthSlotFamily() or 0) ~= 0
    local sellGear = GearSell.AnyEnabled()
    local sure, unsure, kept = {}, {}, 0

    for bag = 0, 5 do
        if not specialSet[bag] and not (bag == 5 and isFifthReagent) then
            for slot = 1, (GetSlotsFn and GetSlotsFn(bag) or 0) do
                local entry, isSure = Judge(bag, slot, setGear, sellGear)
                if entry == false then
                    kept = kept + 1
                elseif entry then
                    local list = isSure and sure or unsure
                    list[#list + 1] = entry
                end
            end
        end
    end
    return sure, unsure, kept
end

local function Sell(entry)
    UseItemFn(entry.bag, entry.slot)
    return entry.copper
end

local function RefreshBags()
    if ns.BagWindow and ns.BagWindow.RefreshIfShown then
        ns.BagWindow.RefreshIfShown()
    end
end

-- byHand: the player asked for the sale, so an empty result is said too (a silent button looks broken).
-- silent: an automatic second pass, which reports only what it sells.
function Merchant.SellJunk(silent, byHand)
    -- Without a merchant the same call would use or equip the item.
    if not (_merchantOpen and UseItemFn) then return 0, 0, 0 end

    local sure, unsure, unsoldCount = Merchant.Scan()
    local sureCopper = 0
    for _, entry in ipairs(sure) do
        sureCopper = sureCopper + Sell(entry)
    end

    -- Sold after the sure junk: the vendor keeps only the last 12 sales for buyback, and these are the ones a
    -- wrong rule would want back.
    local names, unsureCopper = {}, 0
    for _, entry in ipairs(unsure) do
        unsureCopper = unsureCopper + Sell(entry)
        names[#names + 1] = entry.link or entry.name
    end

    if #sure > 0 then
        Print(L("sold_junk_summary", #sure, FormatMoney(sureCopper)))
    end
    -- Named, so a wrong rule is noticed while buyback still has the item.
    if #names > 0 then
        Print(L("sold_list", table.concat(names, " "), FormatMoney(unsureCopper)))
    end
    local soldCount = #sure + #names
    if not silent and soldCount == 0 then
        if unsoldCount > 0 then
            Print(L("unsold_junk_count", unsoldCount))
        elseif byHand then
            Print(L("sell_nothing"))
        end
    end
    RefreshBags()

    return soldCount, sureCopper + unsureCopper, unsoldCount
end

-------------------------------------------------------------------------------
--  Auto-Repair (Guild funds -> personal fallback + PLAYER_MONEY split tracking)
-------------------------------------------------------------------------------

local function PerformRepairStep(isTopUp)
    if not _merchantOpen then return false end
    if not Runs("autoRepair", "vendor.autoRepair") then return false end
    if not (CanMerchantRepair and CanMerchantRepair()) then return false end
    if not GetRepairAllCost then return false end

    local cost, canRepair = GetRepairAllCost()
    if IsSecret(cost) or IsSecret(canRepair) or not canRepair or not cost or cost <= 0 then
        return false
    end

    local useGuild = IsInGuild and IsInGuild()
        and CanGuildBankRepair and CanGuildBankRepair()

    local myMoney = GetMoney and GetMoney() or 0
    if IsSecret(myMoney) or type(myMoney) ~= "number" then myMoney = 0 end

    if useGuild and RepairAllItems then
        local guildCap = GetGuildBankWithdrawMoney and GetGuildBankWithdrawMoney() or 0
        local guildBankTotal = GetGuildBankMoney and GetGuildBankMoney() or nil
        if IsSecret(guildCap) or type(guildCap) ~= "number" then guildCap = 0 end
        if IsSecret(guildBankTotal) or type(guildBankTotal) ~= "number" then guildBankTotal = nil end
        local guildAvail
        if guildCap == -1 then
            guildAvail = guildBankTotal
        elseif guildCap > 0 then
            guildAvail = guildBankTotal and math.min(guildCap, guildBankTotal) or guildCap
        else
            guildAvail = 0
        end
        local hasGuildFunds = (guildAvail == nil) or (guildAvail > 0)
        if hasGuildFunds then
            local covered = (guildAvail == nil) or (guildAvail >= cost)
            if covered then
                RepairAllItems(true)
                if not isTopUp then
                    Print(L("repaired_for", FormatMoney(cost)) .. " " .. L("repaired_guild_suffix"))
                end
                return true
            elseif myMoney >= cost or (guildAvail > 0 and myMoney + guildAvail >= cost) then
                RepairAllItems(true)
                if C_Timer and C_Timer.After then
                    C_Timer.After(0.2, function()
                        if not _merchantOpen then return end
                        local remCost, remCan = GetRepairAllCost()
                        if IsSecret(remCost) or IsSecret(remCan) then return end
                        local nowMoney = GetMoney and GetMoney() or 0
                        if IsSecret(nowMoney) or type(nowMoney) ~= "number" then nowMoney = 0 end
                        if remCan and remCost and remCost > 0 then
                            if nowMoney >= remCost then
                                RepairAllItems(false)
                            else
                                Print(L("repair_broke", FormatMoney(remCost)))
                            end
                        end
                    end)
                end
                if not isTopUp then
                    Print(L("repaired_for", FormatMoney(cost)) .. " " .. L("repaired_guild_suffix"))
                end
                return true
            end
        end
    end

    if myMoney >= cost and RepairAllItems then
        RepairAllItems(false)
        Print(L("repaired_for", FormatMoney(cost)))
        return true
    end

    if not isTopUp and Runs("autoSellJunk", "vendor.autoSell") then
        -- Wait for junk proceeds to fund repair
        _pendingTopUpRepair = true
    else
        Print(L("repair_broke", FormatMoney(cost)))
    end
    return false
end

function Merchant.OnMerchantShow()
    _merchantOpen = true
    _pendingTopUpRepair = false
    Data.SetItemPanelOpen("merchant", true)

    if Data.AutoOpenEnabled("merchant") and ns.BagWindow and ns.BagWindow.Show then
        if not (ns.BagWindow.IsShown and ns.BagWindow.IsShown()) then
            Data.MarkAutoOpened("merchant")
        end
        ns.BagWindow.Show()
    elseif ns.BagWindow and ns.BagWindow.RefreshIfShown then
        ns.BagWindow.RefreshIfShown()
    end

    local didRepair = PerformRepairStep(false)

    local function RetryPendingSell(attempt, needsTopUp)
        if not _merchantOpen or not Runs("autoSellJunk", "vendor.autoSell") then return end
        if not (Categories.HasPendingJunkItems and Categories:HasPendingJunkItems()) then return end
        if not (C_Timer and C_Timer.After) then return end
        C_Timer.After(0.5, function()
            if not _merchantOpen or not Runs("autoSellJunk", "vendor.autoSell") then return end
            local soldCount = Merchant.SellJunk(true)
            if needsTopUp and soldCount > 0 then
                C_Timer.After(0.3, function()
                    if PerformRepairStep(true) then needsTopUp = false end
                end)
            end
            if attempt < 2 then
                RetryPendingSell(attempt + 1, needsTopUp)
            end
        end)
    end

    local function RunSellAndTopUp()
        if not _merchantOpen then return end
        local pendingTopUp = _pendingTopUpRepair
        _pendingTopUpRepair = false
        local hasPending = false
        if Runs("autoSellJunk", "vendor.autoSell") then
            Merchant.SellJunk(false)
            hasPending = Categories.HasPendingJunkItems and Categories:HasPendingJunkItems()
            RetryPendingSell(1, pendingTopUp and hasPending)
        end
        if pendingTopUp and not hasPending then
            -- The money from the sales arrives a moment later.
            if C_Timer and C_Timer.After then
                C_Timer.After(0.3, function() PerformRepairStep(true) end)
            end
        elseif pendingTopUp and hasPending and C_Timer and C_Timer.After then
            C_Timer.After(0.3, function()
                if not _merchantOpen then return end
                local cost, canRepair
                if GetRepairAllCost then cost, canRepair = GetRepairAllCost() end
                if canRepair and not IsSecret(cost) and cost and cost > 0 then
                    local myMoney = GetMoney and GetMoney() or 0
                    if not IsSecret(myMoney) and myMoney >= cost then
                        PerformRepairStep(true)
                    end
                end
            end)
        end
    end

    if didRepair and C_Timer and C_Timer.After then
        C_Timer.After(0.25, RunSellAndTopUp)
    else
        RunSellAndTopUp()
    end
end

function Merchant.OnMerchantClosed()
    _merchantOpen = false
    _pendingTopUpRepair = false
    Data.SetItemPanelOpen("merchant", false)
    local shouldClose = Data.ConsumeAutoOpened("merchant") and Data.AutoOpenEnabled("merchant")

    if shouldClose and ns.BagWindow and ns.BagWindow.Hide then
        ns.BagWindow.Hide()
    elseif ns.BagWindow and ns.BagWindow.RefreshIfShown then
        ns.BagWindow.RefreshIfShown()
    end
end
