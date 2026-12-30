-- Our own friends, guild, who and group window (with "New look: social windows"). The social and guild keys open it;
-- the guild's settings stay in the game's window, which the micro menu still opens.
-- our own question boxes (Monra - Libraries), never the game's StaticPopup: it taints the game's dialogs
local Popup = MonraPopup or { Dialogs = {}, Show = function()
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("Monra: please update Monra - Libraries.") end
end }
local UI = MonraUI.UI
local Kit, P, Look = UI.Kit, UI.Painted, UI.SocialLook

local window

local function plain(value)
    if UI.Secret(value) then return nil end
    if value == "" then return nil end
    return value
end

local function classColor(name)
    if UI.Secret(name) or not name then return nil end
    local direct = RAID_CLASS_COLORS and RAID_CLASS_COLORS[name]
    if direct then return { direct.r, direct.g, direct.b } end
    for _, names in ipairs({ LOCALIZED_CLASS_NAMES_MALE or {}, LOCALIZED_CLASS_NAMES_FEMALE or {} }) do
        for token, words in pairs(names) do
            if words == name then
                local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]
                return c and { c.r, c.g, c.b }
            end
        end
    end
end

-- "5 days", from how long ago the game says
local function span(years, months, days, hours)
    for _, part in ipairs({ { years, "year" }, { months, "month" }, { days, "day" }, { hours, "hour" } }) do
        if part[1] and part[1] > 0 then
            return ("%d %s%s"):format(part[1], part[2], part[1] > 1 and "s" or "")
        end
    end
    return "less than an hour"
end

local function lastOnline(since)
    if not since or since <= 0 then return "Offline" end
    local hours = math.floor(math.max(0, time() - since) / 3600)
    local days = math.floor(hours / 24)
    return "Last online " .. span(math.floor(days / 365), math.floor(days / 30), days, hours) .. " ago"
end

local function find(page, key)
    for _, who in ipairs(page.items or {}) do
        if not who.header and who.key == key then return who end
    end
end

local function choose(page)
    page.who = find(page, page.picked)
    if page.afterSelect then page.afterSelect(page, page.who) end
    Look.showDrawer(page, page.open and page.who or nil)
end

-- a click picks and opens the drawer; on the picked one again it closes it
local function click(page, who)
    page.open = not (page.open and page.picked == who.key)
    page.picked = who.key
    page.list:Draw()
    choose(page)
end

-- who.tell: the character to write to when the row is named after the person; who.bnet: a Battle.net friend
local function whisper(who)
    window:Hide()
    local tell
    if who.bnet then
        tell = ChatFrameUtil and ChatFrameUtil.SendBNetTell or ChatFrame_SendBNetTell
    else
        tell = ChatFrameUtil and ChatFrameUtil.SendTell or ChatFrame_SendTell
    end
    if tell then tell(who.tell or who.name) end
end

local function invite(who)
    if who.bnet then
        if who.game and BNInviteFriend then BNInviteFriend(who.game) end
        return
    end
    local ask = C_PartyInfo and C_PartyInfo.InviteUnit or InviteUnit
    if ask then ask(who.tell or who.name) end
end

local function myself(who)
    return who.me == true
end

local function reachable(who)
    return who ~= nil and who.online == true and not myself(who) and (who.bnet or who.tell ~= nil or who.name ~= nil)
end

local function onlineFirst(a, b)
    if (a.online and 1 or 0) ~= (b.online and 1 or 0) then return a.online end
    return (a.sort or a.name) < (b.sort or b.name)
end

-- A Battle.net friend as a row. The character is known only while they play World of Warcraft.
local function battleNetFriend(i)
    local account = C_BattleNet.GetFriendAccountInfo(i)
    if not account then return end
    local game = account.gameAccountInfo or {}
    local tag = plain(account.battleTag)
    local name = plain(account.accountName) or (tag and tag:match("^[^#]+"))
    if not name then return end
    local online = plain(game.isOnline) == true
    local character = online and plain(game.clientProgram) == (BNET_CLIENT_WOW or "WoW") and plain(game.characterName)
    local class = character and plain(game.className) or nil
    local level = character and plain(game.characterLevel) or 0
    local area = character and plain(game.areaName) or plain(game.richPresence)
    local where = online and (area or "Battle.net") or lastOnline(plain(account.lastOnlineTime))
    local id = character and plain(game.gameAccountID) or nil
    return { key = "bn" .. tostring(plain(account.bnetAccountID) or i), name = name, sort = tag or name, bnet = true,
        account = plain(account.bnetAccountID), note = plain(account.note),
        online = online, away = not character or plain(account.isAFK) == true or plain(account.isDND) == true,
        color = classColor(class) or Look.BNET, sub = character and ("%s, %d"):format(character, level) or nil,
        where = where, game = id, invite = id ~= nil,
        facts = { { "Character", character }, { "Level", character and ("%d %s"):format(level, class or "") },
            { online and "Where" or "Status", where }, { "Note", plain(account.note) } } }
end

local function characterFriend(i)
    local f = C_FriendList.GetFriendInfoByIndex(i)
    local name = f and plain(f.name)
    if not name then return end
    local online = plain(f.connected) == true
    local class = plain(f.className)
    local about = online and ("%d %s"):format(plain(f.level) or 0, class or "") or nil
    local where = online and plain(f.area) or "Offline"
    return { key = name, name = name, note = plain(f.notes), online = online,
        away = plain(f.afk) == true or plain(f.dnd) == true,
        color = classColor(class), sub = about, where = where, invite = online,
        facts = { { "Level", about }, { online and "Where" or "Status", where }, { "Note", plain(f.notes) } } }
