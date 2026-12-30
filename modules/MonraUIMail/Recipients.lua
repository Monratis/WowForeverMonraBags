-- Recipient help on the Send tab: our characters in a small window beside the mail, a list under the name box (recent
-- names and friends; guild members and our characters too once something is typed), the typed name completed, and a
-- Pick button that opens the list for the controller.
local UI = MonraUI.UI
local ns = MonraUIMail
local S = UI.STYLE

local R = { open = false, idle = 0, entries = {}, rows = {}, prevLen = 0 }
ns.Recipients = R

local ROWS, ROW_H, WIDTH = 12, 18, 240
local KIND = { alt = "alt", private = "private list", recent = "recent", friend = "friend", guild = "guild", other = "other faction" }

-- the class colour of a class token (the game's colours, the fallback is the text colour)
local function classRGB(token)
    local c = token and ((C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(token))
        or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]))
    if c then return c.r, c.g, c.b end
    return S.text[1], S.text[2], S.text[3]
end

-- a friend list gives the class by its name in the language of the game; the male names last, they win
local tokens
local function tokenOf(localized)
    if type(localized) ~= "string" then return nil end
    if not tokens then
        tokens = {}
        for _, names in ipairs({ LOCALIZED_CLASS_NAMES_FEMALE or {}, LOCALIZED_CLASS_NAMES_MALE or {} }) do
            for token, name in pairs(names) do
                if type(name) == "string" then tokens[name] = token end
            end
        end
    end
    return tokens[localized]
end

local function usable(text)
    return not UI.Secret(text) and type(text) == "string" and text ~= ""
end

local cachedCollect, cachedPrivate
function R.Invalidate()
    cachedCollect = nil
    cachedPrivate = nil
end

