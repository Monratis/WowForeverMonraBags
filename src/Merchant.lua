local _, ns = ...

local L = ns.L
local Print = ns.Print
local FormatMoney = ns.FormatMoney
local SpecialBags = ns.SpecialBags
local Categories = ns.CategoryManager
local Data = ns.Data

local Merchant = {}
ns.Merchant = Merchant

local GetSlotsFn = C_Container and C_Container.GetContainerNumSlots or _G.GetContainerNumSlots
local GetContainerItemInfoFn = C_Container and C_Container.GetContainerItemInfo
local GetLinkFn = C_Container and C_Container.GetContainerItemLink or _G.GetContainerItemLink
local GetPurchaseInfoFn = C_Container and C_Container.GetContainerItemPurchaseInfo
local UseItemFn = C_Container and C_Container.UseContainerItem or _G.UseContainerItem
local GetItemInfoFn = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo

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

-- Our auto-sell / auto-repair run when switched on here, unless the player gave that chore to another addon
-- (see Conflicts.lua); /mbs sell still works by hand either way.
local function Runs(setting, feature)
    if Data.GetSetting(setting) ~= true then return false end
    local conflicts = ns.Conflicts
    return not (conflicts and conflicts.Yields(feature))
end

-------------------------------------------------------------------------------
--  Safe SellJunk sweep (respects pins, sets, special bags, refundable items)
-------------------------------------------------------------------------------

function Merchant.SellJunk(silent)
    if not _merchantOpen then return 0, 0, 0 end

    local specialSet = SpecialBags() or {}
    local setGear = Categories:GetSetGearLookup() or {}
    local soldCount = 0
    local soldCopper = 0
    local unsoldCount = 0

    for bag = 0, 5 do
        if not specialSet[bag] then
            local num = GetSlotsFn and GetSlotsFn(bag) or 0
            for slot = 1, num do
                local info = GetContainerItemInfoFn and GetContainerItemInfoFn(bag, slot)
                if info and info.itemID and not info.isLocked then
                    local itemID = info.itemID
                    local link = info.hyperlink or (GetLinkFn and GetLinkFn(bag, slot))
                    local isJunk = Categories:IsJunk(itemID, info.quality, bag, slot)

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
                        elseif UseItemFn then
                            local stack = info.stackCount or 1
                            UseItemFn(bag, slot)
                            soldCount = soldCount + 1
                            soldCopper = soldCopper + (sellPrice * stack)
                        end
                    end
                end
            end
        end
    end

    if not silent and Data.GetSetting("autoSellReport") ~= false then
        if soldCount > 0 then
            Print(L("sold_junk_summary", soldCount, FormatMoney(soldCopper)))
        elseif unsoldCount > 0 then
            Print(L("unsold_junk_count", unsoldCount))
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

    local useGuild = Data.GetSetting("autoRepairGuild") == true
        and IsInGuild and IsInGuild()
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
                if Data.GetSetting("autoRepairReport") ~= false and not isTopUp then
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
                if Data.GetSetting("autoRepairReport") ~= false and not isTopUp then
                    Print(L("repaired_for", FormatMoney(cost)) .. " " .. L("repaired_guild_suffix"))
                end
                return true
            end
        end
    end

    if myMoney >= cost and RepairAllItems then
        RepairAllItems(false)
        if Data.GetSetting("autoRepairReport") ~= false then
            Print(L("repaired_for", FormatMoney(cost)))
        end
        return true
    end

    if not isTopUp and Runs("autoSellJunk", "vendor.autoSell") then
        -- Wait for junk proceeds to fund repair
        _pendingTopUpRepair = true
    elseif Data.GetSetting("autoRepairReport") ~= false then
        Print(L("repair_broke", FormatMoney(cost)))
    end
    return false
end

function Merchant.OnMerchantShow()
    _merchantOpen = true
    _pendingTopUpRepair = false
    Data.SetItemPanelOpen("merchant", true)

    if Data.GetSetting("autoOpenMerchant") ~= false and ns.BagWindow and ns.BagWindow.Show then
        if not (ns.BagWindow.IsShown and ns.BagWindow.IsShown()) then
            Data.MarkAutoOpened("merchant")
        end
        ns.BagWindow.Show()
    elseif ns.BagWindow and ns.BagWindow.RefreshIfShown then
        ns.BagWindow.RefreshIfShown()
    end

    local didRepair = PerformRepairStep(false)

    local function RunSellAndTopUp()
        if not _merchantOpen then return end
        if Runs("autoSellJunk", "vendor.autoSell") then
            Merchant.SellJunk(false)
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
    local shouldClose = Data.ConsumeAutoOpened("merchant") and Data.GetSetting("autoOpenMerchant") ~= false

    if shouldClose and ns.BagWindow and ns.BagWindow.Hide then
        ns.BagWindow.Hide()
    elseif ns.BagWindow and ns.BagWindow.RefreshIfShown then
        ns.BagWindow.RefreshIfShown()
    end
end
