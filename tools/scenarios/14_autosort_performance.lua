local Wow = require("wow")

-- Scenario 14: Auto-sort and refresh performance (single refresh on open, coalesced sort updates,
-- targeted ITEM_LOCK_CHANGED, smart NeedsAutoSort pre-check, and pooled SetParent/font reuse).

local ITEMS = {
    [70001] = { itemID = 70001, name = "Hearthstone", quality = 1, classID = 15, subClassID = 0, sellPrice = 0, family = 0 },
    [70002] = { itemID = 70002, name = "Peacebloom", quality = 1, classID = 7, subClassID = 9, sellPrice = 5, family = 32, reagent = true },
    [70003] = { itemID = 70003, name = "Copper Ore", quality = 1, classID = 7, subClassID = 7, sellPrice = 5, family = 1024, reagent = true },
    [70004] = { itemID = 70004, name = "Healing Potion", quality = 1, classID = 0, subClassID = 1, sellPrice = 10, family = 0 },
}

local function SetupClient(opts)
    opts = opts or {}
    local c = Wow.new({
        bagCap = opts.bagCap or { [0] = 16, [1] = 16, [2] = 12, [3] = 0, [4] = 0, [5] = 12 },
        bagFamily = opts.bagFamily or { [0] = 0, [1] = 0, [2] = 32, [3] = 0, [4] = 0, [5] = 2048 },
        items = ITEMS,
    })

    local sortCalls = 0
    local origGetItemInfo = c.env.C_Item.GetItemInfo
    c.env.C_Item.GetItemInfo = function(q)
        local r1, r2, r3, r4, r5, r6, r7, r8, r9, r10, r11, r12, r13, r14, r15 = origGetItemInfo(q)
        if not r1 then return nil end
        local id = type(q) == "number" and q or tonumber(tostring(q):match("item:(%d+)"))
        local cat = id and ITEMS[id]
        return r1, r2, r3, r4, r5, r6, r7, r8, r9, r10, r11, r12, r13, r14, r15, nil, cat and cat.reagent == true
    end
    c.env.C_Item.GetItemFamily = function(q)
        local id = type(q) == "number" and q or tonumber(tostring(q):match("item:(%d+)"))
        local cat = id and ITEMS[id]
        return cat and cat.family or 0
    end
    c.env.C_Container.SortBags = function()
        sortCalls = sortCalls + 1
        if opts.onSort then opts.onSort(c) end
    end

    c.load(".")
    local ns = c.ns
    local refreshCalls = 0
    local origRefresh = ns.BagWindow.Refresh
    ns.BagWindow.Refresh = function(...)
        refreshCalls = refreshCalls + 1
        return origRefresh(...)
    end
    local bankRefreshCalls = 0
    local origBankRefresh = ns.BankWindow.Refresh
    ns.BankWindow.Refresh = function(...)
        bankRefreshCalls = bankRefreshCalls + 1
        return origBankRefresh(...)
    end

    return c, ns, {
        getSortCalls = function() return sortCalls end,
        getRefreshCalls = function() return refreshCalls end,
        resetRefreshCalls = function() refreshCalls = 0 end,
        getBankRefreshCalls = function() return bankRefreshCalls end,
    }
end

-- 1. Single Refresh on first Show & Toggle, plus skipped SortBags when nothing needs moving
do
    local c, ns, stats = SetupClient()
    c.setItem(0, 1, 70001)
    c.setItem(2, 1, 70002, { stackCount = 5 }) -- Herb already in herb bag (bag 2)
    c.setItem(5, 1, 70003, { stackCount = 5 }) -- Reagent already in reagent bag (bag 5)

    ns.BagWindow.Show()
    assert(stats.getRefreshCalls() == 1, "First Show must refresh exactly once, got " .. stats.getRefreshCalls())

    c.advance(1)
    assert(stats.getSortCalls() == 0, "Organized All Items view must skip SortBags on first open")
    assert(stats.getRefreshCalls() == 1, "Skipping SortBags must not trigger extra refreshes")

    ns.BagWindow.Hide()
    stats.resetRefreshCalls()
    ns.BagWindow.Toggle()
    assert(stats.getRefreshCalls() == 1, "Toggle open must refresh once, got " .. stats.getRefreshCalls())
end

-- 2. Single Refresh on BankWindow open
do
    local c, _, stats = SetupClient()
    c.atBank = true
    c.fire("BANKFRAME_OPENED")
    assert(stats.getBankRefreshCalls() == 1, "Bank open must refresh once, got " .. stats.getBankRefreshCalls())
    c.atBank = false
    c.fire("BANKFRAME_CLOSED")
end

