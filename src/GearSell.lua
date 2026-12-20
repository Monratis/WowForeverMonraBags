-- MonraBagSystem: price-based selling of green and blue gear at merchants (on by default).
-- A piece is sold only when Who Won That prices it from an auction house scan younger than the chosen age and the
-- auction house would bring less than the chosen margin over the vendor price. Upgrades, items worth more as
-- disenchant materials, and everything the junk rules protect (pins, sets, quest items, special bags) are kept.
local _, ns = ...

local IsSecret = ns.IsSecret
local Data = ns.Data
local Categories = ns.CategoryManager
local Companions = ns.Companions
local Upgrades = ns.Upgrades

local GearSell = {}
ns.GearSell = GearSell

local GetItemInfoFn = C_Item and C_Item.GetItemInfo
local GetItemInfoInstantFn = C_Item and C_Item.GetItemInfoInstant
local GetPurchaseInfoFn = C_Container and C_Container.GetContainerItemPurchaseInfo

local QUALITY_GREEN, QUALITY_BLUE = 2, 3
local AUCTION_CUT = 0.05   -- the auction house keeps 5% of the sale price
local HOUR = 3600
local MAX_PRICE_DAYS = 1   -- Auctionator counts days: a scan a few hours old can already be "yesterday"

-- Per quality: the switch, and the least auction house gain (silver) that makes keeping the item worth it.
local RULES = {
    [QUALITY_GREEN] = { on = "sellGreenGear", margin = "greenSellMargin" },
    [QUALITY_BLUE] = { on = "sellBlueGear", margin = "blueSellMargin" },
}

-- Seconds since the newest Auctionator scan (full, browse or legacy get-all), or nil when there is none.
-- Who Won That reads its auction prices from Auctionator, which keeps only the day per item, so the scan time is
-- what tells how current the prices are.
function GearSell.PriceDataAge()
    local auctionator = _G.Auctionator
    local state = (type(auctionator) == "table" and type(auctionator.SavedState) == "table" and auctionator.SavedState)
        or (type(_G.AUCTIONATOR_SAVEDVARS) == "table" and _G.AUCTIONATOR_SAVEDVARS)
    if not state or not time then return nil end
    local newest
    for _, key in ipairs({ "TimeOfLastReplicateScan", "TimeOfLastBrowseScan", "TimeOfLastGetAllScan" }) do
        local at = state[key]
        if type(at) == "number" and not IsSecret(at) and (not newest or at > newest) then newest = at end
    end
    if not newest then return nil end
    local age = time() - newest
    return age >= 0 and age or 0
end

-- True when the price data is fresh enough to sell by it.
function GearSell.PricesAreFresh()
    if not Companions.HasValues() then return false end
    local age = GearSell.PriceDataAge()
    local hours = tonumber(Data.GetSetting("gearPriceMaxAge")) or 0
    return age ~= nil and age <= hours * HOUR
end

function GearSell.AnyEnabled()
    return Data.GetSetting("sellGreenGear") == true or Data.GetSetting("sellBlueGear") == true
end

-- A scan refreshes only what is listed at that moment: an item nobody offered keeps its old price, which says
-- nothing about today. No answer counts as old.
local function HasRecentPrice(link)
    local auctionator = _G.Auctionator
    local api = type(auctionator) == "table" and type(auctionator.API) == "table" and auctionator.API.v1
    if type(api) ~= "table" or type(api.GetAuctionAgeByItemLink) ~= "function" then return false end
    local ok, days = pcall(api.GetAuctionAgeByItemLink, "MonraBagSystem", link)
    return ok and type(days) == "number" and not IsSecret(days) and days >= 0 and days <= MAX_PRICE_DAYS
end

-- Only a clear yes from Pawn or GearQuest Forever keeps a piece; the sale itself is confirmed in the review list.
local function IsUpgrade(link)
    if not (Upgrades and Upgrades.IsSureUpgrade) then return false end
    return (Upgrades.IsSureUpgrade(link))
