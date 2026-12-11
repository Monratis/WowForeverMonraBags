-- MonraBagSystem: price-based selling of green and blue gear at merchants (both off by default).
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

-- Pawn or GearQuest Forever calls it an upgrade; Pawn still loading counts as one (never sell on a guess).
local function IsUpgrade(link)
    if not (Upgrades and Upgrades.Check) then return false end
    local pawn, gearQuest = Upgrades.Check(link)
    return pawn ~= false or gearQuest == true
end

local function IsRefundable(bag, slot)
    if not GetPurchaseInfoFn then return false end
    local purchase = GetPurchaseInfoFn(bag, slot, false)
    if not purchase or IsSecret(purchase.refundSeconds) then return purchase ~= nil end
    return (purchase.refundSeconds or 0) > 0
end

-- Price verdict for one item: true when the vendor price is as good as it gets.
-- `slotBound` is the container's own bound flag (a BoE piece that was worn is bound, which its link does not say).
local function PriceSaysSell(link, quality, vendor, slotBound)
    local _, source, auction, bound = Companions.ItemPriceDetails(link)
    if source == "disenchant" then return false end
    if bound or slotBound then
        return Data.GetSetting("sellBoundGear") == true
    end
    if not auction then return false end
    local margin = (tonumber(Data.GetSetting(RULES[quality].margin)) or 0) * 100
    return math.floor(auction * (1 - AUCTION_CUT)) - vendor < margin
end

-- True when the bag slot holds green or blue gear the player chose to sell by price. `info` is the slot's
-- C_Container.GetContainerItemInfo table. Every doubt (missing data, secret values, Pawn not ready) keeps the item.
function GearSell.ShouldSell(info, link, bag, slot)
    if type(info) ~= "table" or type(link) ~= "string" or IsSecret(link) then return false end
    local itemID = info.itemID
    if type(itemID) ~= "number" or IsSecret(itemID) or IsSecret(info.quality) then return false end
    if info.hasNoValue or info.isLocked or IsSecret(info.isBound) then return false end
    if not GetItemInfoFn or not GetItemInfoInstantFn then return false end

    local _, _, quality, _, _, _, _, _, equipSlot, _, vendor = GetItemInfoFn(link)
    if IsSecret(quality) or IsSecret(vendor) or IsSecret(equipSlot) then return false end
    quality = quality or info.quality
    local rule = RULES[quality]
    if not rule or Data.GetSetting(rule.on) ~= true then return false end
    if type(vendor) ~= "number" or vendor <= 0 then return false end

    local _, _, _, _, _, classID, subClassID = GetItemInfoInstantFn(link)
    if not Categories:IsPlainGear(classID, subClassID, equipSlot) then return false end
    if Categories:GetAssignment(itemID) ~= nil then return false end
    if Categories:IsProtectedFromSale(itemID, link, bag, slot) then return false end
    if IsRefundable(bag, slot) then return false end
    if not GearSell.PricesAreFresh() then return false end
    if IsUpgrade(link) then return false end
    return PriceSaysSell(link, quality, vendor, info.isBound == true)
end