-- the people of the Private Friends List addon and their characters we know: its saved table, only read
function R.Private(force)
    if cachedPrivate and not force then return cachedPrivate end
    local out, db = {}, _G.PrivateFriendsListDB
    if type(db) ~= "table" or type(db.people) ~= "table" then
        cachedPrivate = out
        return out
    end
    local realm = "-" .. ns.RealmName()
    for _, person in pairs(db.people) do
        local chars = {}
        for _, info in pairs(type(person.chars) == "table" and person.chars or {}) do
            local name = info.name
            if usable(name) then
                -- our own realm needs no suffix
                if #realm > 1 and name:sub(-#realm) == realm then name = name:sub(1, -#realm - 1) end
                chars[#chars + 1] = { name = name, class = not UI.Secret(info.class) and info.class or nil,
                    level = not UI.Secret(info.level) and info.level or nil }
            end
        end
        if #chars > 0 then
            table.sort(chars, function(x, y) return x.name < y.name end)
            local who = usable(person.label) and person.label or (usable(person.nick) and person.nick or "?")
            out[#out + 1] = { who = who, chars = chars }
        end
    end
    table.sort(out, function(x, y) return x.who:lower() < y.who:lower() end)
    cachedPrivate = out
    return out
end

-- everything we can mail, in the order the list shows it; a name once (R.Build makes the frames)
function R.Collect(force)
    if cachedCollect and not force then return cachedCollect end
    local realm, faction = ns.RealmName(), UnitFactionGroup("player")
    local seen, out = {}, {}
    local function add(e)
        local name = e.target or e.name
        if not usable(name) then return end
        local key = name:lower()
        if seen[key] then return end
        seen[key] = true
        out[#out + 1] = e
    end

    local alts = {}
    local me = ns.PlayerName()
    if usable(me) then
        seen[me:lower()] = true
        if realm and realm ~= "" then seen[(me .. "-" .. realm):lower()] = true end
    end
    for _, a in ipairs(ns.Alts()) do
        if usable(a.name) and type(a.realm) == "string" and not UI.Secret(a.realm) then
            -- this game may name no realm at all: then there is nothing to add to the name
            local sameRealm = a.realm == realm or a.realm == "" or realm == ""
            local sameFaction = faction == nil or a.faction == faction
            alts[#alts + 1] = {
                name = a.name, target = sameRealm and a.name or (a.name .. "-" .. a.realm), class = a.class,
                kind = sameFaction and "alt" or "other", key = a.key, enabled = sameFaction,
                rank = (sameFaction and 0 or 2) + (sameRealm and 0 or 1),
            }
        end
    end
    table.sort(alts, function(x, y)
        if x.rank ~= y.rank then return x.rank < y.rank end
        return x.name < y.name
    end)
    for _, e in ipairs(alts) do add(e) end

    for _, name in ipairs(ns.Recent()) do
        if usable(name) then add({ name = name, target = name, kind = "recent", enabled = true }) end
    end
    for _, person in ipairs(R.Private(force)) do
        for _, c in ipairs(person.chars) do
            add({ name = c.name, target = c.name, class = c.class, kind = "private", enabled = true })
        end
    end
    if C_FriendList and C_FriendList.GetNumFriends and C_FriendList.GetFriendInfoByIndex then
        for i = 1, C_FriendList.GetNumFriends() or 0 do
            local info = C_FriendList.GetFriendInfoByIndex(i)
            if info and usable(info.name) then
                local cls = not UI.Secret(info.className) and tokenOf(info.className) or nil
                add({ name = info.name, target = info.name, class = cls, kind = "friend", enabled = true })
            end
        end
    end
    if IsInGuild and IsInGuild() and GetNumGuildMembers and GetGuildRosterInfo then
        for i = 1, GetNumGuildMembers() or 0 do
            local name, _, _, _, _, _, _, _, _, _, classFile = GetGuildRosterInfo(i)
            if usable(name) then
                local cls = not UI.Secret(classFile) and classFile or nil
                add({ name = name, target = name, class = cls, kind = "guild", enabled = true })
            end
        end
    end
    cachedCollect = out
    return out
end

function R.Pick(target)
    R.open = false
    R.frame:Hide()
    SendMailNameEditBox:SetText(target)
    R.lastText, R.prevLen = target, #target
    SendMailSubjectEditBox:SetFocus()
end

local function makeRow(i)
    local row = {}
    row.button = CreateFrame("Button", nil, R.frame)
    row.button:SetHeight(ROW_H)
    local hi = row.button:CreateTexture(nil, "HIGHLIGHT")
    hi:SetAllPoints()
    hi:SetColorTexture(1, 1, 1, 0.08)
    row.button:SetHighlightTexture(hi)
    row.text = UI.Font(row.button, 12, "LEFT")
    row.text:SetPoint("LEFT", 6, 0)
    row.tag = UI.Font(row.button, 10, "RIGHT")
    row.tag:SetPoint("RIGHT", -24, 0)
    UI.Color(row.tag, S.dim)
    row.remove = ns.Button(row.button, "x", 16, 16)
    row.remove:SetPoint("RIGHT", -3, 0)
    ns.Tip(row.remove, "Remove this character", "It comes back when it logs in again.")
    row.button:SetScript("OnClick", function()
        if row.entry and row.entry.enabled then R.Pick(row.entry.target) end
    end)
    row.remove:SetScript("OnClick", function()
        if row.entry and row.entry.kind == "alt" then
            ns.RemoveAlt(row.entry.key)
            R.Invalidate()
            R.entries = R.Collect()
            R.lastText = nil
            R.Side()
            R.Refresh()
        end
    end)
    row.button:Hide()
    R.rows[i] = row
    return row
end

-- the rows that match what is typed, in the list's order
function R.Refresh()
    if not R.frame then return end
    local raw = SendMailNameEditBox:GetText()
    local typed = (not UI.Secret(raw) and type(raw) == "string") and raw:lower() or ""
    local shown, total = {}, 0
    for _, e in ipairs(R.entries) do
        local match
        if typed == "" then -- nothing typed: the guild is too long a list, and our characters have their own window
            match = e.kind == "recent" or e.kind == "friend"
        else
            match = e.name:lower():find(typed, 1, true)
        end
        if match then
            total = total + 1
            if #shown < ROWS then shown[#shown + 1] = e end
        end
    end
    for i = 1, ROWS do
        local row = R.rows[i] or makeRow(i)
        local e = shown[i]
        if e then
            row.entry = e
            row.button:SetPoint("TOPLEFT", R.frame, "TOPLEFT", 4, -(22 + (i - 1) * ROW_H))
            row.button:SetWidth(WIDTH - 8)
            local label = e.target
            row.text:SetText(label)
            if e.enabled then
                row.text:SetTextColor(classRGB(e.class))
            else
                UI.Color(row.text, S.dim)
            end
            row.tag:SetText(KIND[e.kind] or "")
            row.remove:SetShown(e.kind == "alt")
            row.button:Show()
        else
            row.entry = nil
            row.button:Hide()
        end
    end
    if total == 0 then
        R.head:SetText(typed == "" and "Type a name" or "No match: type another name")
    elseif total > ROWS then
        R.head:SetText(("Recipients: %d, type to narrow down"):format(total))
    else
        R.head:SetText(("Recipients: %d"):format(total))
    end
    R.frame:SetHeight(22 + math.max(1, #shown) * ROW_H + 6)
    R.frame:SetWidth(WIDTH)
    -- with nobody to offer it is only in the way of the letter: out of sight until there is a name
    R.frame:SetAlpha(total > 0 and 1 or 0)
end

-- the small window beside the mail: our characters, a click fills the name
local SIDE_ROWS, SIDE_WIDTH = 16, 244
-- the private friends go under our characters while both fit the height of the mail window, else beside them
function R.Place()
    if not R.people then return end
    R.people:ClearAllPoints()
    R.people:SetPoint("TOPLEFT", R.side, "BOTTOMLEFT", 0, -4)
end

-- how many lines of friends fit under our characters
local function room()
    local left = MailFrame:GetHeight() - 42 - R.side:GetHeight() - 4 - 32
    return math.max(3, math.floor(left / ROW_H))
end

function R.Side()
    if not R.side then return end
    R.entries = R.Collect()
    local n = 0
    for _, e in ipairs(R.entries) do
        if (e.kind == "alt" or e.kind == "other") and e.key and n < SIDE_ROWS then
            n = n + 1
            local row = R.sideRows[n]
            row.entry = e
            row.text:SetText(e.target)
            if e.enabled then row.text:SetTextColor(classRGB(e.class)) else UI.Color(row.text, S.dim) end
            row.button:Show()
        end
    end
    for i = n + 1, SIDE_ROWS do
        R.sideRows[i].entry = nil
        R.sideRows[i].button:Hide()
    end
    R.sideHint:SetShown(n == 0)
    R.side:SetHeight(26 + (n == 0 and 46 or n * ROW_H) + 6)
    R.People(0)
    R.Place()
end

local function buildSide()
    local side = CreateFrame("Frame", nil, SendMailFrame)
    R.side, R.sideRows = side, {}
    side:SetWidth(SIDE_WIDTH)
    side:SetPoint("TOPLEFT", MailFrame, "TOPLEFT", 8, -34) -- under the tabs
    side:EnableMouse(true)
    UI.Skin.Plate(side, S.field, 0.45, nil, S.edge, 0)
    local head = UI.Font(side, 13, "LEFT")
    head:SetPoint("TOPLEFT", 8, -7)
    head:SetText("Your characters")
    UI.Color(head, UI.Skin.AMBER)
    R.sideHint = UI.Font(side, 11, "LEFT")
    R.sideHint:SetPoint("TOPLEFT", 8, -28)
    R.sideHint:SetWidth(SIDE_WIDTH - 16)
    R.sideHint:SetWordWrap(true)
    R.sideHint:SetText("Log in once on another character and it is listed here.")
    UI.Color(R.sideHint, S.dim)
    for i = 1, SIDE_ROWS do
        local row = {}
        row.button = CreateFrame("Button", nil, side)
        row.button:SetSize(SIDE_WIDTH - 8, ROW_H)
        row.button:SetPoint("TOPLEFT", 4, -(26 + (i - 1) * ROW_H))
        local hi = row.button:CreateTexture(nil, "HIGHLIGHT")
        hi:SetAllPoints()
        hi:SetColorTexture(1, 1, 1, 0.08)
        row.button:SetHighlightTexture(hi)
        row.text = UI.Font(row.button, 12, "LEFT")
        row.text:SetPoint("LEFT", 4, 0)
        row.text:SetPoint("RIGHT", -22, 0)
        row.remove = ns.Button(row.button, "x", 16, 16)
        row.remove:SetPoint("RIGHT", -1, 0)
        ns.Tip(row.remove, "Remove this character", "It comes back when it logs in again.")
        row.button:SetScript("OnClick", function()
            if row.entry and row.entry.enabled then R.Pick(row.entry.target) end
        end)
        row.remove:SetScript("OnClick", function()
            if row.entry then
                ns.RemoveAlt(row.entry.key)
                R.Invalidate()
                R.lastText = nil
                R.Side()
                R.Refresh()
            end
        end)
        row.button:Hide()
        R.sideRows[i] = row
    end
    side:SetScript("OnShow", function() R.Side() end)
    R.Side()
end

-- and under or beside it: the private friends, each with the characters we know
local PEOPLE_ROWS = 21
local function buildPeople()
    local panel = CreateFrame("Frame", nil, SendMailFrame)
    R.people, R.peopleRows, R.scroll = panel, {}, 0
    panel:SetWidth(SIDE_WIDTH)
    panel:EnableMouse(true)
    UI.Skin.Plate(panel, S.field, 0.45, nil, S.edge, 0)
    local head = UI.Font(panel, 13, "LEFT")
    head:SetPoint("TOPLEFT", 8, -7)
    head:SetText("Private friends")
    UI.Color(head, UI.Skin.AMBER)
    for i = 1, PEOPLE_ROWS do
        local row = {}
        row.button = CreateFrame("Button", nil, panel)
        row.button:SetSize(SIDE_WIDTH - 8, ROW_H)
        row.button:SetPoint("TOPLEFT", 4, -(26 + (i - 1) * ROW_H))
        local hi = row.button:CreateTexture(nil, "HIGHLIGHT")
        hi:SetAllPoints()
        hi:SetColorTexture(1, 1, 1, 0.08)
        row.button:SetHighlightTexture(hi)
        row.text = UI.Font(row.button, 12, "LEFT")
        row.level = UI.Font(row.button, 10, "RIGHT")
        row.level:SetPoint("RIGHT", -4, 0)
        UI.Color(row.level, S.dim)
        row.button:SetScript("OnClick", function()
            if row.target then R.Pick(row.target) end
        end)
        R.peopleRows[i] = row
    end
    R.up = ns.Button(panel, "^", 18, 16)
    R.up:SetPoint("TOPRIGHT", -24, -5)
    R.down = ns.Button(panel, "v", 18, 16)
    R.down:SetPoint("TOPRIGHT", -4, -5)
    R.up:SetScript("OnClick", function() R.People(-6) end)
    R.down:SetScript("OnClick", function() R.People(6) end)
    panel:EnableMouseWheel(true)
    panel:SetScript("OnMouseWheel", function(_, delta) R.People(-delta * 3) end)
    panel:SetScript("OnShow", function() R.People() end)
end

-- the lines: a person's name, then their characters; `step` scrolls
function R.People(step)
    if not R.people then return end
    local lines = {}
    for _, person in ipairs(R.Private()) do
        lines[#lines + 1] = { who = person.who }
        for _, c in ipairs(person.chars) do lines[#lines + 1] = c end
    end
    R.people:SetShown(#lines > 0)
    local fit = math.min(PEOPLE_ROWS, room())
    local over = math.max(0, #lines - fit)
    R.scroll = math.max(0, math.min(over, (R.scroll or 0) + (step or 0)))
    R.up:SetShown(over > 0)
    R.down:SetShown(over > 0)
    for i = 1, PEOPLE_ROWS do
        local row, line = R.peopleRows[i], i <= fit and lines[R.scroll + i] or nil
        row.target = line and line.name
        row.button:SetShown(line ~= nil)
        if line then
            row.text:ClearAllPoints()
            row.text:SetPoint("LEFT", line.who and 4 or 14, 0)
            row.text:SetPoint("RIGHT", -24, 0)
            row.text:SetText(line.who or line.name)
            if line.who then UI.Color(row.text, S.dim) else row.text:SetTextColor(classRGB(line.class)) end
            row.level:SetText(line.level and line.level > 0 and line.level or "")
        end
    end
    R.people:SetHeight(26 + math.max(1, math.min(#lines, fit)) * ROW_H + 6)
    R.Place()
end

-- typed text completed to the first name it starts; the rest of it is selected, so typing goes on over it
local function complete(text)
    local low = text:lower()
    for _, e in ipairs(R.entries) do
        if e.enabled and #e.target > #text and e.target:lower():sub(1, #low) == low then
            SendMailNameEditBox:SetText(e.target)
            pcall(SendMailNameEditBox.HighlightText, SendMailNameEditBox, #text, #e.target)
            R.lastText, R.prevLen = e.target, #e.target
            return
        end
    end
end

local function show()
    R.entries = R.Collect()
    R.frame:Show()
    R.lastText = nil
end

local function hide()
    R.frame:Hide()
end

function R.Build()
    if R.frame then return end
    R.frame = CreateFrame("Frame", nil, SendMailFrame)
    R.frame:SetWidth(WIDTH)
    R.frame:SetFrameStrata("DIALOG")
    R.frame:SetFrameLevel(SendMailFrame:GetFrameLevel() + 40)
    R.frame:SetPoint("TOPLEFT", SendMailNameEditBox, "BOTTOMLEFT", 0, -4)
    UI.Skin.Plate(R.frame, S.bg, 1, nil, S.edge, 0.8)
    R.frame:Hide()
    R.head = UI.Font(R.frame, 12, "LEFT")
    R.head:SetPoint("TOPLEFT", 6, -6)
    UI.Color(R.head, S.text)
    for i = 1, ROWS do makeRow(i) end
    buildSide()
    buildPeople()
    R.People()

    SendMailNameEditBox:HookScript("OnTextChanged", function(_, isUserInput)
        R.userTyped = isUserInput and true or false
    end)

    local events = CreateFrame("Frame")
    events:RegisterEvent("GUILD_ROSTER_UPDATE")
    events:RegisterEvent("FRIENDLIST_UPDATE")
    events:SetScript("OnEvent", function()
        R.Invalidate()
    end)
    SendMailFrame:HookScript("OnShow", function()
        R.Invalidate()
        local cur = SendMailNameEditBox:GetText()
        local text = (not UI.Secret(cur) and type(cur) == "string") and cur or ""
        R.lastText, R.prevLen = text, #text
        R.userTyped = false
    end)

    -- inside the To box, at its right end (the cost of the letter is written beside it)
    R.button = ns.Button(SendMailNameEditBox, "Pick", 36, 18)
    R.button:SetPoint("RIGHT", SendMailNameEditBox, "RIGHT", -3, 0)
    R.button.label:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
    ns.Tip(R.button, "Pick a recipient", "Recent names and friends; type to search the guild and your characters too.")
    R.button:SetScript("OnClick", function()
        R.open = not R.open
        if R.open then show() else hide() end
    end)

    -- while the name is typed, the list is there; it stays a moment after the mouse leaves it
    R.Tick = function(elapsed)
        if not SendMailFrame:IsShown() then
            R.open = false
            hide()
            return
        end
        local box = SendMailNameEditBox
        local raw = box:GetText()
        local text = (not UI.Secret(raw) and type(raw) == "string") and raw or ""
        if text ~= "" then R.lastName = text end
        local focused = box:HasFocus() and true or false
        if R.open or focused then
            R.idle = 0
            if not R.frame:IsShown() then
                show()
                R.lastText, R.prevLen = text, #text
                R.userTyped = false
                R.Refresh()
            end
            if text ~= R.lastText then
                local grew = #text > (R.prevLen or 0)
                R.lastText, R.prevLen = text, #text
                if focused and grew and R.userTyped then complete(text) end
                R.userTyped = false
                R.Refresh()
            end
        elseif R.frame:IsShown() then
            if R.frame:IsMouseOver() then
                R.idle = 0
            else
                R.idle = R.idle + elapsed
                if R.idle > 0.25 then hide() end
            end
        end
    end
    ns.Every(R.Tick)
end