end

local function IsRefundable(bag, slot)
    if not GetPurchaseInfoFn then return false end
    local purchase = GetPurchaseInfoFn(bag, slot, false)
    if not purchase or IsSecret(purchase.refundSeconds) then return purchase ~= nil end
    return (purchase.refundSeconds or 0) > 0
end

-- Price verdict for one item: true when the vendor price is as good as it gets. The second result says why,
-- the third holds the numbers behind it (copper) for the /mbs gearcheck report.
-- `slotBound` is the container's own bound flag (a BoE piece that was worn is bound, which its link does not say).
local function PriceVerdict(link, quality, vendor, slotBound)
    local best, source, auction, bound = Companions.ItemPriceDetails(link)
    local numbers = { vendor = vendor, auction = auction }
    if best == nil then return false, "Monra - Who Won That has no price for it", numbers end
    if source == "disenchant" then
        numbers.disenchant = best
        return false, "disenchanting is worth more (this character can disenchant)", numbers
    end
    if bound or slotBound then
        if Data.GetSetting("sellBoundGear") == true then return true, "soulbound, sold by the vendor price alone", numbers end
        return false, "soulbound and \"sell soulbound gear\" is off", numbers
    end
    if not auction then return false, "no auction house price", numbers end
    if not HasRecentPrice(link) then return false, "its auction price is older than a day", numbers end
    local margin = (tonumber(Data.GetSetting(RULES[quality].margin)) or 0) * 100
    local net = math.floor(auction * (1 - AUCTION_CUT))
    numbers.net, numbers.margin = net, margin
    if net - vendor < margin then return true, "auction gain is below the margin", numbers end
    return false, "auction gain is at or above the margin", numbers
end

-- Verdict for one bag slot: true when it is green or blue gear the player chose to sell by price, then why
-- (or why not) and the numbers. `info` is the slot's C_Container.GetContainerItemInfo table. Every doubt
-- (missing data, secret values, Pawn not ready) keeps the item.
function GearSell.Explain(info, link, bag, slot)
    if type(info) ~= "table" or type(link) ~= "string" or IsSecret(link) then return false, "no item data" end
    local itemID = info.itemID
    if type(itemID) ~= "number" or IsSecret(itemID) or IsSecret(info.quality) then return false, "no item data" end
    if IsSecret(info.hasNoValue) or IsSecret(info.hasLoot) then return false, "no item data" end
    if info.hasNoValue then return false, "no vendor value" end
    if info.hasLoot then return false, "contains loot" end
    if IsSecret(info.isLocked) or info.isLocked then return false, "item is locked" end
    if IsSecret(info.isBound) then return false, "no item data" end
    if not GetItemInfoFn or not GetItemInfoInstantFn then return false, "item API missing" end

    local _, _, quality, _, _, _, _, _, equipSlot, _, vendor = GetItemInfoFn(link)
    if IsSecret(quality) or IsSecret(vendor) or IsSecret(equipSlot) then return false, "no item data" end
    quality = quality or info.quality
    local rule = RULES[quality]
    if not rule then return false, "not green or blue" end
    if Data.GetSetting(rule.on) ~= true then return false, "selling this quality is switched off" end
    if type(vendor) ~= "number" or vendor <= 0 then return false, "no vendor value" end

    local _, _, _, _, _, classID, subClassID = GetItemInfoInstantFn(link)
    if equipSlot == "INVTYPE_TRINKET" then return false, "trinket (never auto-sold)" end
    if not Categories:IsPlainGear(classID, subClassID, equipSlot) then return false, "not plain weapon or armor" end
    if Categories:IsSpecialUtilityGear(itemID, link, bag, slot) then
        return false, "unique or has an on-use effect"
    end
    if Categories:GetAssignment(itemID) ~= nil then return false, "you assigned it to a category by hand" end
    if Categories:IsWornGear(itemID) then return false, "you have worn it lately" end
    if Categories:IsProtectedFromSale(itemID, link, bag, slot) then
        return false, "protected (pinned, in a set, quest item or special bag)"
    end
    if IsRefundable(bag, slot) then return false, "still refundable" end
    if not GearSell.PricesAreFresh() then return false, "auction prices are missing or too old" end
    if IsUpgrade(link) then return false, "Pawn or GearQuest calls it an upgrade" end
    return PriceVerdict(link, quality, vendor, info.isBound == true)