-- 3. Herb in general bag triggers SortBags; multi-tick BAG_UPDATE_DELAYED bursts coalesce to 1 final refresh
do
    local c, ns, stats
    c, ns, stats = SetupClient({
        onSort = function(client)
            -- Simulate Blizzard moving the herb in two delayed batches
            client.setItem(0, 2, nil)
            client.setItem(2, 1, 70002, { stackCount = 3 })
            client.fire("BAG_UPDATE_DELAYED")
            client.fire("ITEM_LOCK_CHANGED", 0, 2)
            client.fire("BAG_UPDATE_DELAYED")
        end,
    })
    c.setItem(0, 1, 70001)
    c.setItem(0, 2, 70002, { stackCount = 3 }) -- Herb sitting in Backpack while Herb Bag (2) is free

    ns.BagWindow.Show()
    assert(stats.getRefreshCalls() == 1, "Initial paint must be 1 refresh")
    c.advance(0.08)
    assert(stats.getSortCalls() == 1, "Herb outside herb bag must trigger SortBags")
    -- Two BAG_UPDATE_DELAYED events fired during active sort must not refresh immediately
    assert(stats.getRefreshCalls() == 1, "Sort updates must coalesce instead of redrawing on every tick")
    c.advance(0.25)
    assert(stats.getRefreshCalls() == 2, "Coalesced sort must produce exactly 1 post-sort refresh, got " .. stats.getRefreshCalls())
end

-- 4. Duplicate partial stacks in general bags trigger SortBags even without reagents
do
    local c, ns, stats = SetupClient()
    c.setItem(0, 1, 70004, { stackCount = 4 })
    c.setItem(1, 1, 70004, { stackCount = 6 })

    ns.BagWindow.Show()
    c.advance(0.5)
    assert(stats.getSortCalls() == 1, "Split partial stacks must trigger SortBags")
end

-- 5. Targeted ITEM_LOCK_CHANGED does not query GetContainerItemQuestInfo across all buttons
do
    local c, ns = SetupClient()
    local questQueries = 0
    local origQuestInfo = c.env.C_Container.GetContainerItemQuestInfo
    c.env.C_Container.GetContainerItemQuestInfo = function(bag, slot)
        questQueries = questQueries + 1
        return origQuestInfo(bag, slot)
    end
    c.setItem(0, 1, 70001)
    c.setItem(0, 2, 70004)
    c.setItem(1, 1, 70003)
    ns.BagWindow.Show()

    questQueries = 0
    local infoQueries = 0
    local origGetInfo = c.env.C_Container.GetContainerItemInfo
    c.env.C_Container.GetContainerItemInfo = function(bag, slot)
        infoQueries = infoQueries + 1
        return origGetInfo(bag, slot)
    end

    c.containers[0][1].isLocked = true
    c.fire("ITEM_LOCK_CHANGED", 0, 1)
    assert(questQueries == 0, "ITEM_LOCK_CHANGED must reuse cached junk state without re-querying quest info: " .. questQueries)
    assert(infoQueries == 1, "Targeted ITEM_LOCK_CHANGED(0, 1) must inspect only 1 slot, got " .. infoQueries)

    -- Verify the locked icon got desaturated while untouched slot remained normal
    local btn1, btn2
    for _, f in ipairs(c.frames) do
        -- The combat deck owns its own hidden buttons for the same slots: only the grid's count here.
        local onDeck = f._parent and f._parent._parent and f._parent._parent._parent == ns.BagWindow.GetFrame()
        if f._name and f._name:find("MonraBagItemBtn") and f._shown and not onDeck then
            local m = ns.Slots.Meta(f)
            if m and m.bag == 0 and m.slot == 1 then btn1 = f end
            if m and m.bag == 1 and m.slot == 1 then btn2 = f end
        end
    end
    assert(btn1 ~= nil and btn2 ~= nil, "Both slot buttons must exist")
    assert(btn1.icon._desat == true, "Locked slot button must desaturate")
    assert(btn2.icon._desat ~= true, "Unchanged slot button must stay normal")
end

-- 6. Pooled item buttons staying in the same bag skip SetParent on Refresh
do
    local c, ns = SetupClient()
    c.setItem(0, 1, 70001)
    c.setItem(0, 2, 70004)
    ns.BagWindow.Show()

    local reparentCount = 0
    for _, f in ipairs(c.frames) do
        if f._name and f._name:find("MonraBagItemBtn") and f._shown then
            local origSetParent = f.SetParent
            f.SetParent = function(self, p)
                reparentCount = reparentCount + 1
                return origSetParent(self, p)
            end
        end
    end

    ns.BagWindow.Refresh()
    assert(reparentCount == 0, "Refresh must not re-parent pooled buttons staying in the same bag, got " .. reparentCount)
end

-- 7. Gold, currency and header updates skip the bag scan, the grid and the crest layout
do
    local c, ns, stats = SetupClient()
    c.setItem(0, 1, 70001)
    ns.BagWindow.Show()
    stats.resetRefreshCalls()

    c.money = c.money + 12345
    c.fire("PLAYER_MONEY")
    c.fire("CURRENCY_DISPLAY_UPDATE")
    assert(stats.getRefreshCalls() == 0, "Gold and currency events must not refresh the grid, got " .. stats.getRefreshCalls())

    local hdr
    for _, f in ipairs(c.frames) do
        if f.UpdateEmblems and f:GetParent() == ns.BagWindow.GetFrame() then hdr = f end
    end
    assert(hdr ~= nil, "Bag window header expected")
    local layouts = 0
    local origUpdate = hdr.UpdateEmblems
    hdr.UpdateEmblems = function(...)
        layouts = layouts + 1
        return origUpdate(...)
    end
    ns.BagWindow.Refresh()
    assert(layouts == 0, "A refresh at the same width must not lay out the crests again")
    ns.db.showEmblems = false
    ns.BagWindow.Refresh()
    assert(layouts == 1, "Turning the crests off must lay them out again")
end
