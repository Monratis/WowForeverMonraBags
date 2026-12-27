-- Our own friends, guild, who and group window (with "New look: social windows"). The social and guild keys open it;
-- the guild's settings stay in the game's window, which the micro menu still opens.
-- our own question boxes (Monra - Libraries), never the game's StaticPopup: it taints the game's dialogs
local Popup = MonraPopup or { Dialogs = {}, Show = function()
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("Monra: please update Monra - Libraries.") end
end }
local UI = MonraUI.UI
local Kit = UI.Kit
local text, color, tex = Kit.Text, Kit.Color, Kit.Tex
local GOLD, TEXT, MUTED, DIM = Kit.GOLD, Kit.TEXT, Kit.MUTED, Kit.DIM

local window
local ROWS, ROW_H = 20, 24
local SIDE_X, SIDE_W = 622, 274

local function plain(value)
    if UI.Secret(value) then return nil end
    if value == "" then return nil end
    return value
end

local function classColor(name)
    if UI.Secret(name) or not name then return nil end
    local direct = RAID_CLASS_COLORS and RAID_CLASS_COLORS[name]
    if direct then return { direct.r, direct.g, direct.b } end
    for token, words in pairs(LOCALIZED_CLASS_NAMES_MALE or {}) do
        if words == name then
            local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]
            return c and { c.r, c.g, c.b }
        end
    end
    for token, words in pairs(LOCALIZED_CLASS_NAMES_FEMALE or {}) do
        if words == name then
            local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]
            return c and { c.r, c.g, c.b }
        end
    end
end

local function arrange(page)
    local y = -134 - math.min(200, page.body:GetStringHeight()) - 16
    for _, button in ipairs(page.buttons) do
        if button:IsShown() then
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", SIDE_X - 2, y)
            y = y - 32
        end
    end
end

