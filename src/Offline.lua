local _, ns = ...

local L = ns.L
local FormatAge = ns.FormatAge
local HexOf = ns.HexOf
local IsSecret = ns.IsSecret
local Print = ns.Print
local Theme = ns.Theme
local Data = ns.Data

local Offline = {}
ns.Offline = Offline

local GetSlotsFn = C_Container and C_Container.GetContainerNumSlots or _G.GetContainerNumSlots
local GetContainerItemInfoFn = C_Container and C_Container.GetContainerItemInfo
local GetLinkFn = C_Container and C_Container.GetContainerItemLink or _G.GetContainerItemLink
local GetBagNameFn = C_Container and C_Container.GetBagName or _G.GetBagName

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
            local name = (info and info.name ~= "" and info.name)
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
            if info and info.itemID then
                usedSlots = usedSlots + 1
                local count = info.stackCount or 1
                local link = info.hyperlink or (GetLinkFn and GetLinkFn(t.bagID, slot))
                slotMap[slot] = {
                    itemID     = info.itemID,
                    itemLink   = link,
                    stackCount = count,
                    quality    = info.quality or 1,
                    iconFileID = info.iconFileID,
                    isBound    = info.isBound == true,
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
--  Tooltip hook ("In Bank: X")
-------------------------------------------------------------------------------

local _tooltipHooked = false

-- Left to another addon's bank count line when the player picked it (see Conflicts.lua).
local function YieldsTooltip()
    local conflicts = ns.Conflicts
    return conflicts ~= nil and conflicts.Yields("tooltip.bankCount")
end

local function AppendBankCountToTooltip(tooltip, itemLink, itemID)
    if not tooltip or Data.GetSetting("bankTooltipCount") == false then return end
    if Data.GetSetting("bankSnapshotEnabled") == false or YieldsTooltip() then return end
    if tooltip.IsForbidden and tooltip:IsForbidden() then return end
    if tooltip.GetName and tooltip:GetName() == "MonraBagSystemScanTooltip" then return end
    if IsSecret(itemID) then itemID = nil end
    if IsSecret(itemLink) then itemLink = nil end
    if not itemID and itemLink and C_Item and C_Item.GetItemInfoInstant then
        itemID = select(1, C_Item.GetItemInfoInstant(itemLink))
    elseif not itemID and itemLink and GetItemInfoInstant then
        itemID = select(1, GetItemInfoInstant(itemLink))
    end
    if not itemID or IsSecret(itemID) then return end

    local count = Offline.GetBankItemCount(itemID)
    if count <= 0 then return end

    local r, g, b = Theme.Accent()
    local hex = HexOf({ r, g, b })
    local label = L("in_bank_count", count)
    tooltip:AddLine(" ")
    tooltip:AddLine("|cff" .. hex .. label .. "|r", 1, 1, 1)
end

-- True while item tooltips already carry a bank count line: ours, or the addon the player gave it to.
function Offline.ShowsBankCountTooltip()
    if YieldsTooltip() then return true end
    return _tooltipHooked and Data.GetSetting("bankTooltipCount") ~= false
        and Data.GetSetting("bankSnapshotEnabled") ~= false
end

function Offline.InitTooltipHook()
    if _tooltipHooked then return end
    _tooltipHooked = true

    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall
        and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
            if not data then return end
            AppendBankCountToTooltip(tooltip, data.hyperlink, data.id)
        end)
    elseif GameTooltip and GameTooltip.HookScript then
        GameTooltip:HookScript("OnTooltipSetItem", function(self)
            local _, link = self:GetItem()
            if link then
                AppendBankCountToTooltip(self, link, nil)
            end
        end)
    end
end
