local Wow = require("wow")

-- Scenario 15: Dungeon/raid trade highlight for Mage conjured water/food and Warlock healthstones.
local ITEMS = {
    [8079]  = { itemID = 8079,  name = "Conjured Crystal Water", quality = 1, classID = 0, subClassID = 5 },
    [5350]  = { itemID = 5350,  name = "Conjured Water",         quality = 1, classID = 0, subClassID = 5 },
    [22895] = { itemID = 22895, name = "Conjured Cinnamon Roll", quality = 1, classID = 0, subClassID = 5 },
    [5349]  = { itemID = 5349,  name = "Conjured Muffin",        quality = 1, classID = 0, subClassID = 5 },
    [8766]  = { itemID = 8766,  name = "Morning Glory Dew",      quality = 1, classID = 0, subClassID = 5 },
    [8008]  = { itemID = 8008,  name = "Mana Ruby",              quality = 1, classID = 0, subClassID = 8 },
    [5512]  = { itemID = 5512,  name = "Minor Healthstone",      quality = 1, classID = 0, subClassID = 8 },
    [9421]  = { itemID = 9421,  name = "Major Healthstone",      quality = 1, classID = 0, subClassID = 8 },
    [19013] = { itemID = 19013, name = "Major Healthstone",      quality = 1, classID = 0, subClassID = 8 },
    [5232]  = { itemID = 5232,  name = "Minor Soulstone",        quality = 1, classID = 0, subClassID = 8 },
    [99001] = { itemID = 99001, name = "Forever Conjured Tea",   quality = 1, classID = 0, subClassID = 5, conjured = true },
    [99002] = { itemID = 99002, name = "Forever Conjured Brew",  quality = 1, classID = 0, subClassID = 0, conjured = true },
}