end

function GearSell.ShouldSell(info, link, bag, slot)
    return (GearSell.Explain(info, link, bag, slot))
end

-- Copper as "1g 20s 5c" in plain letters, so the report pastes cleanly.
local function Plain(copper)
    if type(copper) ~= "number" then return "-" end
    copper = math.floor(copper)
    return string.format("%dg %ds %dc", math.floor(copper / 10000), math.floor((copper % 10000) / 100), copper % 100)
end

local function Onoff(key)
    return Data.GetSetting(key) == true and "on" or "off"
end

-- The text of the /mbs gearcheck report: the settings and price sources, then every green and blue piece in the
-- bags with the verdict and its reason. Meant to be copied and pasted to someone who can help.
function GearSell.BuildReport()
    local lines = {}
    local function Add(text) lines[#lines + 1] = text end
    local age = GearSell.PriceDataAge()
    local wwt = Companions.HasValues()
    Add("Monra - EasyBags gear-sell check")
    Add(string.format("Sell green: %s (margin %s) | Sell blue: %s (margin %s) | Sell soulbound: %s",
        Onoff("sellGreenGear"), Plain((tonumber(Data.GetSetting("greenSellMargin")) or 0) * 100),
        Onoff("sellBlueGear"), Plain((tonumber(Data.GetSetting("blueSellMargin")) or 0) * 100), Onoff("sellBoundGear")))
    Add(string.format("Monra - Who Won That: %s | Auctionator scan age: %s (limit %s h) | prices fresh: %s",
        wwt and "found" or "NOT found", age and string.format("%.1f h", age / HOUR) or "unknown",
        tostring(Data.GetSetting("gearPriceMaxAge")), GearSell.PricesAreFresh() and "yes" or "NO"))
    Add(string.format("Auto-sell at merchants: %s", Onoff("autoSellJunk")))
    Add("")

    local GetSlots = C_Container and C_Container.GetContainerNumSlots
    local GetInfo = C_Container and C_Container.GetContainerItemInfo
    local GetLink = C_Container and C_Container.GetContainerItemLink
    local shown, sell = 0, 0
    for bag = 0, 5 do
        for slot = 1, (GetSlots and GetSlots(bag) or 0) do
            local info = GetInfo and GetInfo(bag, slot)
            if info and info.itemID and not IsSecret(info.quality) and RULES[info.quality] then
                local link = info.hyperlink or (GetLink and GetLink(bag, slot))
                local name = type(link) == "string" and not IsSecret(link) and GetItemInfoFn and GetItemInfoFn(link)
                local ok, why, n = GearSell.Explain(info, link, bag, slot)
                shown = shown + 1
                if ok then sell = sell + 1 end
                local detail = ""
                if n then
                    if n.disenchant then
                        detail = string.format(" [vendor %s, auction %s, disenchant %s]", Plain(n.vendor),
                            Plain(n.auction), Plain(n.disenchant))
                    else
                        detail = string.format(" [vendor %s, auction %s, after 5%% cut %s]", Plain(n.vendor),
                            Plain(n.auction), Plain(n.net))
                    end
                end
                Add(string.format("bag %d slot %d  %s (%s): %s - %s%s", bag, slot, name or ("item " .. info.itemID),
                    info.quality == QUALITY_BLUE and "blue" or "green", ok and "SELL" or "KEEP", why, detail))
            end
        end
    end
    if shown == 0 then Add("No green or blue items in the bags.") end
    Add("")
    Add(string.format("%d green/blue items, %d would be sold.", shown, sell))
    return table.concat(lines, "\n")
end
