-- Our own large window over the game's group finder search: one dungeon or several picked on the left, one line for
-- every listing with its roles and how far the leader is from the door, and what can be done with the picked one on the
-- right. It asks the server only on a click (the game allows a search no other way) and sends one whisper or invite
-- for one click. Listing your group and Who stay with the game's window. Filters, message templates and the panel
-- for collecting a group are in FinderFilters.lua, FinderMessages.lua and FinderLead.lua.
local UI = MonraUI.UI
if not UI.FinderArt then return end

local Art, Zones = UI.FinderArt, UI.FinderZones
local piece, face = Art.piece, Art.face
local HEADLINE, BODY, GOLD, CREAM, MUTED = Art.HEADLINE, Art.BODY, Art.GOLD, Art.CREAM, Art.MUTED
local GREEN, PINK = { 0.47, 0.78, 0.47 }, { 1, 0.5, 1 }

local ROWS, ROW = 11, 50
local ROLES = { { "TANK", "tank", "tank", "Tank" }, { "HEALER", "heal", "healer", "Healer" },
    { "DAMAGER", "dps", "dps", "Damage" } } -- counts key, atlas, lone player's key, word

local PICKED = 0.05
local window, category, chosen, shown, offset, picked
local game -- (opens the game's own pages; set below)
local listings, activities = {}, {}
local searching, failed, updated = false, false, nil -- searching: when it was asked for
local fighting = false -- (the game says so before InCombatLockdown does)
local asks = {} -- leader -> when our "invite me" went to them
local SEARCH_WAIT = 15 -- seconds after which an unanswered search is given up
-- shared with the other Finder files; each adds its part to F.parts: build(window), refresh(), match(listing), show()
-- offered: leader -> the roles a lone player listed, kept when they are left out; hidden: how many were left out
local F = { parts = {}, offered = {}, hidden = 0 }
UI.Finder = F

-- a value the game may hide (chat lockdown) is as if it were not there
local function plain(value)
    if UI.Secret(value) then return nil end
    return value
end

local function activity(id)
    local known = activities[id]
    if not known then
        local info = C_LFGList.GetActivityInfoTable(id)
        if not info then return nil end
        local name = info.shortName ~= "" and info.shortName or info.fullName
        known = { id = id, name = name, mapID = info.mapID, size = info.maxNumPlayers or 5, -- 0: no limit
            category = info.categoryID,
            low = info.minLevelSuggestion or 0, high = info.maxLevelSuggestion or 0 }
        activities[id] = known
    end
    return known
end

local function classColor(class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then return { c.r, c.g, c.b } end
    return CREAM
end

---------------------------------------------------------------------------
-- What the server answered
---------------------------------------------------------------------------
local function leaderOf(id, members)
    local first = C_LFGList.GetSearchResultLeaderInfo and C_LFGList.GetSearchResultLeaderInfo(id)
    if first then return first end
    for i = 1, members do
        local info = C_LFGList.GetSearchResultPlayerInfo(id, i)
        if info and plain(info.isLeader) then return info end
    end
    return C_LFGList.GetSearchResultPlayerInfo(id, 1)
end

local function read(id)
    local info = C_LFGList.GetSearchResultInfo(id)
    if not info or plain(info.isDelisted) then return nil end
    local name, members = plain(info.leaderName), plain(info.numMembers)
    local ids = plain(info.activityIDs)
    if not name or not members or not ids then return nil end
    -- the activity to show: the first of the picked ones, else the first
    local at
    for _, activityID in ipairs(ids) do
        local known = (not next(chosen) or chosen[activityID]) and activity(activityID)
        if known and (not known.category or known.category == category) then at = known break end
    end
    if not at then return nil end
    local leader = leaderOf(id, members) or {}
    local listing = { id = id, name = name, members = members, activity = at, more = #ids - 1,
        comment = info.comment, own = plain(info.hasSelf), age = plain(info.age),
        level = plain(leader.level), class = plain(leader.classFilename), className = plain(leader.className),
        area = plain(leader.areaName) }
    listing.distance = Zones.Distance(listing.area, at.mapID)
    if members == 1 then
        local roles = plain(leader.lfgRoles)
        listing.solo = {}
        local out, left, offered = 0, 0, {}
        for _, role in ipairs(ROLES) do
            local on = roles and plain(roles[role[3]]) or false
            if on then offered[role[1]] = true end
            -- (the player's own listing is shown as it is)
            if not listing.own and F.banned and F.banned(listing.class, role[1]) then on, out = false, out + 1 end
            if on then left = left + 1 end
            listing.solo[role[1]] = on
        end
        -- left out of everything they offer (or, offering nothing, of every role): not considered at all
        local every = out > 0 and F.CAN[listing.class]
        if every then
            for key in pairs(every) do
                if not F.banned(listing.class, key) then every = false break end
            end
        end
        F.offered[name] = next(offered) and offered or nil
        if next(offered) and out > 0 and left == 0 or every then return nil, true end
    else
        local counts = C_LFGList.GetSearchResultMemberCounts(id)
        listing.counts = {}
        for _, role in ipairs(ROLES) do listing.counts[role[1]] = counts and plain(counts[role[1]]) or 0 end
    end
    listing.classes = {}
    for i = 1, members do
        local ok, member = pcall(C_LFGList.GetSearchResultPlayerInfo, id, i)
        local class = ok and plain(member) and plain(member.classFilename)
        if class then listing.classes[class] = true end
    end
    return listing
end

local function matches(listing)
    for _, part in ipairs(F.parts) do
        if part.match and not part.match(listing) then return false end
    end
    return true
end

-- everybody in a listing, the leader first: the game tells each one's level, class, role and zone
local function roster(listing)
    local list = {}
    for i = 1, listing.members do
        local ok, info = pcall(C_LFGList.GetSearchResultPlayerInfo, listing.id, i)
        info = ok and plain(info) or nil
        local name = info and plain(info.name)
        if name then
            local member = { name = name, level = plain(info.level), class = plain(info.classFilename),
                className = plain(info.className), area = plain(info.areaName), leader = plain(info.isLeader) and true }
            member.distance = Zones.Distance(member.area, listing.activity.mapID)
            if member.distance ~= -1 then member.walk = Zones.Walk(member.area, listing.activity.mapID) end
            -- the role taken, else (nobody has given one yet) the roles offered
            local taken, offered = plain(info.assignedRole), plain(info.lfgRoles)
            member.roles = {}
            for _, role in ipairs(ROLES) do
                if taken == role[1] then member.roles = { role[2] } break end
                if offered and plain(offered[role[3]]) then member.roles[#member.roles + 1] = role[2] end
            end
            table.insert(list, member.leader and 1 or (#list + 1), member)
        end
    end
    return list
end

-- the walk to the door for every listing that is not inside already; then the order: own, closest, newest
local function order()
    for _, listing in ipairs(listings) do
        if listing.distance ~= -1 then listing.walk = Zones.Walk(listing.area, listing.activity.mapID) end
    end
    local function far(l)
        if l.distance == -1 then return 0 end
        if l.walk then return l.walk end
        -- no walk known: four minutes a zone, after everything on foot
        return l.distance and (l.distance >= 99 and 1e6 or 1e5 + l.distance * 240) or 1e7
    end
    table.sort(listings, function(a, b)
        if (a.own and true or false) ~= (b.own and true or false) then return a.own and true or false end
        local x, y = far(a), far(b)
        if x ~= y then return x < y end
        if (a.age or 0) ~= (b.age or 0) then return (a.age or 0) < (b.age or 0) end
        return a.name < b.name
    end)
end

local function gather()
    listings = {}
    F.hidden = 0
    local _, results = C_LFGList.GetFilteredSearchResults()
    for _, id in ipairs(plain(results) or {}) do
        local listing, excluded = read(id)
        if excluded then F.hidden = F.hidden + 1 end
        if listing and (listing.own or matches(listing)) then listings[#listings + 1] = listing end
    end
    order()
end

---------------------------------------------------------------------------
-- Words and clicks
---------------------------------------------------------------------------
-- what is said about the way: the walk's minutes when known, else the zones
local function how(listing)
    if listing.distance == -1 then return Zones.Words(-1) end
    if listing.walk then return Zones.Minutes(listing.walk) .. " walk" end
    return Zones.Words(listing.distance)
end

local function myRoles()
    local roles = C_LFGListRoles and C_LFGListRoles.GetRoles and C_LFGListRoles.GetRoles()
    local words = {}
    for _, role in ipairs(ROLES) do
        if roles and roles[role[3]] then words[#words + 1] = role[4] end
    end
    return #words > 0 and table.concat(words, "/") or "Damage"
end

-- the role to offer a lone player: one my group has none of, else their first
local function roleFor(listing)
    local missing = F.missing and F.missing() or {}
    local first
    for _, role in ipairs(ROLES) do
        if listing.solo and listing.solo[role[1]] then
            if missing[role[1]] then return role[4] end
            first = first or role[4]
        end
    end
    if first then return first end
    -- no role listed: damage, else one their class is not left out of
    local damage
    for _, role in ipairs(ROLES) do
        local open = F.CAN and F.CAN[listing.class] and F.CAN[listing.class][role[1]]
            and not F.banned(listing.class, role[1])
        if open and role[1] == "DAMAGER" then damage = true end
        if open then first = first or role[4] end
    end
    return damage and "Damage" or first or "Damage"
end

local function message(listing)
    local invite = listing.members == 1
    return F.fill(invite and "invite" or "ask", listing.activity.name, listing.name,
        invite and roleFor(listing) or myRoles())
end

-- what the button for a listing does, or why it does nothing
local function action(listing)
    if listing.own then return nil, "Yours" end
    if C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then return nil, "Locked" end
    local size = listing.activity.size
    if size > 0 and listing.members >= size then return nil, "Full" end
    if listing.members == 1 then
        if F.invitedLately and F.invitedLately(listing.name) then return nil, "Sent" end
        if F.canInvite and F.canInvite() then return "invite", "Invite" end
        return "whisper", "Whisper"
    end
    if asks[listing.name] and GetTime() - asks[listing.name] < 600 then return nil, "Sent" end
    return "ask", "Ask"
end

local refresh

local function act(listing, text)
    if not listing then return end
    local what = action(listing)
    if not what then return end
    if what == "whisper" then
        ChatFrameUtil.SendTell(listing.name)
        return
    end
    if what == "invite" then
        F.invite(listing.name, roleFor(listing))
    else
        asks[listing.name] = GetTime()
    end
    text = text and F.fit(text) or ""
    C_ChatInfo.SendChatMessage(text ~= "" and text or message(listing), "WHISPER", nil, listing.name)
    UI.Asked.Note(listing.name)
    refresh()
end

local function search()
    if not category or searching and GetTime() - searching < SEARCH_WAIT then return end
    local ids = C_LFGList.GetAvailableActivities(category)
    if not ids or #ids == 0 then return end
    searching, failed = GetTime(), false
    C_LFGList.Search(category, 0, 0, nil, false, nil, ids)
    refresh()
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local function words(parent, size, list, color, justify)
    local text = parent:CreateFontString(nil, "OVERLAY")
    face(text, size, list, color)
    text:SetJustifyH(justify or "LEFT")
    text:SetWordWrap(false)
    return text
end

local function paint(text, color) text:SetTextColor(color[1], color[2], color[3]) end

local function stroke(parent, x, y, width, label)
    local art = piece(parent, "BACKGROUND", -5, "stroke.tga", 0.9, 0.65, 0.24, 0.4)
    art:SetPoint("LEFT", parent, "TOPLEFT", x - 22, -y)
    art:SetSize(width + 22, 30)
    local title = words(parent, 16, HEADLINE, CREAM)
    title:SetPoint("LEFT", parent, "TOPLEFT", x + 4, -y)
    title:SetText(label)
    return title
end

local function push(parent, width, height, main, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, height)
    b.art = piece(b, "ARTWORK", -8, main and "buttonmain.tga" or "button.tga")
    b.art:SetAllPoints()
    b.hover = piece(b, "HIGHLIGHT", 0, nil, GOLD[1], GOLD[2], GOLD[3], 0.1)
    b.hover:SetPoint("TOPLEFT", 3, -3)
    b.hover:SetPoint("BOTTOMRIGHT", -3, 3)
    b.label = words(b, 13, BODY, main and CREAM or GOLD, "CENTER")
    b.label:SetPoint("CENTER")
    b.main = main
    b:SetScript("OnClick", onClick)
    return b
end

local function set(b, text, on)
    b.label:SetText(text)
    paint(b.label, on and (b.main and CREAM or GOLD) or MUTED)
    b.art:SetTexture(Art.MEDIA .. (on and (b.main and "buttonmain" or "button") or "buttonoff") .. ".tga")
    b:SetEnabled(on)
end

local function role(parent, size)
    local icon = parent:CreateTexture(nil, "ARTWORK")
    icon:SetSize(size, size)
    return icon
end

-- the roles of a listing as icons: a lone player's own, or a group's members and empty places
local function showRoles(icons, listing)
    local list = {}
    if listing.solo then
        for _, r in ipairs(ROLES) do
            if listing.solo[r[1]] then list[#list + 1] = { r[2], true } end
        end
    else
        local size = math.min(listing.activity.size, 5)
        if size == 5 and listing.activity.size == 5 then
            for i, want in ipairs({ { "TANK", 1 }, { "HEALER", 1 }, { "DAMAGER", 3 } }) do
                for n = 1, want[2] do list[#list + 1] = { ROLES[i][2], n <= listing.counts[want[1]] } end
            end
        end
    end
    for i, icon in ipairs(icons) do
        local entry = list[i]
        icon:SetShown(entry and true or false)
        if entry then
            Art.roleArt(icon, entry[1])
            icon:SetDesaturated(not entry[2])
            icon:SetAlpha(entry[2] and 1 or 0.3)
        end
    end
end

local function newRow(index)
    local row = CreateFrame("Button", nil, window)
    row:SetSize(734, ROW - 2)
    row:SetPoint("TOPLEFT", window, "TOPLEFT", 222, -132 - (index - 1) * ROW)
    local ink = piece(row, "BACKGROUND", -6, "ink.tga", 1, 1, 1, 0.95)
    ink:SetAllPoints()
    row.gold = piece(row, "BACKGROUND", -5, "stroke.tga", 0.9, 0.65, 0.24, PICKED)
    row.asked = piece(row, "BACKGROUND", -4, "stroke.tga", UI.Asked.GREEN[1], UI.Asked.GREEN[2], UI.Asked.GREEN[3], 0.09)
    row.asked:SetAllPoints()
    row.gold:SetAllPoints()
    row.bar = piece(row, "BACKGROUND", -3, nil, UI.Asked.GREEN[1], UI.Asked.GREEN[2], UI.Asked.GREEN[3], 0.9)
    row.bar:SetPoint("TOPLEFT", 1, -5)
    row.bar:SetPoint("BOTTOMLEFT", 1, 5)
    row.bar:SetWidth(2)
    local hover = piece(row, "HIGHLIGHT", 0, "stroke.tga", GOLD[1], GOLD[2], GOLD[3], 0.12)
    hover:SetAllPoints()
    local function column(x, y, width, size, list, color)
        local text = words(row, size, list, color)
        text:SetPoint("LEFT", row, "TOPLEFT", x, -y)
        text:SetWidth(width)
        return text
    end
    row.dungeon = column(14, 17, 150, 15, HEADLINE, CREAM)
    row.levels = column(14, 36, 150, 10, BODY, MUTED)
    row.leader = column(170, 17, 118, 13, BODY, CREAM)
    row.who = column(170, 36, 118, 10, BODY, MUTED)
    row.where = column(426, 17, 112, 12, BODY, CREAM)
    row.far = column(426, 36, 112, 10, BODY, MUTED)
    row.note = column(544, 17, 112, 11, BODY, MUTED)
    row.age = column(544, 36, 112, 10, BODY, MUTED)
    row.roles = {}
    for i = 1, 5 do
        row.roles[i] = role(row, 22)
        row.roles[i]:SetPoint("CENTER", row, "TOPLEFT", 306 + (i - 1) * 24, -24)
    end
    row.go = push(row, 64, 28, true, function() act(row.listing) end)
    row.go:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    row:SetScript("OnClick", function()
        picked = row.listing and row.listing.name
        refresh()
    end)
    return row
end

local function newDungeon(index)
    local line = CreateFrame("Button", nil, window)
    line:SetSize(184, 21)
    line:SetPoint("TOPLEFT", window, "TOPLEFT", 20, -196 - (index - 1) * 21)
    line.gold = piece(line, "BACKGROUND", -5, "stroke.tga", 0.9, 0.65, 0.24, 0.5)
    line.gold:SetAllPoints()
    line.ring = piece(line, "ARTWORK", 0, "ring.tga", GOLD[1], GOLD[2], GOLD[3], 0.9)
    line.ring:SetPoint("LEFT", 6, 0)
    line.ring:SetSize(16, 16)
    line.dot = words(line, 22, BODY, GOLD, "CENTER")
    line.dot:SetPoint("CENTER", line.ring, "CENTER", 0, 1)
    line.dot:SetText("\226\128\162")
    line.name = words(line, 12, BODY, CREAM)
    line.name:SetPoint("LEFT", 28, 0)
    line.name:SetWidth(128)
    line.count = words(line, 11, BODY, MUTED, "RIGHT")
    line.count:SetPoint("RIGHT", -4, 0)
    line:SetScript("OnClick", function()
        if not line.id then
            wipe(chosen)
        else
            chosen[line.id] = not chosen[line.id] and true or nil
        end
        offset = 0
        gather()
        refresh()
    end)
    return line
end

local DUNGEONS = 10
local dungeonOffset = 0

-- the places of the category, lowest first, and how many listings each has
local function places()
    local ids = category and C_LFGList.GetAvailableActivities(category) or {}
    local list = {}
    for _, id in ipairs(ids) do
        local at = activity(id)
        if at then list[#list + 1] = at end
    end
    table.sort(list, function(a, b)
        if a.low ~= b.low then return a.low < b.low end
        return a.name < b.name
    end)
    local count, total = {}, 0
    local _, results = C_LFGList.GetFilteredSearchResults()
    for _, id in ipairs(plain(results) or {}) do
        local info = C_LFGList.GetSearchResultInfo(id)
        local of = info and not plain(info.isDelisted) and plain(info.activityIDs)
        if of then
            total = total + 1
            for _, activityID in ipairs(of) do count[activityID] = (count[activityID] or 0) + 1 end
        end
    end
    return list, count, total
end

local function drawPlaces()
    local list, count, total = places()
    dungeonOffset = math.max(0, math.min(dungeonOffset, #list + 1 - DUNGEONS))
    for i, line in ipairs(window.places) do
        local n = i + dungeonOffset
        local at = n > 1 and list[n - 1] or nil
        line:SetShown(n == 1 or at ~= nil)
        line.id = at and at.id
        local on
        if at then on = chosen[at.id] else on = not next(chosen) end
        line.name:SetText(at and at.name or "All places")
        paint(line.name, on and GOLD or CREAM)
        line.count:SetText(at and (count[at.id] or 0) or total)
        line.dot:SetShown(on and true or false)
        line.gold:SetShown(on and at ~= nil)
    end
    local n = 0
    for _ in pairs(chosen) do n = n + 1 end
    -- the wheel reaches the rest: say how many there are
    local below = #list + 1 - DUNGEONS - dungeonOffset
    window.chosen:SetText(n > 0 and (n .. " chosen") or below > 0 and (below .. " more below") or "")
end

local function drawRoles()
    local roles = C_LFGListRoles and C_LFGListRoles.GetRoles and C_LFGListRoles.GetRoles()
    for _, b in ipairs(window.roles) do
        local on = roles and roles[b.key] and true or false
        b.icon:SetDesaturated(not on)
        b.icon:SetAlpha(on and 1 or 0.4)
        paint(b.label, on and CREAM or MUTED)
    end
end

-- a click takes a role on or off; one is always left
local function toggleRole(key)
    if not (C_LFGListRoles and C_LFGListRoles.GetRoles and C_LFGListRoles.SetRoles) then return end
    local now = C_LFGListRoles.GetRoles() or {}
    local new = { tank = now.tank and true or false, healer = now.healer and true or false,
        dps = now.dps and true or false }
    new[key] = not new[key]
    if not (new.tank or new.healer or new.dps) then return end
    C_LFGListRoles.SetRoles(new)
    refresh()
end

-- who was written to and is still listed
local function drawWaiting(side)
    local waiting = {}
    for _, listing in ipairs(listings) do
        local since = UI.Asked.Since(listing.name)
        if since and since < 600 and not listing.own then waiting[#waiting + 1] = { listing, since } end
    end
    table.sort(waiting, function(a, b) return a[2] < b[2] end)
    side.waitingHead:SetShown(#waiting > 0)
    for i, line in ipairs(side.waiting) do
        local entry = waiting[i]
        line:SetText(entry and (entry[1].name .. "  -  " .. entry[1].activity.name .. ", "
            .. math.floor(entry[2] / 60) .. " m") or "")
    end
end

local function drawDetail(listing)
    local side = window.side
    side.title:SetText(listing and listing.activity.name or "Pick a listing")
    local size = listing and listing.activity.size
    side.size:SetText(listing and (listing.members .. (size > 0 and (" / " .. size) or "")) or "")
    local members = listing and roster(listing) or {}
    for i, line in ipairs(side.members) do
        local member = members[i]
        line.name:SetShown(member ~= nil)
        line.info:SetShown(member ~= nil)
        if member then
            line.name:SetText(member.name)
            paint(line.name, classColor(member.class))
            local what = (member.level and (member.level .. " ") or "") .. (member.className or "")
            if member.leader and #members > 1 then what = what .. " - leader" end
            line.info:SetText(what .. (member.area and ("\n" .. member.area .. ", " .. how(member)) or ""))
        end
        for k, icon in ipairs(line.icons) do
            local atlas = member and member.roles[k]
            if atlas then Art.roleArt(icon, atlas) end
            icon:SetShown(atlas ~= nil)
        end
    end
    side.rest:SetText(#members > #side.members and ("+" .. (#members - #side.members) .. " more") or "")
    local own = listing and Zones.Walk(nil, listing.activity.mapID)
    side.you:SetText(own and ("You: " .. Zones.Minutes(own) .. " walk to the door") or "")
    local note = listing and listing.comment
    if note then side.note:SetText(note) else side.note:SetText("") end
    local what, label
    if listing then what, label = action(listing) end
    local sends = what == "ask" or what == "invite"
    -- the words stay as the player edits them, until another listing is picked
    local key = sends and (what .. listing.name) or nil
    if key ~= side.key then
        side.key = key
        side.message:SetText(key and message(listing) or "")
    end
    side.message:SetShown(sends)
    side.messageHead:SetShown(sends)
    local long = { ask = "Ask to join", invite = "Invite and whisper", whisper = "Whisper" }
    side.go:SetShown(listing ~= nil)
    set(side.go, what and long[what] or label or "", what ~= nil)
    side.go.listing = listing
    drawWaiting(side)
end

function refresh()
    if not window or not window:IsShown() then return end
    local max = math.max(0, #listings - ROWS)
    offset = math.max(0, math.min(offset, max))
    local selected
    for _, listing in ipairs(listings) do
        if listing.name == picked then selected = listing break end
    end
    for i, row in ipairs(window.rows) do
        local listing = listings[i + offset]
        row.listing = listing
        row:SetShown(listing ~= nil)
        if listing then
            local at = listing.activity
            row.dungeon:SetText(at.name .. (listing.more > 0 and ("  +" .. listing.more) or ""))
            row.levels:SetText(at.low > 0 and ("level " .. at.low .. "-" .. at.high) or "")
            row.leader:SetText(listing.name)
            paint(row.leader, classColor(listing.class))
            row.who:SetText(listing.level and ((LEVEL_ABBR or "Lvl") .. " " .. listing.level .. " "
                .. (listing.className or "")) or "")
            row.where:SetText(listing.area or "")
            row.far:SetText(how(listing))
            paint(row.far, listing.distance and listing.distance < 2 and GREEN
                or listing.distance and listing.distance < 99 and GOLD or MUTED)
            -- the note is the game's protected string: shown, never taken apart
            row.note:SetText(listing.comment)
            local since = UI.Asked.Since(listing.name)
            if since then
                row.age:SetText(UI.Asked.Words(since))
                row.age:SetTextColor(UI.Asked.GREEN[1], UI.Asked.GREEN[2], UI.Asked.GREEN[3])
            else
                row.age:SetText(listing.age and (math.floor(listing.age / 60) .. " m ago") or "")
                row.age:SetTextColor(MUTED[1], MUTED[2], MUTED[3])
            end
            row.asked:SetShown(since ~= nil)
            row.bar:SetShown(since ~= nil)
            showRoles(row.roles, listing)
            row.gold:SetShown(listing.name == picked)
            local what, label = action(listing)
            set(row.go, label, what ~= nil)
            row.go:SetShown(not listing.own)
        end
    end
    local status
    if searching then status = "Searching..."
    elseif failed then status = "The search failed. Try again."
    elseif not updated then status = "Press Search to see who is looking."
    elseif #listings == 0 then
        status = F.filtered and F.filtered() and "Nobody matches the filters." or "Nobody listed."
    else
        status = (offset + 1) .. "-" .. math.min(offset + ROWS, #listings) .. " of " .. #listings
            .. ", closest first"
    end
    if F.hidden > 0 and not searching then
        status = status .. "  -  " .. F.hidden .. " hidden by excluded classes"
    end
    if updated and not searching then
        status = status .. "  -  updated " .. math.floor(GetTime() - updated) .. " s ago"
    end
    window.status:SetText(status)
    local listed = C_LFGList.HasActiveEntryInfo and C_LFGList.HasActiveEntryInfo()
    local free = not (fighting or InCombatLockdown())
    set(window.list, listed and "Edit my listing" or "List my group", free)
    set(window.who, "Who", free)
    set(window.search, searching and "Searching..." or (updated and "Refresh" or "Search"), not searching)
    local ids = C_LFGList.GetAvailableCategories() or {}
    category = category or ids[1]
    for i, b in ipairs(window.categories) do
        local id = ids[i]
        local info = id and C_LFGList.GetLfgCategoryInfo(id)
        b.id = info and id
        b:SetShown(b.id ~= nil)
        if b.id then
            -- the open kind stands out, the others wait; none while a search is out
            b.main = b.id == category
            set(b, info.name, not searching)
        end
    end
    drawPlaces()
    drawRoles()
    -- collecting a group: the right side is about it, until a listing is clicked
    local leading = F.leading and F.leading() or false
    window.side.frame:SetShown(not (leading and not selected))
    window.side.back:SetShown(leading and selected ~= nil)
    if not (leading and not selected) then drawDetail(selected) end
    for _, part in ipairs(F.parts) do
        if part.refresh then part.refresh(leading and not selected) end
    end
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local function build()
    window = CreateFrame("Frame", "MonraFinderFrame", UIParent)
    window:SetSize(1200, 710)
    window:SetPoint("CENTER")
    window:SetFrameStrata("HIGH")
    window:SetToplevel(true)
    window:EnableMouse(true)
    window:SetMovable(true)
    window:SetClampedToScreen(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    window:Hide()
    table.insert(UISpecialFrames, "MonraFinderFrame") -- Escape closes it

    -- the paint reaches past the window: its worn, round rim lies outside what is written
    local canvas = piece(window, "BACKGROUND", -8, "canvas_wide.tga")
    canvas:SetPoint("TOPLEFT", -22, 16)
    canvas:SetPoint("BOTTOMRIGHT", 22, -16)
    local wash = piece(window, "BACKGROUND", -7, "stroke.tga", 0.9, 0.65, 0.24, 0.55)
    wash:SetPoint("TOPLEFT", 30, -10)
    wash:SetSize(430, 56)
    local title = words(window, 30, HEADLINE, CREAM)
    title:SetPoint("LEFT", window, "TOPLEFT", 84, -38)
    title:SetText("Group Finder")
    window.list = push(window, 140, 28, false, function() game(1) end)
    window.list:SetPoint("TOPRIGHT", -176, -24)
    window.who = push(window, 92, 28, false, function() game(3) end)
    window.who:SetPoint("TOPRIGHT", -72, -24)

    local ring = piece(window, "ARTWORK", 2, "ring.tga")
    ring:SetSize(72, 72)
    ring:SetPoint("CENTER", window, "TOPLEFT", 42, -36)
    local eye = window:CreateTexture(nil, "ARTWORK", nil, 1)
    eye:SetAtlas("groupfinder-eye-single")
    eye:SetSize(46, 46)
    eye:SetPoint("CENTER", ring)
    local close = CreateFrame("Button", nil, window)
    close:SetSize(30, 30)
    close:SetPoint("TOPRIGHT", -18, -14)
    local cross = words(close, 28, BODY, GOLD, "CENTER")
    cross:SetPoint("CENTER")
    cross:SetText("\195\151")
    close:SetScript("OnClick", function() window:Hide() end)

    local left = piece(window, "BACKGROUND", -6, "ink.tga", 1, 1, 1, 0.8)
    left:SetPoint("TOPLEFT", 14, -72)
    left:SetSize(196, 624)
    local right = piece(window, "BACKGROUND", -6, "ink.tga", 1, 1, 1, 0.85)
    right:SetPoint("TOPRIGHT", -14, -72)
    right:SetSize(220, 624)

    -- the kinds of activity, then the places of the picked kind
    window.categories = {}
    for i = 1, 6 do
        local b = push(window, 90, 22, false, function(self)
            category = self.id
            wipe(chosen)
            offset, dungeonOffset, updated = 0, 0, nil
            listings = {}
            search()
            refresh()
        end)
        b:SetPoint("TOPLEFT", window, "TOPLEFT", 22 + ((i - 1) % 2) * 92, -80 - math.floor((i - 1) / 2) * 24)
        window.categories[i] = b
    end
    category = category or (C_LFGList.GetAvailableCategories() or {})[1]
    stroke(window, 24, 172, 176, "Places")
    window.chosen = words(window, 11, BODY, GOLD, "RIGHT")
    window.chosen:SetPoint("RIGHT", window, "TOPLEFT", 200, -172)
    window.places = {}
    for i = 1, DUNGEONS do window.places[i] = newDungeon(i) end

    for _, column in ipairs({ { 236, "Place" }, { 392, "Leader" }, { 516, "Group" }, { 648, "Where" },
        { 766, "Note" } }) do
        local head = words(window, 12, BODY, GOLD)
        head:SetPoint("LEFT", window, "TOPLEFT", column[1], -116)
        head:SetText(column[2])
    end
    window.rows = {}
    for i = 1, ROWS do window.rows[i] = newRow(i) end
    window.status = words(window, 11, BODY, MUTED)
    window.status:SetPoint("LEFT", window, "BOTTOMLEFT", 236, 16)
    window.search = push(window, 120, 28, true, search)
    window.search:SetPoint("BOTTOMRIGHT", window, "BOTTOMLEFT", 956, 2)

    local side = {}
    window.side = side
    local function line(parent, y, size, list, color)
        local text = words(parent, size, list, color)
        text:SetPoint("TOPLEFT", window, "TOPRIGHT", -222, -y)
        text:SetWidth(196)
        return text
    end
    stroke(window, 980, 90, 168, "My role")
    window.roles = {}
    for i, info in ipairs(ROLES) do
        local b = CreateFrame("Button", nil, window)
        b:SetSize(56, 46)
        b:SetPoint("TOP", window, "TOPRIGHT", -188 + (i - 1) * 64, -108)
        b.key = info[3]
        b.icon = role(b, 30)
        Art.roleArt(b.icon, info[2])
        b.icon:SetPoint("TOP")
        b.label = words(b, 9, BODY, MUTED, "CENTER")
        b.label:SetPoint("BOTTOM")
        b.label:SetText(info[4])
        b:SetScript("OnClick", function(self) toggleRole(self.key) end)
        window.roles[i] = b
    end

    local detail = CreateFrame("Frame", nil, window)
    detail:SetAllPoints()
    side.frame = detail
    side.title = stroke(detail, 980, 172, 168, "")
    side.title:SetWidth(150)
    side.size = words(detail, 13, HEADLINE, GOLD, "RIGHT")
    side.size:SetPoint("RIGHT", window, "TOPRIGHT", -24, -172)
    side.members = {}
    for i = 1, 5 do
        local y = 190 + (i - 1) * 44
        local member = { name = line(detail, y, 13, HEADLINE, CREAM), info = line(detail, y + 15, 10, BODY, MUTED),
            icons = {} }
        member.name:SetWidth(140)
        for k = 1, 3 do
            local icon = role(detail, 15)
            icon:SetPoint("TOPRIGHT", window, "TOPRIGHT", -24 - (3 - k) * 16, -y)
            member.icons[k] = icon
        end
        side.members[i] = member
    end
    side.rest = line(detail, 410, 10, BODY, MUTED)
    side.you = line(detail, 424, 11, BODY, GOLD)
    side.note = line(detail, 442, 11, BODY, MUTED)
    side.note:SetWordWrap(true)
    side.note:SetHeight(28)
    side.note:SetJustifyV("TOP")
    side.messageHead = line(detail, 480, 15, HEADLINE, CREAM)
    side.messageHead:SetText("Message")
    side.message = F.editBox(detail, 196, 62, PINK)
    side.message:SetPoint("TOPLEFT", window, "TOPRIGHT", -222, -494)
    side.go = push(detail, 196, 38, true, function(self) act(self.listing, side.message:GetText()) end)
    side.go:SetPoint("TOPLEFT", window, "TOPRIGHT", -222, -566)
    side.back = push(detail, 100, 22, false, function() picked = nil refresh() end)
    side.back:SetPoint("TOPRIGHT", window, "TOPRIGHT", -22, -622)
    set(side.back, "My group", true)
    side.waitingHead = line(detail, 640, 13, HEADLINE, CREAM)
    side.waitingHead:SetText("Waiting for reply")
    side.waiting = { line(detail, 658, 10, BODY, MUTED), line(detail, 672, 10, BODY, MUTED) }
    for _, part in ipairs(F.parts) do
        if part.build then part.build(window) end
    end

    window:EnableMouseWheel(true)
    window:SetScript("OnMouseWheel", function(_, delta)
        local x = GetCursorPosition()
        local edge = window:GetLeft()
        if edge and x / window:GetEffectiveScale() < edge + 214 then
            dungeonOffset = dungeonOffset - delta * 3
        else
            offset = offset - delta * 3
        end
        refresh()
    end)

    local due -- one rebuild for a burst of result updates
    window:SetScript("OnEvent", function(_, event)
        if event == "LFG_LIST_SEARCH_RESULT_UPDATED" then
            if not due then
                due = true
                C_Timer.After(0.4, function()
                    due = false
                    if window:IsShown() then gather() refresh() end
                end)
            end
            return
        end
        if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
            fighting = event == "PLAYER_REGEN_DISABLED"
        end
        if event == "LFG_LIST_SEARCH_RESULTS_RECEIVED" then
            searching, failed, updated = false, false, GetTime()
            gather()
        elseif event == "LFG_LIST_SEARCH_FAILED" then
            searching, failed = false, true
        end
        refresh()
    end)
    local ticker
    window:SetScript("OnShow", function(self)
        -- smaller on a screen the full size would not fit
        local w, h = UIParent:GetWidth(), UIParent:GetHeight()
        if w and h and w > 0 and h > 0 then self:SetScale(math.min(1, w * 0.96 / 1200, h * 0.75 / 710)) end
        for _, event in ipairs({ "LFG_LIST_SEARCH_RESULTS_RECEIVED", "LFG_LIST_SEARCH_FAILED",
            "LFG_LIST_SEARCH_RESULT_UPDATED", "LFG_LIST_AVAILABILITY_UPDATE", "LFG_LIST_ACTIVE_ENTRY_UPDATE",
            "LFG_LIST_ROLE_UPDATE", "PLAYER_ROLES_ASSIGNED", "GROUP_ROSTER_UPDATE", "PLAYER_REGEN_DISABLED",
            "PLAYER_REGEN_ENABLED" }) do
            self:RegisterEvent(event)
        end
        ticker = C_Timer.NewTicker(5, function()
            if searching and GetTime() - searching >= SEARCH_WAIT then searching, failed = false, true end
            refresh()
        end)
        for _, part in ipairs(F.parts) do
            if part.show then part.show() end
        end
        gather()
        refresh()
    end)
    window:SetScript("OnHide", function(self)
        self:UnregisterAllEvents()
        if ticker then ticker:Cancel() ticker = nil end
        fighting = false
        searching = false -- (the answer would not be heard: the next search starts afresh)
    end)
end

local function open(keep)
    if not C_LFGList then return end
    chosen, offset = chosen or {}, offset or 0
    if not window then build() end
    if window:IsShown() then
        if not keep then window:Hide() end
        return
    end
    window:Show()
end
UI.OpenFinder = open
UI.Asked.listeners[#UI.Asked.listeners + 1] = function() refresh() end

F.ROLES, F.GREEN, F.PINK = ROLES, GREEN, PINK
F.words, F.paint, F.stroke, F.push, F.set, F.role = words, paint, stroke, push, set, role
F.plain, F.activity, F.classColor, F.how = plain, activity, classColor, how
function F.listings() return listings end
function F.refresh() refresh() end
function F.regather() if window and window:IsShown() then offset = 0 gather() refresh() end end
function F.chosen() chosen = chosen or {} return chosen end
function F.setCategory(id) category = id end

---------------------------------------------------------------------------
-- Our window is the group finder: whatever opens the game's one (the key, the eye, the menu button) gets ours. The
-- game's pages stay a click away for what ours has not: listing a group and Who. In combat and with a gamepad the
-- game's window opens as it always did.
---------------------------------------------------------------------------
local theirs -- the game's window was asked for by name
local intent -- what asked for the game's window just now: { toggle, who, activities }

-- the game's own calls tell what was meant; read by the redirect a moment later, then forgotten
local function meant(key, value)
    if not intent then
        intent = {}
        C_Timer.After(0, function() C_Timer.After(0, function() intent = nil end) end)
    end
    intent[key] = value
end

function game(tab)
    if InCombatLockdown() then return end
    if not _G.LFGParentFrame and C_AddOns and C_AddOns.LoadAddOn then
        C_AddOns.LoadAddOn("Blizzard_GroupFinder_VanillaStyle")
    end
    if not _G.LFGParentFrame then return end
    theirs = true
    if window then window:Hide() end
    if not _G.LFGParentFrame:IsShown() then ShowUIPanel(_G.LFGParentFrame) end
    local click = _G["LFGParentFrameTab" .. tab .. "_OnClick"]
    if click then click() end
end
UI.OpenGameFinder = game

-- the search the game was asked to show (a listing's "browse others"): the same places picked in ours
local function pick(activities)
    local first = activities[1] and activity(activities[1])
    if not first then return end
    chosen = chosen or {}
    wipe(chosen)
    for _, id in ipairs(activities) do chosen[id] = true end
    category = first.category or category
end

local function redirect()
    local parent = _G.LFGParentFrame
    local asked = intent or {}
    if theirs or asked.who or not parent:IsShown() or InCombatLockdown() then return end
    if C_GamePad and C_GamePad.IsEnabled and C_GamePad.IsEnabled() then return end
    HideUIPanel(parent)
    if asked.activities then pick(asked.activities) end
    -- (ours open already: the key that opened it closes it; anything else leaves it open)
    open(not asked.toggle)
    if asked.activities then F.regather() end
end

local function listen()
    local function who() meant("who", true) end
    if _G.ShowWhoPanel then hooksecurefunc("ShowWhoPanel", who) end
    if _G.LFGWhoListFrame and _G.LFGWhoListFrame.UpdateWhoList then
        hooksecurefunc(_G.LFGWhoListFrame, "UpdateWhoList", who)
    end
    if _G.LFGVanilla_ToggleFrame then
        hooksecurefunc("LFGVanilla_ToggleFrame", function(tab)
            if tab == 3 then who() else meant("toggle", true) end
        end)
    end
    if _G.LFGVanilla_ShowFrame then
        hooksecurefunc("LFGVanilla_ShowFrame", function(tab) if tab == 3 then who() end end)
    end
    if _G.LFGBrowseFrame.ShowSearchForActivities then
        hooksecurefunc(_G.LFGBrowseFrame, "ShowSearchForActivities", function(_, activities)
            if type(activities) == "table" then meant("activities", activities) end
        end)
    end
end

UI.Module("skinsocial", function()
    SLASH_MONRAFINDER1 = "/mgf"
    SlashCmdList.MONRAFINDER = function() open() end
    UI.Skin.When("LFGBrowseFrame", function()
        if shown then return end
        listen()
        _G.LFGParentFrame:HookScript("OnShow", function() C_Timer.After(0, function() UI.Try(redirect) end) end)
        _G.LFGParentFrame:HookScript("OnHide", function() theirs = false end)
        shown = push(_G.LFGBrowseFrame, 96, 26, false, function()
            if not InCombatLockdown() then HideUIPanel(_G.LFGParentFrame) end
            open()
        end)
        set(shown, "Large list", true)
        shown:SetPoint("TOPRIGHT", _G.LFGParentFrame, "TOPRIGHT", -84, 66)
    end)
end)
