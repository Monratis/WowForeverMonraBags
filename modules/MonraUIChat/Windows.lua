-- The chat windows and channels in one place: pick a window, tick what it shows, give a kind its colour, make, rename
-- or close windows, join and leave channels. All of it is the game's own setup, so the game keeps it.
local F = MonraUI
local UI = F.UI
local STYLE = UI.STYLE
local Chat = UI.Chat

-- label, the message groups it stands for (the first one gives the colour)
Chat.KINDS = {
    { "Say", "SAY" }, { "Yell", "YELL" }, { "Emotes", "EMOTE" }, { "Guild", "GUILD" }, { "Officers", "OFFICER" },
    { "Party", "PARTY", "PARTY_LEADER" }, { "Raid", "RAID", "RAID_LEADER" }, { "Raid warnings", "RAID_WARNING" },
    { "Instance", "INSTANCE_CHAT", "INSTANCE_CHAT_LEADER" }, { "Whispers", "WHISPER", "BN_WHISPER" },
    { "System", "SYSTEM", "ERRORS" }, { "Loot", "LOOT" }, { "Money", "MONEY" }, { "Experience", "COMBAT_XP_GAIN" },
    { "Reputation", "COMBAT_FACTION_CHANGE" }, { "Honor", "COMBAT_HONOR_GAIN" }, { "Skills", "SKILL" },
    { "Achievements", "ACHIEVEMENT", "GUILD_ACHIEVEMENT" },
    { "NPC talk", "MONSTER_SAY", "MONSTER_YELL", "MONSTER_EMOTE", "MONSTER_WHISPER" },
    { "Boss talk", "MONSTER_BOSS_EMOTE", "MONSTER_BOSS_WHISPER" }, { "Away and busy", "AFK", "DND" },
}

local picked = 1 -- the window's number

local function frameOf(id) return _G["ChatFrame" .. id] end

