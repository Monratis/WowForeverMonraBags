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
local listings, activities = {}, {}
local searching, failed, updated = false, false, nil -- searching: when it was asked for
local asks = {} -- leader -> when our "invite me" went to them
local SEARCH_WAIT = 15 -- seconds after which an unanswered search is given up
-- shared with the other Finder files; each adds its part to F.parts: build(window), refresh(), match(listing), show()
-- offered: leader -> the roles a lone player listed, kept when they are left out; hidden: how many were left out
local F = { parts = {}, offered = {}, hidden = 0 }
UI.Finder = F

-- what each class can be asked to do: no other role is offered, shown or sent for it, whatever was ticked
F.CAN = { WARRIOR = { TANK = true, DAMAGER = true }, PALADIN = { TANK = true, HEALER = true, DAMAGER = true },
    HUNTER = { DAMAGER = true }, ROGUE = { DAMAGER = true }, PRIEST = { HEALER = true, DAMAGER = true },
    SHAMAN = { TANK = true, HEALER = true, DAMAGER = true }, MAGE = { DAMAGER = true },
    WARLOCK = { DAMAGER = true }, DRUID = { TANK = true, HEALER = true, DAMAGER = true } }

-- role is "TANK", "HEALER" or "DAMAGER"; a class that is not known is not held back
function F.can(class, role)
    local of = class and F.CAN[class]
    return not of or of[role] == true
end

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

-- a place whose suggested levels the player is inside of; one that suggests none is always kept
local function fits(at)
    local level = plain(UnitLevel("player"))
    if not level then return true end
    return (at.low <= 0 or level >= at.low) and (at.high <= 0 or level <= at.high)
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

-- a lone player's roles (tank, healer, dps) without the classes left out; true when nothing of theirs is wanted
local function lone(listing, roles)
    listing.solo = {}
    local out, left, offered = 0, 0, {}
    for _, role in ipairs(ROLES) do
        local on = roles and plain(roles[role[3]]) and F.can(listing.class, role[1]) or false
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
    F.offered[listing.name] = next(offered) and offered or nil
    return next(offered) and out > 0 and left == 0 or every and true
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
        if lone(listing, plain(leader.lfgRoles)) then return nil, true end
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

---------------------------------------------------------------------------
-- Groups of other layers, heard over the OpenGroup network (OpenGroupNet.lua)
---------------------------------------------------------------------------
local PROBED = 10 -- leaders of one search asked whether they run it too

local function bit(bits, b) return (bits or 0) % (b * 2) >= b end

local function network()
    return UI.OpenGroup and UI.OpenGroup.Rows() or {}
end

-- the activity of a network row to show, as read() picks it
local function placeOf(ids)
    for _, id in ipairs(ids) do
        -- (the number came from somebody else: the game may refuse it)
        local ok, known = pcall(activity, id)
        if ok and known and (not next(chosen) or chosen[id]) and known.category == category then return known end
    end
end

local function fromNetwork(row)
    local at = placeOf(row.acts)
    if not at then return nil end
    local class = row.class and row.class ~= "" and row.class or nil
    local listing = { network = true, name = row.leader, members = row.size or 1, activity = at, more = #row.acts - 1,
        comment = row.note or "", age = row.got and time() - row.got, class = class,
        level = row.level and row.level > 0 and row.level or nil,
        className = class and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class],
        layer = row.shard and row.shard > 0 and row.shard or nil, classes = class and { [class] = true } or {} }
    local need = row.need or 0
    local roles = { tank = bit(need, 1), healer = bit(need, 2), dps = bit(need, 4) }
    if listing.members == 1 then
        if lone(listing, roles) then return nil, true end
    else
        -- only what the group still wants is told: the other places count as taken
        listing.counts = { TANK = roles.tank and 0 or 1, HEALER = roles.healer and 0 or 1, DAMAGER = roles.dps and 2 or 3 }
    end
    return listing
end

