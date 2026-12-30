-- The large group finder while collecting a group (the player's own listing is up, or they lead a group): who is in
-- and what is missing, who wrote, whom to invite next - one click, one invite and one message.
local UI = MonraUI.UI
local F, Art = UI.Finder, UI.FinderArt
if not F then return end
local T = UI.FinderText

local SLOTS = { "TANK", "HEALER", "DAMAGER", "DAMAGER", "DAMAGER" }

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

-- (for the saved conversations: somebody whose words ask for a place while I collect a group)
function F.askedForPlace(name)
    for _, whisper in ipairs(whispers) do
        if whisper.name == name then return whisper.intent == "join" end
    end
    return false
end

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
        C_ChatInfo.SendChatMessage(F.fill("invite", place and place.name or T("a dungeon"), candidate.name, T(role)),
            "WHISPER", nil, candidate.name)
    end
    F.refresh()
end

-- the classes the leader is after (saved): their players stand at the top
local function wantedClasses()
    local db = UI.DB()
    db.finderWant = db.finderWant or {}
    return db.finderWant
end

local function classes(members)
    local has = {}
    for _, member in ipairs(members) do
        if member.class then has[member.class] = true end
    end
    return has
end

-- everybody who wants in: those who wrote and asked first (newest on top), then the lone players looking for a role
-- that is missing, the closest first
local function applicants(here, open)
    local out, seen = {}, {}
    local want, have = wantedClasses(), classes(group())
    local listed = {}
    for _, listing in ipairs(F.listings()) do listed[listing.name] = listing end
    for _, whisper in ipairs(whispers) do
        local name = whisper.name
        if whisper.intent == "join" and not (here[name] or skipped[name]) then
            local info, excluded = wanted(whisper, open)
            seen[name] = true
            out[#out + 1] = { name = name, class = whisper.class, level = whisper.level, listing = listed[name],
                said = whisper.text, role = info, excluded = excluded, order = #out }
        end
    end
    for _, listing in ipairs(F.listings()) do
        local name = listing.name
        local whisper = whisperFrom(name)
        if listing.solo and not listing.own and not seen[name] and not (whisper and whisper.intent == "no")
            and not (here[name] or skipped[name]) then
            local info = firstMissing(listing.solo, open)
            if info then
                out[#out + 1] = { name = name, class = listing.class, level = listing.level, listing = listing,
                    role = info }
            end
        end
    end
    local function far(who)
        local l = who.listing
        if not l then return 1e7 end
        if l.distance == -1 then return 0 end
        return l.walk or l.distance and 1e5 + l.distance * 240 or 1e7
    end
    for _, who in ipairs(out) do who.spare = who.class and have[who.class] and true or false end
    table.sort(out, function(a, b)
        local x, y = a.class and want[a.class] and 1 or 0, b.class and want[b.class] and 1 or 0
        if x ~= y then return x > y end
        x, y = tonumber(a.level) or 0, tonumber(b.level) or 0
        if x ~= y then return x > y end
        if (a.order ~= nil) ~= (b.order ~= nil) then return a.order ~= nil end
        if a.order then return a.order < b.order end
        x, y = far(a), far(b)
        if x ~= y then return x < y end
        return a.name < b.name
    end)
    return out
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
local ROWS, ROW = 5, 44
local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local DIM = 0.5 -- a class the group has already: still there to invite, a step back

local first = 0 -- applicants scrolled past

local function textFor(name, role)
    local place = dungeon()
    return F.fill("invite", place and place.name or T("a dungeon"), name, T(role))
end

local function status(who)
    local label = invitedLately(who.name) and "Sent" or declined[who.name] and "Declined"
        or who.excluded and "Excluded" or not who.role and "Taken" or "Invite"
    return T(label), label == "Invite" and may() and true or false
end

local function allEntries()
    local out = {}
    for _, who in ipairs(applicants(inGroup(group()), missing())) do
        local reach, color = F.reach(who.listing)
        local label, on = status(who)
        out[#out + 1] = { name = who.name, class = who.class, level = who.level, role = who.role and who.role[2],
            reach = reach, color = color, label = label, on = on, tip = who.said, spare = who.spare,
            click = function() inviteWith({ name = who.name, role = who.role[4] }) end }
    end
    return T("Wants to join"), out
end

local function hover(self)
    local who = self.who
    if not who then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText(who.name)
    local spec = who.listing and who.listing.spec
    if spec and spec ~= "" then GameTooltip:AddLine(spec, 1, 1, 1) end
    if who.said then GameTooltip:AddLine(who.said, 1, 1, 1, true) end
    if who.spare then GameTooltip:AddLine(T("Your group has this class already."), 0.95, 0.75, 0.25, true) end
    if who.role then GameTooltip:AddLine(textFor(who.name, who.role[4]), F.PINK[1], F.PINK[2], F.PINK[3], true) end
    GameTooltip:AddLine(T("Click: whisper. Right-click: remove."), 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

local function newApplicant(window, parent, i)
    local y = 364 + (i - 1) * ROW
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(206, ROW - 4)
    row:SetPoint("TOPLEFT", window, "TOPRIGHT", -227, -y)
    local glow = Art.piece(row, "HIGHLIGHT", 0, "stroke.tga", Art.GOLD[1], Art.GOLD[2], Art.GOLD[3], 0.18)
    glow:SetAllPoints()
    row.icon = F.role(row, 20)
    row.icon:SetPoint("LEFT", 5, 0)
    row.name = F.words(row, 13, Art.HEADLINE, Art.CREAM)
    row.name:SetPoint("TOPLEFT", 30, -3)
    row.name:SetWidth(114)
    row.level = F.words(row, 11, Art.BODY, Art.MUTED)
    row.level:SetPoint("BOTTOMLEFT", 30, 4)
    row.far = F.words(row, 13, Art.HEADLINE, Art.MUTED)
    row.far:SetPoint("LEFT", row.level, "RIGHT", 6, 0)
    row.invite = F.push(row, 54, 24, true, function()
        local who = row.who
        if who and who.role then inviteWith({ name = who.name, role = who.role[4] }) end
    end)
    row.invite:SetPoint("RIGHT", -2, 0)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            skipped[self.who.name] = true
            return F.refresh()
        end
        ChatFrameUtil.SendTell(self.who.name)
    end)
    row:SetScript("OnEnter", hover)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end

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

    panel.head = F.stroke(frame, 980, 320, 168, "")
    panel.head:SetWidth(160)
    panel.wants = {}
    for i, class in ipairs(CLASSES) do
        local b = CreateFrame("Button", nil, frame)
        b:SetSize(20, 20)
        b:SetPoint("TOPLEFT", window, "TOPRIGHT", -224 + (i - 1) * 22.5, -338)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
        b.icon:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
        local at = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
        if at then b.icon:SetTexCoord(at[1], at[2], at[3], at[4]) end
        b.class = class
        b:SetScript("OnClick", function(self)
            local want = wantedClasses()
            want[self.class] = not want[self.class] and true or nil
            first = 0
            F.refresh()
        end)
        b:SetScript("OnEnter", function(self)
            local names = _G.LOCALIZED_CLASS_NAMES_MALE
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(names and names[self.class] or self.class)
            GameTooltip:AddLine(T("Click: these players go to the top of the list."), 0.6, 0.6, 0.6, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        panel.wants[i] = b
    end
    F.wantButtons = panel.wants
    panel.none = line(-222, 366, 196, 11, Art.BODY, Art.MUTED)
    panel.none:SetWordWrap(true)
    panel.rows = {}
    for i = 1, ROWS do panel.rows[i] = newApplicant(window, frame, i) end
    F.applicantRows = panel.rows
    panel.all = F.push(frame, 196, 22, false, function() F.openList(allEntries) end)
    panel.all:SetPoint("TOPLEFT", window, "TOPRIGHT", -222, -(364 + ROWS * ROW + 4))
    panel.tally = line(-222, 618, 196, 10, Art.BODY, Art.MUTED)

    local wheel = CreateFrame("Frame", nil, frame)
    wheel:SetPoint("TOPLEFT", window, "TOPRIGHT", -227, -364)
    wheel:SetSize(206, ROWS * ROW)
    wheel:EnableMouseWheel(true)
    wheel:SetScript("OnMouseWheel", function(_, delta)
        first = first - delta
        F.refresh()
    end)
end

local function refresh(shown)
    frame:SetShown(shown)
    if not shown then return end
    local place = dungeon()
    local filled = slots()
    panel.title:SetText(place and place.name or T("My group"))
    local members = group()
    local size = room()
    panel.size:SetText(#members .. (size > 0 and (" / " .. size) or ""))
    for i, slot in ipairs(panel.slots) do
        local member = filled[i]
        Art.roleArt(slot.icon, i == 1 and "tank" or i == 2 and "heal" or "dps")
        slot.icon:SetDesaturated(not member)
        slot.icon:SetAlpha(member and 1 or 0.35)
        slot.text:SetText(member and (member.name .. "  " .. (member.level or "")
            .. (member.me and ("  (" .. T("you") .. ")") or "")) or T("open"))
        F.paint(slot.text, member and F.classColor(member.class) or Art.MUTED)
    end

    local list = applicants(inGroup(members), missing())
    local want = wantedClasses()
    for _, b in ipairs(panel.wants) do
        local on = not next(want) or want[b.class]
        b.icon:SetDesaturated(not on)
        b.icon:SetAlpha(on and 1 or 0.45)
    end
    first = math.max(0, math.min(first, #list - ROWS))
    panel.head:SetText(T("Wants to join") .. (#list > 0 and (" (" .. #list .. ")") or ""))
    for i, row in ipairs(panel.rows) do
        local who = list[i + first]
        row.who = who
        row:SetShown(who ~= nil)
        if who then
            local role = who.role
            for _, part in ipairs({ row.icon, row.name, row.level, row.far }) do part:SetAlpha(who.spare and DIM or 1) end
            row.icon:SetShown(role ~= nil)
            if role then Art.roleArt(row.icon, role[2]) end
            row.name:SetText(who.name)
            F.paint(row.name, F.classColor(who.class))
            row.level:SetText(who.level and T("lvl %s"):format(who.level) or "")
            local reach, color = F.reach(who.listing)
            -- (the row is narrow: an unknown way is a question mark, the words for it are in the other panel)
            row.far:SetText(who.listing and who.listing.distance and reach or "? min")
            F.paint(row.far, color)
            F.set(row.invite, status(who))
        end
    end
    panel.all:SetShown(#list > ROWS)
    if #list > ROWS then F.set(panel.all, T("Show all (%d)"):format(#list), true) end
    panel.none:SetShown(#list == 0)
    panel.none:SetText(full() and T("Your group is full.")
        or not IsInRaid() and #members >= 5 and T("Make it a raid to add more.")
        or T("Search to see who is looking."))
    local n_sent = count(sent)
    panel.tally:SetText(n_sent > 0 and T("%d invited, %d declined"):format(n_sent, count(declined)) or "")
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
