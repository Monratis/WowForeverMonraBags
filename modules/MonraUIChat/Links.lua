-- Copying out of the chat: web addresses turn into links that open a box to copy them from, Alt+click does the same
-- for an item, spell or quest link, and the whole text of a window can be taken at once.
local F = MonraUI
local UI = F.UI
local STYLE = UI.STYLE
local Chat = {}
UI.Chat = Chat

local PREFIX = "addon:MonraUIChat:url:"

local function isAddress(word)
    local from = word:find("%a[%a%d+.-]*://[^%s|<>\"]+")
    if from then return from end
    local s = word:match("^[^%w]*()www%.[%w_-]+%.[^%s|<>\"]+")
    if s then return s end
    return (word:find("[%w_-]+%.[%w_.-]*%a%a/[^%s|<>\"]*"))
end

local function linked(address)
    -- punctuation that ends a sentence is not part of the address; keep balanced ')'
    local tail = ""
    while address ~= "" do
        local last = address:sub(-1)
        if last == "." or last == "," or last == ";" or last == ":" or last == "!" or last == "?" or last == "]" then
            tail = last .. tail
            address = address:sub(1, -2)
        elseif last == ")" then
            local _, opens = address:gsub("%(", "")
            local _, closes = address:gsub("%)", "")
            if closes > opens then
                tail = last .. tail
                address = address:sub(1, -2)
            else
                break
            end
        else
            break
        end
    end
    return "|cff4fb4ff|H" .. PREFIX .. address .. "|h[" .. address .. "]|h|r" .. tail
end

-- Plain words only: what is already a link, a colour or a picture is left exactly as it is.
local function plain(text)
    return (text:gsub("%S+", function(word)
        local from = isAddress(word)
        if not from then return word end
        return word:sub(1, from - 1) .. linked(word:sub(from))
    end))
end

local ESCAPE_PATTERNS = {
    "||",
    "|H.-|h.-|h",
    "|T.-|t",
    "|A.-|a",
    "|K.-|k",
    "|c%x%x%x%x%x%x%x%x",
    "|cn[^:]+:",
    "|r",
}

local function nextEscape(msg, at)
    local bestFrom, bestTo
    for _, pat in ipairs(ESCAPE_PATTERNS) do
        local from, to = msg:find(pat, at)
        if from and (not bestFrom or from < bestFrom) then
            bestFrom, bestTo = from, to
        end
    end
    return bestFrom, bestTo
end

-- runs `fn` over the words only: links, pictures, Battle.net tags and colour escapes are left as they are
function Chat.OutsideLinks(msg, fn)
    local out, at = {}, 1
    while true do
        local from, to = nextEscape(msg, at)
        if not from then break end
        if from > at then out[#out + 1] = fn(msg:sub(at, from - 1)) end
        out[#out + 1] = msg:sub(from, to)
        at = to + 1
    end
    if at <= #msg then out[#out + 1] = fn(msg:sub(at)) end
    return table.concat(out)
end

function Chat.LinkAddresses(msg)
    return Chat.OutsideLinks(msg, plain)
end

local PIPE_SENTINEL = "\1MONRA_PIPE\2"

-- a chat line as it reads, without colours, links and pictures
function Chat.PlainText(text)
    text = text:gsub("||", PIPE_SENTINEL)
    text = text:gsub("|K.-|k", "???") -- (a Battle.net name: the game does not give it out)
    text = text:gsub("|H.-|h(.-)|h", "%1")
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]+:", ""):gsub("|r", "")
    text = text:gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("|n", "\n")
    return (text:gsub(PIPE_SENTINEL, "|"))
end

---------------------------------------------------------------------------
-- The box to copy from: the text is selected, Ctrl+C takes it, Esc closes.
---------------------------------------------------------------------------
local box

local function build()
    local f = CreateFrame("Frame", "MonraUIChatCopy", UIParent)
    f:SetFrameStrata("DIALOG")
    f:SetPoint("CENTER", 0, 120)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    UI.Fill(f, "BACKGROUND", STYLE.bg, 1):SetAllPoints()
    for _, edge in ipairs(UI.Border(f)) do UI.Paint(edge, STYLE.trim, 0.8) end
    tinsert(UISpecialFrames, "MonraUIChatCopy")

    f.title = UI.Font(f, 13)
    f.title:SetPoint("TOPLEFT", 12, -10)
    UI.Color(f.title, STYLE.heading)
    local hint = UI.Font(f, 11)
    hint:SetPoint("BOTTOMLEFT", 12, 9)
    hint:SetText("Ctrl+C copies, Esc closes")
    UI.Color(hint, STYLE.dim)

    local close = CreateFrame("Button", nil, f)
    close:SetSize(24, 22)
    close:SetPoint("TOPRIGHT", -6, -5)
    local x = UI.Font(close, 12, "CENTER")
    x:SetPoint("CENTER")
    x:SetText("X")
    close:SetScript("OnClick", function() f:Hide() end)

    local field = CreateFrame("Frame", nil, f)
    field:SetPoint("TOPLEFT", 10, -30)
    field:SetPoint("BOTTOMRIGHT", -10, 28)
    UI.Fill(field, "BACKGROUND", STYLE.field, 1):SetAllPoints()
    for _, edge in ipairs(UI.Border(field)) do UI.Paint(edge, STYLE.border) end

    local scroll = CreateFrame("ScrollFrame", nil, field)
    scroll:SetPoint("TOPLEFT", 8, -6)
    scroll:SetPoint("BOTTOMRIGHT", -8, 6)
    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetFont(STANDARD_TEXT_FONT, 12, "")
    UI.Color(edit, STYLE.text)
    scroll:SetScrollChild(edit)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local most = self:GetVerticalScrollRange()
        self:SetVerticalScroll(math.max(0, math.min(most, self:GetVerticalScroll() - delta * 40)))
    end)
    edit:SetScript("OnEscapePressed", function() f:Hide() end)
    f.gen = 0
    edit:SetScript("OnKeyDown", function(_, key)
        if key == "C" and IsControlKeyDown() and C_Timer then
            local mine = f.gen
            C_Timer.After(0.1, function()
                if f.gen == mine then f:Hide() end
            end)
        end
    end)
    -- what is shown is for copying: typing over it puts it back
    edit:SetScript("OnTextChanged", function(self, typed)
        if typed then
            self:SetText(f.words)
            self:HighlightText()
        end
    end)
    f.scroll, f.edit, f.close = scroll, edit, close

    if MonraScale then MonraScale.Register(f, { fit = true }) end
    if MonraGamepad then
        f:HookScript("OnShow", function()
            MonraGamepad.MarkButton(close, MonraGamepad.IsGamepadStyle() and "PAD2" or nil, { size = 22, x = 0, y = 0 })
        end)
        MonraGamepad.AttachNav(f, { auto = true })
    end
    return f
