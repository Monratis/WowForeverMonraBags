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
-- (see Conflicts.lua); /mbs sell still works by hand either way.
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
    return (purchase.refundSeconds or 0) > 0
end

-- What may be sold from one slot: nil when it is not junk; false when it is junk that has to stay; else the entry
-- and whether it is sure junk (gray, or marked by the player).
local function Judge(bag, slot, setGear, sellGear)
    local info = GetContainerItemInfoFn and GetContainerItemInfoFn(bag, slot)
    if not (info and info.itemID) or info.isLocked then return nil end
    local itemID = info.itemID
    local link = info.hyperlink or (GetLinkFn and GetLinkFn(bag, slot))
    local isJunk = Categories:IsJunk(itemID, info.quality, bag, slot, link)
    local isGear = not isJunk and sellGear and SellsByPrice(info, link, bag, slot)
    if not (isJunk or isGear) then return nil end

    -- An unopened container still has its loot inside.
    if Data.IsItemPinned(link, itemID) or setGear[bag * 1000 + slot] or info.hasNoValue or info.hasLoot
        or QuestNeedsItem(itemID) or IsRefundable(bag, slot) then
        return false
    end
    local query = link or itemID
    if not query or not GetItemInfoFn then return false end
    local name, _, quality, _, _, _, _, _, _, _, price = GetItemInfoFn(query)
    if not price or price <= 0 then return false end

    local count = info.stackCount or 1
    local entry = {
        bag = bag, slot = slot, itemID = itemID, link = link, name = name or link, count = count,
        copper = price * count, quality = info.quality or quality, icon = info.iconFileID,
    }
    return entry, not isGear and Categories:IsSureJunk(itemID, info.quality, link)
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
    if not canRepair or not cost or cost <= 0 then
        return false
    end

    local useGuild = IsInGuild and IsInGuild()
        and CanGuildBankRepair and CanGuildBankRepair()

    local myMoney = GetMoney and GetMoney() or 0

    if useGuild and RepairAllItems then
        local guildCap = GetGuildBankWithdrawMoney and GetGuildBankWithdrawMoney() or 0
        local guildBankTotal = GetGuildBankMoney and GetGuildBankMoney() or nil
        local hasGuildFunds = (guildBankTotal == nil or guildBankTotal > 0)
            and (guildCap == -1 or guildCap > 0)
        if hasGuildFunds then
            local covered = (guildCap == -1 or guildCap >= cost)
                and (guildBankTotal == nil or guildBankTotal >= cost)
            if covered then
                RepairAllItems(true)
                if not isTopUp then
                    Print(L("repaired_for", FormatMoney(cost)) .. " " .. L("repaired_guild_suffix"))
                end
                return true
            elseif myMoney >= cost or (guildCap > 0 and myMoney + guildCap >= cost) then
                RepairAllItems(true)
                if C_Timer and C_Timer.After then
                    C_Timer.After(0.2, function()
                        if not _merchantOpen then return end
                        local remCost, remCan = GetRepairAllCost()
                        if remCan and remCost and remCost > 0 and (GetMoney and GetMoney() or 0) >= remCost then
                            RepairAllItems(false)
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

    local function RetryPendingSell(attempt)
        if not _merchantOpen or not Runs("autoSellJunk", "vendor.autoSell") then return end
        if not (Categories.HasPendingJunkItems and Categories:HasPendingJunkItems()) then return end
        if not (C_Timer and C_Timer.After) then return end
        C_Timer.After(0.5, function()
            if not _merchantOpen or not Runs("autoSellJunk", "vendor.autoSell") then return end
            Merchant.SellJunk(true)
            if attempt < 2 then
                RetryPendingSell(attempt + 1)
            end
        end)
    end

    local function RunSellAndTopUp()
        if not _merchantOpen then return end
        if Runs("autoSellJunk", "vendor.autoSell") then
            Merchant.SellJunk(false)
            RetryPendingSell(1)
        end
        if _pendingTopUpRepair then
            _pendingTopUpRepair = false
            -- The money from the sales arrives a moment later.
            if C_Timer and C_Timer.After then
                C_Timer.After(0.3, function() PerformRepairStep(true) end)
            end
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
