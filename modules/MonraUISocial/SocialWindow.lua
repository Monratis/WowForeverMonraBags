-- Our own friends, guild, who and group window (with "New look: social windows"). The social and guild keys open it;
-- the guild's settings stay in the game's window, which the micro menu still opens.
local UI = MonraUI.UI
local Kit = UI.Kit
local text, color, tex = Kit.Text, Kit.Color, Kit.Tex
local GOLD, GOLD_TEXT, TEXT, MUTED, DIM = Kit.GOLD, Kit.GOLD_TEXT, Kit.TEXT, Kit.MUTED, Kit.DIM

local window
local ROWS, ROW_H = 20, 24
local SIDE_X, SIDE_W = 622, 274

local function classColor(name)
    for token, words in pairs(LOCALIZED_CLASS_NAMES_MALE or {}) do
        if words == name then
            local c = RAID_CLASS_COLORS[token]
            return c and { c.r, c.g, c.b }
        end
    end
end

local function column(page)
    Kit.Panel(page, 14, -92, 584, 494)
    Kit.Panel(page, 610, -92, 294, 494)
    page.head = Kit.Heading(page, SIDE_X - 4, -100, SIDE_W + 4, "")
    page.body = Kit.Paragraph(page, 12, SIDE_W - 8)
    page.body:SetPoint("TOPLEFT", SIDE_X, -134)
    page.body:SetHeight(200)
    page.empty = text(page, 13, MUTED, "CENTER")
    page.empty:SetPoint("CENTER", page, "TOPLEFT", 306, -260)
    page.list = Kit.List(page, { x = 22, y = -100, width = 560, rows = ROWS, height = ROW_H,
        build = function(row)
            row.pick = tex(row, "BACKGROUND", 1, GOLD[1], GOLD[2], GOLD[3], 0.2)
            row.pick:SetAllPoints()
            row.dot = tex(row, "ARTWORK", 0)
            row.dot:SetSize(7, 7)
            row.dot:SetPoint("LEFT", 9, 0)
            row.name = text(row, 12, TEXT)
            row.name:SetPoint("LEFT", 24, 0)
            row.name:SetWidth(170)
            row.info = text(row, 11, MUTED)
            row.info:SetPoint("LEFT", 200, 0)
            row.info:SetWidth(150)
            row.zone = text(row, 11, MUTED, "RIGHT")
            row.zone:SetPoint("RIGHT", -8, 0)
            row.zone:SetWidth(200)
        end,
        draw = function(row, who)
            row.dot:SetColorTexture(who.online and 0.35 or 0.4, who.online and 0.85 or 0.4, who.online and 0.4 or 0.42, 1)
            row.name:SetText(who.name)
            color(row.name, who.online and (classColor(who.class) or TEXT) or DIM)
            row.info:SetText(who.info or "")
            row.zone:SetText(who.online and (who.zone or "") or "offline")
            row.pick:SetShown(page.picked == who.name)
        end,
        click = function(who)
            page.picked = who.name
            window:Refresh()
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
        button:SetPoint("TOPLEFT", SIDE_X - 2, -356 - (i - 1) * 32)
        button.always = entry[3]
        page.buttons[i] = button
    end
end

local function fill(page, items, emptyWords)
    local chosen
    for _, who in ipairs(items) do
        if who.name == page.picked then chosen = who end
    end
    chosen = chosen or items[1]
    page.who, page.picked = chosen, chosen and chosen.name
    page.list:Set(items)
    page.empty:SetText(#items == 0 and emptyWords or "")
    page.head:SetText(chosen and chosen.name or "")
    local body = ""
    if chosen then
        body = (chosen.info or "") .. "\n" .. (chosen.online and (chosen.zone or "") or "Offline")
        if chosen.note and chosen.note ~= "" then body = body .. "\n\n" .. chosen.note end
    end
    page.body:SetText(body)
    for _, button in ipairs(page.buttons) do button:SetShown(button.always or chosen ~= nil) end
end

local function whisper(who)
    window:Hide()
    local tell = ChatFrameUtil and ChatFrameUtil.SendTell or ChatFrame_SendTell
    if tell then tell(who.name) end
end

local function invite(who)
    local ask = C_PartyInfo and C_PartyInfo.InviteUnit or InviteUnit
    if ask then ask(who.name) end
end

StaticPopupDialogs.MONRAUI_ADD_FRIEND = {
    text = "Add a friend - name:", button1 = ACCEPT or "Accept", button2 = CANCEL or "Cancel", hasEditBox = true,
    OnAccept = function(self)
        local box = self.GetEditBox and self:GetEditBox() or self.editBox
        local name = box and box:GetText()
        if name and name ~= "" then C_FriendList.AddFriend(name) end
    end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

local friends = {
    key = "friends", label = "Friends", events = { "FRIENDLIST_UPDATE" },
    prompts = { { key = "A", label = "Select" }, { key = "B", label = "Close" } },
    build = function(page)
        column(page)
        buttons(page, {
            { "Whisper", whisper },
            { "Invite to group", invite },
            { "Remove friend", function(who) C_FriendList.RemoveFriend(who.name) end },
            { "Add a friend", function() StaticPopup_Show("MONRAUI_ADD_FRIEND") end, true },
        })
    end,
    refresh = function(page)
        local items = {}
        for i = 1, C_FriendList.GetNumFriends() or 0 do
            local f = C_FriendList.GetFriendInfoByIndex(i)
            if f then
                items[#items + 1] = { name = f.name, online = f.connected, class = f.className, zone = f.area,
                    note = f.notes,
                    info = f.connected and ("Level %d %s"):format(f.level or 0, f.className or "") or "" }
            end
        end
        table.sort(items, function(a, b)
            if (a.online and 1 or 0) ~= (b.online and 1 or 0) then return a.online end
            return a.name < b.name
        end)
        fill(page, items, "No friends on your list yet.")
    end,
}

local function guildMembers()
    local out = {}
    local club = C_Club and C_Club.GetGuildClubId and C_Club.GetGuildClubId()
    if not club then return out end
    local offline = Enum.ClubMemberPresence and Enum.ClubMemberPresence.Offline or 3
    for _, id in ipairs(C_Club.GetClubMembers(club) or {}) do
        local m = C_Club.GetMemberInfo(club, id)
        if m and m.name then
            local class = m.classID and GetClassInfo and GetClassInfo(m.classID)
            out[#out + 1] = { name = m.name, online = m.presence ~= offline and m.presence ~= 0, class = class,
                zone = m.zone, note = m.memberNote, level = m.level or 0,
                info = ("Level %d %s%s"):format(m.level or 0, class or "", m.guildRank and (" · " .. m.guildRank) or "") }
        end
    end
    table.sort(out, function(a, b)
        if (a.online and 1 or 0) ~= (b.online and 1 or 0) then return a.online end
        if a.level ~= b.level then return a.level > b.level end
        return a.name < b.name
    end)
    return out
end

local guild = {
    key = "guild", label = "Guild", events = { "GUILD_ROSTER_UPDATE", "CLUB_MEMBER_UPDATED", "CLUB_MEMBER_PRESENCE_UPDATED" },
    prompts = { { key = "A", label = "Select" }, { key = "B", label = "Close" } },
    build = function(page)
        column(page)
        buttons(page, { { "Whisper", whisper }, { "Invite to group", invite } })
    end,
    refresh = function(page)
        if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster() end
        fill(page, guildMembers(), IsInGuild() and "The roster is on its way." or "You are not in a guild.")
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
            if w then
                items[#items + 1] = { name = w.fullName, online = true, class = w.classStr, zone = w.area,
                    note = w.fullGuildName and w.fullGuildName ~= "" and ("<" .. w.fullGuildName .. ">") or nil,
                    info = ("Level %d %s %s"):format(w.level or 0, w.raceStr or "", w.classStr or "") }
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
    end,
    refresh = function(page)
        local items = {}
        if IsInRaid() then
            for i = 1, GetNumGroupMembers() do
                local name, _, sub, level, class, _, zone, online = GetRaidRosterInfo(i)
                if name then
                    items[#items + 1] = { name = name, online = online, class = class, zone = zone,
                        info = ("Group %d · level %d %s"):format(sub or 1, level or 0, class or "") }
                end
            end
        elseif IsInGroup() then
            for i = 1, GetNumSubgroupMembers() do
                local unit = "party" .. i
                local name = GetUnitName(unit, true)
                if name then
                    local class = UnitClass(unit)
                    items[#items + 1] = { name = name, online = UnitIsConnected(unit), class = class, zone = "",
                        info = ("Level %d %s"):format(UnitLevel(unit) or 0, class or "") }
                end
            end
        end
        fill(page, items, "You are not in a group.")
        page.buttons[2]:SetShown(IsInGroup() and not IsInRaid() and UnitIsGroupLeader("player") and true or false)
        page.buttons[3]:SetShown(IsInGroup() and true or false)
    end,
}

local function title()
    local online = C_FriendList.GetNumOnlineFriends and C_FriendList.GetNumOnlineFriends() or 0
    local name = IsInGuild() and GetGuildInfo and GetGuildInfo("player")
    return "Social", name and ("<%s> · %d friends online"):format(name, online) or (online .. " friends online")
end

UI.Module("skinsocial", function()
    if window then return end
    window = Kit.Window({ name = "MonraSocialFrame", pages = { friends, guild, whoPage, groupPage }, title = title })
    UI.socialWindow = window
    Kit.Keys({
        { "TOGGLESOCIAL", "MonraSocialToggle", function() window:Toggle("friends") end },
        { "TOGGLEFRIENDSTAB", "MonraFriendsToggle", function() window:Toggle("friends") end },
        { "TOGGLEGUILDTAB", "MonraGuildToggle", function() window:Toggle("guild") end },
    })
end)
