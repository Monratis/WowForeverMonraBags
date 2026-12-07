-- MonraBagSystemAPI for Quest Tracker Pro / Who Won That, and selling junk with and without Quest Tracker Pro.
local Wow = require("wow")

local ITEMS = {
    [10001] = { itemID = 10001, name = "Ruined Pelt", quality = 0, classID = 15, subClassID = 0, sellPrice = 1500 },
    [10002] = { itemID = 10002, name = "Linen Cloth", quality = 1, classID = 7, subClassID = 5, sellPrice = 100 },
    [10003] = { itemID = 10003, name = "Pinned Grey Charm", quality = 0, classID = 15, subClassID = 0, sellPrice = 500 },
}

local function NewClient(questNeeds)
    local c = Wow.new({ money = 10000, items = ITEMS })
    if questNeeds then
        -- stand-in for Quest Tracker Pro: only what it tells about items
        c.env.QuestTrackerProAPI = {
            IsReady = function() return true end,
            GetItemQuestInfo = function(itemID)
                if questNeeds[itemID] then
                    return { neededBySelf = { { questID = 1, name = "Cloth for the tailor" } } }
                end
                return nil
            end,
        }
    end
    c.load(".")
    local ns = c.ns
    c.setItem(0, 1, 10001)
    c.setItem(0, 2, 10002, { stackCount = 5 })
    c.setItem(0, 3, 10003)
    ns.CategoryManager:ToggleJunk(10002)
    ns.Data.TogglePin(c.env.C_Container.GetContainerItemLink(0, 3), 10003)
    return c, ns
end

local function SellAtVendor(c)
    c.atMerchant = true
    c.fire("MERCHANT_SHOW")
    c.advance(0.5)
    c.atMerchant = false
    c.fire("MERCHANT_CLOSED")
end

-- The API answers what the settings and the bags say.
do
    local c, ns = NewClient(nil)
    local api = c.env.MonraBagSystemAPI
    assert(type(api) == "table" and api.version == 2, "MonraBagSystemAPI is published")
    ns.db.autoSellJunk = true
    ns.db.autoRepair = false
    assert(api.SellsJunk() == true, "SellsJunk follows the setting")
    assert(api.Repairs() == false, "Repairs follows the setting")
    assert(api.IsItemPinned(10003) == true, "pinned item by ID")
    assert(api.IsItemPinned(c.env.C_Container.GetContainerItemLink(0, 3)) == true, "pinned item by link")
    assert(api.IsItemPinned(10001) == false, "not pinned")
    assert(api.IsJunk(10002, 1) == true, "marked item is junk")
    assert(api.IsJunk(10001, 0) == true, "grey item is junk")
    assert(api.IsItemPinned("garbage") == false, "bad input is harmless")
    assert(api.GetBankCounts() == nil, "no bank snapshot yet")
    ns.db.bankSnapshot = { itemCounts = { [10002] = 7 } }
    local counts = api.GetBankCounts()
    assert(counts and counts[10002] == 7, "bank counts from the snapshot")
    counts[10002] = 0
    assert(ns.db.bankSnapshot.itemCounts[10002] == 7, "GetBankCounts returns a copy")
    ns.db.bankSnapshotEnabled = false
    assert(api.GetBankCounts() == nil, "no bank counts while the snapshot is off")

    -- Without Quest Tracker Pro, marked junk is sold as before.
    SellAtVendor(c)
    assert(c.env.C_Container.GetContainerItemInfo(0, 1) == nil, "grey sold")
    assert(c.env.C_Container.GetContainerItemInfo(0, 2) == nil, "marked cloth sold without QTP")
    assert(c.env.C_Container.GetContainerItemInfo(0, 3) ~= nil, "pinned grey kept")
end

-- With Quest Tracker Pro, an item a quest still needs stays in the bags even when marked as junk.
do
    local c, ns = NewClient({ [10002] = true })
    ns.db.autoSellJunk = true
    SellAtVendor(c)
    assert(c.env.C_Container.GetContainerItemInfo(0, 1) == nil, "grey sold")
    assert(c.env.C_Container.GetContainerItemInfo(0, 2) ~= nil, "quest cloth kept with QTP")
    assert(c.env.C_Container.GetContainerItemInfo(0, 3) ~= nil, "pinned grey kept")
end

-- A broken Quest Tracker Pro bridge never stops the sale.
do
    local c, ns = NewClient({})
    c.env.QuestTrackerProAPI.GetItemQuestInfo = function() error("boom") end
    ns.db.autoSellJunk = true
    SellAtVendor(c)
    assert(c.env.C_Container.GetContainerItemInfo(0, 2) == nil, "marked cloth sold when QTP errors")
end
