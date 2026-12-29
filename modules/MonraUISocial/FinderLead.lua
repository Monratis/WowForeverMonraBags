-- The large group finder while collecting a group (the player's own listing is up, or they lead a group): who is in
-- and what is missing, who wrote, whom to invite next - one click, one invite and one message.
local UI = MonraUI.UI
local F, Art = UI.Finder, UI.FinderArt
if not F then return end

local SLOTS = { "TANK", "HEALER", "DAMAGER", "DAMAGER", "DAMAGER" }
local WHISPERS = 2

-- invited: when (held back for a while, freed by a decline or a new whisper); wantedAs: the role they were asked for;
-- sent and declined: for the count, of this listing or group only
local whispers, skipped, invited, wantedAs, sent, declined = {}, {}, {}, {}, {}, {}
local HELD = 90 -- seconds an unanswered invite is not sent again
local frame, panel

local function plain(value)
    if UI.Secret(value) then return nil end
    return value
end

local function invitedLately(name)
    return invited[name] ~= nil and GetTime() - invited[name] < HELD
end
F.invitedLately = invitedLately

local function count(set)
    local n = 0
    for _ in pairs(set) do n = n + 1 end
    return n
end

local function leading()
    if C_LFGList.HasActiveEntryInfo and C_LFGList.HasActiveEntryInfo() then
        return not IsInGroup() or UnitIsGroupLeader("player") and true or false
    end
    return IsInGroup() and not IsInRaid() and UnitIsGroupLeader("player") and true or false
end
F.leading = leading

local function myEntry()
    local ok, entry = pcall(function() return C_LFGList.GetActiveEntryInfo and C_LFGList.GetActiveEntryInfo() end)
    local ids = ok and plain(entry) and plain(entry.activityIDs)
    return ids or nil
end

-- the dungeon collected for: the listed one, else the first picked on the left
local function dungeon()
    local ids = myEntry()
    local id = ids and ids[1] or next(F.chosen())
    return id and F.activity(id)
end

---------------------------------------------------------------------------
-- Who is in, and what is missing
---------------------------------------------------------------------------
local function roleOf(unit, name)
    local role = UnitGroupRolesAssigned and plain(UnitGroupRolesAssigned(unit))
    local _, class = UnitClass(unit)
    if role and role ~= "NONE" and F.can(plain(class), role) then return role end
    if unit == "player" then
        local mine = F.mine()
        if mine then return mine.tank and "TANK" or mine.healer and "HEALER" or "DAMAGER" end
    end
    return name and wantedAs[name] or nil
end

local function group()
    local list = {}
    local units = { "player", "party1", "party2", "party3", "party4" }
    if IsInRaid() then
        units = {}
        for i = 1, GetNumGroupMembers() do units[i] = "raid" .. i end
    end
    for _, unit in ipairs(units) do
        local name = (unit == "player" or UnitExists(unit)) and plain((UnitName(unit)))
        if name then
            local _, class = UnitClass(unit)
            list[#list + 1] = { name = name, class = plain(class), level = plain(UnitLevel(unit)),
                role = roleOf(unit, name), me = unit == "player" or UnitIsUnit(unit, "player") and true or false }
        end
    end
    return list
end

-- the five places filled: tanks and healers in theirs, everybody else where there is room
local function slots()
    local filled, rest = {}, {}
    for _, member in ipairs(group()) do
        local placed = false
        for i, role in ipairs(SLOTS) do
            if not filled[i] and member.role == role then
                filled[i], placed = member, true
                break
            end
        end
        if not placed then rest[#rest + 1] = member end
    end
    for _, member in ipairs(rest) do
        for _, i in ipairs({ 3, 4, 5, 2, 1 }) do
            if not filled[i] then filled[i] = member break end
        end
    end
    return filled
end

-- how many the listed place takes; 0: no limit
local function room()
    local place = dungeon()
    return place and place.size or 5
end

local function full()
    local size = room()
    return size > 0 and #group() >= size
end

local function missing()
    local open = {}
    if room() ~= 5 then
        -- a raid or an open activity has no fixed places
        if not full() then open = { TANK = true, HEALER = true, DAMAGER = true } end
        return open
    end
    local filled = slots()
    for i, role in ipairs(SLOTS) do
        if not filled[i] then open[role] = true end
    end
    return open
end
F.missing = missing

-- `open`: what missing() answered, asked once by whoever looks at many players
local function firstMissing(offered, open)
    open = open or missing()
    for _, info in ipairs(F.ROLES) do
        if open[info[1]] and (not offered or offered[info[1]]) then return info end
    end
end

-- the role somebody who wrote is wanted for: the one their words name, else one they are listed with, else one of
-- their class's that is missing. nil when it is taken already; second true when their class is left out of it.
local function wanted(whisper, places)
    -- what their class is not wanted as is not offered, whatever they write; second: true when that alone rules out
    local function open(offered)
        local ok, out = {}, false
        for key in pairs(offered) do
            if F.banned(whisper.class, key) then out = true else ok[key] = true end
        end
        return firstMissing(ok, places), out and next(ok) == nil
    end
    -- every role their words name ("heal or dps"), else what they are listed with
    local named = {}
    for role in pairs(F.rolesIn(whisper.roleText)) do
        if F.can(whisper.class, role) then named[role] = true end
    end
    if next(named) then return open(named) end
    -- (nothing listed either: what the class can do; a class not known: damage, the role anybody can have)
    return open(F.offered[whisper.name] or F.CAN[whisper.class] or { DAMAGER = true })
end

---------------------------------------------------------------------------
-- What a message is about
---------------------------------------------------------------------------
-- "join": they want in; "no": they turn it down; "talk": anything else, a friend's chat among it

-- small letters also where string.lower leaves them: accented Latin and Cyrillic (two bytes in UTF-8)
local function small(text)
    text = text:lower()
    text = text:gsub("\195([\128-\158])", function(c) return "\195" .. string.char(c:byte() + 32) end)
    return (text:gsub("\208([\129\144-\175])", function(c)
        local b = c:byte()
        if b == 129 then return "\209\145" end
        if b < 160 then return "\208" .. string.char(b + 32) end
        return "\209" .. string.char(b - 32)
    end))
end

-- the words alone, each between two spaces
local function wordsOf(text)
    return " " .. small(text):gsub("[^%w%+\128-\255]+", " ") .. " "
end

local function has(words, list)
    for _, word in ipairs(list.words) do
        if words:find(" " .. word .. " ", 1, true) then return true end
    end
    for _, part in ipairs(list.parts) do
        if words:find(part, 1, true) then return true end
    end
    return false
end

local ROLE_LISTS = { TANK = "tank", HEALER = "heal", DAMAGER = "damage" }

-- the roles a line names
function F.rolesIn(text)
    local words, named = wordsOf(text), {}
    for role, list in pairs(ROLE_LISTS) do
        if has(words, F.TALK[list]) then named[role] = true end
    end
    return named
end

local function listingOf(name)
    for _, listing in ipairs(F.listings()) do
        if listing.name == name then return listing end
    end
end

local function intent(text, name)
    local words = wordsOf(text)
    for _, bare in ipairs(F.TALK.bare) do
        if words == " " .. bare .. " " then return "no" end
    end
    if has(words, F.TALK.refused) then return "no" end
    local asks = has(words, F.TALK.asking) or words:find(" lvl%d") ~= nil or next(F.rolesIn(text)) ~= nil
    -- the client's own class names ask for a place too
    local class = UnitClass and LOCALIZED_CLASS_NAMES_MALE
    for _, list in ipairs({ class or nil, class and LOCALIZED_CLASS_NAMES_FEMALE or nil }) do
        for _, className in pairs(list) do
            if words:find(" " .. small(className) .. " ", 1, true) then asks = true end
        end
    end
    if has(words, F.TALK.apology) and not asks then return "no" end
    if asks then return "join" end
    -- listed as looking for a group: whatever they write, it is about that
    local listing = listingOf(name)
    return listing and listing.solo and "join" or "talk"
end

-- the level their words give ("lvl 21", "21 mage"), else the one they are listed with
local function levelOf(text, name)
    local words = wordsOf(text)
    local level = words:match(" (%d+) %a+ ")
    for _, pattern in ipairs({ " lvl ?(%d+) ", " level (%d+) ", " stufe (%d+) ", " niveau (%d+) ", " nivel (%d+) ",
        " nível (%d+) ", " livello (%d+) ", " (%d+) лвл ", " (%d+) ур ", "(%d+)级", "(%d+)級", "(%d+)렙",
        "(%d+)레벨" }) do
        level = words:match(pattern) or level
    end
    level = tonumber(level)
    if level and level >= 1 and level <= 60 then return level end
    local listing = listingOf(name)
    return listing and listing.level
end

local ORDER = { join = 1, talk = 2, no = 3 }

-- those who want in first, the newest first among equals
local function sortedWhispers(here)
    local out = {}
    for _, whisper in ipairs(whispers) do
        if not here[whisper.name] then out[#out + 1] = whisper end
    end
    table.sort(out, function(a, b)
        if a.intent ~= b.intent then return ORDER[a.intent] < ORDER[b.intent] end
        return a.at > b.at
    end)
    return out
end

local function whisperFrom(name)
    for i, whisper in ipairs(whispers) do
        if whisper.name == name then return whisper, i end
    end
end

-- the names of everybody in the group, as a set
local function inGroup(members)
    local names = {}
    for _, member in ipairs(members) do names[member.name] = true end
    return names
end

---------------------------------------------------------------------------
-- Inviting
---------------------------------------------------------------------------
local function may()
    if full() then return false end
    -- a sixth needs a raid: the game's own question, not ours to bring up
    if not IsInRaid() and GetNumGroupMembers and GetNumGroupMembers() >= 5 then return false end
    return not IsInGroup() or UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")
end
F.canInvite = may

-- roleWord: the role offered ("Tank"), kept to fill the slot it was invited for
function F.invite(name, roleWord)
    wantedAs[name] = "DAMAGER"
    for _, info in ipairs(F.ROLES) do
        if info[4] == roleWord then wantedAs[name] = info[1] end
    end
    invited[name], sent[name], declined[name] = GetTime(), true, nil
    C_PartyInfo.InviteUnit(name)
end

local function inviteWith(candidate)
    local place = dungeon()
    if not (candidate and candidate.role and may()) then return end
    local role = candidate.role
    F.invite(candidate.name, role)
    if not (C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()) then
        C_ChatInfo.SendChatMessage(F.fill("invite", place and place.name or "a dungeon", candidate.name, role),
            "WHISPER", nil, candidate.name)
    end
    F.refresh()
end

-- whom to invite next: somebody who wrote first, else the closest lone player offering what is missing
local function nextUp(here, open)
    for _, whisper in ipairs(whispers) do
        local name = whisper.name
        -- (one invite each is suggested: an answer such as "no thanks" must not bring them up again)
        if whisper.intent == "join" and not (sent[name] or skipped[name] or here[name]) then
            local info = wanted(whisper, open)
            if info then
                return { name = name, class = whisper.class, role = info[4], why = "asked you" }
            end
        end
    end
    for _, listing in ipairs(F.listings()) do
        local name = listing.name
        local whisper = whisperFrom(name)
        if listing.solo and not listing.own and not (whisper and whisper.intent == "no")
            and not (sent[name] or skipped[name] or here[name]) then
            local info = firstMissing(listing.solo, open)
            if info then
                local why = listing.area and (listing.area .. ", " .. F.how(listing)) or "listed alone"
                return { name = name, class = listing.class, role = info[4], why = why }
            end
        end
    end
end

---------------------------------------------------------------------------
-- What others write
---------------------------------------------------------------------------
local function heard(text, sender, guid)
    text, sender = plain(text), plain(sender)
    if not (text and sender) or not leading() then return end
    local who, realm = sender:match("^([^-]+)-(.+)$")
    if who and GetNormalizedRealmName and realm == GetNormalizedRealmName() then sender = who end
    -- a leader turning my own request down is not somebody who wants in: it stays in the chat
    if F.answersMe(sender) then return end
    local class
    guid = plain(guid)
    if guid and GetPlayerInfoByGUID then
        local _, file = GetPlayerInfoByGUID(guid)
        class = plain(file)
    end
    local before, at = whisperFrom(sender)
    if before then table.remove(whispers, at) end
    local about = intent(text, sender)
    -- "thanks" after "inv" changes nothing; a role named earlier stays until another is
    if about == "talk" and before then about = before.intent end
    local roleText = text
    if before and not next(F.rolesIn(text)) then
        roleText = before.roleText
    end
    -- writing again frees them: a missed or refused invite can be sent anew
    invited[sender], skipped[sender], declined[sender] = nil, nil, nil
    table.insert(whispers, 1, { name = sender, text = text, class = class or before and before.class, at = GetTime(),
        intent = about, roleText = roleText, level = levelOf(text, sender) or before and before.level })
    while #whispers > 10 do table.remove(whispers) end
    F.refresh()
end

-- "%s declines your group invitation." as a pattern, in the game's language
local function declinedName(message)
    local format = _G.ERR_DECLINE_GROUP_S
    message = plain(message)
    if not (format and message) then return nil end
    local pattern = "^" .. format:gsub("[%(%)%.%+%-%*%?%[%]%^%$]", "%%%0"):gsub("%%s", "(.+)") .. "$"
    return message:match(pattern)
end

-- the listing or the group is over: the next one starts clean
local function forget()
    wipe(whispers)
    wipe(skipped)
    wipe(invited)
    wipe(wantedAs)
    wipe(sent)
    wipe(declined)
end

local listener = CreateFrame("Frame")
for _, event in ipairs({ "CHAT_MSG_WHISPER", "CHAT_MSG_SYSTEM", "GROUP_LEFT", "LFG_LIST_ACTIVE_ENTRY_UPDATE" }) do
    listener:RegisterEvent(event)
end
listener:SetScript("OnEvent", function(_, event, text, sender, ...)
    if event == "CHAT_MSG_WHISPER" then
        UI.Try(heard, text, sender, select(10, ...))
    elseif event == "CHAT_MSG_SYSTEM" then
        local name = declinedName(text)
        if name and invited[name] then
            declined[name], invited[name] = true, nil
            F.refresh()
        end
    elseif event == "GROUP_LEFT" or not leading() then
        forget()
    end
end)

---------------------------------------------------------------------------
-- The panel, where the picked listing's details are otherwise
---------------------------------------------------------------------------
local function build(window)
    frame = CreateFrame("Frame", nil, window)
    frame:SetAllPoints()
    frame:Hide()
    panel = {}
    local function line(x, y, width, size, list, color)
        local text = F.words(frame, size, list, color)
        text:SetPoint("TOPLEFT", window, "TOPRIGHT", x, -y)
        text:SetWidth(width)
        return text
    end
    panel.title = F.stroke(frame, 980, 172, 168, "")
    panel.title:SetWidth(150)
    panel.size = F.words(frame, 13, Art.HEADLINE, Art.GOLD, "RIGHT")
    panel.size:SetPoint("RIGHT", window, "TOPRIGHT", -24, -172)

    panel.slots = {}
    for i = 1, #SLOTS do
        local y = 190 + (i - 1) * 23
        local slot = { icon = F.role(frame, 19), text = line(-198, y + 4, 172, 12, Art.BODY, Art.CREAM) }
        slot.icon:SetPoint("TOPLEFT", window, "TOPRIGHT", -222, -y)
        panel.slots[i] = slot
    end

    panel.inbox = F.stroke(frame, 980, 320, 168, "Messages to you")
    panel.inbox:SetWidth(160)
    panel.none = line(-222, 340, 196, 11, Art.BODY, Art.MUTED)
    panel.none:SetText("Nobody has written yet.")
    panel.whispers = {}
    for i = 1, WHISPERS do
        local y = 340 + (i - 1) * 68
        local entry = { name = line(-222, y, 92, 12, Art.HEADLINE, Art.CREAM),
            when = line(-222, y + 17, 92, 10, Art.BODY, Art.MUTED),
            text = line(-222, y + 32, 196, 11, Art.BODY, F.PINK) }
        -- (two lines: a refusal or an offer is read here without opening the chat)
        entry.text:SetWordWrap(true)
        entry.text:SetHeight(28)
        entry.text:SetJustifyV("TOP")
        entry.invite = F.push(frame, 54, 22, true, function() inviteWith(entry.candidate) end)
        entry.invite:SetPoint("TOPLEFT", window, "TOPRIGHT", -128, -y)
        entry.close = F.push(frame, 18, 22, false, function()
            local name = entry.candidate and entry.candidate.name
            local _, at = whisperFrom(name)
            if at then table.remove(whispers, at) end
            if name then skipped[name] = true end
            F.refresh()
        end)
        entry.close:SetPoint("TOPLEFT", window, "TOPRIGHT", -32, -y)
        entry.reply = F.push(frame, 38, 22, false, function()
            if entry.candidate then ChatFrameUtil.SendTell(entry.candidate.name) end
        end)
        entry.reply:SetPoint("TOPLEFT", window, "TOPRIGHT", -72, -y)
        panel.whispers[i] = entry
    end

    F.stroke(frame, 980, 488, 168, "Next up")
    panel.who = line(-222, 508, 196, 13, Art.HEADLINE, Art.CREAM)
    panel.why = line(-222, 526, 196, 10, Art.BODY, Art.MUTED)
    panel.message = line(-222, 544, 196, 11, Art.BODY, F.PINK)
    panel.message:SetWordWrap(true)
    panel.message:SetHeight(30)
    panel.message:SetJustifyV("TOP")
    panel.go = F.push(frame, 196, 36, true, function() inviteWith(panel.candidate) end)
    panel.go:SetPoint("TOPLEFT", window, "TOPRIGHT", -222, -580)
    panel.skip = F.push(frame, 80, 24, false, function()
        if panel.candidate then skipped[panel.candidate.name] = true end
        F.refresh()
    end)
    panel.skip:SetPoint("TOPLEFT", window, "TOPRIGHT", -222, -622)
    panel.remove = F.push(frame, 112, 24, false, function() C_LFGList.RemoveListing() end)
    panel.remove:SetPoint("TOPLEFT", window, "TOPRIGHT", -138, -622)
    panel.tally = line(-222, 656, 196, 10, Art.BODY, Art.MUTED)
end

local function refresh(shown)
    frame:SetShown(shown)
    if not shown then return end
    local place = dungeon()
    local filled = slots()
    panel.title:SetText(place and place.name or "My group")
    local members = group()
    local size = room()
    panel.size:SetText(#members .. (size > 0 and (" / " .. size) or ""))
    for i, slot in ipairs(panel.slots) do
        local member = filled[i]
        Art.roleArt(slot.icon, i == 1 and "tank" or i == 2 and "heal" or "dps")
        slot.icon:SetDesaturated(not member)
        slot.icon:SetAlpha(member and 1 or 0.35)
        slot.text:SetText(member and (member.name .. "  " .. (member.level or "") .. (member.me and "  (you)" or ""))
            or "open")
        F.paint(slot.text, member and F.classColor(member.class) or Art.MUTED)
    end

    local here, open = inGroup(members), missing()
    local waiting = sortedWhispers(here)
    local n = math.min(#waiting, WHISPERS)
    for i = 1, n do
        local whisper, entry = waiting[i], panel.whispers[i]
        local info, out = wanted(whisper, open)
        entry.candidate = { name = whisper.name, role = info and info[4] }
        entry.name:SetText(whisper.name)
        F.paint(entry.name, F.classColor(whisper.class))
        local class = whisper.class and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[whisper.class]
        local who = whisper.intent == "no" and "said no"
            or whisper.level and class and (whisper.level .. " " .. class)
            or whisper.level and ("lvl " .. whisper.level) or class or ""
        local ago = math.floor((GetTime() - whisper.at) / 60) .. " m"
        entry.when:SetText(who ~= "" and (who .. ", " .. ago) or (ago .. " ago"))
        entry.text:SetText(whisper.text)
        F.paint(entry.text, whisper.intent == "join" and F.PINK or Art.MUTED)
        local held = invitedLately(whisper.name)
        local label = held and "Sent" or out and "Excluded" or not info and "Taken" or "Invite"
        F.set(entry.invite, label, label == "Invite" and may() and true or false)
        F.set(entry.reply, "Reply", true)
        F.set(entry.close, "x", true)
    end
    for i, entry in ipairs(panel.whispers) do
        for _, part in ipairs({ entry.name, entry.when, entry.text, entry.invite, entry.reply, entry.close }) do
            part:SetShown(i <= n)
        end
    end
    panel.inbox:SetText(#waiting > WHISPERS and ("Messages to you (" .. #waiting .. ")") or "Messages to you")
    panel.none:SetShown(n == 0)

    local candidate = may() and nextUp(here, open) or nil
    panel.candidate = candidate
    local done = full()
    local convert = not done and not IsInRaid() and #members >= 5
    panel.who:SetText(candidate and candidate.name or done and "Your group is full."
        or convert and "Make it a raid to add more." or "Nobody to suggest.")
    F.paint(panel.who, candidate and F.classColor(candidate.class) or Art.MUTED)
    panel.why:SetText(candidate and candidate.why or (done or convert) and "" or "Search to see who is looking.")
    panel.message:SetText(candidate and F.fill("invite", place and place.name or "a dungeon", candidate.name,
        candidate.role) or "")
    F.set(panel.go, candidate and ("Invite next: " .. candidate.role:lower()) or "Invite next",
        candidate ~= nil)
    F.set(panel.skip, "Skip", candidate ~= nil)
    local listed = C_LFGList.HasActiveEntryInfo and C_LFGList.HasActiveEntryInfo()
    panel.remove:SetShown(listed and true or false)
    F.set(panel.remove, "Remove listing", true)
    local n_sent = count(sent)
    panel.tally:SetText(n_sent > 0 and (n_sent .. " invited, " .. count(declined) .. " declined") or "")
end

-- collecting for a listed dungeon: the list starts on it
local function show()
    local ids = leading() and myEntry()
    local chosen = F.chosen()
    if not ids or next(chosen) then return end
    local info = C_LFGList.GetActivityInfoTable(ids[1])
    if info and info.categoryID then F.setCategory(info.categoryID) end
    for _, id in ipairs(ids) do chosen[id] = true end
end

table.insert(F.parts, { build = build, refresh = refresh, show = show })
