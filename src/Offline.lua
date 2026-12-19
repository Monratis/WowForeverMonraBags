local _, ns = ...

local L = ns.L
local FormatAge = ns.FormatAge
local FormatMoney = ns.FormatMoney
local HexOf = ns.HexOf
local IsSecret = ns.IsSecret
local Print = ns.Print
local Theme = ns.Theme
local Data = ns.Data

local Offline = {}
ns.Offline = Offline

local GetSlotsFn = C_Container.GetContainerNumSlots
local GetContainerItemInfoFn = C_Container and C_Container.GetContainerItemInfo
local GetLinkFn = C_Container.GetContainerItemLink
local GetBagNameFn = C_Container.GetBagName

-------------------------------------------------------------------------------
--  Discover Character Bank Tab IDs (WoW Forever 16001 supports Tab_1..Tab_9)
-------------------------------------------------------------------------------

function Offline.GetAllCandidateBankBagIDs()
    local ids = {}
    local idx = Enum and Enum.BagIndex
    if idx then
        for i = 1, 9 do
            local key = "CharacterBankTab_" .. i
            if idx[key] then
                ids[#ids + 1] = { bagID = idx[key], tabIndex = i }
            end
        end
    end
    if #ids == 0 then
        ids[#ids + 1] = { bagID = -1, tabIndex = 0 }
        for bag = 6, 12 do
            ids[#ids + 1] = { bagID = bag, tabIndex = bag - 5 }
        end
    end
    return ids
end

-- Purchased tab names and icons chosen by the player, keyed by tab ID (= bag ID).
local function PurchasedTabInfo()
    local byID = {}
    if C_Bank and C_Bank.FetchPurchasedBankTabData and Enum and Enum.BankType then
        local ok, list = pcall(C_Bank.FetchPurchasedBankTabData, Enum.BankType.Character)
        if ok and type(list) == "table" then
            for _, tab in ipairs(list) do
                if tab.ID then byID[tab.ID] = tab end
            end
        end
    end
    return byID
end

function Offline.GetActiveBankTabs()
    local out = {}
    local purchased = PurchasedTabInfo()
    for _, cand in ipairs(Offline.GetAllCandidateBankBagIDs()) do
        local num = GetSlotsFn and GetSlotsFn(cand.bagID) or 0
        if num > 0 then
            local info = purchased[cand.bagID]
            local name = (info and not IsSecret(info.name) and info.name ~= "" and info.name)
                or (GetBagNameFn and GetBagNameFn(cand.bagID)) or L("bank_tab_n", cand.tabIndex)
            out[#out + 1] = {
                bagID = cand.bagID,
                tabIndex = cand.tabIndex,
                numSlots = num,
                name = name,
                icon = info and info.icon,
            }
        end
    end
    return out
end

-------------------------------------------------------------------------------
--  Snapshot capture & lookup (single-character CharDB.bankSnapshot)
-------------------------------------------------------------------------------

function Offline.CaptureBankSnapshot()
    if not ns.db or Data.GetSetting("bankSnapshotEnabled") == false then return nil end

    local tabs = Offline.GetActiveBankTabs()
    if #tabs == 0 then return nil end

    local snapTabs = {}
    local itemCounts = {}
    local totalSlots = 0
    local usedSlots = 0

    for _, t in ipairs(tabs) do
        local slotMap = {}
        local freeSlots = 0
        for slot = 1, t.numSlots do
            totalSlots = totalSlots + 1
            local info = GetContainerItemInfoFn and GetContainerItemInfoFn(t.bagID, slot)
            if info and info.itemID and not IsSecret(info.itemID) then
                usedSlots = usedSlots + 1
                local count = (not IsSecret(info.stackCount) and type(info.stackCount) == "number" and info.stackCount) or 1
                local quality = (not IsSecret(info.quality) and type(info.quality) == "number" and info.quality) or 1
                local link = (not IsSecret(info.hyperlink) and info.hyperlink) or (GetLinkFn and GetLinkFn(t.bagID, slot))
                if IsSecret(link) then link = nil end
                local icon = (not IsSecret(info.iconFileID)) and info.iconFileID or nil
                local bound = (not IsSecret(info.isBound)) and info.isBound == true or false
                slotMap[slot] = {
                    itemID     = info.itemID,
                    itemLink   = link,
                    stackCount = count,
                    quality    = quality,
                    iconFileID = icon,
                    isBound    = bound,
                }
                itemCounts[info.itemID] = (itemCounts[info.itemID] or 0) + count
            else
                freeSlots = freeSlots + 1
            end
        end
        snapTabs[#snapTabs + 1] = {
            bagID     = t.bagID,
            tabIndex  = t.tabIndex,
            name      = t.name,
            numSlots  = t.numSlots,
            freeSlots = freeSlots,
            items     = slotMap,
        }
    end

    local snap = {
        timestamp  = time and time() or 0,
        tabs       = snapTabs,
        itemCounts = itemCounts,
        totalSlots = totalSlots,
        usedSlots  = usedSlots,
    }
    ns.db.bankSnapshot = snap
    return snap
end

function Offline.GetSnapshot()
    return ns.db and ns.db.bankSnapshot or nil
end

function Offline.GetBankItemCount(itemID)
    if not itemID then return 0 end
    local snap = Offline.GetSnapshot()
    local counts = snap and snap.itemCounts
    return (counts and counts[itemID]) or 0
end

function Offline.FormatSnapshotAge()
    local snap = Offline.GetSnapshot()
    if not snap or not snap.timestamp or snap.timestamp <= 0 then
        return L("snapshot_never")
    end
    local now = time and time() or snap.timestamp
    if math.max(0, now - snap.timestamp) < 45 then
        return L("snapshot_just_now")
    end
    return FormatAge(snap.timestamp)
end

function Offline.ClearSnapshot()
    if ns.db then
        ns.db.bankSnapshot = nil
    end
    Print(L("bank_snapshot_cleared"))
    if ns.OfflineView and ns.OfflineView.RefreshIfShown then
        ns.OfflineView.RefreshIfShown()
    end
end

-------------------------------------------------------------------------------
--  Mail & Guild Bank single-character snapshots + Equipped item count
-------------------------------------------------------------------------------

local function ExtractItemID(itemLink)
    if not itemLink or IsSecret(itemLink) then return nil end
    return (C_Item.GetItemInfoInstant(itemLink))
end

function Offline.CaptureMailSnapshot()
    if not (ns.db and GetInboxNumItems and GetInboxItem) then return nil end
    local numItems = GetInboxNumItems() or 0
    local maxAttach = ATTACHMENTS_MAX_RECEIVE or 16
    local counts = {}

    for i = 1, numItems do
        for attach = 1, maxAttach do
            local name, itemID, _, count = GetInboxItem(i, attach)
            if name and type(itemID) == "number" and not IsSecret(itemID) and not IsSecret(count) then
                counts[itemID] = (counts[itemID] or 0) + (count or 1)
            end
        end
    end

    local snap = {
        timestamp = time and time() or 0,
        itemCounts = counts,
    }
    ns.db.mailSnapshot = snap
    return snap
end

function Offline.GetMailSnapshot()
    return ns.db and ns.db.mailSnapshot or nil
end

function Offline.GetMailItemCount(itemID)
    if not itemID then return 0 end
    local snap = Offline.GetMailSnapshot()
    local counts = snap and snap.itemCounts
    return (counts and counts[itemID]) or 0
end

function Offline.CaptureGuildSnapshot(specificTab)
    if not (ns.db and GetNumGuildBankTabs and GetGuildBankTabInfo) then return nil end
    local numTabs = GetNumGuildBankTabs() or 0
    if numTabs <= 0 then return nil end

    local gName = GetGuildInfo and GetGuildInfo("player") or nil
    local snap = ns.db.guildSnapshot
    if not snap or (gName and snap.guildName and snap.guildName ~= gName) then
        snap = {
            guildName = gName,
            timestamp = 0,
            tabs = {},
            itemCounts = {},
        }
    end
    if gName then snap.guildName = gName end
    snap.timestamp = time and time() or 0
    if GetGuildBankMoney then
        snap.money = GetGuildBankMoney()
    end

    local currentTab = GetCurrentGuildBankTab and GetCurrentGuildBankTab() or specificTab
    local maxSlots = MAX_GUILDBANK_SLOTS_PER_TAB or 98

    for tab = 1, numTabs do
        local name, icon, isViewable = GetGuildBankTabInfo(tab)
        local prev = snap.tabs[tab]
        local entry = prev or { tabIndex = tab, items = {} }
        entry.tabIndex = tab
        entry.name = (name and name ~= "") and name or L("guild_tab_n", tab)
        entry.icon = icon or entry.icon
        entry.isViewable = isViewable == true

        if isViewable and (not specificTab or specificTab == tab) and GetGuildBankItemInfo then
            local slotMap = {}
            local found = 0
            for slot = 1, maxSlots do
                local texture, count, _, _, quality = GetGuildBankItemInfo(tab, slot)
                if texture then
                    local link = GetGuildBankItemLink and GetGuildBankItemLink(tab, slot)
                    local itemID = ExtractItemID(link)
                    if itemID then
                        found = found + 1
                        slotMap[slot] = {
                            itemID = itemID,
                            itemLink = link,
                            stackCount = count or 1,
                            quality = quality or 1,
                            iconFileID = texture,
                        }
                    end
                end
            end
            -- Non-active tabs often return empty before QueryGuildBankTab; preserve cached items unless active.
            if tab == currentTab or found > 0 or not prev then
                entry.items = slotMap
            end
        elseif not isViewable then
            entry.items = {}
        end

        snap.tabs[tab] = entry
    end

    -- Prune tabs removed or no longer present
    for tab = numTabs + 1, #snap.tabs do
        snap.tabs[tab] = nil
    end

    local counts = {}
    for _, tabEntry in ipairs(snap.tabs) do
        if tabEntry.items then
            for _, item in pairs(tabEntry.items) do
                if item.itemID then
                    counts[item.itemID] = (counts[item.itemID] or 0) + (item.stackCount or 1)
                end
            end
        end
    end
    snap.itemCounts = counts
    ns.db.guildSnapshot = snap
    return snap
end

function Offline.GetGuildSnapshot()
    return ns.db and ns.db.guildSnapshot or nil
end

function Offline.GetGuildBankItemCount(itemID)
    if not itemID then return 0 end
    local snap = Offline.GetGuildSnapshot()
    local counts = snap and snap.itemCounts
    return (counts and counts[itemID]) or 0
end

function Offline.ClearGuildSnapshot()
    if ns.db then
        ns.db.guildSnapshot = nil
    end
    if ns.GuildBankWindow and ns.GuildBankWindow.RefreshIfShown then
        ns.GuildBankWindow.RefreshIfShown()
    end
end

function Offline.GetEquippedItemCount(itemID)
    if not (itemID and GetInventoryItemID) then return 0 end
    local total = 0
    for invSlot = 1, 19 do
        if GetInventoryItemID("player", invSlot) == itemID then
            total = total + 1
        end
    end
    return total
end

-------------------------------------------------------------------------------
--  Tooltip hook ("In Bank: X")
-------------------------------------------------------------------------------

local _tooltipHooked = false

-- Left to another addon's bank count line when the player picked it (see Conflicts.lua).
local function YieldsTooltip()
    local conflicts = ns.Conflicts
    return conflicts ~= nil and conflicts.Yields("tooltip.bankCount")
end

local function AppendBankCountToTooltip(tooltip, itemLink, itemID)
    if not tooltip then return end
    if tooltip.IsForbidden and tooltip:IsForbidden() then return end
    if tooltip.GetName and tooltip:GetName() == "MonraBagSystemScanTooltip" then return end
    if IsSecret(itemID) then itemID = nil end
    if IsSecret(itemLink) then itemLink = nil end
    if not itemID and itemLink then
        itemID = ExtractItemID(itemLink)
    end
    if not itemID or IsSecret(itemID) then return end

    local lines = {}
    if Data.GetSetting("bankSnapshotEnabled") ~= false
        and not YieldsTooltip() then
        local bankCount = Offline.GetBankItemCount(itemID)
        if bankCount > 0 then
            lines[#lines + 1] = L("in_bank_count", bankCount)
        end
    end

    local eqCount = Offline.GetEquippedItemCount(itemID)
    if eqCount > 0 then
        lines[#lines + 1] = L("in_equipped_count", eqCount)
    end
    local mailCount = Offline.GetMailItemCount(itemID)
    if mailCount > 0 then
        lines[#lines + 1] = L("in_mail_count", mailCount)
    end
    local guildCount = Offline.GetGuildBankItemCount(itemID)
    if guildCount > 0 then
        lines[#lines + 1] = L("in_guild_count", guildCount)
    end

    if #lines == 0 then return end

    local r, g, b = Theme.Accent()
    local hex = HexOf({ r, g, b })
    tooltip:AddLine(" ")
    for _, label in ipairs(lines) do
        tooltip:AddLine("|cff" .. hex .. label .. "|r", 1, 1, 1)
    end
end

-- True while item tooltips already carry a bank count line: ours, or the addon the player gave it to.
function Offline.ShowsBankCountTooltip()
    if YieldsTooltip() then return true end
    return _tooltipHooked and Data.GetSetting("bankSnapshotEnabled") ~= false
end

function Offline.InitTooltipHook()
    if _tooltipHooked then return end
    _tooltipHooked = true

    if TooltipDataProcessor and TooltipDataProcessor.AddLinePreCall
        and Enum and Enum.TooltipDataLineType and Enum.TooltipDataLineType.SellPrice then
        -- Replaces Blizzard's MoneyFrame embedding on SellPrice tooltip lines to avoid tainting action bars/bags.
        TooltipDataProcessor.AddLinePreCall(Enum.TooltipDataLineType.SellPrice, function(tip, data)
            if not tip or (tip.IsForbidden and tip:IsForbidden()) or tip.isShopping then return end
            if data and data.price and tip.AddLine then
                local sellLbl = SELL_PRICE or "Sell Price"
                local moneyFn = GetMoneyString
                if data.maxPrice and data.maxPrice >= 1 then
                    local minStr = moneyFn and moneyFn(data.price, true) or FormatMoney(data.price)
                    local maxStr = moneyFn and moneyFn(data.maxPrice, true) or FormatMoney(data.maxPrice)
                    tip:AddLine(string.format("%s:", sellLbl), 1, 1, 1, true)
                    tip:AddLine(string.format("    %s: %s", MINIMUM or "Minimum", minStr), 1, 1, 1, true)
                    tip:AddLine(string.format("    %s: %s", MAXIMUM or "Maximum", maxStr), 1, 1, 1, true)
                else
                    local pStr = moneyFn and moneyFn(data.price, true) or FormatMoney(data.price)
                    tip:AddLine(string.format("%s: %s", sellLbl, pStr), 1, 1, 1, true)
                end
                return true
            end
        end)
    end

    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall
        and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
            if not data then return end
            AppendBankCountToTooltip(tooltip, data.hyperlink, data.id)
        end)
    end
end
