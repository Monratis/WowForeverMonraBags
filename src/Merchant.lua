local _, ns = ...

local L = ns.L
local Print = ns.Print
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

-- byHand: the player asked for the sale, so an empty result is said too; a silent button looks broken.
function Merchant.SellJunk(silent, byHand)
    if not _merchantOpen then return 0, 0, 0 end

    local specialSet = SpecialBags() or {}
    local setGear = Categories:GetSetGearLookup() or {}
    local soldCount = 0
    local soldCopper = 0
    local unsoldCount = 0

    local isFifthReagent = FifthSlotFamily and (FifthSlotFamily() or 0) ~= 0
    local sellGear = GearSell.AnyEnabled()
    local soldGear = {}
    local gearQueue = {}

    local function Sell(bag, slot, info, sellPrice)
        UseItemFn(bag, slot)
        soldCount = soldCount + 1
        soldCopper = soldCopper + sellPrice * (info.stackCount or 1)
    end

    for bag = 0, 5 do
        if not specialSet[bag] and not (bag == 5 and isFifthReagent) then
            local num = GetSlotsFn and GetSlotsFn(bag) or 0
            for slot = 1, num do
                local info = GetContainerItemInfoFn and GetContainerItemInfoFn(bag, slot)
                if info and info.itemID and not info.isLocked then
                    local itemID = info.itemID
                    local link = info.hyperlink or (GetLinkFn and GetLinkFn(bag, slot))
                    local isJunk = Categories:IsJunk(itemID, info.quality, bag, slot, link)
                    local isGear = false
                    if not isJunk and sellGear and SellsByPrice(info, link, bag, slot) then
                        isJunk, isGear = true, true
                    end

                    if isJunk then
                        local skip = false
                        if Data.IsItemPinned(link, itemID) then skip = true end
                        if not skip and setGear[bag * 1000 + slot] then skip = true end
                        if not skip and info.hasNoValue then skip = true end
                        if not skip and QuestNeedsItem(itemID) then skip = true end
                        if not skip and GetPurchaseInfoFn then
                            local purchase = GetPurchaseInfoFn(bag, slot, false)
                            if purchase and purchase.refundSeconds and purchase.refundSeconds > 0 then skip = true end
                        end

                        local sellPrice = 0
                        local query = link or itemID
                        if not skip then
                            if not query or not GetItemInfoFn then
                                skip = true
                            else
                                sellPrice = select(11, GetItemInfoFn(query)) or 0
                                if sellPrice <= 0 then skip = true end
                            end
                        end

                        if skip then
                            unsoldCount = unsoldCount + 1
                        elseif UseItemFn and isGear then
                            gearQueue[#gearQueue + 1] = { bag = bag, slot = slot, info = info, price = sellPrice, link = link }
                        elseif UseItemFn then
                            Sell(bag, slot, info, sellPrice)
                        end
                    end
                end
            end
        end
    end

    -- The vendor keeps only the last 12 sales for buyback: gear goes after the junk, so a piece sold on a wrong
    -- price can still be bought back.
    for _, gear in ipairs(gearQueue) do
        Sell(gear.bag, gear.slot, gear.info, gear.price)
        soldGear[#soldGear + 1] = gear.link
    end

    -- Gear sold by price is named, so a wrong price is noticed while buyback still has the item.
    if #soldGear > 0 then
        Print(L("sold_gear_list", table.concat(soldGear, " ")))
    end
    if not silent then
        if soldCount > 0 then
            Print(L("sold_junk_summary", soldCount, FormatMoney(soldCopper)))
        elseif unsoldCount > 0 then
            Print(L("unsold_junk_count", unsoldCount))
        elseif byHand then
            Print(L("sell_nothing"))
        end
    end

    if ns.BagWindow and ns.BagWindow.RefreshIfShown then
        ns.BagWindow.RefreshIfShown()
    end

    return soldCount, soldCopper, unsoldCount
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
            local sold, copper = Merchant.SellJunk(true)
            if sold > 0 then
                Print(L("sold_junk_summary", sold, FormatMoney(copper)))
            end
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
            PerformRepairStep(true)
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