-- the windows the player has: docked or shown, the combat log left to the game
function Chat.WindowList()
    local list = {}
    for i = 1, NUM_CHAT_WINDOWS or 10 do
        local name, _, _, _, _, _, shown, _, docked = GetChatWindowInfo(i)
        local frame = frameOf(i)
        if frame and i ~= 2 and (i == 1 or shown or docked) then
            list[#list + 1] = { id = i, name = name ~= "" and name or ("Window " .. i), frame = frame }
        end
    end
    return list
end

local function fight()
    if InCombatLockdown() then
        UI.Say("Not in combat.")
        return true
    end
    return false
end

function Chat.Shows(frame, kind)
    return frame:ContainsMessageGroup(kind[2]) and true or false
end

function Chat.SetKind(frame, kind, on)
    -- the frame's own methods: the ChatFrame_* globals exist only with the game's deprecation fallbacks on
    local change = on and frame.AddMessageGroup or frame.RemoveMessageGroup
    for i = 2, #kind do change(frame, kind[i]) end
end

-- the channels joined, as { number, name }
function Chat.Channels()
    local found, list = { GetChannelList() }, {}
    for i = 1, #found, 3 do list[#list + 1] = { found[i], found[i + 1] } end
    return list
end

function Chat.Join(name, frame)
    name = (name or ""):match("^%s*(.-)%s*$"):gsub("%s+", "")
    if name == "" or fight() then return end
    JoinPermanentChannel(name, nil, frame:GetID())
    if frame.AddChannel then frame:AddChannel(name) end
end

function Chat.NewWindow(name)
    if fight() then return end
    if FCF_CanOpenNewWindow and not FCF_CanOpenNewWindow() then return UI.Say("There is no room for another window.") end
    local frame = FCF_OpenNewWindow(name ~= "" and name or "New window")
    if frame then picked = frame:GetID() end
    Chat.Apply()
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------
local function button(parent, w, h, label, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.bg = UI.Fill(b, "BACKGROUND", STYLE.panel)
    b.bg:SetAllPoints()
    b.edges = UI.Border(b)
    for _, edge in ipairs(b.edges) do UI.Paint(edge, STYLE.border) end
    b.text = UI.Font(b, 12, "CENTER")
    b.text:SetPoint("CENTER")
    b.text:SetText(label)
    b:SetScript("OnEnter", function(self) UI.Paint(self.bg, STYLE.panelHi) end)
    b:SetScript("OnLeave", function(self) UI.Paint(self.bg, STYLE.panel) end)
    b:SetScript("OnClick", onClick)
    return b
end

local function field(parent, w, hint)
    local box = CreateFrame("EditBox", nil, parent)
    box.monraField = true -- the pad keyboard may fill it
    box:SetSize(w, 22)
    box:SetAutoFocus(false)
    box:SetFont(STANDARD_TEXT_FONT, 12, "")
    box:SetTextInsets(6, 6, 0, 0)
    box:SetMaxLetters(31)
    UI.Fill(box, "BACKGROUND", STYLE.field):SetAllPoints()
    for _, edge in ipairs(UI.Border(box)) do UI.Paint(edge, STYLE.border) end
    local faint = UI.Font(box, 11)
    faint:SetPoint("LEFT", 7, 0)
    faint:SetText(hint)
    UI.Color(faint, STYLE.dim)
    box:SetScript("OnTextChanged", function(self) faint:SetShown(self:GetText() == "") end)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    return box
end

-- a tick box with its words
local function tick(parent, width, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, 18)
    local square = CreateFrame("Frame", nil, b)
    square:SetSize(14, 14)
    square:SetPoint("LEFT")
    UI.Fill(square, "BACKGROUND", STYLE.field):SetAllPoints()
    for _, edge in ipairs(UI.Border(square)) do UI.Paint(edge, STYLE.edge or STYLE.border) end
    b.on = square:CreateTexture(nil, "ARTWORK")
    b.on:SetPoint("TOPLEFT", 3, -3)
    b.on:SetPoint("BOTTOMRIGHT", -3, 3)
    UI.Paint(b.on, STYLE.accent)
    b.label = UI.Font(b, 12)
    b.label:SetPoint("LEFT", square, "RIGHT", 6, 0)
    b.label:SetPoint("RIGHT", -2, 0)
    b:SetScript("OnClick", onClick)
    return b
end

local function heading(parent, text, x, y)
    local t = UI.Font(parent, 12)
    t:SetPoint("TOPLEFT", x, y)
    t:SetText(text)
    UI.Color(t, STYLE.heading)
    return t
end

function Chat.BuildWindows(parent)
    local page = CreateFrame("Frame", nil, parent)
    page:SetSize(468, 420)

    local function current()
        local list = Chat.WindowList()
        for i, entry in ipairs(list) do
            if entry.id == picked then return entry, i, list end
        end
        picked = list[1].id
        return list[1], 1, list
    end

    local function walk(by)
        local _, at, list = current()
        picked = list[(at - 1 + by) % #list + 1].id
        page.Refresh()
    end

    local before = button(page, 26, 22, "<", function() walk(-1) end)
    before:SetPoint("TOPLEFT", 0, 0)
    page.name = button(page, 150, 22, "", function()
        local entry = current()
        if FCF_SelectDockFrame then FCF_SelectDockFrame(entry.frame) end
    end)
    page.name:SetPoint("LEFT", before, "RIGHT", 3, 0)
    local after = button(page, 26, 22, ">", function() walk(1) end)
    after:SetPoint("LEFT", page.name, "RIGHT", 3, 0)

    local close = button(page, 120, 22, "Close window", function()
        local entry = current()
        if entry.id == 1 or fight() then return end
        FCF_Close(entry.frame)
        picked = 1
        page.Refresh()
    end)
    close:SetPoint("TOPRIGHT")
    page.close = close

    local title = field(page, 208, "Name of a window")
    title:SetPoint("TOPLEFT", 0, -28)
    local make = button(page, 124, 22, "New window", function()
        Chat.NewWindow(title:GetText())
        title:SetText("")
        page.Refresh()
    end)
    make:SetPoint("LEFT", title, "RIGHT", 8, 0)
    local rename = button(page, 120, 22, "Rename", function()
        local entry = current()
        if title:GetText() == "" or fight() then return end
        FCF_SetWindowName(entry.frame, title:GetText())
        title:SetText("")
        page.Refresh()
    end)
    rename:SetPoint("TOPRIGHT", 0, -28)

    heading(page, "What this window shows  (the square at the right is the colour)", 2, -60)
    page.kinds = {}
    for i, kind in ipairs(Chat.KINDS) do
        local column, line = (i - 1) % 3, math.floor((i - 1) / 3)
        local box = tick(page, 130, function()
            local entry = current()
            if fight() then return end
            Chat.SetKind(entry.frame, kind, not Chat.Shows(entry.frame, kind))
            page.Refresh()
        end)
        box:SetPoint("TOPLEFT", column * 158, -78 - line * 20)
        box.label:SetText(kind[1])
        local swatch = CreateFrame("Button", nil, page)
        swatch:SetSize(14, 14)
        swatch:SetPoint("LEFT", box, "RIGHT", 4, 0)
        swatch.color = swatch:CreateTexture(nil, "ARTWORK")
        swatch.color:SetAllPoints()
        for _, edge in ipairs(UI.Border(swatch)) do UI.Paint(edge, STYLE.border) end
        swatch:SetScript("OnClick", function()
            local info = ChatTypeInfo[kind[2]]
            if not (info and ColorPickerFrame and ColorPickerFrame.SetupColorPickerAndShow) then return end
            local was = { info.r, info.g, info.b }
            local function take(r, g, b)
                for k = 2, #kind do ChangeChatColor(kind[k], r, g, b) end
                swatch.color:SetColorTexture(r, g, b, 1)
            end
            ColorPickerFrame:SetupColorPickerAndShow({ r = was[1], g = was[2], b = was[3],
                swatchFunc = function() take(ColorPickerFrame:GetColorRGB()) end,
                cancelFunc = function() take(was[1], was[2], was[3]) end })
        end)
        box.swatch, box.kind = swatch, kind
        page.kinds[i] = box
    end

    heading(page, "Channels", 2, -228)
    page.channels = {}
    for i = 1, 10 do
        local column, line = (i - 1) % 2, math.floor((i - 1) / 2)
        local box = tick(page, 180, function(self)
            local entry = current()
            if fight() then return end
            if entry.frame:ContainsChannel(self.channel) then
                entry.frame:RemoveChannel(self.channel)
            else
                entry.frame:AddChannel(self.channel)
            end
            page.Refresh()
        end)
        box:SetPoint("TOPLEFT", column * 236, -246 - line * 24)
        local leave = button(page, 44, 18, "Leave", function()
            if fight() then return end
            LeaveChannelByName(box.channel)
        end)
        leave:SetPoint("LEFT", box, "RIGHT", 2, 0)
        leave.text:SetFont(STANDARD_TEXT_FONT, 10, "")
        box.leave = leave
        page.channels[i] = box
    end
    page.none = UI.Font(page, 11)
    page.none:SetPoint("TOPLEFT", 2, -248)
    page.none:SetText("You are in no channel.")
    UI.Color(page.none, STYLE.dim)

    local joined = field(page, 208, "Channel to join")
    joined:SetPoint("TOPLEFT", 0, -374)
    local function join()
        Chat.Join(joined:GetText(), current().frame)
        joined:SetText("")
        joined:ClearFocus()
        page.Refresh()
    end
    joined:SetScript("OnEnterPressed", join)
    local go = button(page, 124, 22, "Join", join)
    go:SetPoint("LEFT", joined, "RIGHT", 8, 0)
    local game = button(page, 120, 22, "The game's list", function()
        if ToggleChannelFrame then ToggleChannelFrame() end
    end)
    game:SetPoint("TOPRIGHT", 0, -374)

    function page.Refresh()
        local entry = current()
        page.name.text:SetText(entry.name)
        page.close:SetAlpha(entry.id == 1 and 0.4 or 1)
        for _, box in ipairs(page.kinds) do
            box.on:SetShown(Chat.Shows(entry.frame, box.kind))
            local info = ChatTypeInfo and ChatTypeInfo[box.kind[2]]
            box.swatch.color:SetColorTexture(info and info.r or 1, info and info.g or 1, info and info.b or 1, 1)
        end
        local channels = Chat.Channels()
        for i, box in ipairs(page.channels) do
            local channel = channels[i]
            box:SetShown(channel ~= nil)
            box.leave:SetShown(channel ~= nil)
            if channel then
                box.channel = channel[2]
                box.label:SetText(channel[1] .. ". " .. channel[2])
                box.on:SetShown(entry.frame:ContainsChannel(channel[2]) and true or false)
            end
        end
        page.none:SetShown(#channels == 0)
    end

    -- a join or a leave is answered later
    for _, event in ipairs({ "CHANNEL_UI_UPDATE", "CHAT_MSG_CHANNEL_NOTICE", "UPDATE_CHAT_WINDOWS" }) do
        page:RegisterEvent(event)
    end
    page:SetScript("OnEvent", function(self) if self:IsVisible() then self.Refresh() end end)
    return page
end

-- The game's chat settings are drawn with golden boxes round every row: the lines go faint, the dialog border and
-- its title plate give way to a flat one.
local plated = setmetatable({}, { __mode = "k" })
local flattened = setmetatable({}, { __mode = "k" })

local function flatten(frame, depth)
    if not frame or (frame.IsForbidden and frame:IsForbidden()) then return end
    if not flattened[frame] then
        flattened[frame] = true
        for _, key in ipairs({ "NineSlice", "Border" }) do
            local art = frame[key]
            if type(art) == "table" and art.SetAlpha then art:SetAlpha(0) end
        end
        if frame.SetBackdropBorderColor and frame.GetBackdrop and frame:GetBackdrop() then
            frame:SetBackdropBorderColor(1, 1, 1, 0.07)
        end
    end
    for _, region in ipairs({ frame:GetRegions() }) do
        if not flattened[region] and not (region.IsForbidden and region:IsForbidden()) then
            flattened[region] = true
            if region:GetObjectType() == "Texture" then
                local atlas = region.GetAtlas and region:GetAtlas()
                local tex = not atlas and region.GetTexture and region:GetTexture() or nil
                local val = atlas or tex
                if not UI.Secret(val) and val then
                    local file = tostring(val):lower()
                    if file:find("dialogbox", 1, true) or file:find("diamondmetal", 1, true) then region:SetAlpha(0) end
                end
            end
        end
    end
    if depth < 6 then
        for _, child in ipairs({ frame:GetChildren() }) do flatten(child, depth + 1) end
    end
end

local function config(frame)
    if not plated[frame] then plated[frame] = UI.Skin.Plate(frame, STYLE.bg, 1, nil, STYLE.trim, 0.8) end
    flatten(frame, 0)
    local header = frame.Header
    if header then
        for _, region in ipairs({ header:GetRegions() }) do
            if region:GetObjectType() == "Texture" then region:SetAlpha(0) end
        end
    end
end

-- the game's own windows for the same things, in our look
function Chat.SkinGameWindows()
    if not UI.Skin then return end
    UI.Skin.Window("ChatConfigFrame", {})
    UI.Skin.Frame("ChatConfigFrame", config)
    UI.Skin.Window("ChannelFrame", {})
    UI.Skin.Frame("ChannelFrame", function(frame)
        -- the round picture in its corner
        local icon = frame.Icon or (frame.PortraitContainer and frame.PortraitContainer.portrait)
        if icon and icon.SetAlpha then icon:SetAlpha(0) end
    end)
end