-- everybody in a listing, the leader first: the game tells each one's level, class, role and zone
local function roster(listing)
    local list = {}
    if listing.network then
        -- only the leader is told
        local roles = {}
        for _, role in ipairs(ROLES) do
            if listing.solo and listing.solo[role[1]] then roles[#roles + 1] = role[2] end
        end
        return { { name = listing.name, level = listing.level, class = listing.class, className = listing.className,
            leader = true, roles = roles } }
    end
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
                if F.can(member.class, role[1]) then
                    if taken == role[1] then member.roles = { role[2] } break end
                    if offered and plain(offered[role[3]]) then member.roles[#member.roles + 1] = role[2] end
                end
            end
            table.insert(list, member.leader and 1 or (#list + 1), member)
        end
    end
    return list
end

-- the walk to the door for every listing that is not inside already; then the order: own, closest, newest
local function order()
    for _, listing in ipairs(listings) do
        -- no zone told: no walk (Walk without one answers for the player)
        if listing.area and listing.distance ~= -1 then
            listing.walk = Zones.Walk(listing.area, listing.activity.mapID)
        end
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
    -- a picked place that is no longer listed on the left (a level gained) is picked no more
    for id in pairs(chosen) do
        local at = activity(id)
        if at and not fits(at) then chosen[id] = nil end
    end
    listings = {}
    F.hidden = 0
    local _, results = C_LFGList.GetFilteredSearchResults()
    local named = {}
    local function add(listing, excluded)
        if excluded then F.hidden = F.hidden + 1 end
        if listing and (listing.own or matches(listing)) then listings[#listings + 1] = listing end
    end
    for _, id in ipairs(plain(results) or {}) do
        local listing, excluded = read(id)
        if listing then named[listing.name] = true end
        add(listing, excluded)
    end
    -- the game's own result says more, so it wins over the network's
    for _, row in ipairs(network()) do
        if not named[row.leader] then add(fromNetwork(row)) end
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

local function myClass()
    local _, class = UnitClass("player")
    return plain(class)
end

-- the roles ticked in the game, without those my class cannot take (damage when none is left); second: true when
-- the game holds something else
function F.mine()
    local ticked = C_LFGListRoles and C_LFGListRoles.GetRoles and C_LFGListRoles.GetRoles()
    if not ticked then return nil end
    local class, mine, wrong = myClass(), {}, false
    for _, role in ipairs(ROLES) do
        local on = ticked[role[3]] and true or false
        mine[role[3]] = on and F.can(class, role[1])
        if mine[role[3]] ~= on then wrong = true end
    end
    if not (mine.tank or mine.healer or mine.dps) then mine.dps, wrong = true, true end
    return mine, wrong
end

local function myRoles()
    local roles = F.mine()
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

local ASKED = 600 -- seconds a request to join is taken as waiting for its answer

-- whether what this player writes answers my request to join their group (not once they are listed alone)
function F.answersMe(name)
    if not (asks[name] and GetTime() - asks[name] < ASKED) then return false end
    for _, listing in ipairs(listings) do
        if listing.name == name then return listing.solo == nil end
    end
    return true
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
    if asks[listing.name] and GetTime() - asks[listing.name] < ASKED then return nil, "Sent" end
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
        if listing.network and UI.OpenGroup then UI.OpenGroup.Join(listing.name) end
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
    if UI.OpenGroup then UI.OpenGroup.AskAll() end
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
        if at and fits(at) then list[#list + 1] = at end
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
    for _, listing in ipairs(listings) do
        if listing.network then
            total = total + 1
            local id = listing.activity.id
            count[id] = (count[id] or 0) + 1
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
    local roles = F.mine()
    local class, shown = myClass(), {}
    for _, b in ipairs(window.roles) do
        b:SetShown(F.can(class, b.role))
        if F.can(class, b.role) then shown[#shown + 1] = b end
    end
    -- only my class's roles, kept in the middle of the column
    for i, b in ipairs(shown) do
        b:ClearAllPoints()
        b:SetPoint("TOP", window, "TOPRIGHT", -124 + (i - (#shown + 1) / 2) * 64, -108)
    end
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
    local new = F.mine() or { tank = false, healer = false, dps = false }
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
    side.note:SetText("")
    if listing then side.note:SetText(listing.comment) end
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

-- the eye looks around while my group is listed, as the game's own does; else it rests
local function drawEye()
    local listed = C_LFGList.HasActiveEntryInfo and C_LFGList.HasActiveEntryInfo() and true or false
    local eye = window.eye
    eye.still:SetShown(not listed)
    eye.moving:SetShown(listed)
    if not listed then
        eye.loop:Stop()
    elseif not eye.loop:IsPlaying() then
        eye.loop:Play()
    end
end

function refresh()
    if not window or not window:IsShown() then return end
    drawEye()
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
            row.where:SetText(listing.network and (listing.layer and ("Layer " .. listing.layer) or "Other layer")
                or listing.area or "")
            row.far:SetText(listing.network and "via OpenGroup" or how(listing))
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
    elseif not updated and #listings == 0 then status = "Press Search to see who is looking."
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
-- the switches for the other layers: what each shares is said in its tooltip
local SWITCHES = {
    { text = "Other layers",
        tip = "Uses the OpenGroup addon's network: hidden addon whispers between its players and ours. While on, they (players you meet, whisper or see posting a group included) learn your name, level and layer, when you list a group or ask to join one also your class and roles, and your game helps pass their Trade and LookingForGroup lines (with their authors' names) on. The hello also goes to your guild, party and friends, and the names of players known to run it are passed on. Switching off says goodbye for a minute or two.",
        get = function(net) return net.IsOn() end, set = function(net, value) net.SetOn(value) end },
    { key = "noResults", text = "Share my search results",
        tip = "Groups your Group Finder search found are sent to players on other servers." },
    { key = "noLines", text = "Share Trade and LFG lines",
        tip = "Buy, sell and group posts you see on your layer are passed to the other layers." },
}

local function layersLabel()
    local net = UI.OpenGroup
    local state = not net.IsOn() and "off" or net.Theirs() and "from your OpenGroup" or "on"
    window.layers.label:SetText("Other layers: " .. state)
    paint(window.layers.label, net.IsOn() and GOLD or MUTED)
    for _, line in ipairs(window.layers.lines) do
        local switch = line.switch
        local value
        if switch.key then value = net.Shares(switch.key) else value = net.IsOn() end
        local live = not switch.key or net.IsOn() and not net.Theirs()
        line.label:SetText(switch.text .. (value and ": on" or ": off"))
        paint(line.label, value and live and GOLD or MUTED)
    end
end

local function tip(owner, title, text)
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    GameTooltip:SetText(title)
    GameTooltip:AddLine(text, 1, 1, 1, true)
    GameTooltip:Show()
end

local function buildLayers()
    local b = CreateFrame("Button", nil, window)
    b:SetSize(180, 22)
    b:SetPoint("BOTTOMRIGHT", window, "BOTTOMLEFT", 826, 5)
    b.label = words(b, 11, BODY, GOLD, "RIGHT")
    b.label:SetPoint("RIGHT")
    window.layers = b
    local menu = CreateFrame("Frame", nil, b)
    menu:SetSize(230, #SWITCHES * 22 + 12)
    menu:SetPoint("BOTTOMRIGHT", b, "TOPRIGHT", 0, 4)
    menu:SetFrameLevel(b:GetFrameLevel() + 10)
    menu:EnableMouse(true)
    -- solid: the rows of the list are under it
    local paper = piece(menu, "BACKGROUND", -6, nil, 0.07, 0.06, 0.05, 0.98)
    paper:SetAllPoints()
    menu:Hide()
    b.lines = {}
    for i, switch in ipairs(SWITCHES) do
        local line = CreateFrame("Button", nil, menu)
        line:SetSize(214, 22)
        line:SetPoint("TOPRIGHT", -8, -6 - (i - 1) * 22)
        line.label = words(line, 12, BODY, GOLD, "RIGHT")
        line.label:SetPoint("RIGHT")
        line.switch = switch
        line:SetScript("OnClick", function()
            local net = UI.OpenGroup
            if switch.key then net.SetShare(switch.key, not net.Shares(switch.key))
            else switch.set(net, not switch.get(net)) end
            layersLabel()
        end)
        line:SetScript("OnEnter", function(self) tip(self, switch.text, switch.tip) end)
        line:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b.lines[i] = line
    end
    b:SetScript("OnClick", function() menu:SetShown(not menu:IsShown()) end)
    layersLabel()
end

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
    -- the game's pages are only said where to find: opening them from here would taint the game's windows
    local theirs = words(window, 11, BODY, MUTED, "RIGHT")
    theirs:SetPoint("RIGHT", window, "TOPRIGHT", -72, -38)
    theirs:SetText("List your group, Who: right-click the Group Finder button on the menu bar")

    local ring = piece(window, "ARTWORK", 2, "ring.tga")
    ring:SetSize(72, 72)
    ring:SetPoint("CENTER", window, "TOPLEFT", 42, -36)
    local eye = window:CreateTexture(nil, "ARTWORK", nil, 1)
    eye:SetAtlas("groupfinder-eye-single")
    eye:SetSize(46, 46)
    eye:SetPoint("CENTER", ring)
    local moving = window:CreateTexture(nil, "ARTWORK", nil, 1)
    moving:SetAtlas("groupfinder-eye-flipbook-searching")
    moving:SetSize(46, 46)
    moving:SetPoint("CENTER", ring)
    moving:Hide()
    local loop = moving:CreateAnimationGroup()
    loop:SetLooping("REPEAT")
    local frames = loop:CreateAnimation("FlipBook")
    frames:SetDuration(2)
    frames:SetFlipBookRows(8)
    frames:SetFlipBookColumns(11)
    frames:SetFlipBookFrames(80)
    window.eye = { still = eye, moving = moving, loop = loop }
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
    if UI.OpenGroup then buildLayers() end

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
        b.key, b.role = info[3], info[1]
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
        if event == "LFG_LIST_SEARCH_RESULTS_RECEIVED" then
            searching, failed, updated = false, false, GetTime()
            gather()
            local net, asked = UI.OpenGroup, 0
            for _, listing in ipairs(net and listings or {}) do
                if asked < PROBED and not listing.own and not listing.network then
                    asked = asked + 1
                    net.Probe(listing.name)
                end
            end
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
            "LFG_LIST_ROLE_UPDATE", "PLAYER_ROLES_ASSIGNED", "GROUP_ROSTER_UPDATE" }) do
            self:RegisterEvent(event)
        end
        ticker = C_Timer.NewTicker(5, function()
            if searching and GetTime() - searching >= SEARCH_WAIT then searching, failed = false, true end
            refresh()
        end)
        for _, part in ipairs(F.parts) do
            if part.show then part.show() end
        end
        if window.layers then layersLabel() end
        -- a role ticked elsewhere that my class cannot take: taken off, so that the game does not send it
        local mine, wrong = F.mine()
        if wrong and C_LFGListRoles.SetRoles then C_LFGListRoles.SetRoles(mine) end
        gather()
        refresh()
    end)
    window:SetScript("OnHide", function(self)
        self:UnregisterAllEvents()
        if ticker then ticker:Cancel() ticker = nil end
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

-- what the network heard is shown a moment later, many messages in one go
if UI.OpenGroup then
    local due
    table.insert(UI.OpenGroup.listeners, function()
        if due or not window or not window:IsShown() then return end
        due = true
        C_Timer.After(1, function()
            due = false
            if window:IsShown() then gather() refresh() end
        end)
    end)
end

F.ROLES, F.GREEN, F.PINK = ROLES, GREEN, PINK
F.words, F.paint, F.stroke, F.push, F.set, F.role = words, paint, stroke, push, set, role
F.plain, F.activity, F.classColor, F.how = plain, activity, classColor, how
function F.listings() return listings end
function F.refresh() refresh() end
function F.regather() if window and window:IsShown() then offset = 0 gather() refresh() end end
function F.chosen() chosen = chosen or {} return chosen end
function F.setCategory(id) category = id end

---------------------------------------------------------------------------
-- Our window is the group finder: its key and the left click on its menu button open ours. The game's window is never
-- shown or hidden from here (that taints its panels): a right click on the menu button, the minimap eye and the Who
-- key reach it through the game's own code. With a gamepad the key and the button stay the game's.
---------------------------------------------------------------------------
-- the pad in use, not merely switched on: the controller module keeps the game's controller support on for keyboard
-- players too, so their pad can be heard
local function padOff()
    return not (MonraGamepad and MonraGamepad.IsGamepadStyle())
end

---------------------------------------------------------------------------
-- The game's smaller window: its Send Message button sends our message too
---------------------------------------------------------------------------
-- the picked row of the game's list, as much of a listing as the message and the button need
local function picked(frame)
    local ok, id = pcall(function()
        local selection = frame.selectionBehavior
        return selection:HasSelection() and selection:GetSelectedElementData()[1].data.resultID
    end)
    local info = ok and id and C_LFGList.GetSearchResultInfo(id)
    if not info or plain(info.isDelisted) then return nil end
    local name, members, ids = plain(info.leaderName), plain(info.numMembers), plain(info.activityIDs)
    local at = ids and ids[1] and activity(ids[1])
    if not (name and members and at) then return nil end
    local leader = leaderOf(id, members) or {}
    local listing = { name = name, members = members, activity = at, own = plain(info.hasSelf),
        class = plain(leader.classFilename) }
    if members == 1 then lone(listing, plain(leader.lfgRoles)) end
    return listing
end

local LABELS = { ask = "Ask to join", invite = "Offer group", whisper = "Send Message" }

local function requestButton(frame)
    local theirs = frame.SendMessageButton
    if not theirs then return end
    local button = push(frame, 140, 36, true, function() end)
    button:SetAllPoints(theirs)
    button:SetFrameLevel(theirs:GetFrameLevel() + 5)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local function update()
        -- with a gamepad the game's button stays: its cursor walks the game's own
        local ours = padOff()
        button:SetShown(ours)
        theirs:SetAlpha(ours and 0 or 1)
        if not ours then return end
        local listing = picked(frame)
        local what, why
        if listing then what, why = action(listing) end
        if what == "ask" and UI.Asked.Since(listing.name) and UI.Asked.Since(listing.name) < ASKED then
            what, why = nil, "Sent"
        end
        -- a full or already asked group can still be written to by hand
        set(button, LABELS[what] or why or LABELS.whisper, listing ~= nil and not listing.own)
    end

    button:SetScript("OnClick", function(_, mouse)
        local listing = picked(frame)
        if not listing then return end
        local what = action(listing)
        -- the right button, and whoever cannot be asked, get an empty line to write in
        local asked = UI.Asked.Since(listing.name)
        if mouse == "RightButton" or not what or what == "whisper" or what == "ask" and asked and asked < ASKED then
            ChatFrameUtil.SendTell(listing.name)
        else
            act(listing) -- as in our window: a lone player is invited too, and only a request to join awaits an answer
        end
        update()
    end)
    button:HookScript("OnEnter", function(self)
        local listing = picked(frame)
        if not listing or not action(listing) or action(listing) == "whisper" then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(message(listing), 1, 0.5, 1, 1, true)
        GameTooltip:AddLine("Right-click: write your own.", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    button:HookScript("OnLeave", function() GameTooltip:Hide() end)
    hooksecurefunc(frame, "UpdateButtonState", update)
    UI.Asked.listeners[#UI.Asked.listeners + 1] = function() if frame:IsShown() then update() end end
    button:RegisterEvent("CVAR_UPDATE")
    button:SetScript("OnEvent", update)
    frame:HookScript("OnShow", update)
    update()
end

UI.Module("skinsocial", function()
    if UI.OpenGroup then UI.OpenGroup.Start() end
    SLASH_MONRAFINDER1 = "/mgf"
    SlashCmdList.MONRAFINDER = function() open() end
    -- another group finder picked in "Who does what": the key and the menu button are left to it
    if UI.Yields and UI.Yields("ui.groupfinder") then return end
    UI.Kit.Keys({ { "TOGGLEGROUPFINDER", "MonraFinderToggle", function() open() end, padOff } })
    local over = UI.Kit.Cover("LFDMicroButton", function() open() end)
    if over then
        if over.SetPassThroughButtons then over:SetPassThroughButtons("RightButton") end
        over:SetShown(padOff())
        over:RegisterEvent("CVAR_UPDATE")
        over:SetScript("OnEvent", function(self) self:SetShown(padOff()) end)
    end
    UI.Skin.When("LFGBrowseFrame", function() requestButton(_G.LFGBrowseFrame) end)
    UI.Skin.When("LFGBrowseFrame", function()
        if shown then return end
        -- their window asked for: ours steps aside
        _G.LFGParentFrame:HookScript("OnShow", function() if window then window:Hide() end end)
        shown = push(_G.LFGBrowseFrame, 96, 26, false, function() open(true) end)
        set(shown, "Large list", true)
        shown:SetPoint("BOTTOM", _G.LFGParentFrame, "BOTTOM", -5, 30)
    end)
end)
