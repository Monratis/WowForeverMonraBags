-- What a line says: short channel names, the time on every line, class colours on names in the text, and a sound or a
-- note on the screen for a whisper.
local F = MonraUI
local UI = F.UI
local STYLE = UI.STYLE
local Chat = UI.Chat

local SHORT = { GUILD = "G", OFFICER = "O", PARTY = "P", RAID = "R", INSTANCE_CHAT = "I" }

local fullNames = {} -- link target -> the name before it was shortened

local function shortName(id, label)
    local form = Chat.Settings().channels
    if id:find("^channel:") then
        local number, name = label:match("^(%d+)%.%s*(.+)$")
        if not number then return label end
        if form == "letter" then return name:match("^[%z\1-\127\194-\244][\128-\191]*") end
        if form == "number" then return number end
        return number .. ". " .. name:gsub("%s+%-%s.*$", "") -- without the zone or realm part
    end
    if form == "zone" then return label end
    local kind = id:match("^[^:]+")
    local short = SHORT[kind]
    if not short then return label end
    if label == CHAT_MSG_PARTY_LEADER or label == CHAT_MSG_RAID_LEADER or label == CHAT_MSG_INSTANCE_CHAT_LEADER then
        short = short .. "L"
    end
    return short
end

-- the whole name of a shortened channel link, for its tooltip
function Chat.FullChannel(link)
    local id = link:match("^channel:(.+)$")
    if not id or Chat.Settings().channels == "full" then return end
    if fullNames[id] then return fullNames[id] end
    -- a line kept over a reload: ask the game
    local number = tonumber(id:match("^channel:(%d+)"))
    if not number or not GetChannelName then return end
    local _, name = GetChannelName(number)
    return name and (number .. ". " .. name)
end

local function stamped(msg)
    local plain = msg:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    return plain:find("^%[?%d%d?:%d%d") ~= nil
end

-- the line as it is to be shown
function Chat.Rewrite(msg)
    local set = Chat.Settings()
    if set.channels ~= "full" then
        msg = msg:gsub("(|Hchannel:([^|]-)|h)%[(.-)%]|h", function(open, id, label)
            local short = shortName(id, label)
            if short ~= label then fullNames[id] = label end
            return open .. "[" .. short .. "]|h"
        end)
    end
    if set.stampAll then
        local format = C_CVar.GetCVar("showTimestamps")
        if format and format ~= "none" and not stamped(msg) then msg = date(format) .. msg end
    end
    return msg
end

-- after the game has added a line, ours takes its place in the window's own list
local function watch(frame)
    hooksecurefunc(frame, "AddMessage", function(self, text)
        Chat.Woke()
        if text == nil or UI.Secret(text) or not self.TransformMessages then return end
        local new = Chat.Rewrite(text)
        if new == text then return end
        self:TransformMessages(function(message) return not UI.Secret(message) and message == text end,
            function(_, ...) return new, ... end)
    end)
end

---------------------------------------------------------------------------
-- Names of the people around, in their class colour where the text mentions them
---------------------------------------------------------------------------
local known = {} -- name -> class
local function learn(name, class)
    if name and class and not UI.Secret(name) and not UI.Secret(class) then known[name:match("^[^-]+")] = class end
end

local function roster()
    for i = 1, 40 do
        for _, unit in ipairs({ "party" .. i, "raid" .. i }) do
            if UnitExists(unit) then learn(UnitName(unit), select(2, UnitClass(unit))) end
        end
    end
    for i = 1, GetNumGuildMembers and GetNumGuildMembers() or 0 do
        local name, _, _, _, _, _, _, _, _, _, class = GetGuildRosterInfo(i)
        learn(name, class)
    end
end

-- the roster is read when a line needs it, not on every change of the guild (hundreds of members)
local stale, readAt = true, -10
local function fresh()
    if not stale or GetTime() - readAt < 5 then return end
    stale, readAt = false, GetTime()
    roster()
end

function Chat.ColorNames(msg)
    fresh()
    return Chat.OutsideLinks(msg, function(text)
        return (text:gsub("[^%s%p%d]+", function(word)
            local class = known[word]
            local c = class and (CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS)[class]
            if c then return ("|cff%02x%02x%02x%s|r"):format(c.r * 255, c.g * 255, c.b * 255, word) end
        end))
    end)
end

-- selling, buying, swapping and looking for people: each has its colour, to be found at a glance
local LOOKING = "ffd080ff"
local WORDS = { WTS = "ff40e070", WTB = "ff40c8ff", WTT = "ffffa030", LF = LOOKING, LFM = LOOKING, LFG = LOOKING,
    LFW = LOOKING }
local COINS = { g = "ffffd100", s = "ffc7c7cf", c = "ffeda55f" }

