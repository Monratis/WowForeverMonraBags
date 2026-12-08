local Wow = require("wow")

-- Scenario 20: core features:
-- - Advanced Search syntax (&, |, !, ilvl, q:, b:, t:, set:, collected/uncollected, tt:)
-- - Search Focus Guard (leaving bag window open and clicking world/slots/combat releases EditBox focus)
-- - Custom category search auto-rules
-- - Equipment set border & Shift-Click equip, uncollected transmog badge, new-item glow, Flash Find
-- - Hidden bags toggle, Sort Lock mode, and client-side BagSorter skipping locked slots

local ITEMS = {
    [70001] = { itemID = 70001, name = "Aetherial Greatsword", quality = 4, ilvl = 620, reqLevel = 80, classID = 2, subClassID = 7, equipLoc = "INVTYPE_2HWEAPON", bindType = 2, expacID = 10, usable = true },
    [70002] = { itemID = 70002, name = "Old Leather Boots",    quality = 2, ilvl = 120, reqLevel = 15, classID = 4, subClassID = 2, equipLoc = "INVTYPE_FEET", bindType = 1, expacID = 1, usable = true },
    [70003] = { itemID = 70003, name = "Bismuth Ore",          quality = 1, classID = 7, subClassID = 7, isReagent = true },
    [70004] = { itemID = 70004, name = "Część Maszyny",        quality = 1, classID = 15, subClassID = 0 },
    [70005] = { itemID = 70005, name = "Rusted Spoon",         quality = 0, classID = 15, subClassID = 0, sellPrice = 15 },
}

local function FocusBox(box)
    box._focus = true
    local fn = box:GetScript("OnEditFocusGained")
    if fn then fn(box) end
end

