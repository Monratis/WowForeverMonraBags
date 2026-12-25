-- What a line says: short channel names, the time on every line, class colours on names in the text, and a sound or a
-- note on the screen for a whisper.
local F = MonraUI
local UI = F.UI
local STYLE = UI.STYLE
local Chat = UI.Chat

local SHORT = { GUILD = "G", OFFICER = "O", PARTY = "P", RAID = "R", INSTANCE_CHAT = "I" }

local function shortName(id, label)
    if id:find("^channel:") then
        local number, name = label:match("^(%d+)%.%s*(.+)$")
        if not number then return label end
        if Chat.Settings().letters then return name:match("^[%z\1-\127\194-\244][\128-\191]*") end
        return number
    end
    local kind = id:match("^[^:]+")
    local short = SHORT[kind]
    if not short then return label end
    if label == CHAT_MSG_PARTY_LEADER or label == CHAT_MSG_RAID_LEADER or label == CHAT_MSG_INSTANCE_CHAT_LEADER then
        short = short .. "L"
    end
    return short
end

local function stamped(msg)
    local plain = msg:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    return plain:find("^%[?%d%d?:%d%d") ~= nil
end

-- the line as it is to be shown
function Chat.Rewrite(msg)
    local set = Chat.Settings()
    if set.short then
        msg = msg:gsub("(|Hchannel:([^|]-)|h)%[(.-)%]|h", function(open, id, label)
            return open .. "[" .. shortName(id, label) .. "]|h"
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
    local out, at = {}, 1
    local function plain(text)
        return (text:gsub("[^%s%p%d]+", function(word)
            local class = known[word]
            local c = class and (CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS)[class]
            if c then return ("|cff%02x%02x%02x%s|r"):format(c.r * 255, c.g * 255, c.b * 255, word) end
        end))
    end
    while true do
        local from, to = msg:find("|H.-|h.-|h", at)
        if not from then break end
        out[#out + 1] = plain(msg:sub(at, from - 1))
        out[#out + 1] = msg:sub(from, to)
        at = to + 1
    end
    out[#out + 1] = plain(msg:sub(at))
    return table.concat(out)
end

local function nameFilter(_, _, msg, ...)
    if not Chat.Settings().namesInText or msg == nil or UI.Secret(msg) then return false end
    local new = Chat.ColorNames(msg)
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
            add("CHAT_MSG_" .. event, nameFilter)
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
