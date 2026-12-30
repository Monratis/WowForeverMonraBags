-- The Chat page of Monra UI's settings window: its own row of pages, every setting one button.
local F = MonraUI
local UI = F.UI
local STYLE = UI.STYLE
local Chat = UI.Chat

local function onOff(value) return value and "On" or "Off" end

local function step(values, now, mouse)
    local at = 1
    for i, value in ipairs(values) do
        if value == now then at = i end
    end
    return values[(at - 1 + (mouse == "RightButton" and -1 or 1)) % #values + 1]
end

-- a row that goes round the values of one setting; `names`: a table or a function for how a value reads
local function row(label, key, values, names)
    return { label = label,
        text = function()
            local value = Chat.Settings()[key]
            if type(names) == "function" then return names(value) end
            if names then return names[value] or tostring(value) end
            if type(value) == "boolean" then return onOff(value) end
            return tostring(value)
        end,
        click = function(mouse) Chat.Settings()[key] = step(values, Chat.Settings()[key], mouse) end }
end

local function switch(label, key, names) return row(label, key, { false, true }, names) end

local function faceRow(label, key, first)
    return { label = label,
        text = function()
            local now = Chat.Settings()[key]
            if first and now == first[1] then return first[2] end
            for _, entry in ipairs(Chat.Faces()) do
                if entry[1] == now then return entry[2] end
            end
            return now
        end,
        click = function(mouse)
            local values = {}
            if first then values[1] = first[1] end
            for _, entry in ipairs(Chat.Faces()) do values[#values + 1] = entry[1] end
            Chat.Settings()[key] = step(values, Chat.Settings()[key], mouse)
        end }
end

-- a colour of the player's own: the game's picker
local function pick(key)
    local set = Chat.Settings()
    set.custom = set.custom or {}
    local was = set.custom[key] or { 1, 1, 1 }
    if not (ColorPickerFrame and ColorPickerFrame.SetupColorPickerAndShow) then return end
    local function take(r, g, b)
        set.custom[key] = { r, g, b }
        if UI.ModuleOn("chat") then Chat.Apply() end
    end
    ColorPickerFrame:SetupColorPickerAndShow({ r = was[1], g = was[2], b = was[3],
        swatchFunc = function() take(ColorPickerFrame:GetColorRGB()) end,
        cancelFunc = function() take(was[1], was[2], was[3]) end })
end

local function colorRow(label, key, values, names)
    local made = row(label, key, values, names)
    local go = made.click
    made.click = function(mouse)
        go(mouse)
        if Chat.Settings()[key] == "custom" then pick(key) end
    end
    return made
end

local function percent(v) return ("%d%%"):format(math.floor(v * 100 + 0.5)) end
local function seconds(v) return v .. " s" end
local function asGame(v) return v == 0 and "As the game has it" or tostring(v) end
local COLORS = { "white", "gold", "theme", "accent", "class", "grey", "custom" }
local COLOR_NAMES = { white = "White", gold = "Gold", theme = "Theme", accent = "Accent", class = "Class",
    grey = "Grey", subtle = "Faint white", custom = "Your own..." }

-- The game keeps the time on lines as one format string (none = off). The page shows it as two choices: what is
-- written and on which clock. The clock is also kept by us (the minimap shows it too).
local STAMPS = {
    ["24"] = { min = "%H:%M ", sec = "%H:%M:%S " },
    ["12"] = { min = "%I:%M %p ", sec = "%I:%M:%S %p " },
}
local CLOCK_NAMES = { ["24"] = "24-hour", ["12"] = "12-hour AM/PM" }

local function stamp()
    local value = C_CVar.GetCVar("showTimestamps")
    if value and value ~= "none" then return value end
end

local function precision()
    local value = stamp()
    if not value then return "off" end
    return value:find("%S", 1, true) and "sec" or "min"
end

local function setStamp(hours, what)
    UI.DB().clock = hours
    C_CVar.SetCVar("showTimestamps", what == "off" and "none" or STAMPS[hours][what])
end

local TEXTURE_NAMES = { flat = "Flat", gradient = "Gradient", bar = "Classic bar", raid = "Raid bar" }
for _, entry in ipairs(Chat.PATTERNS) do TEXTURE_NAMES[entry[1]] = entry[2] end

local function textureRow()
    local made = row("Background texture", "texture", {}, function(v) return TEXTURE_NAMES[v] or (v:gsub("^lsm:", "")) end)
    made.click = function(mouse) Chat.Settings().texture = step(Chat.Textures(), Chat.Settings().texture, mouse) end
    return made
end

local PAGES = {
    { "Panel", {
        row("When the chat is seen", "show", { "always", "mouseover", "combat", "peace" },
            { always = "Always", mouseover = "Under the pointer", combat = "In combat", peace = "Out of combat" }),
        row("Background strength", "alpha", { 0, 0.25, 0.5, 0.65, 0.75, 0.9, 0.95, 1 }, percent),
        colorRow("Background colour", "bg", { "theme", "slate", "black", "custom" },
            { theme = "Theme", slate = "Slate", black = "Black", custom = "Your own..." }),
        textureRow(),
        row("Texture strength", "textureStrength", { 0.5, 0.75, 1, 1.5, 2 }, percent),
        row("Border thickness", "border", { 0, 1, 2, 3 }),
        colorRow("Border colour", "borderColor", { "subtle", "theme", "accent", "class", "white", "custom" }, COLOR_NAMES),
        row("Border away from the text", "borderOut", { -3, 0, 2, 4, 6 }),
        switch("Dim when nothing happens", "idle"),
        row("Dim after", "idleDelay", { 5, 10, 15, 30, 60, 120 }, seconds),
        row("Dim by", "idleStrength", { 0.25, 0.4, 0.6, 0.8, 1 }, percent),
        switch("Stay lit in combat", "wakeCombat"),
        switch("Arrow to the newest line on the panel", "scrollOnPanel"),
        switch("Tabs inside the panel", "tabsInside"),
        { label = "Size (drag the corner in Edit UI)",
            text = function() return ("%d x %d"):format(ChatFrame1:GetWidth(), ChatFrame1:GetHeight()) end,
            click = function(mouse)
                if mouse == "RightButton" then return Chat.ResetSize() end
                if MonraHub and MonraHub.frame then MonraHub.frame:Hide() end
                UI.SetUnlocked(true)
            end },
        { label = "Main window locked in place",
            text = function() return onOff(ChatFrame1.isLocked) end,
            click = function() if FCF_SetLocked then FCF_SetLocked(ChatFrame1, not ChatFrame1.isLocked) end end },
    } },
    { "Windows", {}, custom = true },
    { "Text", {
        faceRow("Letters", "face"),
        row("Font size change", "font", { -3, -2, -1, 0, 1, 2, 3, 4, 5, 6 },
            function(v) return (v > 0 and "+" or "") .. v end),
        row("Edge of the letters", "outline", { "shadow", "outline", "thick" },
            { shadow = "Shadow", outline = "Outline", thick = "Thick outline" }),
        row("Space between lines", "spacing", { 0, 1, 2, 3, 4, 6 }),
        switch("Old lines fade away", "fade"),
        row("Typing line", "top", { false, true }, { [false] = "Below the chat", [true] = "Above the chat" }),
        faceRow("Typing letters face", "editFace", { "chat", "As the chat" }),
        row("Typing line height", "editHeight", { 26, 28, 32, 36, 40, 48 }),
        row("Typing letters", "editSize", { 0, 11, 12, 13, 14, 16, 18 },
            function(v) return v == 0 and "As the chat" or tostring(v) end),
    } },
    { "Lines", {
        row("Channel names", "channels", { "full", "zone", "short", "number" },
            { full = "Full", zone = "3. Trade", short = "T, Gen, P", number = "3, G, P" }),
        switch("Colour WTS, LF and prices", "trade"),
        { label = "Time on lines",
            text = function()
                local value = stamp()
                if not value then return "Off" end
                local ok, out = pcall(date, value, time())
                return ok and out or value
            end,
            click = function(mouse) setStamp(UI.Clock(), step({ "off", "min", "sec" }, precision(), mouse)) end },
        { label = "Clock",
            text = function()
                local hours = UI.Clock()
                local ok, out = pcall(date, STAMPS[hours].min, time())
                local sample = ok and type(out) == "string" and (out:gsub(" $", "")) or ""
                return ("%s (%s)"):format(CLOCK_NAMES[hours], sample)
            end,
            click = function(mouse) setStamp(step({ "24", "12" }, UI.Clock(), mouse), precision()) end },
        switch("Time on system and loot lines too", "stampAll"),
        { label = "Class colours on the speaker's name",
            text = function() return onOff(Chat.ClassNames()) end,
            click = function() Chat.SetClassNames(not Chat.ClassNames()) end },
        switch("Class colours on names in the text", "namesInText"),
        switch("Tooltip when pointing at a link", "hover"),
        switch("Keep lines over a reload", "history"),
        row("Lines kept per window", "keep", { 50, 100, 200, 500 }),
        switch("Loot rolls: only who won", "rolls"),
        switch("Loot rolls: show each item as it starts", "rollStarts"),
        { label = "Text of the open window", text = function() return "Copy" end,
            click = function() Chat.CopyWindow() end },
    } },
    { "Tabs", {
        faceRow("Tab letters", "tabFace", { "chat", "As the chat" }),
        row("Tab letter size", "tabSize", { 10, 11, 12, 13, 14, 16 }),
        colorRow("Name colour", "tabColor", COLORS, COLOR_NAMES),
        colorRow("Name colour of the open tab", "tabActive", COLORS, COLOR_NAMES),
        row("Tab background", "tabBg", { "none", "faint", "solid" },
            { none = "None", faint = "Faint", solid = "Solid" }),
        row("Tab texture", "tabTexture", { "flat", "gradient", "bar" },
            { flat = "Flat", gradient = "Gradient", bar = "Classic bar" }),
        colorRow("Tab background colour", "tabBgColor", { "theme", "custom" },
            { theme = "Theme", custom = "Your own..." }),
        switch("Line under the open tab", "underline"),
        colorRow("Colour of that line", "underlineColor", COLORS, COLOR_NAMES),
        switch("Border round the open tab", "tabBorder"),
        row("Tab height", "tabHeight", { 0, 22, 24, 28, 32 }, asGame),
        row("Room beside the name", "tabPad", { 0, 6, 10, 14, 18 }, asGame),
        row("Space between tabs", "tabGap", { 0, 1, 3, 6, 10 }, asGame),
    } },
    { "Buttons", {
        row("Side buttons", "sidebar", { "always", "mouseover", "never" },
            { always = "Always", mouseover = "Under the pointer", never = "Hidden" }),
        row("On which side", "side", { "auto", "left", "right" },
            { auto = "Where there is room", left = "Left", right = "Right" }),
        switch("Their background", "sideBg"),
        row("Width of the strip", "sideWidth", { 22, 26, 30, 36 }),
        row("Apart from the chat", "sideApart", { 0, 2, 5, 10 }),
        colorRow("Picture colour", "iconColor", COLORS, COLOR_NAMES),
        row("Picture size", "iconSize", { 12, 14, 16, 18, 20, 24 }),
        row("Space between pictures", "iconSpace", { 0, 3, 5, 8, 12 }),
        switch("Move pictures with Shift + drag", "freeIcons"),
        { label = "Pictures back in their places", text = function() return "Reset" end,
            click = function()
                local set = Chat.IconSettings()
                wipe(set.places)
                wipe(set.order)
            end },
    } },
    { "Icons", {} },
    { "Whispers", {
        { label = "Sound of a whisper",
            text = function()
                for _, entry in ipairs(Chat.SOUNDS) do
                    if entry[1] == Chat.Settings().whisper then return entry[2] end
                end
            end,
            click = function(mouse)
                local values = {}
                for i, entry in ipairs(Chat.SOUNDS) do values[i] = entry[1] end
                Chat.Settings().whisper = step(values, Chat.Settings().whisper, mouse)
                Chat.PlayWhisper()
            end },
        switch("Note on the screen for a whisper", "alert"),
        switch("With what was said", "alertText"),
        row("The note stays", "alertTime", { 3, 5, 8, 12 }, seconds),
        { label = "See the note", text = function() return "Show" end,
            click = function() Chat.Alert("Someone", "This is how a whisper will look.") end },
    } },
}

-- one row per picture: a click shows or hides it, a right click moves it up
local iconRows
for _, page in ipairs(PAGES) do
    if page[1] == "Icons" then iconRows = page[2] end
end
for _, info in ipairs(Chat.ICONS) do
    iconRows[#iconRows + 1] = { icon = info.key,
        label = info.label,
        text = function() return Chat.IconSettings().icons[info.key] and "Shown" or "Hidden" end,
        click = function(mouse)
            local set = Chat.IconSettings()
            if mouse == "RightButton" then return Chat.MoveIcon(info.key, -1) end
            set.icons[info.key] = not set.icons[info.key]
        end }
end

local function button(parent, w, h, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.bg = UI.Fill(b, "BACKGROUND", STYLE.panel)
    b.bg:SetAllPoints()
    b.edges = UI.Border(b)
    for _, edge in ipairs(b.edges) do UI.Paint(edge, STYLE.border) end
    b.text = UI.Font(b, 12, "CENTER")
    b.text:SetPoint("CENTER")
    b:SetScript("OnEnter", function(self) UI.Paint(self.bg, STYLE.panelHi) end)
    b:SetScript("OnLeave", function(self) UI.Paint(self.bg, STYLE.panel) end)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", onClick)
    return b
end

local function build(window)
    local board = CreateFrame("Frame", nil, window)
    local page = 1
    board.tabs, board.rows = {}, {}

    function board.Refresh()
        for i, tab in ipairs(board.tabs) do
            for _, edge in ipairs(tab.edges) do UI.Paint(edge, i == page and STYLE.accent or STYLE.border) end
            UI.Color(tab.text, i == page and STYLE.accent or STYLE.text)
        end
        local rows = PAGES[page][2]
        -- the windows and channels have a page of their own making
        if PAGES[page].custom and not board.custom then
            board.custom = Chat.BuildWindows(board)
            board.custom:SetPoint("TOPLEFT", 0, -30)
        end
        if board.custom then
            board.custom:SetShown(PAGES[page].custom == true)
            if PAGES[page].custom then board.custom.Refresh() end
        end
        board.hint:SetShown(not PAGES[page].custom)
        -- the pictures are listed in the order they stand
        if PAGES[page][1] == "Icons" then
            local at = {}
            for i, key in ipairs(Chat.IconSettings().order) do at[key] = i end
            table.sort(rows, function(a, b) return (at[a.icon] or 99) < (at[b.icon] or 99) end)
        end
        for i, line in ipairs(board.rows) do
            local info = rows[i]
            line.info = info
            line:SetShown(info ~= nil)
            if info then
                line.label:SetText(info.label)
                line.value.text:SetText(info.text() or "")
            end
        end
        board.hint:SetText(PAGES[page][1] == "Icons" and "Click: show or hide. Right click: move up."
            or "Right click goes back.")
    end

    local width = (468 - (#PAGES - 1) * 3) / #PAGES
    for i, info in ipairs(PAGES) do
        local tab = button(board, width, 22, function()
            page = i
            board.Refresh()
        end)
        tab.text:SetText(info[1])
        tab:SetPoint("TOPLEFT", (i - 1) * (width + 3), 0)
        board.tabs[i] = tab
    end

    local longest = 0
    for _, info in ipairs(PAGES) do longest = math.max(longest, #info[2]) end
    for i = 1, longest do
        local line = CreateFrame("Frame", nil, board)
        line:SetSize(468, 24)
        line:SetPoint("TOPLEFT", 0, -30 - (i - 1) * 27)
        line.label = UI.Font(line, 12)
        line.label:SetPoint("LEFT", 2, 0)
        UI.Color(line.label, STYLE.text)
        line.value = button(line, 180, 22, function(_, mouse)
            line.info.click(mouse)
            if UI.ModuleOn("chat") then Chat.Apply() end
            board.Refresh()
        end)
        line.value:SetPoint("RIGHT")
        board.rows[i] = line
    end

    board.hint = UI.Font(board, 11)
    board.hint:SetPoint("BOTTOMLEFT", 2, 2)
    UI.Color(board.hint, STYLE.dim)
    board.Refresh()
    return board
end

Chat.PAGES = PAGES
UI.HubPage(function(api, parent)
    UI.HubCanvas(api, parent, "Chat", 460, build)
end)