end

local function nameDialog(which, question, act)
    local function run(box)
        local name = box and box:GetText()
        if name and name ~= "" then act(name) end
    end
    Popup.Dialogs[which] = {
        text = question, button1 = ACCEPT or "Accept", button2 = CANCEL or "Cancel", hasEditBox = true,
        OnAccept = function(self) run(self.GetEditBox and self:GetEditBox() or self.editBox) end,
        EditBoxOnEnterPressed = function(self)
            run(self)
            self:GetParent():Hide()
        end,
        EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
        timeout = 0, whileDead = true, hideOnEscape = true,
    }
end
nameDialog("MONRAUI_ADD_FRIEND", "Add a friend - name:", function(name) C_FriendList.AddFriend(name) end)
nameDialog("MONRAUI_INVITE_PLAYER", "Invite to the group - name:", function(name) invite({ name = name }) end)

Popup.Dialogs.MONRAUI_REMOVE_FRIEND = {
    text = "Remove %s from your friends list?", button1 = ACCEPT or "Accept", button2 = CANCEL or "Cancel",
    OnAccept = function(_, data)
        if data and C_FriendList and C_FriendList.RemoveFriend then C_FriendList.RemoveFriend(data) end
    end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

-- a question with a line to type in, opened with what is written now
local function noteDialog(which, question, letters, act)
    local function run(box, data)
        if box and data then act(data, box:GetText() or "") end
    end
    Popup.Dialogs[which] = {
        text = question, button1 = ACCEPT or "Accept", button2 = CANCEL or "Cancel", hasEditBox = true,
        maxLetters = letters,
        OnAccept = function(self, data)
            run(self.GetEditBox and self:GetEditBox() or self.editBox, data)
        end,
        EditBoxOnEnterPressed = function(self, data)
            run(self, data)
            self:GetParent():Hide()
        end,
        EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
        timeout = 0, whileDead = true, hideOnEscape = true,
    }
end

local function askNote(which, name, data, now)
    local popup = Popup.Show(which, name, nil, data)
    local box = popup and (popup.GetEditBox and popup:GetEditBox() or popup.editBox)
    if box and now then box:SetText(now) end
end

noteDialog("MONRAUI_FRIEND_NOTE", "Note about %s:", 48, function(who, words)
    C_FriendList.SetFriendNotes(who.name, words)
end)
noteDialog("MONRAUI_BNET_NOTE", "Note about %s:", 127, function(who, words)
    if BNSetFriendNote and who.account then BNSetFriendNote(who.account, words) end
end)
noteDialog("MONRAUI_PUBLIC_NOTE", "Public note about %s:", 31, function(who, words)
    C_GuildInfo.SetNote(who.guid, words, true)
end)
noteDialog("MONRAUI_OFFICER_NOTE", "Officer note about %s:", 31, function(who, words)
    C_GuildInfo.SetNote(who.guid, words, false)
end)
nameDialog("MONRAUI_IGNORE_PLAYER", "Ignore a player - name:", function(name) C_FriendList.AddIgnore(name) end)

local function editNote(who)
    askNote(who.bnet and "MONRAUI_BNET_NOTE" or "MONRAUI_FRIEND_NOTE", who.name, who, who.note)
end
local function ignore(who) C_FriendList.AddIgnore(who.tell or who.name) end

-- the ignored ones under the button: a click takes a name off the list
local function ignored(page, anchor)
    local entries = { { "Ignore a player...", function() Popup.Show("MONRAUI_IGNORE_PLAYER") end } }
    for i = 1, C_FriendList.GetNumIgnores() or 0 do
        local name = plain(C_FriendList.GetIgnoreName(i))
        if name then
            entries[#entries + 1] = { "Stop ignoring " .. name, function() C_FriendList.DelIgnore(name) end }
        end
    end
    Look.menu(page, anchor, entries)
end

-- the game's own window, for what ours does not do
local function openGames(frame)
    if InCombatLockdown() then return Kit.Say(ERR_NOT_IN_COMBAT or "Not in combat.") end
    if not frame then return end
    if Kit.PadOwnsPanels() then
        -- showing it from here would taint: the next time the game shows it, it stays
        if not Kit.PadLetThrough(frame) then return end
        window:Hide()
        return Kit.Say("Now open it from the game's menu: this time the game's own window stays.")
    end
    window:Hide()
    ShowUIPanel(frame)
end

-- joining, creating and settings of guilds and communities are only in the game's window
local function openCommunities()
    if C_AddOns and C_AddOns.LoadAddOn then C_AddOns.LoadAddOn("Blizzard_Communities") end
    openGames(CommunitiesFrame)
end

-- The pad's menu and the like call the game's functions, not the keys: when one of those has just opened the game's
-- window, ours takes its place.
local function takeOver(frame, key)
    if Kit.Dismiss(frame) then window:FromGame(key) end
end

---------------------------------------------------------------------------
-- What every page shares: title, the two-line list, the drawer and the two buttons at the bottom
---------------------------------------------------------------------------
local PROMPTS = { { key = "A", label = "Select" }, { key = "B", label = "Close" } }

local function head(name, sub)
    window.title:SetText(name)
    window.sub:SetText(sub or "")
end

-- B closes the drawer first, then the window
local function closeDrawer(page)
    if not page.open then return false end
    page.open = false
    choose(page)
    return true
end

local function list(page, top, bottom, actions)
    Look.drawer(page, actions)
    Look.list(page, top, bottom, function(who) click(page, who) end, invite)
end

-- the pair under the list: { label, click }, the right one is the page's main action
local function pair(page, y, left, right)
    local half = (Look.W - 40) / 2
    local a = P.button(page, 14, y, half, 30, left[1], { size = 12, click = function()
        left[2](page.who)
        window:Refresh()
    end })
    local b = P.button(page, Look.W - 14 - half, y, half, 30, right[1], { size = 12, main = true, click = function()
        right[2](page.who)
        window:Refresh()
    end })
    return a, b
end

local function message(who)
    if reachable(who) then whisper(who) end
end

-- "Online" and "Offline" over their names, where the page has both
local function grouped(items)
    local online = 0
    for _, who in ipairs(items) do
        if who.online then online = online + 1 end
    end
    local out = {}
    for i, who in ipairs(items) do
        if i == 1 and online > 0 then out[#out + 1] = { header = "Online  " .. online } end
        if i == online + 1 then out[#out + 1] = { header = "Offline  " .. (#items - online) } end
        out[#out + 1] = who
    end
    return out
end

local function fill(page, items, emptyWords)
    page.items = items
    if not find(page, page.picked) then
        page.picked, page.open = nil, false
        for _, who in ipairs(items) do
            if not who.header then
                page.picked = who.key
                break
            end
        end
    end
    page.list:Set(items)
    page.empty:SetText(#items == 0 and emptyWords or "")
    choose(page)
end

---------------------------------------------------------------------------
-- Friends: the own status and BattleTag, then the list
---------------------------------------------------------------------------
local STATES = {
    { "Available", { 0.35, 0.85, 0.40 }, function() return false, false end },
    { "Away", { 0.94, 0.82, 0.31 }, function() return true, false end },
    { "Busy", { 0.90, 0.33, 0.28 }, function() return false, true end },
}

local function setStatus(afk, dnd)
    local setAFK = C_BattleNet and C_BattleNet.SetAFK or BNSetAFK
    local setDND = C_BattleNet and C_BattleNet.SetDND or BNSetDND
    if not (setAFK and setDND) then return end
    if dnd then return setDND(true) end
    setAFK(afk)
    if not afk then setDND(false) end
end

local function statusBar(page)
    local dot
    local status = P.button(page, 14, 74, 62, 28, "", { mark = "down" })
    dot = Look.img(status, "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask", 14, 9, 10, 10, nil, 1, "ARTWORK")
    status:SetScript("OnClick", function()
        local entries = {}
        for i, state in ipairs(STATES) do
            entries[i] = { state[1], function()
                setStatus(state[3]())
                window:Refresh()
            end, page.state == i }
        end
        Look.menu(page, status, entries)
    end)
    local plate = P.slice(page, "box6.tga", 9, "BACKGROUND", 1)
    P.place(plate, page, 84, 74, Look.W - 98, 28)
    plate:SetVertexColor(0.06, 0.17, 0.30, 0.85)
    local tag = Look.words(page, 13, 84, 81, Look.BNET, false, Look.W - 98, "CENTER")
    function page.status()
        local battleTag, afk, dnd
        if BNGetInfo then
            local _, mine, _, _, isAFK, isDND = BNGetInfo()
            battleTag, afk, dnd = plain(mine), plain(isAFK), plain(isDND)
        end
        page.state = dnd and 3 or afk and 2 or 1
        local c = STATES[page.state][2]
        dot:SetVertexColor(c[1], c[2], c[3])
        status:SetOff(not battleTag)
        tag:SetText(battleTag or "Battle.net is not available")
    end
end

local function friendsSubline()
    local online = C_FriendList.GetNumOnlineFriends and C_FriendList.GetNumOnlineFriends() or 0
    if BNGetNumFriends then
        local _, battleNet = BNGetNumFriends()
        online = online + (battleNet or 0)
    end
    local name = IsInGuild() and GetGuildInfo and GetGuildInfo("player")
    return name and ("<%s> · %d friends online"):format(name, online) or (online .. " friends online")
end

local friends = {
    key = "friends", label = "Friends",
    events = { "FRIENDLIST_UPDATE", "BN_CONNECTED", "BN_DISCONNECTED", "BN_INFO_CHANGED", "BN_FRIEND_INFO_CHANGED",
        "BN_FRIEND_ACCOUNT_ONLINE", "BN_FRIEND_ACCOUNT_OFFLINE", "BN_FRIEND_LIST_SIZE_CHANGED" },
    prompts = PROMPTS, onCancel = closeDrawer,
    build = function(page)
        statusBar(page)
        local top = 112
        if PrivateFriendsListAPI then
            Look.subtabs(page, 106)
            top = 140
        end
        list(page, top, 528, {
            { "Invite to group", invite, function(who) return who.online and (not who.bnet or who.game ~= nil) end },
            -- Battle.net friends are removed in the game's own window only
            { "Edit note", editNote },
            { "Ignore", ignore, function(who) return not who.bnet end },
            { "Remove friend", function(who) Popup.Show("MONRAUI_REMOVE_FRIEND", who.name, nil, who.name) end,
                function(who) return not who.bnet end },
        })
        local _, send = pair(page, 536, { "Add Friend", function() Popup.Show("MONRAUI_ADD_FRIEND") end },
            { "Send Message", message })
        page.afterSelect = function(_, who) send:SetOff(not reachable(who)) end
        local function words(x, said, act)
            local link = CreateFrame("Button", nil, page)
            P.place(link, page, x, 574, 160, 22)
            local label = P.words(link, 11, Look.DIM, false, "CENTER")
            label:SetPoint("CENTER")
            label:SetText(said)
            link:SetScript("OnEnter", function() P.color(label, P.CREAM) end)
            link:SetScript("OnLeave", function() P.color(label, Look.DIM) end)
            link:SetScript("OnClick", act)
        end
        words(14, "Ignored players", function(self) ignored(page, self) end)
        -- Battle.net requests and the rest live only there
        words(Look.W - 174, "Game's friends window", function() openGames(FriendsFrame) end)
    end,
    refresh = function(page)
        head("Social", friendsSubline())
        page.status()
        local items = {}
        for i = 1, C_FriendList.GetNumFriends() or 0 do
            local friend = characterFriend(i)
            if friend then items[#items + 1] = friend end
        end
        if C_BattleNet and C_BattleNet.GetFriendAccountInfo and BNGetNumFriends then
            for i = 1, (BNGetNumFriends()) or 0 do
                -- one entry the client keeps secret must not empty the list
                local ok, friend = pcall(battleNetFriend, i)
                if ok and friend then items[#items + 1] = friend end
            end
        end
        table.sort(items, onlineFirst)
        fill(page, grouped(items), "No friends on your list yet.")
    end,
}

---------------------------------------------------------------------------
-- Guild: the message of the day and the roster
---------------------------------------------------------------------------
local function clubMembers(club)
    local out, online = {}, 0
    if not club then return out, online end
    local offline = Enum.ClubMemberPresence and Enum.ClubMemberPresence.Offline or 3
    local away = Enum.ClubMemberPresence and Enum.ClubMemberPresence.Away or 4
    local busy = Enum.ClubMemberPresence and Enum.ClubMemberPresence.Busy or 5
    local ids = C_Club.GetClubMembers(club)
    if UI.Secret(ids) or not ids then return out, online end
    for _, id in ipairs(ids) do
        local m = C_Club.GetMemberInfo(club, id)
        local name = m and plain(m.name)
        if name then
            local classID = plain(m.classID)
            local class = classID and GetClassInfo and plain(GetClassInfo(classID))
            local presence = plain(m.presence)
            local here = presence ~= nil and presence ~= offline and presence ~= 0
            local level = plain(m.level) or 0
            local rank = plain(m.guildRank)
            local about = ("%d %s"):format(level, class or "")
            local where
            if here then
                where = plain(m.zone)
                online = online + 1
            elseif plain(m.lastOnlineYear) then
                where = "Last online " .. span(m.lastOnlineYear, plain(m.lastOnlineMonth), plain(m.lastOnlineDay),
                    plain(m.lastOnlineHour)) .. " ago"
            else
                where = "Offline"
            end
            local me = plain(m.isSelf) == true
            out[#out + 1] = { guid = plain(m.guid), rankOrder = plain(m.guildRankOrder), publicNote = plain(m.memberNote),
                officerNote = plain(m.officerNote),
                key = name, name = name, online = here, away = presence == away or presence == busy,
                color = classColor(class), level = level, sub = rank and (about .. " · " .. rank) or about,
                where = where, me = me, invite = here and not me,
                facts = { { "Level", about }, { "Rank", rank }, { here and "Where" or "Status", where },
                    { "Note", plain(m.memberNote) }, { "Officer note", plain(m.officerNote) } } }
        end
    end
    table.sort(out, function(a, b)
        if (a.online and 1 or 0) ~= (b.online and 1 or 0) then return a.online end
        if a.level ~= b.level then return a.level > b.level end
        return a.name < b.name
    end)
    return out, online
end

local MEMBER_ACTIONS = {
    { "Invite to group", invite, function(who) return who.online and not myself(who) end },
}

local GUILD_ACTIONS = {
    MEMBER_ACTIONS[1],
    { "Public note", function(who) askNote("MONRAUI_PUBLIC_NOTE", who.name, who, who.publicNote) end,
        function(who)
            return who.guid ~= nil and (who.me or (CanEditPublicNote and CanEditPublicNote())) and true or false
        end },
    { "Officer note", function(who) askNote("MONRAUI_OFFICER_NOTE", who.name, who, who.officerNote) end,
        function(who)
            return who.guid ~= nil and C_GuildInfo and C_GuildInfo.CanEditOfficerNote
                and C_GuildInfo.CanEditOfficerNote() and true or false
        end },
}

-- ranks are counted from the guild master down (1): one acts only on those below oneself
local function myRank()
    local _, _, index = GetGuildInfo("player")
    index = plain(index)
    return index and index + 1
end

local function below(who, steps)
    local mine = myRank()
    return mine ~= nil and who.rankOrder ~= nil and who.rankOrder > mine + (steps or 0)
end

Popup.Dialogs.MONRAUI_GUILD_REMOVE = {
    text = "Remove %s from the guild?", button1 = YES or "Yes", button2 = NO or "No",
    -- by name: the game keeps the call that takes the member's id to itself
    OnAccept = function(_, name) if name then C_GuildInfo.Uninvite(name) end end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

GUILD_ACTIONS[#GUILD_ACTIONS + 1] = { "Promote", function(who) C_GuildInfo.Promote(who.name) end,
    function(who) return CanGuildPromote ~= nil and CanGuildPromote() and below(who, 1) end }
GUILD_ACTIONS[#GUILD_ACTIONS + 1] = { "Demote", function(who) C_GuildInfo.Demote(who.name) end,
    function(who)
        return CanGuildDemote ~= nil and CanGuildDemote() and below(who)
            and who.rankOrder < (GuildControlGetNumRanks() or 0)
    end }
GUILD_ACTIONS[#GUILD_ACTIONS + 1] = { "Remove from guild",
    function(who) Popup.Show("MONRAUI_GUILD_REMOVE", who.name, nil, who.name) end,
    function(who) return CanGuildRemove ~= nil and CanGuildRemove() and below(who) end }

local lastRoster = 0
local function requestGuildRoster()
    if not (C_GuildInfo and C_GuildInfo.GuildRoster) then return end
    local now = GetTime()
    if now - lastRoster >= 15 then
        lastRoster = now
        C_GuildInfo.GuildRoster()
    end
end

local function messageOfTheDay()
    local read = C_GuildInfo and C_GuildInfo.GetMOTD or GetGuildRosterMOTD
    return read and plain(read()) or nil
end

local guild = {
    key = "guild", label = "Guild",
    events = { "GUILD_ROSTER_UPDATE", "GUILD_MOTD", "CLUB_MEMBER_UPDATED", "CLUB_MEMBER_PRESENCE_UPDATED" },
    prompts = PROMPTS, onCancel = closeDrawer,
    build = function(page)
        Look.ground(page, 14, 74, Look.W - 28, 44)
        Look.words(page, 10, 26, 80, Look.DIM):SetText("Message of the day")
        page.motd = Look.words(page, 12, 26, 96, P.TEXT, false, Look.W - 52)
        -- a long one is cut short; the whole of it under the mouse
        local hover = CreateFrame("Frame", nil, page)
        P.place(hover, page, 14, 74, Look.W - 28, 44)
        hover:EnableMouse(true)
        hover:SetScript("OnEnter", function(self)
            if not page.message then return end
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(page.message, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        hover:SetScript("OnLeave", GameTooltip_Hide)
        list(page, 124, 562, GUILD_ACTIONS)
        local _, send = pair(page, 572, { "Guild finder, settings", openCommunities }, { "Send Message", message })
        page.afterSelect = function(_, who) send:SetOff(not reachable(who)) end
        page:HookScript("OnShow", requestGuildRoster)
    end,
    refresh = function(page)
        local club = C_Club and C_Club.GetGuildClubId and C_Club.GetGuildClubId()
        local members, online = clubMembers(club)
        local name = IsInGuild() and GetGuildInfo and GetGuildInfo("player")
        head("Guild", name and ("<%s> · %d of %d online"):format(name, online, #members) or nil)
        page.message = messageOfTheDay()
        page.motd:SetText(page.message or "No message today.")
        fill(page, grouped(members), IsInGuild() and "The roster is on its way." or "You are not in a guild.")
    end,
}

---------------------------------------------------------------------------
-- Communities: the ones you are in, their chat and their members
---------------------------------------------------------------------------
local HISTORY = 60
local asked = {} -- streams whose older messages were already requested

local function communities()
    local out = {}
    local list = C_Club and C_Club.GetSubscribedClubs and C_Club.GetSubscribedClubs()
    if UI.Secret(list) or not list then return out end
    local guildType = Enum.ClubType and Enum.ClubType.Guild or 2
    for _, club in ipairs(list) do
        local id, name = plain(club.clubId), plain(club.name)
        if id and name and plain(club.clubType) ~= guildType then out[#out + 1] = { id = id, name = name } end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

local function channels(club)
    local out = {}
    local list = club and C_Club.GetStreams(club)
    if UI.Secret(list) or not list then return out end
    for _, stream in ipairs(list) do
        local id, name = plain(stream.streamId), plain(stream.name)
        if id then out[#out + 1] = { id = id, name = name or "Chat" } end
    end
    return out
end

-- the entry with the chosen id, or the first one; `step` moves on to the next
local function pick(list, id, step)
    local at = 1
    for i, entry in ipairs(list) do
        if entry.id == id then at = i end
    end
    return list[(at - 1 + (step or 0)) % math.max(1, #list) + 1]
end

local function blur(page)
    if page.focus and C_Club.UnfocusStream then C_Club.UnfocusStream(page.focus[1], page.focus[2]) end
    page.focus = nil
end

-- the game only sends a stream's messages while it is focused
local function focus(page, club, stream)
    if page.focus and page.focus[1] == club and page.focus[2] == stream then return end
    blur(page)
    if C_Club.FocusStream then C_Club.FocusStream(club, stream) end
    if C_Club.SetClubPresenceSubscription then C_Club.SetClubPresenceSubscription(club) end
    page.focus = { club, stream }
end

local function leave(page)
    page.input:ClearFocus()
    blur(page)
    if C_Club.ClearClubPresenceSubscription then C_Club.ClearClubPresenceSubscription() end
end

local function history(club, stream)
    local ranges = C_Club.GetMessageRanges(club, stream)
    if UI.Secret(ranges) or not ranges or #ranges == 0 then
        local key = tostring(club) .. ":" .. tostring(stream)
        if not asked[key] then
            asked[key] = true
            C_Club.RequestMoreMessagesBefore(club, stream, nil, HISTORY)
        end
        return {}
    end
    return C_Club.GetMessagesBefore(club, stream, ranges[#ranges].newestMessageId, HISTORY) or {}
end

-- which message a line is, so the same one is found again after its words were edited
local function messageKey(message)
    local id = message.messageId
    local epoch, position = id and plain(id.epoch), id and plain(id.position)
    return epoch and (epoch .. ":" .. (position or 0))
end

-- Member and presence events refresh the page too: the log is only rewritten when what it shows has changed,
-- or a player reading older lines would be thrown to the bottom. Keys hold readable values only.
local function writeChat(log, stream, messages)
    local lines, keys = {}, {}
    for _, message in ipairs(messages) do
        local words = not message.destroyed and plain(message.content)
        if words then
            local author = message.author or {}
            local classID = plain(author.classID)
            local token = classID and GetClassInfo and select(2, GetClassInfo(classID))
            local c = token and RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]
            local when = message.messageId and plain(message.messageId.epoch)
            local line = ("|cff8a8d96%s|r |c%s%s|r: %s"):format(when and date("%H:%M", when / 1000000) or "",
                c and c.colorStr or "ffffffff", plain(author.name) or "?", words)
            lines[#lines + 1], keys[#keys + 1] = line, messageKey(message) or line
        end
    end
    local shown = tostring(stream) .. "\n" .. table.concat(lines, "\n")
    if log.shown == shown then return end
    -- scrolled up: the offset counts from the newest line, so the line at the foot is looked up again
    local offset = log.stream == stream and log.GetScrollOffset and log:GetScrollOffset() or 0
    local foot = offset > 0 and log.keys[#log.keys - offset]
    log.shown, log.stream, log.keys = shown, stream, keys
    log:Clear()
    for _, line in ipairs(lines) do log:AddMessage(line) end
    if offset == 0 then return end
    for i = #keys, 1, -1 do
        if keys[i] == foot then
            offset = #keys - i
            break
        end
    end
    log:SetScrollOffset(offset)
end

local function chatBox(page)
    local log = CreateFrame("ScrollingMessageFrame", nil, page)
    P.place(log, page, 26, 120, Look.W - 52, 398)
    log:SetFont(STANDARD_TEXT_FONT, 13, "")
    log:SetJustifyH("LEFT")
    log:SetFading(false)
    log:SetMaxLines(HISTORY)
    log:SetSpacing(2)
    log:EnableMouseWheel(true)
    log:SetScript("OnMouseWheel", function(self, delta)
        if delta > 0 then self:ScrollUp() else self:ScrollDown() end
    end)
    log:SetHyperlinksEnabled(true)
    log:SetScript("OnHyperlinkClick", function(_, link, words, button) SetItemRef(link, words, button) end)
    page.log = log
end

local function send(page)
    local words = page.input:GetText()
    -- the game takes no messages just now: the words stay in the box
    if C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then return end
    if words ~= "" and page.focus then C_Club.SendMessage(page.focus[1], page.focus[2], words) end
    page.input:SetText("")
    page.input:ClearFocus()
end

-- the button that names the choice, with the others under it
local function chooser(page, x, width, entries)
    local button = P.button(page, x, 74, width, 30, "", { size = 12, mark = "down" })
    button.words:SetWidth(width - 30)
    button:SetScript("OnClick", function() Look.menu(page, button, entries()) end)
    return button
end

local communitiesPage = {
    key = "communities", label = "Communities",
    events = { "INITIAL_CLUBS_LOADED", "CLUB_ADDED", "CLUB_REMOVED", "CLUB_STREAMS_LOADED", "CLUB_MESSAGE_ADDED",
        "CLUB_MESSAGE_HISTORY_RECEIVED", "CLUB_MEMBER_UPDATED", "CLUB_MEMBER_PRESENCE_UPDATED" },
    prompts = PROMPTS, onCancel = closeDrawer,
    build = function(page)
        list(page, 112, 526, MEMBER_ACTIONS)
        chatBox(page)
        page.input = Look.field(page, 14, 532, Look.W - 28, "Write a message...", function() send(page) end)
        local manage, main = pair(page, 572, { "Join or manage", openCommunities }, { "Send", function(who)
            if page.chat then send(page) else message(who) end
        end })
        page.afterSelect = function(_, who)
            main:SetLabel(page.chat and "Send" or "Send Message")
            main:SetOff(not page.chat and not reachable(who))
        end
        -- also when another tab takes its place; the next refresh focuses the stream again
        page:HookScript("OnHide", leave)
        page.showChat = true
        page.clubButton = chooser(page, 14, 186, function()
            local entries = {}
            for i, club in ipairs(communities()) do
                entries[i] = { club.name, function()
                    page.club, page.stream, page.picked, page.open = club.id, nil, nil, false
                    window:Refresh()
                end, club.id == page.club }
            end
            return entries
        end)
        page.streamButton = chooser(page, 206, 106, function()
            local entries = {}
            for i, stream in ipairs(channels(page.club)) do
                entries[i] = { "# " .. stream.name, function()
                    page.stream = stream.id
                    window:Refresh()
                end, stream.id == page.stream }
            end
            return entries
        end)
        page.viewButton = P.button(page, 318, 74, Look.W - 332, 30, "", { size = 12, click = function()
            page.showChat, page.open = not page.showChat, false
            window:Refresh()
        end })
    end,
    refresh = function(page)
        local club = pick(communities(), page.club)
        page.club = club and club.id
        local stream = club and pick(channels(club.id), page.stream)
        page.stream = stream and stream.id
        page.chat = stream and page.showChat and true or false
        local chat = page.chat
        local members, online = clubMembers(page.club)
        head("Communities", club and ("%s · %d online"):format(club.name, online) or nil)
        page.clubButton:SetLabel(club and club.name or "No community")
        page.clubButton:SetOff(not club)
        page.streamButton:SetLabel(stream and ("# " .. stream.name) or "")
        page.streamButton:SetShown(stream ~= nil)
        page.viewButton:SetLabel(page.showChat and "Members" or "Chat")
        page.viewButton:SetShown(club ~= nil)
        fill(page, chat and {} or grouped(members),
            club and "The members are on their way." or "You are in no community yet.")
        page.list:SetShown(not chat)
        page.log:SetShown(chat)
        page.input:SetShown(chat)
        page.input.line:SetShown(chat)
        if not chat then return end
        page.empty:SetText("")
        if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
            page.log.shown = nil
            page.log:Clear()
            page.log:AddMessage("The game hides chat during this encounter.")
            return
        end
        focus(page, page.club, page.stream)
        writeChat(page.log, page.club .. ":" .. page.stream, history(page.club, page.stream))
    end,
}

---------------------------------------------------------------------------
-- Who: a search of the game's who list
---------------------------------------------------------------------------
local whoPage = {
    key = "who", label = "Who", events = { "WHO_LIST_UPDATE" },
    prompts = PROMPTS, onCancel = closeDrawer,
    build = function(page)
        local function search()
            if C_FriendList.SetWhoToUi then C_FriendList.SetWhoToUi(true) end
            C_FriendList.SendWho(page.box:GetText(), Enum.SocialWhoOrigin and Enum.SocialWhoOrigin.Social)
            page.box:ClearFocus()
        end
        page.box = Look.field(page, 14, 74, Look.W - 130, "Name, zone or class", search)
        P.button(page, Look.W - 108, 74, 94, 30, "Search", { size = 12, main = true, click = search })
        list(page, 112, 562, { { "Invite to group", invite }, { "Ignore", ignore } })
        local add, talk = pair(page, 572, { "Add to friends", function(who)
            if who then C_FriendList.AddFriend(who.name) end
        end }, { "Send Message", message })
        page.afterSelect = function(_, who)
            add:SetOff(not who)
            talk:SetOff(not reachable(who))
        end
    end,
    refresh = function(page)
        local items = {}
        for i = 1, C_FriendList.GetNumWhoResults() or 0 do
            local w = C_FriendList.GetWhoInfo(i)
            local name = w and plain(w.fullName)
            if name then
                local guildName = plain(w.fullGuildName)
                local class = plain(w.classStr)
                local about = ("%d %s"):format(plain(w.level) or 0, class or "")
                items[#items + 1] = { key = name, name = name, online = true, color = classColor(class), sub = about,
                    where = plain(w.area), right = guildName and ("<" .. guildName .. ">") or nil, invite = true,
                    facts = { { "Level", about }, { "Race", plain(w.raceStr) }, { "Guild", guildName },
                        { "Where", plain(w.area) } } }
            end
        end
        head("Who", #items > 0 and (#items .. " players found") or nil)
        fill(page, items, "Type a name, zone or class and search.")
    end,
    hidden = function(page)
        page.box:ClearFocus()
        if C_FriendList.SetWhoToUi then C_FriendList.SetWhoToUi(false) end
    end,
}

---------------------------------------------------------------------------
-- The group you are in: party or raid
---------------------------------------------------------------------------
local function member(name, class, classToken, level, online, zone, role, me, unit)
    local about = ("%d %s"):format(level, class or "")
    return { key = name, name = name, online = online, unit = unit, color = classColor(classToken or class),
        sub = role and (about .. " · " .. role) or about, where = online and zone or "Offline", me = me,
        facts = { { "Level", about }, { "Role", role }, { "Where", online and zone or "Offline" } } }
end

local function partyMembers()
    local out = {}
    local zone = GetRealZoneText and plain(GetRealZoneText()) or nil
    for i = 0, GetNumSubgroupMembers() do
        local unit = i == 0 and "player" or "party" .. i
        local name = plain(GetUnitName(unit, true))
        if name then
            local class, token = UnitClass(unit)
            local role = plain(UnitIsGroupLeader(unit)) == true and "leader" or nil
            -- where the others are is not told to an addon; the player's own zone is
            out[#out + 1] = member(name, plain(class), plain(token), plain(UnitLevel(unit)) or 0,
                i == 0 or plain(UnitIsConnected(unit)) == true, i == 0 and zone or "", role, i == 0,
                unit)
        end
    end
    return out, ("Party · %d players"):format(#out)
end

local groupPage = {
    key = "group", label = "Group", events = { "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED",
        "PLAYER_ROLES_ASSIGNED", "PARTY_LOOT_METHOD_CHANGED", "UPDATE_INSTANCE_INFO" },
    prompts = PROMPTS, onCancel = closeDrawer,
    build = function(page)
        local Raid = UI.SocialRaid
        list(page, 74, 524, Raid.Actions(page,
            { { "Whisper", message, function(who) return reachable(who) end } }))
        page.secure = Raid.Secure(page)
        local third = (Look.W - 40) / 3
        local function button(i, label, click)
            return P.button(page, 14 + (i - 1) * (third + 6), 532, third, 30, label, { size = 12, click = click })
        end
        page.ready = button(1, "Ready check", function()
            local check = C_PartyInfo and C_PartyInfo.DoReadyCheck or DoReadyCheck
            if check then check() end
        end)
        page.poll = button(2, "Role check", function()
            if InitiateRolePoll then InitiateRolePoll() end
        end)
        local tools
        tools = button(3, "Group tools", function() Raid.Tools(page, tools) end)
        page.leave = pair(page, 572, { "Leave Group", function()
            if C_PartyInfo and C_PartyInfo.LeaveParty then C_PartyInfo.LeaveParty() end
        end }, { "Invite...", function() Popup.Show("MONRAUI_INVITE_PLAYER") end })
        -- the saved instances are asked for ahead of the menu that lists them
        page:HookScript("OnShow", function() if RequestRaidInfo then RequestRaidInfo() end end)
    end,
    refresh = function(page)
        page.secure.Uncover() -- the buttons may move to other places
        local items, sub = {}, "You are not in a group"
        if IsInRaid() then
            items, sub = UI.SocialRaid.Members(classColor)
        elseif IsInGroup() then
            items, sub = partyMembers()
        end
        head("Group", sub)
        local inGroup = IsInGroup() and true or false
        local leads = inGroup and UI.SocialRaid.Leads()
        page.ready:SetOff(not leads)
        page.poll:SetOff(not (leads and InitiateRolePoll))
        page.leave:SetOff(not inGroup)
        fill(page, items, "You are not in a group.")
    end,
}

---------------------------------------------------------------------------
-- The list of the Private Friends List addon, when it is installed
---------------------------------------------------------------------------
local STATUS = { online = true, afk = true, dnd = true, silent = true }

local privatePage = {
    key = "private", label = "Private", events = { "BN_INFO_CHANGED" },
    prompts = PROMPTS, onCancel = closeDrawer,
    build = function(page)
        statusBar(page)
        Look.subtabs(page, 106)
        list(page, 140, 562, { { "Invite to group", invite, function(who) return who.invite end } })
        local _, talk = pair(page, 572, { "Manage the list", function()
            window:Hide()
            PrivateFriendsListAPI.Show()
        end }, { "Send Message", function(who)
            if who and who.online and who.tell then whisper(who) end
        end })
        page.afterSelect = function(_, who) talk:SetOff(not (who and who.online and who.tell)) end
    end,
    refresh = function(page)
        page.status()
        local items = {}
        for _, entry in ipairs(PrivateFriendsListAPI.Rows() or {}) do
            local char = entry.char
            local online = STATUS[entry.status] == true
            local classToken = char and plain(char.class)
            local class = classToken and (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[classToken])
            local name = plain(entry.name)
            if name then
                local character = char and plain(char.name)
                local level = char and plain(char.level) or 0
                local where = online and char and plain(char.zone) or (online and "Online" or "Offline")
                items[#items + 1] = { key = entry.key, name = name, online = online, away = entry.status ~= "online",
                    color = classColor(classToken), tell = character,
                    sub = character and ("%s, %d"):format(character, level) or nil, where = where,
                    invite = online and character ~= nil,
                    facts = { { "Character", character },
                        { "Level", character and ("%d %s"):format(level, class or "") },
                        { online and "Where" or "Status", where }, { "Note", plain(entry.note) } } }
            end
        end
        table.sort(items, onlineFirst)
        local online = 0
        for _, who in ipairs(items) do
            if who.online then online = online + 1 end
        end
        head("Private list", ("%d of %d online"):format(online, #items))
        fill(page, grouped(items), "Nobody on your private list yet.")
    end,
}

UI.Module("skinsocial", function()
    if window then return end
    local pages = { friends, guild, communitiesPage, whoPage, groupPage }
    if PrivateFriendsListAPI then table.insert(pages, 2, privatePage) end
    window = Kit.Window({ name = "MonraSocialFrame", pages = pages, width = Look.W, height = Look.H, foot = Look.FOOT,
        dress = Look.dress })
    UI.socialWindow = window
    -- the character friend list is only as fresh as the last time it was asked for
    window:HookScript("OnShow", function()
        if C_FriendList.ShowFriends then C_FriendList.ShowFriends() end
    end)
    if PrivateFriendsListAPI then
        PrivateFriendsListAPI.OnChange(function() window:Refresh() end)
    end
    Kit.Keys({
        { "TOGGLESOCIAL", "MonraSocialToggle", function() window:Toggle("friends") end },
        { "TOGGLEFRIENDSTAB", "MonraFriendsToggle", function() window:Toggle("friends") end },
        { "TOGGLEGUILDTAB", "MonraGuildToggle", function() window:Toggle(IsInGuild() and "guild" or "communities") end },
    })
    local function guildKey() return IsInGuild() and "guild" or "communities" end
    -- with the controller the game's windows are swapped for ours as the game shows them
    Kit.PadSwap("FriendsFrame", function() window:FromGame("friends") end)
    Kit.PadSwap("SocialUIFrame", function() window:FromGame("friends") end)
    Kit.PadSwap("CommunitiesFrame", function() window:FromGame(guildKey()) end)
    Kit.Cover("GuildMicroButton", function() window:Toggle(guildKey()) end)
    -- a client without one of these must not stop the rest of the setup
    if ToggleGuildFrame then
        hooksecurefunc("ToggleGuildFrame", function() takeOver(CommunitiesFrame, guildKey()) end)
    end
    if ToggleFriendsFrame then
        hooksecurefunc("ToggleFriendsFrame", function(tab)
            -- the raid and quick join tabs stay the game's
            local key = (tab == nil or tab == FRIEND_TAB_FRIENDS) and "friends" or (tab == FRIEND_TAB_WHO and "who")
            if not key then return end
            takeOver(FriendsFrame, key)
            takeOver(SocialUIFrame, key)
        end)
    end
end)