local function showDetails(page, chosen)
    page.head:SetText(chosen and chosen.name or "")
    local body = ""
    if chosen then
        local facts = {}
        local function say(label, value)
            if value and value ~= "" then facts[#facts + 1] = "|cff8a8d96" .. label .. "|r\n" .. value end
        end
        say("Character", chosen.info)
        say(chosen.online and "Where" or "Status", chosen.online and chosen.zone or (not chosen.online and "Offline"))
        say("Note", chosen.note)
        body = table.concat(facts, "\n\n")
    end
    page.body:SetText(body)
    for _, button in ipairs(page.buttons) do button:SetShown(button.always or chosen ~= nil) end
    if page.afterSelect then page.afterSelect(page, chosen) end
    arrange(page)
end

local function redrawSelection(page)
    local chosen
    for _, who in ipairs(page.items or {}) do
        if (who.key or who.name) == page.picked then
            chosen = who
            break
        end
    end
    page.who = chosen
    page.list:Draw()
    showDetails(page, chosen)
end

-- `top`: room left above the list for a page's own controls
local function column(page, top)
    top = top or 0
    Kit.Panel(page, 14, -92, 584, 494)
    Kit.Panel(page, 610, -92, 294, 494)
    page.head = Kit.Heading(page, SIDE_X - 4, -100, SIDE_W + 4, "")
    page.body = Kit.Paragraph(page, 12, SIDE_W - 8)
    page.body:SetPoint("TOPLEFT", SIDE_X, -134)
    page.body:SetHeight(200)
    page.empty = text(page, 13, MUTED, "CENTER")
    page.empty:SetPoint("CENTER", page, "TOPLEFT", 306, -260)
    page.list = Kit.List(page, { x = 22, y = -100 - top, width = 560, rows = ROWS - math.ceil(top / ROW_H), height = ROW_H,
        build = function(row)
            row.pick = Kit.Picked(row)
            -- "Online" and "Offline" over their names
            row.group = text(row, 12, GOLD)
            row.group:SetPoint("LEFT", 8, -2)
            row.rule = tex(row, "ARTWORK", 0, GOLD[1], GOLD[2], GOLD[3], 0.30)
            row.rule:SetPoint("LEFT", row.group, "RIGHT", 8, 0)
            row.rule:SetPoint("RIGHT", -8, 0)
            row.rule:SetHeight(1)
            row.dot = tex(row, "ARTWORK", 0)
            row.dot:SetSize(7, 7)
            row.dot:SetPoint("LEFT", 9, 0)
            row.name = text(row, 13, TEXT)
            row.name:SetPoint("LEFT", 24, 0)
            row.name:SetWidth(160)
            row.info = text(row, 11, MUTED)
            row.info:SetPoint("LEFT", 190, 0)
            row.info:SetWidth(248)
            row.zone = text(row, 11, MUTED, "RIGHT")
            row.zone:SetPoint("RIGHT", -8, 0)
            row.zone:SetWidth(114)
        end,
        draw = function(row, who)
            row.group:SetText(who.header or "")
            row.rule:SetShown(who.header ~= nil)
            row.band:SetShown(who.header == nil)
            row.dot:SetShown(who.header == nil)
            row:EnableMouse(who.header == nil)
            row.padSkip = who.header ~= nil
            if who.header then
                row.name:SetText("")
                row.info:SetText("")
                row.zone:SetText("")
                row.pick:SetShown(false)
                return
            end
            row.dot:SetColorTexture(who.online and 0.35 or 0.4, who.online and 0.85 or 0.4, who.online and 0.4 or 0.42, 1)
            row.name:SetText(who.name)
            color(row.name, who.online and (classColor(who.classToken or who.class) or TEXT) or DIM)
            row.info:SetText(who.info or "")
            row.zone:SetText(who.online and (who.zone or "") or "")
            row.pick:SetShown(page.picked == (who.key or who.name))
        end,
        click = function(who)
            if who.header then return end
            page.picked = who.key or who.name
            redrawSelection(page)
        end })
    page.lists[1] = page.list
end

local function buttons(page, list)
    page.buttons = {}
    for i, entry in ipairs(list) do
        local button = Kit.Button(page, entry[1], SIDE_W, function()
            if entry[3] or page.who then entry[2](page.who) end
            window:Refresh()
        end)
        button.always = entry[3]
        page.buttons[i] = button
    end
end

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
    local chosen
    for _, who in ipairs(items) do
        if (who.key or who.name) == page.picked then chosen = who end
    end
    chosen = chosen or items[1]
    page.who, page.picked = chosen, chosen and (chosen.key or chosen.name)
    -- the who list comes as searched, all online: groups only where there are both
    local sorted = true
    for i = 2, #items do
        if items[i].online and not items[i - 1].online then sorted = false end
    end
    page.list:Set(sorted and grouped(items) or items)
    page.empty:SetText(#items == 0 and emptyWords or "")
    showDetails(page, chosen)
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
    local info = ""
    if character then
        info = ("%s · level %d %s"):format(character, plain(game.characterLevel) or 0, class or "")
    elseif online then
        info = "Battle.net"
    end
    return { key = "bn" .. tostring(plain(account.bnetAccountID) or i), name = name, sort = tag or name, bnet = true,
        online = online, class = class, info = info, note = plain(account.note),
        zone = character and plain(game.areaName) or plain(game.richPresence),
        game = character and plain(game.gameAccountID) or nil }
end

Popup.Dialogs.MONRAUI_ADD_FRIEND = {
    text = "Add a friend - name:", button1 = ACCEPT or "Accept", button2 = CANCEL or "Cancel", hasEditBox = true,
    OnAccept = function(self)
        local box = self.GetEditBox and self:GetEditBox() or self.editBox
        local name = box and box:GetText()
        if name and name ~= "" then C_FriendList.AddFriend(name) end
    end,
    EditBoxOnEnterPressed = function(self)
        local parent = self:GetParent()
        local name = self:GetText()
        if name and name ~= "" then C_FriendList.AddFriend(name) end
        parent:Hide()
    end,
    EditBoxOnEscapePressed = function(self)
        self:GetParent():Hide()
    end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

Popup.Dialogs.MONRAUI_REMOVE_FRIEND = {
    text = "Remove %s from your friends list?", button1 = ACCEPT or "Accept", button2 = CANCEL or "Cancel",
    OnAccept = function(_, data)
        if data and C_FriendList and C_FriendList.RemoveFriend then C_FriendList.RemoveFriend(data) end
    end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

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
    if Kit.Dismiss(frame) then window:Toggle(key) end
end

local friends = {
    key = "friends", label = "Friends",
    events = { "FRIENDLIST_UPDATE", "BN_CONNECTED", "BN_DISCONNECTED", "BN_FRIEND_INFO_CHANGED",
        "BN_FRIEND_ACCOUNT_ONLINE", "BN_FRIEND_ACCOUNT_OFFLINE", "BN_FRIEND_LIST_SIZE_CHANGED" },
    prompts = { { key = "A", label = "Select" }, { key = "B", label = "Close" } },
    build = function(page)
        column(page)
        buttons(page, {
            { "Whisper", whisper },
            { "Invite to group", invite },
            { "Remove friend", function(who)
                if who and who.name then Popup.Show("MONRAUI_REMOVE_FRIEND", who.name, nil, who.name) end
            end },
            { "Add a friend", function() Popup.Show("MONRAUI_ADD_FRIEND") end, true },
            -- ignore list, Battle.net requests and the rest live only there
            { "Game's friends window", function() openGames(FriendsFrame) end, true },
        })
        page.afterSelect = function(p, who)
            if who and who.bnet then
                p.buttons[2]:SetShown(who.game ~= nil)
                p.buttons[3]:Hide() -- Battle.net friends are removed in the game's own window only
            end
        end
    end,
    refresh = function(page)
        local items = {}
        for i = 1, C_FriendList.GetNumFriends() or 0 do
            local f = C_FriendList.GetFriendInfoByIndex(i)
            local name = f and plain(f.name)
            if name then
                local online = plain(f.connected) == true
                local class = plain(f.className)
                local level = plain(f.level) or 0
                items[#items + 1] = { name = name, online = online, class = class, zone = plain(f.area),
                    note = plain(f.notes),
                    info = online and ("Level %d %s"):format(level, class or "") or "" }
            end
        end
        if C_BattleNet and C_BattleNet.GetFriendAccountInfo and BNGetNumFriends then
            for i = 1, (BNGetNumFriends()) or 0 do
                -- one entry the client keeps secret must not empty the list
                local ok, friend = pcall(battleNetFriend, i)
                if ok and friend then items[#items + 1] = friend end
            end
        end
        table.sort(items, onlineFirst)
        fill(page, items, "No friends on your list yet.")
    end,
}

local function clubMembers(club)
    local out = {}
    if not club then return out end
    local offline = Enum.ClubMemberPresence and Enum.ClubMemberPresence.Offline or 3
    local ids = C_Club.GetClubMembers(club)
    if UI.Secret(ids) or not ids then return out end
    for _, id in ipairs(ids) do
        local m = C_Club.GetMemberInfo(club, id)
        local name = m and plain(m.name)
        if name then
            local classID = plain(m.classID)
            local class = classID and GetClassInfo and plain(GetClassInfo(classID))
            local presence = plain(m.presence)
            local level = plain(m.level) or 0
            local rank = plain(m.guildRank)
            out[#out + 1] = { name = name, online = presence ~= nil and presence ~= offline and presence ~= 0,
                class = class, zone = plain(m.zone), note = plain(m.memberNote), level = level,
                info = ("Level %d %s%s"):format(level, class or "", rank and (" · " .. rank) or "") }
        end
    end
    table.sort(out, function(a, b)
        if (a.online and 1 or 0) ~= (b.online and 1 or 0) then return a.online end
        if a.level ~= b.level then return a.level > b.level end
        return a.name < b.name
    end)
    return out
end

local lastRoster = 0
local function requestGuildRoster()
    if not (C_GuildInfo and C_GuildInfo.GuildRoster) then return end
    local now = GetTime()
    if now - lastRoster >= 15 then
        lastRoster = now
        C_GuildInfo.GuildRoster()
    end
end

local guild = {
    key = "guild", label = "Guild", events = { "GUILD_ROSTER_UPDATE", "CLUB_MEMBER_UPDATED", "CLUB_MEMBER_PRESENCE_UPDATED" },
    prompts = { { key = "A", label = "Select" }, { key = "B", label = "Close" } },
    build = function(page)
        column(page)
        buttons(page, { { "Whisper", whisper }, { "Invite to group", invite },
            { "Guild finder and settings", openCommunities, true } })
        page:HookScript("OnShow", requestGuildRoster)
    end,
    refresh = function(page)
        local club = C_Club and C_Club.GetGuildClubId and C_Club.GetGuildClubId()
        fill(page, clubMembers(club), IsInGuild() and "The roster is on its way." or "You are not in a guild.")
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
    log:SetPoint("TOPLEFT", 24, -134)
    log:SetSize(556, 406)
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

    local box = CreateFrame("EditBox", nil, page)
    box:SetSize(560, 28)
    box:SetPoint("TOPLEFT", 22, -548)
    box:SetAutoFocus(false)
    box:SetFont(STANDARD_TEXT_FONT, 13, "")
    box:SetTextInsets(8, 8, 0, 0)
    box:SetMaxLetters(255)
    local back = tex(box, "BACKGROUND", 0, 0, 0, 0, 0.6)
    back:SetAllPoints()
    Kit.Lines(box, GOLD[1], GOLD[2], GOLD[3], 0.4)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    box:SetScript("OnEnterPressed", function(self)
        local words = self:GetText()
        if words ~= "" and page.focus then C_Club.SendMessage(page.focus[1], page.focus[2], words) end
        self:SetText("")
        self:ClearFocus()
    end)
    page.input = box
end

local communitiesPage = {
    key = "communities", label = "Communities",
    events = { "INITIAL_CLUBS_LOADED", "CLUB_ADDED", "CLUB_REMOVED", "CLUB_STREAMS_LOADED", "CLUB_MESSAGE_ADDED",
        "CLUB_MESSAGE_HISTORY_RECEIVED", "CLUB_MEMBER_UPDATED", "CLUB_MEMBER_PRESENCE_UPDATED" },
    prompts = { { key = "A", label = "Select" }, { key = "B", label = "Close" } },
    build = function(page)
        column(page, 34)
        buttons(page, { { "Whisper", whisper }, { "Invite to group", invite },
            { "Join or manage", openCommunities, true } })
        chatBox(page)
        -- also when another tab takes its place; the next refresh focuses the stream again
        page:HookScript("OnHide", leave)
        page.showChat = true
        page.clubButton = Kit.Button(page, "", 230, function()
            local club = pick(communities(), page.club, 1)
            page.club, page.stream, page.picked = club and club.id, nil, nil
            window:Refresh()
        end)
        page.clubButton:SetPoint("TOPLEFT", 22, -100)
        page.streamButton = Kit.Button(page, "", 180, function()
            local stream = pick(channels(page.club), page.stream, 1)
            page.stream = stream and stream.id
            window:Refresh()
        end)
        page.streamButton:SetPoint("TOPLEFT", 258, -100)
        page.viewButton = Kit.Button(page, "", 138, function()
            page.showChat = not page.showChat
            window:Refresh()
        end)
        page.viewButton:SetPoint("TOPLEFT", 444, -100)
    end,
    refresh = function(page)
        local club = pick(communities(), page.club)
        page.club = club and club.id
        local stream = club and pick(channels(club.id), page.stream)
        page.stream = stream and stream.id
        local chat = stream and page.showChat and true or false
        page.clubButton:SetText(club and club.name or "No community")
        page.streamButton:SetText(stream and ("# " .. stream.name) or "")
        page.streamButton:SetShown(stream ~= nil)
        page.viewButton:SetText(page.showChat and "Show members" or "Show chat")
        page.viewButton:SetShown(club ~= nil)
        fill(page, clubMembers(page.club),
            club and "The members are on their way." or "You are in no community yet.")
        page.list:SetShown(not chat)
        page.log:SetShown(chat)
        page.input:SetShown(chat)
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
    prompts = { { key = "A", label = "Select" }, { key = "B", label = "Close" } },
    build = function(page)
        column(page)
        buttons(page, { { "Whisper", whisper }, { "Invite to group", invite },
            { "Add to friends", function(who) C_FriendList.AddFriend(who.name) end } })
        local box = CreateFrame("EditBox", nil, page)
        box:SetSize(SIDE_W - 4, 24)
        box:SetPoint("TOPLEFT", SIDE_X, -520)
        box:SetAutoFocus(false)
        box:SetFont(STANDARD_TEXT_FONT, 12, "")
        box:SetTextInsets(6, 6, 0, 0)
        local back = tex(box, "BACKGROUND", 0, 0, 0, 0, 0.6)
        back:SetAllPoints()
        Kit.Lines(box, GOLD[1], GOLD[2], GOLD[3], 0.4)
        local function search()
            if C_FriendList.SetWhoToUi then C_FriendList.SetWhoToUi(true) end
            C_FriendList.SendWho(box:GetText(), Enum.SocialWhoOrigin and Enum.SocialWhoOrigin.Social)
            box:ClearFocus()
        end
        box:SetScript("OnEnterPressed", search)
        box:SetScript("OnEscapePressed", box.ClearFocus)
        page.box = box
        Kit.Button(page, "Search", SIDE_W, search):SetPoint("TOPLEFT", SIDE_X - 2, -550)
    end,
    refresh = function(page)
        local items = {}
        for i = 1, C_FriendList.GetNumWhoResults() or 0 do
            local w = C_FriendList.GetWhoInfo(i)
            local name = w and plain(w.fullName)
            if name then
                local guildName = plain(w.fullGuildName)
                local class = plain(w.classStr)
                items[#items + 1] = { name = name, online = true, class = class, zone = plain(w.area),
                    note = guildName and ("<" .. guildName .. ">") or nil,
                    info = ("Level %d %s %s"):format(plain(w.level) or 0, plain(w.raceStr) or "", class or "") }
            end
        end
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
local groupPage = {
    key = "group", label = "Group", events = { "GROUP_ROSTER_UPDATE" },
    prompts = { { key = "A", label = "Select" }, { key = "B", label = "Close" } },
    build = function(page)
        column(page)
        buttons(page, {
            { "Whisper", whisper },
            { "Turn into a raid", function()
                if C_PartyInfo and C_PartyInfo.ConvertToRaid then C_PartyInfo.ConvertToRaid() end
            end, true },
            { "Leave group", function()
                if C_PartyInfo and C_PartyInfo.LeaveParty then C_PartyInfo.LeaveParty() end
            end, true },
        })
        page.afterSelect = function(p)
            p.buttons[2]:SetShown(IsInGroup() and not IsInRaid() and UnitIsGroupLeader("player") and true or false)
            p.buttons[3]:SetShown(IsInGroup() and true or false)
        end
    end,
    refresh = function(page)
        local items = {}
        if IsInRaid() then
            for i = 1, GetNumGroupMembers() do
                local name, _, sub, level, class, fileName, zone, online = GetRaidRosterInfo(i)
                name = plain(name)
                if name then
                    class = plain(class)
                    items[#items + 1] = { name = name, online = plain(online) == true, class = class,
                        classToken = plain(fileName), zone = plain(zone),
                        info = ("Group %d · level %d %s"):format(plain(sub) or 1, plain(level) or 0, class or "") }
                end
            end
        elseif IsInGroup() then
            for i = 1, GetNumSubgroupMembers() do
                local unit = "party" .. i
                local name = plain(GetUnitName(unit, true))
                if name then
                    local class, englishClass = UnitClass(unit)
                    class = plain(class)
                    items[#items + 1] = { name = name, online = plain(UnitIsConnected(unit)) == true, class = class,
                        classToken = plain(englishClass), zone = "",
                        info = ("Level %d %s"):format(plain(UnitLevel(unit)) or 0, class or "") }
                end
            end
        end
        fill(page, items, "You are not in a group.")
    end,
}

---------------------------------------------------------------------------
-- The list of the Private Friends List addon, when it is installed
---------------------------------------------------------------------------
local STATUS = { online = true, afk = true, dnd = true, silent = true }

local privatePage = {
    key = "private", label = "Private",
    prompts = { { key = "A", label = "Select" }, { key = "B", label = "Close" } },
    build = function(page)
        column(page)
        buttons(page, {
            { "Whisper", whisper },
            { "Invite to group", invite },
            { "Manage the list", function()
                window:Hide()
                PrivateFriendsListAPI.Show()
            end, true },
        })
        page.afterSelect = function(p, who)
            local reachable = who and who.online and who.tell and true or false
            p.buttons[1]:SetShown(reachable)
            p.buttons[2]:SetShown(reachable)
        end
    end,
    refresh = function(page)
        local items = {}
        for _, entry in ipairs(PrivateFriendsListAPI.Rows() or {}) do
            local char = entry.char
            local online = STATUS[entry.status] == true
            local classToken = char and plain(char.class)
            local class = classToken and (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[classToken])
            local name = plain(entry.name)
            if name then
                items[#items + 1] = { key = entry.key, name = name, online = online, class = class,
                    classToken = classToken, tell = char and plain(char.name),
                    zone = online and char and plain(char.zone) or nil, note = plain(entry.note),
                    info = char and plain(char.name) and ("%s · level %d %s"):format(char.name, plain(char.level) or 0, class or "") or "" }
            end
        end
        table.sort(items, onlineFirst)
        fill(page, items, "Nobody on your private list yet.")
    end,
}

local function title()
    local online = C_FriendList.GetNumOnlineFriends and C_FriendList.GetNumOnlineFriends() or 0
    if BNGetNumFriends then
        local _, battleNet = BNGetNumFriends()
        online = online + (battleNet or 0)
    end
    local name = IsInGuild() and GetGuildInfo and GetGuildInfo("player")
    return "Social", name and ("<%s> · %d friends online"):format(name, online) or (online .. " friends online")
end

UI.Module("skinsocial", function()
    if window then return end
    local pages = { friends, guild, communitiesPage, whoPage, groupPage }
    if PrivateFriendsListAPI then table.insert(pages, 2, privatePage) end
    window = Kit.Window({ name = "MonraSocialFrame", pages = pages, title = title })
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
    Kit.PadSwap("FriendsFrame", function() window:Toggle("friends") end)
    Kit.PadSwap("SocialUIFrame", function() window:Toggle("friends") end)
    Kit.PadSwap("CommunitiesFrame", function() window:Toggle(guildKey()) end)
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