local function ActiveItemButtons(c, ns)
    local out = {}
    for _, f in ipairs(c.frames) do
        if f._name and f._name:find("MonraBagItemBtn", 1, true) and f:IsShown() then
            local m = ns.Slots.Meta(f)
            if m and m.data and m.data.info then
                out[#out + 1] = { btn = f, meta = m, id = m.data.info.itemID }
            end
        end
    end
    return out
end

local function ButtonsForItem(c, ns, itemID, wantBank)
    local list = {}
    for _, entry in ipairs(ActiveItemButtons(c, ns)) do
        if entry.id == itemID and (entry.meta.isBank == true) == (wantBank == true) then
            list[#list + 1] = entry
        end
    end
    return list
end

local function AssertGlow(c, ns, itemID, expected, msg, wantBank)
    local list = ButtonsForItem(c, ns, itemID, wantBank)
    assert(#list > 0, "Expected visible button for item " .. itemID .. ": " .. msg)
    for _, entry in ipairs(list) do
        local glow = entry.meta.overlay.tradeGlow
        assert(glow:IsShown() == expected, msg .. " (item " .. itemID .. ", got " .. tostring(glow:IsShown()) .. ")")
        if expected then
            assert(glow._pulse and glow._pulse:IsPlaying(), msg .. " (pulse must play)")
        else
            assert(not glow._pulse or not glow._pulse:IsPlaying(), msg .. " (pulse must stop)")
        end
    end
    return list
end

-------------------------------------------------------------------------------
-- 1. Mage in dungeon & raid: highlights conjured water/food (including duplicate stacks & tooltip fallback)
-------------------------------------------------------------------------------
do
    local c = Wow.new({
        class = "MAGE",
        inInstance = false,
        instanceType = "none",
        items = ITEMS,
    })
    c.load(".")
    local ns = c.ns

    c.setItem(0, 1, 8079, { stackCount = 20 })
    c.setItem(0, 2, 8079, { stackCount = 20 }) -- second stack to verify unmerging on trade
    c.setItem(0, 3, 22895, { stackCount = 20 })
    c.setItem(0, 4, 5350, { stackCount = 10 })
    c.setItem(0, 5, 5349, { stackCount = 10 })
    c.setItem(0, 6, 8766, { stackCount = 20 })                 -- regular vendor water
    c.setItem(0, 7, 19013)                                     -- healthstone held by a Mage
    c.setItem(0, 8, 8008, { isBound = true })                  -- soulbound mana gem
    c.setItem(0, 9, 99001, { stackCount = 5 })                 -- unlisted conjured drink via ITEM_CONJURED tooltip

    ns.BagWindow.Show()

    -- Outside dungeon: trading does not highlight.
    c.fire("TRADE_SHOW"); c.advance(0)
    AssertGlow(c, ns, 8079, false, "Mage outside dungeon must not highlight water")
    AssertGlow(c, ns, 22895, false, "Mage outside dungeon must not highlight food")
    c.fire("TRADE_CLOSED"); c.advance(0)

    -- PvP instance: trading does not highlight.
    c.inInstance, c.instanceType = true, "pvp"
    c.fire("TRADE_SHOW"); c.advance(0)
    AssertGlow(c, ns, 8079, false, "Mage in battleground must not highlight water")
    c.fire("TRADE_CLOSED"); c.advance(0)

    -- Inside 5-man dungeon ("party"): trading highlights Mage water & food in blue.
    c.inInstance, c.instanceType = true, "party"
    c.fire("TRADE_SHOW"); c.advance(0)

    local waterBtns = AssertGlow(c, ns, 8079, true, "Mage in dungeon must highlight Conjured Crystal Water")
    assert(#waterBtns == 2, "Trade must unmerge duplicate water stacks and highlight both")
    local brdColor = waterBtns[1].meta.overlay.tradeGlow._brdB_
    local brdRed = waterBtns[1].meta.overlay.tradeGlow._brdR_
    assert(brdColor > 0.9 and brdRed < 0.5, "Mage trade highlight must be blue")

    AssertGlow(c, ns, 22895, true, "Mage in dungeon must highlight Conjured Cinnamon Roll")
    AssertGlow(c, ns, 5350, true, "Mage in dungeon must highlight lower-rank Conjured Water")
    AssertGlow(c, ns, 5349, true, "Mage in dungeon must highlight lower-rank Conjured Muffin")
    AssertGlow(c, ns, 99001, true, "Mage in dungeon must highlight unlisted conjured drink via tooltip")
    AssertGlow(c, ns, 8766, false, "Regular vendor water must not highlight")
    AssertGlow(c, ns, 19013, false, "Healthstone in Mage bag must not highlight")
    AssertGlow(c, ns, 8008, false, "Bound Mana Ruby must not highlight")

    -- Setting toggle turns it off and back on immediately.
    local setting = c.settingsList["MONRABAG_tradeDungeonHighlight"]
    assert(setting and setting.get() == true, "tradeDungeonHighlight setting must default to true")
    setting.set(false)
    AssertGlow(c, ns, 8079, false, "Disabling setting must turn off trade highlight")
    setting.set(true)
    AssertGlow(c, ns, 8079, true, "Re-enabling setting must restore trade highlight")

    -- Closing trade clears the highlight.
    c.fire("TRADE_CLOSED"); c.advance(0)
    AssertGlow(c, ns, 8079, false, "TRADE_CLOSED must clear water highlight")
    AssertGlow(c, ns, 22895, false, "TRADE_CLOSED must clear food highlight")

    -- Inside raid ("raid") when BagWindow opens AFTER TRADE_SHOW:
    c.inInstance, c.instanceType = true, "raid"
    ns.BagWindow.Hide()
    c.fire("TRADE_SHOW"); c.advance(0)
    ns.BagWindow.Show()
    AssertGlow(c, ns, 8079, true, "Mage opening bags after TRADE_SHOW in raid must highlight water")
    c.fire("TRADE_CLOSED"); c.advance(0)
    AssertGlow(c, ns, 8079, false, "TRADE_CLOSED in raid must clear highlight")

    -- Combat lockdown: TRADE_SHOW / TRADE_CLOSED while bags are open still updates button overlays.
    c.inCombat = true
    c.fire("TRADE_SHOW"); c.advance(0)
    AssertGlow(c, ns, 8079, true, "TRADE_SHOW in combat must toggle tradeGlow on open buttons")
    c.fire("TRADE_CLOSED"); c.advance(0)
    AssertGlow(c, ns, 8079, false, "TRADE_CLOSED in combat must clear tradeGlow on open buttons")
    c.inCombat = false
end

-------------------------------------------------------------------------------
-- 2. Warlock in dungeon & raid: highlights Healthstones in green, ignores Mage water/food and bound stones
-------------------------------------------------------------------------------
do
    local c = Wow.new({
        class = "WARLOCK",
        inInstance = true,
        instanceType = "party",
        items = ITEMS,
    })
    c.load(".")
    local ns = c.ns

    c.setItem(0, 1, 5512)
    c.setItem(0, 2, 9421)
    c.setItem(0, 3, 19013)
    c.setItem(0, 4, 19012, { isBound = true }) -- bound healthstone cannot be traded
    c.setItem(0, 5, 8079, { stackCount = 20 }) -- mage water in warlock bag
    c.setItem(0, 6, 5232, { isBound = true })  -- soulstone
    c.setItem(101, 1, 19013)                   -- healthstone in bank

    ns.BagWindow.Show()
    c.atBank = true
    c.fire("BANKFRAME_OPENED")

    c.fire("TRADE_SHOW"); c.advance(0)
    AssertGlow(c, ns, 5512, true, "Warlock in dungeon must highlight Minor Healthstone")
    AssertGlow(c, ns, 9421, true, "Warlock in dungeon must highlight Major Healthstone")
    local hsBtns = AssertGlow(c, ns, 19013, true, "Warlock in dungeon must highlight improved Major Healthstone")
    local brdGreen = hsBtns[1].meta.overlay.tradeGlow._brdG_
    local brdRed = hsBtns[1].meta.overlay.tradeGlow._brdR_
    assert(brdGreen > 0.85 and brdRed < 0.5, "Warlock trade highlight must be green")

    AssertGlow(c, ns, 19012, false, "Soulbound Healthstone must not highlight")
    AssertGlow(c, ns, 8079, false, "Mage water in Warlock bag must not highlight")
    AssertGlow(c, ns, 5232, false, "Soulstone must not highlight")
    AssertGlow(c, ns, 19013, false, "Bank items must never get trade highlight", true)

    -- Outside dungeon: Warlock does not highlight Healthstones on trade.
    c.fire("TRADE_CLOSED"); c.advance(0)
    c.inInstance, c.instanceType = false, "none"
    c.fire("TRADE_SHOW"); c.advance(0)
    AssertGlow(c, ns, 19013, false, "Warlock outside dungeon must not highlight Healthstone")
    c.fire("TRADE_CLOSED"); c.advance(0)
end

-------------------------------------------------------------------------------
-- 3. Other classes in dungeon: never highlight on trade
-------------------------------------------------------------------------------
do
    local c = Wow.new({
        class = "PALADIN",
        inInstance = true,
        instanceType = "party",
        items = ITEMS,
    })
    c.load(".")
    local ns = c.ns
    c.setItem(0, 1, 8079, { stackCount = 20 })
    c.setItem(0, 2, 19013)
    ns.BagWindow.Show()
    c.fire("TRADE_SHOW"); c.advance(0)
    AssertGlow(c, ns, 8079, false, "Non-Mage must not highlight conjured water")
    AssertGlow(c, ns, 19013, false, "Non-Warlock must not highlight healthstone")
    c.fire("TRADE_CLOSED"); c.advance(0)
end

-------------------------------------------------------------------------------
-- 4. WoW Forever interaction-manager, TradeFrame, GetInstanceInfo & subClass 0 fallbacks
-------------------------------------------------------------------------------
do
    local c = Wow.new({
        class = "MAGE",
        inInstance = false,
        instanceType = "none",
        instanceInfoType = "party",
        items = ITEMS,
    })
    c.env.TradeFrame = c.env.CreateFrame("Frame", "TradeFrame", c.env.UIParent)
    c.load(".")
    local ns = c.ns
    c.setItem(0, 1, 8079, { stackCount = 20 })
    c.setItem(0, 2, 99002, { stackCount = 10 })

    -- Re-init trade hooks after TradeFrame exists (simulates PLAYER_LOGIN order)
    ns.Integrations.InitTradeHooks()
    ns.BagWindow.Show()

    -- PLAYER_INTERACTION_MANAGER_FRAME_SHOW with TradePartner
    c.fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", c.env.Enum.PlayerInteractionType.TradePartner); c.advance(0)
    AssertGlow(c, ns, 8079, true, "TradePartner interaction + GetInstanceInfo fallback highlights water")
    AssertGlow(c, ns, 99002, true, "Conjured subclass 0 item highlights via ITEM_CONJURED tooltip")

    c.fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", c.env.Enum.PlayerInteractionType.TradePartner); c.advance(0)
    AssertGlow(c, ns, 8079, false, "TradePartner HIDE clears trade highlight")

    -- Direct TradeFrame:Show() / Hide() fallback (when no TRADE_SHOW fired)
    c.env.TradeFrame:Show(); c.advance(0)
    AssertGlow(c, ns, 8079, true, "TradeFrame:Show() hook highlights water")
    c.env.TradeFrame:Hide(); c.advance(0)
    AssertGlow(c, ns, 8079, false, "TradeFrame:Hide() hook clears trade highlight")

    -- The client sorter never moves items while a trade is open
    c.fire("TRADE_SHOW"); c.advance(0)
    assert(ns.BagSorter.SortBags() == false, "client sorter refuses to run during a trade")
    c.fire("TRADE_CLOSED"); c.advance(0)
    assert(ns.BagSorter.SortBags() == true, "client sorter runs again after the trade")
    ns.BagSorter.Stop()
end