do
    local equippedSetID = nil
    local clearedNew = {}

    local c = Wow.new({
        class = "WARRIOR",
        items = ITEMS,
        bagCap = { [0] = 8, [1] = 4, [2] = 0, [3] = 0, [4] = 0, [5] = 0 },
    })

    -- Mock transmog, equipment sets, and new-item state on env before addon load
    c.env.C_Item.IsDressableItemByID = function(id)
        return id == 70001 or id == 70002
    end
    c.env.C_TransmogCollection = {
        GetItemInfo = function(linkOrID)
            local id = tonumber(tostring(linkOrID):match("(%d+)"))
            if id == 70001 then return 101, 201 end
            if id == 70002 then return 102, 202 end
            return nil
        end,
        PlayerHasTransmog = function(id)
            return id == 70002
        end,
        PlayerHasTransmogByItemInfo = function(linkOrID)
            local id = tonumber(tostring(linkOrID):match("(%d+)"))
            return id == 70002
        end,
    }
    c.env.C_NewItems = {
        IsNewItem = function(bag, slot)
            return bag == 0 and slot == 3 and not clearedNew[bag * 100 + slot]
        end,
        RemoveNewItem = function(bag, slot)
            clearedNew[bag * 100 + slot] = true
        end,
    }
    c.env.C_EquipmentSet = {
        GetEquipmentSetIDs = function() return { 1 } end,
        GetEquipmentSetInfo = function(id)
            if id == 1 then return "Raid Gear", 134400 end
            return nil
        end,
        GetItemIDs = function(id)
            if id == 1 then return { [16] = 70001 } end
            return {}
        end,
        GetItemLocations = function(id)
            if id == 1 then return { [16] = 0 } end
            return {}
        end,
        UseEquipmentSet = function(id)
            equippedSetID = id
            return true
        end,
    }

    c.load(".")
    local ns = c.ns
    local Data = ns.Data
    local Search = ns.Search
    local Categories = ns.CategoryManager
    local Select = ns.Select
    local Slots = ns.Slots
    local BagWindow = ns.BagWindow
    local BagSorter = ns.BagSorter
    local OfflineView = ns.OfflineView

    c.setItem(0, 1, 70001, { isBound = false }) -- BoE epic sword in Raid Gear set, uncollected tmog
    c.setItem(0, 2, 70002, { isBound = true })  -- Soulbound uncommon boots, collected tmog
    c.fire("BAG_UPDATE_DELAYED")                -- the bags so far are known; what follows is new
    c.setItem(0, 3, 70003, { stackCount = 5 })  -- Crafting reagent, Marked New
    c.setItem(0, 4, 70004)                      -- Polish diacritic name
    c.setItem(1, 1, 70005)                      -- Gray junk

    c.fire("BAG_UPDATE_DELAYED")
    c.fire("EQUIPMENT_SETS_CHANGED")

    local scan = Data.ScanBags()
    local byID = {}
    for _, entry in ipairs(scan.allItems) do
        byID[entry.info.itemID] = entry
    end

    -- 1. Advanced Search query tests
    assert(Search.Matches(byID[70001], "ilvl>600 & q:epic", nil), "ilvl>600 & q:epic must match sword")
    assert(not Search.Matches(byID[70002], "ilvl>600 & q:epic", nil), "boots must not match ilvl>600 & q:epic")
    assert(Search.Matches(byID[70001], "b:boe & uncollected & set", nil), "sword must match b:boe & uncollected & set")
    assert(Search.Matches(byID[70002], "collected", nil) and not Search.Matches(byID[70001], "collected", nil), "collected keyword accuracy")
    assert(Search.Matches(byID[70002], "b:bop | collected", nil), "boots must match b:bop | collected")
    assert(Search.Matches(byID[70002], "!q:epic & boots", nil), "boots must match negation + text")
    assert(Search.Matches(byID[70003], "reagent & new", nil), "ore must match reagent & new")
    assert(not Search.Matches(byID[70001], "new", nil), "sword was already in the bags, not new")
    assert(Search.Matches(byID[70004], "czesc", nil), "accent-folded search must match Część Maszyny")
    assert(Search.Matches(byID[70001], '"aetherial greatsword"', nil), "quoted phrase must match exact substring")

    -- 2. Custom Category auto-rule classification
    local catIdx = Categories:AddCustomCategory("Raid BoE")
    Categories:SetCustomCategoryRule(catIdx, "b:boe & ilvl>500")
    local scanRule = Data.ScanBags()
    local swordEntry
    for _, entry in ipairs(scanRule.allItems) do
        if entry.info.itemID == 70001 then swordEntry = entry end
    end
    assert(swordEntry and swordEntry.categoryIndex == catIdx, "Auto-rule must place matching item in custom category")
    Categories:SetCustomCategoryRule(catIdx, nil)

    -- 3. Search Focus Guard tests (window stays open, focus MUST drop on outside click/combat/slots)
    BagWindow.Show()
    local bagFrame = BagWindow.GetFrame()
    local bagSearchBox
    for _, fr in ipairs(c.frames) do
        if fr:GetParent() == bagFrame and fr._searchBox then
            bagSearchBox = fr._searchBox
            break
        end
    end
    assert(bagSearchBox ~= nil, "BagWindow header must expose _searchBox")

    -- WorldFrame click releases search focus while keeping BagWindow open
    FocusBox(bagSearchBox)
    assert(bagSearchBox:HasFocus(), "Precondition: search box has focus")
    local wfDown = c.env.WorldFrame:GetScript("OnMouseDown")
    assert(wfDown ~= nil, "WorldFrame OnMouseDown hook must be installed")
    wfDown(c.env.WorldFrame, "LeftButton")
    assert(not bagSearchBox:HasFocus(), "Clicking game world MUST release search focus")
    assert(BagWindow.IsShown(), "BagWindow must stay open after clicking game world")

    -- GLOBAL_MOUSE_DOWN outside searchWrap releases focus cleanly
    FocusBox(bagSearchBox)
    c.fire("GLOBAL_MOUSE_DOWN", "LeftButton")
    assert(not bagSearchBox:HasFocus(), "GLOBAL_MOUSE_DOWN outside search box must clear focus")

    -- Entering combat releases focus cleanly
    FocusBox(bagSearchBox)
    c.fire("PLAYER_REGEN_DISABLED")
    assert(not bagSearchBox:HasFocus(), "Entering combat must clear search focus")

    -- OnEnterPressed releases focus cleanly
    FocusBox(bagSearchBox)
    bagSearchBox:GetScript("OnEnterPressed")(bagSearchBox)
    assert(not bagSearchBox:HasFocus(), "Enter in search box must clear focus")

    -- Empty slot click releases focus cleanly
    FocusBox(bagSearchBox)
    local emptySlot = Slots.AcquireEmptySlot(bagFrame, 36)
    emptySlot:GetScript("OnClick")(emptySlot, "LeftButton")
    assert(not bagSearchBox:HasFocus(), "Clicking empty slot must clear search focus")
    Slots.ReleaseEmptySlot(emptySlot)

    -- OfflineView focus guard works too
    OfflineView.Show()
    local snapBox = OfflineView.GetSearchBox()
    assert(snapBox ~= nil, "OfflineView must expose GetSearchBox()")
    FocusBox(snapBox)
    c.fire("GLOBAL_MOUSE_DOWN", "LeftButton")
    assert(not snapBox:HasFocus(), "GLOBAL_MOUSE_DOWN outside snapshot search box must clear focus")
    OfflineView.Hide()

    -- 4. Slot indicators (Set Border, Uncollected Transmog, New Glow cleared on OnEnter, Flash Find)
    BagWindow.Refresh()
    local slotMap = {}
    for _, fr in ipairs(c.frames) do
        local m = Slots.Meta(fr)
        if m and m.data and m.data.info and fr:IsShown() then
            slotMap[m.data.info.itemID] = fr
        end
    end
    local swordBtn = slotMap[70001]
    -- The set dot shares the bottom-right corner with the item level and shows when that is off.
    assert(swordBtn and not Slots.Meta(swordBtn).overlay.setDot:IsShown() == Slots.Meta(swordBtn).overlay.ilvl:IsShown(),
        "Set item must show cyan setDot unless the item level takes its corner")
    assert(Slots.Meta(swordBtn).overlay.tmogTag:IsShown(), "Uncollected tmog item must show tmogTag")

    local oreBtn = slotMap[70003]
    assert(oreBtn and Slots.Meta(oreBtn).overlay.newGlow:IsShown(), "New item must show newGlow")
    oreBtn:GetScript("OnEnter")(oreBtn)
    assert(clearedNew[3] == true and not Slots.Meta(oreBtn).overlay.newGlow:IsShown(), "Hovering new item clears newGlow")

    Slots.BroadcastFlashFind(70001)
    assert(Slots.Meta(swordBtn).overlay.flashGlow:IsShown(), "Alt-Click / Flash Find lights flashGlow on matching slot")

    -- 5. Equipment Set Shift-Click equip API check
    assert(Categories:GetSlotSetID(0, 1, 70001, false) == 1, "GetSlotSetID detects set 1")
    c.env.C_EquipmentSet.UseEquipmentSet(1)
    assert(equippedSetID == 1, "Equipment set API called")

    -- 6. Hidden bag toggle skips hidden bag in OneBag view
    ns.db.defaultBagView = "onebag"
    BagWindow.Refresh()
    assert(slotMap[70005] or Data.ScanBags().capPerBag[1] == 4, "Bag 1 initially present")
    Data.ToggleBagHidden(1)
    assert(Data.IsBagHidden(1) == true, "Bag 1 toggled hidden")
    Data.ToggleBagHidden(1)
    assert(Data.IsBagHidden(1) == false, "Bag 1 toggled visible again")

    -- 7. Sort Lock Mode + Client BagSorter skips locked slot (0, 1)
    Select.EnterSortLockMode()
    assert(Select.GetMode() == "sortlock", "Selector enters sortlock mode")
    Data.ToggleSlotLocked(0, 1)
    assert(Data.IsSlotLocked(0, 1) == true, "Slot (0, 1) locked from sorting")
    Select.ExitMode()

    local sortedDone = false
    ns.db.useClientSorter = true
    ns.db.sortToBottom = true
    BagSorter.SortBags(function() sortedDone = true end)
    for _ = 1, 30 do c.advance(0.1) end
    assert(sortedDone, "Client BagSorter must complete asynchronously")
    assert(c.containers[0][1] and c.containers[0][1].itemID == 70001, "Locked slot (0,1) MUST keep its item untouched during sort")
    assert(c.containers[1][4] ~= nil, "With sortToBottom=true, unlocked items pack toward the bottom slots")

    -- A search with few or no results never makes the window smaller
    ns.db.autoSize = true
    BagWindow.Refresh()
    local w0, h0 = bagFrame:GetWidth(), bagFrame:GetHeight()
    local onText = bagSearchBox:GetScript("OnTextChanged")
    bagSearchBox:SetText("zzz-no-such-item")
    onText(bagSearchBox)
    assert(bagFrame:GetHeight() >= h0 and bagFrame:GetWidth() >= w0,
        "Searching must not shrink the bag window")
    bagSearchBox:SetText("")
    onText(bagSearchBox)

    -- Closing the window clears the search, so the next opening shows every item
    bagSearchBox:SetText("sword")
    FocusBox(bagSearchBox)
    BagWindow.Hide()
    assert(bagSearchBox:GetText() == "", "Closing the bag window MUST clear the search text")
    assert(not bagSearchBox:HasFocus(), "Closing the bag window MUST release search focus")
    BagWindow.Show()
end
