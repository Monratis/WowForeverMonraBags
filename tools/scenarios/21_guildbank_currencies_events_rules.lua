local Wow = require("wow")

-- Scenario 21: Guild Bank window (live & snapshot), up to 12 currencies,
-- mail/guild/equipped tooltips, anti-money-taint SellPrice hook, extended
-- auto-open/close events, slash commands, bindings & API.

local ITEMS = {
    [80001] = { itemID = 80001, name = "Guild Flask",      quality = 3, classID = 0, subClassID = 5, sellPrice = 2500 },
    [80002] = { itemID = 80002, name = "Guild Ore",        quality = 1, classID = 7, subClassID = 7, sellPrice = 100 },
    [80003] = { itemID = 80003, name = "Equipped Ring",    quality = 4, ilvl = 615, classID = 4, subClassID = 0, equipLoc = "INVTYPE_FINGER", sellPrice = 5000 },
}

do
    local guildMoney = 1234500
    local currentGuildTab = 1
    local guildTabs = {
        [1] = { name = "Consumables", icon = 134830, viewable = true, canDeposit = true, numWithdrawals = -1, remaining = -1, text = "Raid consumables" },
        [2] = { name = "Materials",   icon = 132836, viewable = true, canDeposit = true, numWithdrawals = 5,  remaining = 5,  text = "" },
    }
    local guildItems = {
        [1] = { [1] = { itemID = 80001, count = 12, texture = 134830, quality = 3 } },
        [2] = { [3] = { itemID = 80002, count = 40, texture = 132836, quality = 1 } },
    }
    local tokenUntrackedID = nil
    local openedCharPanel = nil

    local c = Wow.new({
        items = ITEMS,
        bagCap = { [0] = 8, [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0 },
        currencies = {
            { name = "Honor",          quantity = 1500, iconFileID = 132485, currencyTypesID = 1792 },
            { name = "Valorstones",    quantity = 320,  iconFileID = 135833, currencyTypesID = 3008 },
            { name = "Weathered Crest",quantity = 45,   iconFileID = 134565, currencyTypesID = 2914 },
            { name = "Carved Crest",   quantity = 15,   iconFileID = 134566, currencyTypesID = 2915 },
            { name = "Runed Crest",    quantity = 10,   iconFileID = 134567, currencyTypesID = 2916 },
            { name = "Gilded Crest",   quantity = 5,    iconFileID = 134568, currencyTypesID = 2917 },
        },
    })

    -- Mock SellPrice pre-call tracking + Guild Bank + Mail + Equipped + Character/Map frames
    local preSellCallback = nil
    c.env.TooltipDataProcessor = {
        AddTooltipPostCall = function(_, fn) c._tooltipPostCall = fn end,
        AddLinePreCall = function(lineType, fn)
            if lineType == c.env.Enum.TooltipDataLineType.SellPrice then
                preSellCallback = fn
            end
        end,
    }
    c.env.Enum.TooltipDataLineType = { SellPrice = 20 }
    c.env.Enum.PlayerInteractionType = {
        TradePartner = 1,
        GuildBanker = 10,
        Transmogrifier = 57,
        ItemUpgrade = 62,
        Socketing = 52,
        Professions = 63,
    }

    local guildFrame = c.env.CreateFrame("Frame", "GuildBankFrame", c.env.UIParent)
    c.env.GuildBankFrame = guildFrame
    local charFrame = c.env.CreateFrame("Frame", "CharacterFrame", c.env.UIParent)
    c.env.CharacterFrame = charFrame
    local mapFrame = c.env.CreateFrame("Frame", "WorldMapFrame", c.env.UIParent)
    c.env.WorldMapFrame = mapFrame

    c.env.IsInGuild = function() return true end
    c.env.GetGuildInfo = function() return "Test Raiders" end
    c.env.GetNumGuildBankTabs = function() return #guildTabs end
    c.env.GetCurrentGuildBankTab = function() return currentGuildTab end
    c.env.SetCurrentGuildBankTab = function(t) currentGuildTab = t end
    c.env.QueryGuildBankTab = function() end
    c.env.GetGuildBankTabInfo = function(t)
        local d = guildTabs[t]
        if not d then return nil end
        return d.name, d.icon, d.viewable, d.canDeposit, d.numWithdrawals, d.remaining
    end
    c.env.GetGuildBankItemInfo = function(t, s)
        local it = guildItems[t] and guildItems[t][s]
        if not it then return nil end
        return it.texture, it.count, false, false, it.quality
    end
    c.env.GetGuildBankItemLink = function(t, s)
        local it = guildItems[t] and guildItems[t][s]
        if not it then return nil end
        return string.format("|cff1eff00|Hitem:%d::::::::80:::::|h[%s]|h|r", it.itemID, ITEMS[it.itemID].name)
    end
    c.env.GetGuildBankMoney = function() return guildMoney end
    c.env.CanWithdrawGuildBankMoney = function() return true end
    c.env.GetGuildBankTabCost = function() return 0 end
    c.env.IsGuildLeader = function() return true end
    c.env.GetGuildBankText = function(t) return guildTabs[t] and guildTabs[t].text or "" end
    c.env.CloseGuildBankFrame = function() end
    c.env.GetNumGuildBankTransactions = function() return 1 end
    c.env.GetGuildBankTransaction = function() return "deposit", "Monratis", ITEMS[80001].name, 12, 1, nil, 0, 0, 0, 1 end
    c.env.GetNumGuildBankMoneyTransactions = function() return 1 end
    c.env.GetGuildBankMoneyTransaction = function() return "deposit", "Monratis", 50000, 0, 0, 0, 1 end

    c.env.GetInboxNumItems = function() return 1 end
    c.env.GetInboxItem = function(i, attach)
        if i == 1 and attach == 1 then
            return "Guild Flask", 80001, 134830, 8, 3, true
        end
        return nil
    end
    c.env.GetInventoryItemID = function(unit, slot)
        if unit == "player" and slot == 11 then return 80003 end
        return nil
    end
    c.env.C_CurrencyInfo.SetCurrencyBackpack = function(id, tracked)
        if not tracked then tokenUntrackedID = id end
    end
    c.env.ToggleCharacter = function(frameName) openedCharPanel = frameName end
    c.env.GetMoneyString = function(copper) return tostring(copper) .. "c" end

    c.load(".")
    local ns = c.ns
    local Offline = ns.Offline
    local BagWindow = ns.BagWindow
    local GuildBankWindow = ns.GuildBankWindow

    -- 1. Live Guild Bank open + snapshot capture across tab switches
    c.fire("GUILDBANKFRAME_OPENED")
    assert(GuildBankWindow.IsOpen() and GuildBankWindow.IsLive(), "GuildBankWindow must open live")
    assert(c.env.GuildBankFrame:GetParent() ~= c.env.UIParent, "Blizzard GuildBankFrame stashed offscreen")
    assert(Offline.GetGuildBankItemCount(80001) == 12, "Guild bank snapshot captures tab 1 item count")
    assert(Offline.GetGuildSnapshot().money == guildMoney, "Guild bank snapshot captures guild bank copper")

    -- Simulate switching to tab 2 where WoW client returns empty tab 1 until re-queried
    currentGuildTab = 2
    local savedTab1 = guildItems[1]
    guildItems[1] = {}
    c.fire("GUILDBANKBAGSLOTS_CHANGED")
    guildItems[1] = savedTab1
    assert(Offline.GetGuildBankItemCount(80001) == 12, "Switching to tab 2 must NOT clobber cached tab 1 snapshot")
    assert(Offline.GetGuildBankItemCount(80002) == 40, "Tab 2 snapshot captured")

    c.fire("GUILDBANKFRAME_CLOSED")
    assert(not GuildBankWindow.IsOpen() and not GuildBankWindow.IsLive(), "Closing Guild Bank updates live state")

    -- Reopen offline snapshot via /mbs guild and test category mode + toggle close
    c.slash("guild")
    assert(GuildBankWindow.IsOpen() and not GuildBankWindow.IsLive(), "/mbs guild opens Guild Bank Snapshot")
    ns.db.guildGroupByCategory = true
    GuildBankWindow.Refresh()
    assert(GuildBankWindow.IsOpen(), "Category mode refresh succeeds")
    c.slash("guild")
    assert(not GuildBankWindow.IsOpen(), "/mbs guild toggles Guild Bank closed")

    -- 2. Mail snapshot & Equipped count & Extended Tooltips
    c.fire("MAIL_SHOW")
    c.fire("MAIL_INBOX_UPDATE")
    assert(Offline.GetMailItemCount(80001) == 8, "Mail snapshot captures mailbox attachments")
    assert(Offline.GetEquippedItemCount(80003) == 1, "Equipped item count finds equipped ring")
    c.fire("MAIL_CLOSED")

    local tipLines = c.tooltipFor(80001)
    local hasGuild, hasMail = false, false
    for _, ln in ipairs(tipLines) do
        if ln.leftText and ln.leftText:find("12", 1, true) then hasGuild = true end
        if ln.leftText and ln.leftText:find("8", 1, true) then hasMail = true end
    end
    assert(hasGuild and hasMail, "Item tooltip displays Guild Bank and Mail counts")

    -- 3. Anti-Money-Taint SellPrice pre-call
    assert(preSellCallback ~= nil, "TooltipDataProcessor SellPrice pre-call registered")
    c.env.GameTooltip:ClearLines()
    local handled = preSellCallback(c.env.GameTooltip, { price = 2500 })
    assert(handled == true and #c.env.GameTooltip._lines == 1, "antiMoneyTaint replaces SellPrice MoneyFrame cleanly")
    ns.db.antiMoneyTaint = false
    assert(preSellCallback(c.env.GameTooltip, { price = 2500 }) == nil, "Disabling antiMoneyTaint yields to default handler")
    ns.db.antiMoneyTaint = true

    -- 4. Footer up to 12 currencies + click actions
    BagWindow.Show()
    local bagFrame = BagWindow.GetFrame()
    local tokenCount = 0
    local firstTokenBtn
    for _, ch in ipairs(c.frames) do
        if ch:GetParent() == bagFrame and ch._tokens then
            for _, tb in ipairs(ch._tokens) do
                if tb:IsShown() then
                    tokenCount = tokenCount + 1
                    firstTokenBtn = firstTokenBtn or tb
                end
            end
        end
    end
    assert(tokenCount == 6, "Expected all 6 tracked currencies in footer (got " .. tostring(tokenCount) .. ")")
    firstTokenBtn:GetScript("OnClick")(firstTokenBtn, "LeftButton")
    assert(openedCharPanel == "TokenFrame", "Left-clicking footer currency opens TokenFrame")
    firstTokenBtn:GetScript("OnClick")(firstTokenBtn, "RightButton")
    assert(tokenUntrackedID == 1792, "Right-clicking footer currency untracks it")

    -- 5. Extended Auto-Open & Auto-Close + Bindings + API
    BagWindow.Hide()
    ns.db.autoOpenCharacter = true
    charFrame:Show()
    assert(BagWindow.IsShown(), "autoOpenCharacter opens BagWindow when CharacterFrame shows")
    assert(not ns.Data.IsAnyItemPanelOpen(), "CharacterFrame must NOT break stack merging via IsAnyItemPanelOpen")
    charFrame:Hide()
    assert(not BagWindow.IsShown(), "Auto-opened bags close when CharacterFrame hides")

    BagWindow.Show()
    ns.db.autoCloseMap = true
    mapFrame:Show()
    assert(not BagWindow.IsShown(), "autoCloseMap hides bags on WorldMapFrame show")

    BagWindow.Show()
    ns.db.autoCloseCombat = true
    c.fire("PLAYER_REGEN_DISABLED")
    assert(not BagWindow.IsShown(), "autoCloseCombat hides bags on combat entry")

    BagWindow.Show()
    ns.db.autoCloseVehicle = true
    c.fire("UNIT_ENTERED_VEHICLE", "player")
    assert(not BagWindow.IsShown(), "autoCloseVehicle hides bags on vehicle entry")

    assert(c.env.MonraBagSystemAPI.ToggleGuildBank ~= nil, "API exposes ToggleGuildBank")
    assert(c.env.MonraBagSystemAPI.ToggleBank ~= nil, "API exposes ToggleBank")
    assert(c.env.BINDING_HEADER_MONRABAGSYSTEM ~= nil, "Keybind header initialized")
    assert(c.env.BINDING_NAME_MONRABAGSYSTEM_TOGGLE_GUILD ~= nil, "Guild keybind label initialized")
end
