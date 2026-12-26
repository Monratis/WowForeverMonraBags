local Wow = require("wow")

-- Scenario 52: editing a guild bank tab never erases a description that had not arrived yet, a used-up
-- withdraw limit is not shown as unlimited, and /eb reset also covers the guild bank window.

local c = Wow.new({
    items = {},
    accountDB = { setupRev = 2 },
    bagCap = { [0] = 16, [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0 },
})
-- Monra - Libraries' question boxes: here they go to the StaticPopup stand-in of the scenario
do
    local e = c.env
    e.MonraPopup = { Dialogs = {}, Show = function(...) return e.StaticPopup_Show(...) end }
end
local env = c.env
local text, saved, prompt = "", nil, nil
env.IsInGuild = function() return true end
env.GetGuildInfo = function() return "Test Raiders" end
env.GetNumGuildBankTabs = function() return 1 end
env.GetCurrentGuildBankTab = function() return 1 end
env.SetCurrentGuildBankTab = function() end
env.QueryGuildBankTab = function() end
env.QueryGuildBankText = function() end
env.GetGuildBankTabInfo = function() return "Flasks", 134830, true, true, 5, 5 end
env.GetGuildBankItemInfo = function() end
env.GetGuildBankItemLink = function() end
env.GetGuildBankMoney = function() return 100000 end
env.CanWithdrawGuildBankMoney = function() return true end
env.GetGuildBankWithdrawMoney = function() return 0 end
env.GetGuildBankTabCost = function() return 0 end
env.IsGuildLeader = function() return true end
env.GetGuildBankText = function() return text end
env.SetGuildBankText = function(_, value) saved = value end
env.SetGuildBankTabInfo = function() end
env.CloseGuildBankFrame = function() end
env.StaticPopup_Show = function(which) prompt = env.MonraPopup.Dialogs[which].text end

c.load(".")
local ns = c.ns

local function Find(frame, test)
    for _, child in ipairs({ frame:GetChildren() }) do
        if test(child) then return child end
        local found = Find(child, test)
        if found then return found end
    end
end

local function Labelled(label)
    return function(f)
        for _, region in ipairs(f._children or {}) do
            if region.GetText and region:GetText() == label and f:GetScript("OnClick") then return true end
        end
        return false
    end
end

c.fire("GUILDBANKFRAME_OPENED")
local window = env.MonraGuildBankFrame
local tabRow = Find(window, function(f) return f._lbl and f._lbl:GetText() == "Flasks" end)
assert(tabRow, "the tab is listed")

local function Edit()
    tabRow:GetScript("OnClick")(tabRow, "RightButton")
    return env.MonraGuildTabEditPopup
end

local function Save(popup)
    local button = Find(popup, Labelled(env.SAVE or "Save"))
    button:GetScript("OnClick")(button)
end

Save(Edit())
assert(saved == nil, "an untouched description is not written back")

local popup = Edit()
text = "Raid flasks only"
c.fire("GUILDBANK_UPDATE_TEXT")
c.advance(0)
assert(popup._descBox:GetText() == "Raid flasks only", "the text that arrives later shows up")

popup._descBox:SetText("New rules")
c.fire("GUILDBANK_UPDATE_TEXT")
c.advance(0)
assert(popup._descBox:GetText() == "New rules", "what the player typed stays")
Save(popup)
assert(saved == "New rules", "an edited description is saved")

local withdraw = Find(window, Labelled(ns.L("guild_withdraw_gold")))
withdraw:GetScript("OnClick")(withdraw)
assert(prompt and not prompt:find(ns.L("guild_unlimited"), 1, true), "a used-up limit is not unlimited")

local stale = { "TOPLEFT", "TOPLEFT", 900, -900 }
ns.db.guildPos, ns.db.guildColumns, ns.db.guildHeight = stale, 20, 700
ns.Slash.ResetPositions()
assert(ns.db.guildPos ~= stale and ns.db.guildColumns == ns.DEFAULTS.guildColumns
    and ns.db.guildHeight == ns.DEFAULTS.guildHeight, "reset covers the guild bank")

-- the money log speaks the addon's language
env.GetNumGuildBankMoneyTransactions = function() return 1 end
env.GetGuildBankMoneyTransaction = function() return "repair", "Monratis", 50, 0, 0, 0, 3 end
ns.GuildBankWindow.OnGuildBankOpened()
ns.db.language = "plPL"
local logButton = Find(window, function(f)
    if not f:GetScript("OnClick") then return false end
    for _, region in ipairs(f._children or {}) do
        if region.GetTexture and region:GetTexture() == 133784 then return true end
    end
    return false
end)
assert(logButton, "the money log button is there")
logButton:GetScript("OnClick")(logButton, "LeftButton")
local log = Find(window, function(f) return f._lines ~= nil end)
local line = log and log._lines[1] or ""
assert(line:find("3 hours temu", 1, true) and line:find("(naprawa)", 1, true), "the log line is translated: " .. line)
