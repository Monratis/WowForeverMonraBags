-- Conversations with the players met through the large group finder: who was listed, asked or invited, and who asked
-- for a place while I collected a group. Their whispers and mine are kept (in Monra UI's saved settings) and read in a
-- panel of their own, which stays open when the finder is closed. Other whispers are not recorded.
local UI = MonraUI.UI
local F, Art = UI.Finder, UI.FinderArt
if not F then return end
local T = UI.FinderText

local TALKS, LINES, NAMES = 30, 60, 8
local panel, current
local first = 0 -- names scrolled past

local function plain(value)
    if UI.Secret(value) then return nil end
    return value
end

-- newest first
local function talks()
    local db = UI.DB()
    db.finderTalk = db.finderTalk or {}
    return db.finderTalk
end

local function talkWith(name)
    for i, talk in ipairs(talks()) do
        if talk.name == name then return talk, i end
    end
end

local function met(name)
    if talkWith(name) or UI.Asked.Since(name) then return true end
    if F.invitedLately and F.invitedLately(name) then return true end
    if F.askedForPlace and F.askedForPlace(name) then return true end
    for _, listing in ipairs(F.listings()) do
        if listing.name == name then return true end
    end
    return false
end

local function short(name)
    local who, realm = name:match("^([^-]+)-(.+)$")
    if who and GetNormalizedRealmName and realm == GetNormalizedRealmName() then return who end
    return name
end

local function unread()
    local n = 0
    for _, talk in ipairs(talks()) do
        if talk.unread then n = n + 1 end
    end
    return n
end

local function when(at)
    local seconds = time() - at
    if seconds < 3600 then return T("%d m ago"):format(math.max(0, math.floor(seconds / 60))) end
    if seconds < 86400 then return T("%d h ago"):format(math.floor(seconds / 3600)) end
    return T("%d d ago"):format(math.floor(seconds / 86400))
end

---------------------------------------------------------------------------
-- The panel
---------------------------------------------------------------------------
local openButton

local function label()
    if not openButton then return end
    local n = unread()
    F.set(openButton, n > 0 and (T("Talk") .. " " .. n) or T("Talk"), true)
    openButton.main = n > 0
end

local function lineOf(talk, line)
    local who = line.me and ("|cffff80ff" .. T("you") .. ":|r |cffff80ff") or ("|cffe6ac46" .. talk.name .. ":|r |cfff2e6c8")
    return who .. line.text:gsub("|", "||") .. "|r"
end

local function draw()
    label()
    if not panel or not panel:IsShown() then return end
    local list = talks()
    if not talkWith(current) then current = list[1] and list[1].name end
    first = math.max(0, math.min(first, #list - NAMES))
    for i, row in ipairs(panel.names) do
        local talk = list[i + first]
        row.talk = talk
        row:SetShown(talk ~= nil)
        if talk then
            row.name:SetText(talk.name)
            F.paint(row.name, F.classColor(talk.class))
            row.when:SetText((talk.unread and "* " or "") .. when(talk.at))
            row.gold:SetShown(talk.name == current)
        end
    end
    local talk = talkWith(current)
    panel.log:Clear()
    if talk then
        talk.unread = nil
        for _, line in ipairs(talk.lines) do panel.log:AddMessage(lineOf(talk, line)) end
    end
    panel.title:SetText(T("Conversations"))
    panel.empty:SetText(T("Nothing yet. Talks with players met in the group finder are kept here."))
    panel.empty:SetShown(not talk)
    panel.hint:SetText(T("kept after logout"))
    F.set(panel.send, T("Send"), talk ~= nil)
    F.set(panel.delete, T("Delete this talk"), talk ~= nil)
    label()
end

local function send()
    local talk = talkWith(current)
    local text = F.fit(panel.box:GetText())
    if not talk or text == "" then return end
    if C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then return end
    C_ChatInfo.SendChatMessage(text, "WHISPER", nil, talk.name)
    panel.box:SetText("")
end

local function build()
    panel = CreateFrame("Frame", "MonraFinderTalk", UIParent)
    panel:SetSize(350, 600)
    panel:SetPoint("RIGHT", -20, 20)
    panel:SetFrameStrata("HIGH")
    panel:SetToplevel(true)
    panel:EnableMouse(true)
    panel:SetMovable(true)
    panel:SetClampedToScreen(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
    panel:Hide()
    table.insert(UISpecialFrames, "MonraFinderTalk")
    local solid = Art.piece(panel, "BACKGROUND", -8, nil, 0.07, 0.06, 0.05, 1)
    solid:SetPoint("TOPLEFT", 8, -8)
    solid:SetPoint("BOTTOMRIGHT", -8, 8)
    local canvas = Art.piece(panel, "BACKGROUND", -7, "canvas.tga")
    canvas:SetAllPoints()
    panel.title = F.stroke(panel, 30, 34, 200, "")

    local close = CreateFrame("Button", nil, panel)
    close:SetSize(30, 30)
    close:SetPoint("TOPRIGHT", -14, -18)
    local cross = F.words(close, 26, Art.BODY, Art.GOLD, "CENTER")
    cross:SetPoint("CENTER")
    cross:SetText("\195\151")
    close:SetScript("OnClick", function() panel:Hide() end)

    panel.names = {}
    for i = 1, NAMES do
        local row = CreateFrame("Button", nil, panel)
        row:SetSize(310, 22)
        row:SetPoint("TOPLEFT", 20, -56 - (i - 1) * 22)
        row.gold = Art.piece(row, "BACKGROUND", -5, "stroke.tga", 0.9, 0.65, 0.24, 0.45)
        row.gold:SetAllPoints()
        row.name = F.words(row, 13, Art.HEADLINE, Art.CREAM)
        row.name:SetPoint("LEFT", 8, 0)
        row.when = F.words(row, 11, Art.BODY, Art.MUTED, "RIGHT")
        row.when:SetPoint("RIGHT", -8, 0)
        row:SetScript("OnClick", function(self)
            current = self.talk.name
            draw()
        end)
        panel.names[i] = row
    end
    panel:EnableMouseWheel(true)
    panel:SetScript("OnMouseWheel", function(_, delta)
        first = first - delta * 2
        draw()
    end)

    local log = CreateFrame("ScrollingMessageFrame", nil, panel)
    log:SetPoint("TOPLEFT", 28, -244)
    log:SetSize(296, 252)
    Art.face(log, 12, Art.BODY, Art.CREAM)
    log:SetJustifyH("LEFT")
    log:SetFading(false)
    log:SetMaxLines(LINES)
    log:EnableMouseWheel(true)
    log:SetScript("OnMouseWheel", function(self, delta)
        if delta > 0 then self:ScrollUp() else self:ScrollDown() end
    end)
    panel.log = log
    panel.empty = F.words(panel, 11, Art.BODY, Art.MUTED)
    panel.empty:SetPoint("TOPLEFT", 28, -244)
    panel.empty:SetWidth(296)
    panel.empty:SetWordWrap(true)

    panel.box = F.editBox(panel, 210, 30, Art.CREAM)
    panel.box:SetMultiLine(false)
    panel.box:SetPoint("BOTTOMLEFT", 30, 66)
    panel.box:SetScript("OnEnterPressed", send)
    panel.send = F.push(panel, 74, 30, true, send)
    panel.send:SetPoint("BOTTOMRIGHT", -26, 66)
    panel.delete = F.push(panel, 150, 24, false, function()
        local _, i = talkWith(current)
        if i then table.remove(talks(), i) end
        current = nil
        draw()
    end)
    panel.delete:SetPoint("BOTTOMLEFT", 26, 26)
    panel.hint = F.words(panel, 10, Art.BODY, Art.MUTED, "RIGHT")
    panel.hint:SetPoint("BOTTOMRIGHT", -28, 34)
    panel:SetScript("OnShow", draw)

    local G = MonraGamepad
    if G and G.AttachNav then
        G.AttachNav(panel, { auto = true, onCancel = function() panel:Hide() end })
    end
end

local function toggle()
    if not panel then build() end
    panel:SetShown(not panel:IsShown())
end
F.toggleTalk = toggle

---------------------------------------------------------------------------
-- What is heard
---------------------------------------------------------------------------
local function keep(name, text, me, class)
    local talk, i = talkWith(name)
    local list = talks()
    if talk then table.remove(list, i) else talk = { name = name, lines = {} } end
    talk.at, talk.class = time(), class or talk.class
    talk.lines[#talk.lines + 1] = { me = me or nil, text = text, at = talk.at }
    while #talk.lines > LINES do table.remove(talk.lines, 1) end
    if not me and not (panel and panel:IsShown() and current == name) then talk.unread = true end
    table.insert(list, 1, talk)
    while #list > TALKS do table.remove(list) end
    draw()
end

local function heard(event, text, name, guid)
    text, name = plain(text), plain(name)
    if not (text and name) then return end
    name = short(name)
    if not met(name) then return end
    local class
    guid = plain(guid)
    if guid and GetPlayerInfoByGUID and event == "CHAT_MSG_WHISPER" then
        local _, file = GetPlayerInfoByGUID(guid)
        class = plain(file)
    end
    if not class then
        for _, listing in ipairs(F.listings()) do
            if listing.name == name then class = listing.class break end
        end
    end
    keep(name, text, event == "CHAT_MSG_WHISPER_INFORM", class)
end

local listener = CreateFrame("Frame")
listener:RegisterEvent("CHAT_MSG_WHISPER")
listener:RegisterEvent("CHAT_MSG_WHISPER_INFORM")
listener:SetScript("OnEvent", function(_, event, text, name, ...)
    local guid = select(10, ...)
    -- (a moment later: the leader panel has then read the line, and knows whether it asks for a place)
    local function record() UI.Try(heard, event, text, name, guid) end
    if C_Timer and C_Timer.After then C_Timer.After(0, record) else record() end
end)

local function buildButton(window)
    openButton = F.push(window, 52, 22, false, toggle)
    openButton:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", 154, 14)
end

table.insert(F.parts, { build = buildButton, refresh = label })