local function paint(color, text) return "|c" .. color .. text .. "|r" end

-- "480g", "30s", "1g50s": each part in its coin's colour (nil when the word is no price)
local function price(word)
    local out = {}
    while word ~= "" do
        local amount, coin, rest = word:match("^(%d[%d%.,]*[kK]?)([gGsScC])(.*)$")
        if not amount then return end
        out[#out + 1] = paint(COINS[coin:lower()], amount .. coin)
        word = rest
    end
    return table.concat(out)
end

function Chat.ColorTrade(msg)
    return Chat.OutsideLinks(msg, function(text)
        return (text:gsub("%f[%w][%w%.,]+", function(found)
            local word, tail = found:match("^(.-)([%.,]*)$")
            local upper = word:upper()
            local color = WORDS[upper] or upper:find("^LF%d+M?$") and LOOKING
            if color then return paint(color, word) .. tail end
            local priced = price(word)
            return priced and priced .. tail
        end))
    end)
end

local function wordFilter(_, _, msg, ...)
    if msg == nil or UI.Secret(msg) then return false end
    local set, new = Chat.Settings(), msg
    if set.namesInText then new = Chat.ColorNames(new) end
    if set.trade then new = Chat.ColorTrade(new) end
    if new == msg then return false end
    return false, new, ...
end

---------------------------------------------------------------------------
-- Whispers
---------------------------------------------------------------------------
Chat.SOUNDS = { { "none", "The game's only" }, { "TELL_MESSAGE", "Whisper chime" }, { "READY_CHECK", "Ready check" },
    { "RAID_WARNING", "Raid warning" }, { "AUCTION_WINDOW_OPEN", "Auction bell" }, { "UI_BNET_TOAST", "Battle.net" } }

function Chat.PlayWhisper()
    local kit = SOUNDKIT and SOUNDKIT[Chat.Settings().whisper]
    if kit then PlaySound(kit, "Master") end
end

local alert
function Chat.Alert(sender, msg)
    local set = Chat.Settings()
    if not alert then
        alert = CreateFrame("Frame", "MonraUIChatAlert", UIParent)
        alert:SetSize(420, 54)
        alert:SetPoint("TOP", 0, -140)
        alert:SetFrameStrata("HIGH")
        UI.Fill(alert, "BACKGROUND", STYLE.bg, 0.95):SetAllPoints()
        for _, edge in ipairs(UI.Border(alert)) do UI.Paint(edge, STYLE.trim, 0.8) end
        alert.who = UI.Font(alert, 14, "CENTER")
        alert.who:SetPoint("TOP", 0, -10)
        UI.Color(alert.who, STYLE.heading)
        alert.words = UI.Font(alert, 12, "CENTER")
        alert.words:SetPoint("TOPLEFT", 10, -32)
        alert.words:SetPoint("TOPRIGHT", -10, -32)
    end
    local hidden = UI.Secret(sender) or sender == nil
    alert.who:SetText(hidden and "Whisper" or ("Whisper from " .. sender:gsub("|K.-|k", "a friend")))
    local show = set.alertText and msg ~= nil and not UI.Secret(msg)
    alert.words:SetText(show and Chat.PlainText(msg) or "")
    alert:SetHeight(show and 54 or 34)
    alert.shown = GetTime()
    alert:Show()
    if C_Timer then
        local mine = alert.shown
        C_Timer.After(set.alertTime, function() if alert.shown == mine then alert:Hide() end end)
    end
end

function Chat.StartLines()
    for i = 1, NUM_CHAT_WINDOWS or 10 do
        local frame = _G["ChatFrame" .. i]
        if frame and i ~= 2 then watch(frame) end -- (not the combat log)
    end
    local add = ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter or ChatFrame_AddMessageEventFilter
    if add then
        for _, event in ipairs({ "SAY", "YELL", "GUILD", "OFFICER", "PARTY", "PARTY_LEADER", "RAID", "RAID_LEADER",
            "WHISPER", "CHANNEL", "INSTANCE_CHAT", "INSTANCE_CHAT_LEADER" }) do
            add("CHAT_MSG_" .. event, wordFilter)
        end
    end
    local events = CreateFrame("Frame")
    for _, event in ipairs({ "CHAT_MSG_WHISPER", "CHAT_MSG_BN_WHISPER", "GROUP_ROSTER_UPDATE", "GUILD_ROSTER_UPDATE",
        "PLAYER_ENTERING_WORLD" }) do
        events:RegisterEvent(event)
    end
    events:SetScript("OnEvent", function(_, event, msg, sender)
        if event:find("^CHAT_MSG") then
            Chat.PlayWhisper()
            if Chat.Settings().alert then Chat.Alert(sender, msg) end
        else
            stale = true
        end
    end)
end
