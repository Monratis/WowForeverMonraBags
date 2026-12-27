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
local SAID = { { "tank", "TANK" }, { "heal", "HEALER" }, { "dps", "DAMAGER" }, { "dmg", "DAMAGER" } }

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
    local text, named = whisper.text:lower(), {}
    for _, word in ipairs(SAID) do
        if text:find(word[1], 1, true) and F.can(whisper.class, word[2]) then named[word[2]] = true end
    end
    if next(named) then return open(named) end
    -- (nothing listed either: what the class can do; a class not known: damage, the role anybody can have)
    return open(F.offered[whisper.name] or F.CAN[whisper.class] or { DAMAGER = true })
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
        if not (sent[name] or skipped[name] or here[name]) then
            local info = wanted(whisper, open)
            if info then
                return { name = name, class = whisper.class, role = info[4], why = "asked you" }
            end
        end
    end
    for _, listing in ipairs(F.listings()) do
        local name = listing.name
        if listing.solo and not listing.own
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
    for i, whisper in ipairs(whispers) do
        if whisper.name == sender then table.remove(whispers, i) break end
    end
    -- writing again frees them: a missed or refused invite can be sent anew
    invited[sender], skipped[sender], declined[sender] = nil, nil, nil
    table.insert(whispers, 1, { name = sender, text = text, class = class, at = GetTime() })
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

    F.stroke(frame, 980, 320, 168, "Messages to you")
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
        entry.invite = F.push(frame, 56, 22, true, function() inviteWith(entry.candidate) end)
        entry.invite:SetPoint("TOPLEFT", window, "TOPRIGHT", -128, -y)
        entry.reply = F.push(frame, 42, 22, false, function()
            if entry.candidate then ChatFrameUtil.SendTell(entry.candidate.name) end
        end)
        entry.reply:SetPoint("TOPLEFT", window, "TOPRIGHT", -68, -y)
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
    local n = 0
    for _, whisper in ipairs(whispers) do
        if n < WHISPERS and not here[whisper.name] then
            n = n + 1
            local entry = panel.whispers[n]
            local info, out = wanted(whisper, open)
            entry.candidate = { name = whisper.name, role = info and info[4] }
            entry.name:SetText(whisper.name)
            F.paint(entry.name, F.classColor(whisper.class))
            entry.when:SetText(math.floor((GetTime() - whisper.at) / 60) .. " m ago")
            entry.text:SetText(whisper.text)
            local held = invitedLately(whisper.name)
            local label = held and "Sent" or out and "Excluded" or not info and "Taken" or "Invite"
            F.set(entry.invite, label, label == "Invite" and may() and true or false)
            F.set(entry.reply, "Reply", true)
        end
    end
    for i, entry in ipairs(panel.whispers) do
        for _, part in ipairs({ entry.name, entry.when, entry.text, entry.invite, entry.reply }) do
            part:SetShown(i <= n)
        end
    end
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
