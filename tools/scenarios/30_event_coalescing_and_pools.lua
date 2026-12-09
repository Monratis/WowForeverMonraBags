local Wow = require("wow")

-- Scenario 30: bursts of bank and guild bank events settle into one pass per frame, and a warm
-- bag window redraws without creating a single new widget.

local ITEMS = {}
for i = 1, 40 do
    ITEMS[9000 + i] = { itemID = 9000 + i, name = "Thing " .. i, quality = (i % 5) + 1, classID = i % 8, sellPrice = 10, ilvl = 100 + i }
end

local c = Wow.new({
    items = ITEMS,
    accountDB = { setupDone = true },
    bankTabCount = 2,
    bagCap = { [0] = 24, [1] = 24, [2] = 0, [3] = 0, [4] = 0, [5] = 0 },
    inGuild = true,
})

-- A guild bank with 3 viewable tabs of 98 filled slots.
local GUILD_TABS = 3
local env = c.env
env.GetNumGuildBankTabs = function() return GUILD_TABS end
env.GetCurrentGuildBankTab = function() return 1 end
env.SetCurrentGuildBankTab = function() end
env.QueryGuildBankTab = function() end
env.GetGuildBankTabInfo = function(t) return "Tab " .. t, 134400, true, true, 100, 100 end
env.GetGuildBankItemInfo = function() return 134400, 1, false, false, 2 end
env.GetGuildBankItemLink = function(t, s)
    return string.format("|cff1eff00|Hitem:%d::::::::80:::::|h[x]|h|r", 9001 + ((t * s) % 40))
end
env.GetGuildBankMoney = function() return 1000 end
env.CanWithdrawGuildBankMoney = function() return true end
env.GetGuildBankTabCost = function() return 0 end
env.IsGuildLeader = function() return true end
env.GetGuildBankText = function() return "" end
env.CloseGuildBankFrame = function() end
env.GetNumGuildBankTransactions = function() return 0 end
env.GetNumGuildBankMoneyTransactions = function() return 0 end
env.GetGuildInfo = function() return "Test Raiders" end
env.IsInGuild = function() return true end
env.Enum.PlayerInteractionType = { TradePartner = 1, GuildBanker = 10 }
env.CreateFrame("Frame", "GuildBankFrame", env.UIParent)

c.load(".")
local ns = c.ns

local n = 0
for bag = 0, 1 do
    for slot = 1, 24 do
        n = n + 1
        c.setItem(bag, slot, 9001 + (n % 40), { stackCount = (n % 4) + 1 })
    end
end
for tab = 101, 102 do
    for slot = 1, 28 do c.setItem(tab, slot, 9001 + ((tab * slot) % 40)) end
end

local function Count(tbl, name, key, counters)
    local original = tbl[name]
    tbl[name] = function(...)
        counters[key] = (counters[key] or 0) + 1
        return original(...)
    end
end
local counts = {}
Count(ns.BankWindow, "Refresh", "bankRefresh", counts)
Count(ns.Offline, "CaptureBankSnapshot", "bankSnapshot", counts)
Count(ns.GuildBankWindow, "Refresh", "guildRefresh", counts)
Count(ns.Offline, "CaptureGuildSnapshot", "guildSnapshot", counts)

local function Reset() for k in pairs(counts) do counts[k] = 0 end end
local function Get(k) return counts[k] or 0 end

ns.BagWindow.Show()
c.advance(10)

-- 1. Bank: one event per changed slot plus BAG_UPDATE_DELAYED, all in one frame
c.atBank = true
c.fire("BANKFRAME_OPENED")
c.advance(1)
Reset()
for _ = 1, 40 do c.fire("PLAYERBANKSLOTS_CHANGED") end
c.fire("BAG_UPDATE_DELAYED")
c.fire("BANK_TAB_SETTINGS_UPDATED")
assert(Get("bankRefresh") == 0, "Bank events must wait for the end of the frame, got " .. Get("bankRefresh"))
c.advance(0)
assert(Get("bankRefresh") == 1, "A burst of bank events must redraw the bank once, got " .. Get("bankRefresh"))
assert(Get("bankSnapshot") == 1, "A burst of bank events must save the snapshot once, got " .. Get("bankSnapshot"))
c.advance(1)
assert(Get("bankRefresh") == 1 and Get("bankSnapshot") == 1, "Nothing may be left queued after the burst")

-- The next burst works again
c.setItem(101, 1, 9005, { stackCount = 7 })
c.fire("PLAYERBANKSLOTS_CHANGED")
c.advance(0)
assert(Get("bankRefresh") == 2, "A later bank event must redraw again")
assert(ns.Offline.GetBankItemCount(9005) >= 7, "The settled snapshot holds the new stack")

-- Closing the bank before the frame ends drops the queued pass
Reset()
c.fire("PLAYERBANKSLOTS_CHANGED")
c.atBank = false
c.fire("BANKFRAME_CLOSED")
local snapshotsAtClose = Get("bankSnapshot")
c.advance(0)
assert(Get("bankRefresh") == 0 and Get("bankSnapshot") == snapshotsAtClose,
    "A queued bank pass must not run after the bank closed")

-- 2. Guild bank: the events of one opening (tabs, one per tab, money, text) rescan once
c.fire("GUILDBANKFRAME_OPENED")
c.advance(1)
Reset()
c.fire("GUILDBANK_UPDATE_TABS")
for _ = 1, GUILD_TABS do c.fire("GUILDBANKBAGSLOTS_CHANGED") end
c.fire("GUILDBANK_UPDATE_MONEY")
c.fire("GUILDBANK_UPDATE_TEXT")
assert(Get("guildSnapshot") == 0 and Get("guildRefresh") == 0, "Guild bank events must wait for the end of the frame")
c.advance(0)
assert(Get("guildSnapshot") == 1, "A burst of guild bank events must rescan the tabs once, got " .. Get("guildSnapshot"))
assert(Get("guildRefresh") == 1, "A burst of guild bank events must redraw once, got " .. Get("guildRefresh"))
c.fire("GUILDBANKFRAME_CLOSED")

-- 3. A warm bag window creates no widgets: refresh, search, restyle, close and reopen
local frame = ns.BagWindow.GetFrame()
local searchBox
for _, fr in ipairs(c.frames) do
    if fr:GetParent() == frame and fr._searchBox then searchBox = fr._searchBox end
end
assert(searchBox, "The bag header exposes its search box")
local onText = searchBox:GetScript("OnTextChanged")
ns.BagWindow.Refresh()
local widgets = #c.frames
for _ = 1, 3 do ns.BagWindow.Refresh() end
for _, word in ipairs({ "t", "th", "thi", "thing", "thing 1" }) do
    searchBox:SetText(word)
    onText(searchBox)
end
searchBox:SetText("")
onText(searchBox)
for _ = 1, 3 do ns.Theme.Restyle() end
ns.BagWindow.Hide()
ns.BagWindow.Show()
c.fire("BAG_UPDATE_DELAYED")
c.advance(1)
assert(#c.frames == widgets,
    "A warm bag window must not create widgets, created " .. (#c.frames - widgets))

print("30 ok")