end

function Chat.ShowCopy(title, words, tall)
    box = box or build()
    box.gen = (box.gen or 0) + 1
    box.words = words
    box.title:SetText(title)
    box:SetSize(tall and 620 or 460, tall and 420 or 100)
    box.edit:SetWidth((tall and 620 or 460) - 40)
    box:Show()
    box.edit:SetText(words)
    box.edit:SetFocus()
    box.edit:HighlightText()
    box.scroll:SetVerticalScroll(0)
    -- the newest lines are at the bottom: start there
    if tall and C_Timer then
        C_Timer.After(0, function() box.scroll:SetVerticalScroll(box.scroll:GetVerticalScrollRange()) end)
    end
end

function Chat.CopyWindow(frame)
    frame = frame or SELECTED_CHAT_FRAME or DEFAULT_CHAT_FRAME
    if not frame then return end
    local lines = {}
    for i = 1, frame:GetNumMessages() do
        local text = frame:GetMessageInfo(i)
        if not UI.Secret(text) and type(text) == "string" then lines[#lines + 1] = Chat.PlainText(text) end
    end
    if #lines == 0 then return UI.Say("Nothing to copy in this window.") end
    Chat.ShowCopy("Chat text", table.concat(lines, "\n"), true)
end

---------------------------------------------------------------------------
-- Turning it on
---------------------------------------------------------------------------
local EVENTS = { "SAY", "YELL", "EMOTE", "TEXT_EMOTE", "GUILD", "OFFICER", "PARTY", "PARTY_LEADER", "RAID",
    "RAID_LEADER", "RAID_WARNING", "INSTANCE_CHAT", "INSTANCE_CHAT_LEADER", "WHISPER", "WHISPER_INFORM", "BN_WHISPER",
    "BN_WHISPER_INFORM", "CHANNEL", "COMMUNITIES_CHANNEL", "SYSTEM", "AFK", "DND" }

local function filter(_, _, msg, ...)
    if type(msg) == "nil" or UI.Secret(msg) then return false end
    local new = Chat.LinkAddresses(msg)
    if new == msg then return false end
    return false, new, ...
end

local NOT_PLAYERS = { item = true, spell = true, quest = true, enchant = true, achievement = true, talent = true,
    trade = true }

function Chat.StartLinks()
    local add = ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter or ChatFrame_AddMessageEventFilter
    if add then
        for _, event in ipairs(EVENTS) do add("CHAT_MSG_" .. event, filter) end
    end
    hooksecurefunc("SetItemRef", function(link, text)
        if type(link) ~= "string" or UI.Secret(link) then return end
        if link:sub(1, #PREFIX) == PREFIX then
            return Chat.ShowCopy("Web link", link:sub(#PREFIX + 1))
        end
        -- Alt on a player's name invites: only links to things
        if IsAltKeyDown() and NOT_PLAYERS[link:match("^(%a+):") or ""] then
            local name = (not UI.Secret(text) and type(text) == "string") and (Chat.PlainText(text):match("%[(.-)%]") or "") or ""
            local kind, id = link:match("^(%a+):(%d+)")
            Chat.ShowCopy(name ~= "" and name or "Link", name .. (id and (" (" .. kind .. " " .. id .. ")") or ""))
        end
    end)
end
