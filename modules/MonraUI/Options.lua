-- The settings window of the unit frames (/mui): a frame picked on the left, a preview, its choices below.
-- Flat dark panels in the style of the other Monra windows.
local F = MonraUI
local unpack = unpack or table.unpack
local UI = F.UI
local Options = {}
UI.Options = Options

local STYLE = UI.STYLE

local TEXTS = { "percent", "value", "both", "none" }
local TEXT_NAMES = { percent = "Percent", value = "Health", both = "Health and percent", none = "Nothing" }

local function hasCast(spec) return spec.cast ~= nil end
local function canBeElite(spec) return spec.unit ~= "player" and spec.unit ~= "pet" end

-- page: "frame" and "marks" belong to the picked frame, "look" to all of them, "general" switches the bags, "experimental"
-- and "windows" (its two halves) everything that is not finished yet
local ROWS = {
    { page = "general", key = "easybags", label = "Module: Bags and bank", toggle = true, module = true },
    { page = "experimental", key = "units", label = "Module: Unit frames", toggle = true, module = true },
    { page = "experimental", key = "group", label = "Module: Party and raid frames", toggle = true, module = true },
    { page = "experimental", key = "healer", label = "Module: Healer", toggle = true, module = true },
    { page = "experimental", key = "buffs", label = "Module: Buffs", toggle = true, module = true },
    { page = "experimental", key = "bars", label = "Module: Action bars", toggle = true, module = true },
    { page = "experimental", key = "chat", label = "Module: Chat", toggle = true, module = true },
    { page = "experimental", key = "autopad", label = "Module: Automatic Gamepad UI", toggle = true, module = true },
    { page = "experimental", key = "padback", label = "Automatic Gamepad UI: back with the keyboard", toggle = true,
        value = function() return UI.InputMode.SwitchesBack() end,
        only = function() return UI.InputMode ~= nil end },
    { page = "windows", key = "skinchar", label = "New look: character windows", toggle = true, module = true },
    { page = "windows", key = "skintrade", label = "New look: trading windows", toggle = true, module = true },
    { page = "windows", key = "skinworld", label = "New look: world windows", toggle = true, module = true },
    { page = "windows", key = "skinsocial", label = "New look: social windows", toggle = true, module = true },
    { page = "windows", key = "skinsystem", label = "New look: menus and tooltips", toggle = true, module = true },
    { page = "windows", key = "skinhud", label = "New look: minimap and buffs", toggle = true, module = true },
    { page = "windows", key = "skinmail", label = "Mail: new look and helpers", toggle = true, module = true },
    { page = "experimental", key = "pad", label = "Gamepad cross bar", toggle = true,
        only = function() return UI.Bars ~= nil end },
    { page = "experimental", key = "portraits", label = "Portraits (unit and party frames)", toggle = true,
        only = function() return UI.Frames ~= nil end },
    { page = "bars", key = "bar", label = "Which bar", step = 1, limits = { 1, 8 } },
    { page = "bars", key = "shown", label = "Shown", toggle = true },
    { page = "bars", key = "buttons", label = "Buttons", step = 1, limits = { 1, 12 } },
    { page = "bars", key = "row", label = "In a row", step = 1, limits = { 1, 12 } },
    { page = "bars", key = "size", label = "Size", step = 2, limits = { 20, 64 } },
    { key = "w", label = "Width", step = 4 },
    { key = "h", label = "Height", step = 2 },
    { key = "power", label = "Power bar height (0 hides it)", step = 1 },
    { key = "text", label = "Health text", choice = TEXTS, names = TEXT_NAMES },
    { key = "name", label = "Name", toggle = true },
    { key = "level", label = "Level", toggle = true },
    { key = "portrait", label = "Portrait", toggle = true },
    { key = "cast", label = "Cast bar", toggle = true, only = hasCast },
    { key = "castHeight", label = "Cast bar height", step = 2, only = hasCast },
    { page = "marks", key = "marker", label = "Raid marker", toggle = true },
    { page = "marks", key = "leader", label = "Group leader", toggle = true },
    { page = "marks", key = "combat", label = "In combat", toggle = true },
    { page = "marks", key = "elite", label = "Elite or rare", toggle = true, only = canBeElite },
    { page = "look", key = "texture", label = "Bar texture", choice = { "painted", "flat", "blizzard", "raid" },
        names = { painted = "Painted", flat = "Flat", blizzard = "Classic", raid = "Raid" } },
    { page = "look", key = "class", label = "Health in class colours", toggle = true },
    { page = "look", key = "dark", label = "Dark health bars", toggle = true },
    { page = "look", key = "border", label = "Border thickness", step = 1, limits = { 0, 3 } },
    { page = "look", key = "font", label = "Font size change", step = 1, limits = { -3, 5 } },
}

-- Monra UI's own theme: a click takes the next one, a right click the one before
if UI.THEME then
    ROWS[#ROWS + 1] = { page = "look", key = "theme", label = "Theme of Monra UI",
        text = function() return UI.THEME.Label() end,
        click = function(mouse) UI.THEME.Next(mouse == "RightButton" and -1 or 1) end }
end

local window, selected, page = nil, "player", "frame"
local extraPages = {}
-- A module's own pages: rows with `label`, `text()` and `click(mouseButton)`; `applied` runs after a click.
function UI.AddPages(pages, rows, applied)
    for _, info in ipairs(pages) do extraPages[#extraPages + 1] = info end
    for _, row in ipairs(rows) do
        row.applied = applied
        ROWS[#ROWS + 1] = row
    end
end
local barPick = { bar = 1 }
local changed = false -- a part was switched: the game has to be reloaded

local function onFrames() return page == "frame" or page == "marks" end

-- pages without the unit preview box: their rows start at the top of the window
local NO_PREVIEW = { windows = true, general = true, experimental = true, bars = true, buffs = true }

local function pageOf(info) return info.page or "frame" end
local function experimental(name) return name == "experimental" or name == "windows" end
-- the pages of switches: the bags, the unfinished modules, and the game windows with the new look
local function switches(name) return name == "general" or experimental(name) end

local function framesOn() return UI.ModuleOn("units") or UI.ModuleOn("group") end

-- the frame pages come with the Unit Frames module; a module's settings show only once it is switched on
local function order() return UI.Units and framesOn() and UI.Units.ORDER or {} end

-- the module a page added by UI.AddPages belongs to
local PAGE_MODULE = { heal = "healer", healkeys = "healer", healpad = "healer", buffs = "buffs", chat = "chat" }

-- the table a row reads and writes
local function settingsFor(info)
    if pageOf(info) == "look" then return UI.Frames.Look() end
    if switches(pageOf(info)) then return UI.DB() end
    if pageOf(info) == "bars" then
        if info.key == "bar" then return barPick end
        return UI.Bars.Settings(barPick.bar)
    end
    return UI.Units.Settings(selected)
end

local function panel(parent, color)
    local f = CreateFrame("Frame", nil, parent)
    UI.Fill(f, "BACKGROUND", color):SetAllPoints()
    for _, edge in ipairs(UI.Border(f)) do UI.Paint(edge, STYLE.border) end
    return f
end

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

local function mark(tab, on)
    for _, edge in ipairs(tab.edges) do UI.Paint(edge, on and STYLE.accent or STYLE.border) end
    UI.Color(tab.text, on and STYLE.accent or STYLE.text)
end

local function refresh()
    local spec = UI.Units and UI.Units.SPECS[selected]
    for unit, tab in pairs(window.tabs) do mark(tab, onFrames() and unit == selected) end
    mark(window.general, page == "general")
    mark(window.experimental, experimental(page))
    for name, tab in pairs(window.halves) do
        tab:SetShown(experimental(page))
        mark(tab, page == name)
    end
    if window.look then mark(window.look, page == "look") end
    if window.bars then mark(window.bars, page == "bars") end
    for key, tab in pairs(window.extra) do mark(tab, page == key) end
    -- a module's own page takes the whole right side; General, Action bars and Buffs have no preview box
    window.stage:SetShown(not window.boards[page] and not NO_PREVIEW[page])
    for key, board in pairs(window.boards) do
        board:SetShown(page == key)
        if page == key then board.Refresh() end
    end
    for name, tab in pairs(window.pages) do
        tab:SetShown(onFrames())
        mark(tab, page == name)
    end
    if window.preview then window.preview:Show_(selected) end
    window.reset.text:SetText(page == "look" and "Reset the look" or "Reset this frame")
    window.empty:SetShown(not window.preview)
    window.move.text:SetText("Move the frames")
    window.bottom()
    -- General has no preview: its switches start at the top and sit a little apart
    local step = switches(page) and 26 or 27
    window.list:ClearAllPoints()
    -- the rows sit under the preview, below the Size and text / Marks tabs on the frame pages
    local top = experimental(page) and -80 or NO_PREVIEW[page] and -44 or onFrames() and -244 or -216
    window.list:SetPoint("TOPLEFT", window, "TOPLEFT", 178, top)
    local y = 0
    for _, row in ipairs(window.rows) do
        local info = row.info
        local shown = pageOf(info) == page and (not info.only or info.only(spec))
        local set = shown and not info.text and settingsFor(info) or nil
        row:SetShown(shown)
        if shown then
            row:SetPoint("TOPLEFT", window.list, "TOPLEFT", 0, -y)
            y = y + step
        end
        if shown and info.text then
            row.label:SetText(type(info.label) == "function" and info.label() or info.label)
            row.value.text:SetText(info.text())
        elseif not set then -- a hidden row may belong to a module that is not loaded
        elseif info.toggle then
            local on = set[info.key]
            if info.module then on = UI.ModuleOn(info.key) end
            if info.value then on = info.value() end
            row.value.text:SetText(on and "On" or "Off")
            UI.Color(row.value.text, on and STYLE.accent or STYLE.muted)
        elseif info.choice then
            row.value.text:SetText(info.names[set[info.key]])
        else
            row.number:SetText(set[info.key])
        end
    end
    window.note:SetShown(switches(page))
    window.note:ClearAllPoints()
    window.note:SetPoint("TOPLEFT", window.list, "TOPLEFT", 2, -(y + 6))
    window.note:SetText(experimental(page)
        and "Experimental: not finished yet, use at your own risk.\nA switch takes effect after a reload."
        or "A module switch takes effect after a reload.")
end

local function change(info, value)
    if switches(pageOf(info)) then
        if info.module then
            UI.SwitchModule(info.key, value)
        else
            UI.Command(info.key .. " " .. (value and "on" or "off"))
            if info.key == "portraits" or info.value then return refresh() end
        end
        changed = true
    elseif pageOf(info) == "bars" then
        if info.key == "bar" then
            barPick.bar = value
        else
            if InCombatLockdown() then return UI.Say("Not in combat.") end
            local what, number = info.key, value
            if info.key == "shown" then what, number = value and "on" or "off", nil end
            UI.Bars.Set(barPick.bar, what, number)
        end
    elseif pageOf(info) == "look" then
        settingsFor(info)[info.key] = value
        UI.Frames.ApplyLook()
    else
        if InCombatLockdown() then return UI.Say("Not in combat.") end
        settingsFor(info)[info.key] = value
        UI.Units.Apply(selected)
    end
    refresh()
end

local function step(info, direction)
    local low, high = unpack(info.limits or UI.Units.LIMITS[info.key])
    local value = settingsFor(info)[info.key] + direction * info.step
    change(info, math.max(low, math.min(high, value)))
end

local function optionRow(parent, info)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(468, 24)
    row.info = info
    local label = UI.Font(row, 12)
    label:SetPoint("LEFT", 2, 0)
    label:SetText(type(info.label) == "string" and info.label or "")
    UI.Color(label, STYLE.text)
    row.label = label
    if info.labelClick then
        -- the label is a setting too (a key to press)
        local key = button(row, 190, 22, "", function(_, mouse)
            info.labelClick(mouse, function()
                if info.applied then info.applied() end
                refresh()
            end)
        end)
        key:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        key:SetPoint("LEFT")
        row.label = key.text
    end
    if info.text then
        -- `click` may finish later (a picker): it is handed what to call then
        local function done()
            if info.applied then info.applied() end
            refresh()
        end
        row.value = button(row, 220, 22, "", function(_, mouse)
            info.click(mouse, done)
            done()
        end)
        row.value:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        -- a spell dragged from the spellbook onto the setting
        row.value:SetScript("OnReceiveDrag", function()
            info.click("LeftButton", done)
            done()
        end)
        row.value:SetPoint("RIGHT")
    elseif info.toggle then
        row.value = button(row, 150, 22, "", function()
            if info.module then return change(info, not UI.ModuleOn(info.key)) end
            if info.value then return change(info, not info.value()) end
            change(info, not settingsFor(info)[info.key])
        end)
        row.value:SetPoint("RIGHT")
    elseif info.choice then
        row.value = button(row, 150, 22, "", function()
            local now = settingsFor(info)[info.key]
            for i, mode in ipairs(info.choice) do
                if mode == now then return change(info, info.choice[i % #info.choice + 1]) end
            end
        end)
        row.value:SetPoint("RIGHT")
    else
        local plus = button(row, 34, 22, "+", function() step(info, 1) end)
        plus:SetPoint("RIGHT")
        local minus = button(row, 34, 22, "-", function() step(info, -1) end)
        minus:SetPoint("RIGHT", -116, 0)
        row.number = UI.Font(row, 12, "CENTER")
        row.number:SetPoint("LEFT", minus, "RIGHT")
        row.number:SetPoint("RIGHT", plus, "LEFT")
    end
    return row
end

local function pick(unit)
    selected = unit
    if not onFrames() then page = "frame" end
    refresh()
end

local function open(name)
    page = name
    refresh()
end

-- Under a controller the focused control carries the A picture, the frame list LB / RB, the close button B.
local function pad(f, close)
    if not MonraGamepad then return end
    local marked
    local function glyphs()
        local on = MonraGamepad.IsGamepadStyle()
        f.prev:SetText(on and MonraGamepad.ButtonGlyph("PADLSHOULDER", 22) or "")
        f.next:SetText(on and MonraGamepad.ButtonGlyph("PADRSHOULDER", 22) or "")
        MonraGamepad.MarkButton(close, on and "PAD2" or nil, { size = 24, x = 0, y = 0 })
        if not on and marked then MonraGamepad.MarkButton(marked, nil) end
    end
    f:HookScript("OnShow", glyphs)
    MonraGamepad.AttachNav(f, {
        auto = true,
        onFocus = function(item)
            if marked then MonraGamepad.MarkButton(marked, nil) end
            marked = item
            if item and item ~= close and MonraGamepad.IsGamepadStyle() then
                MonraGamepad.MarkButton(item, "PAD1", { size = 24, point = "RIGHT", x = -2, y = 0 })
            end
        end,
        onTab = function(delta)
            -- down the left column, whatever is in it
            local at = 1
            for i, entry in ipairs(f.column) do
                if entry.unit and onFrames() and entry.unit == selected then at = i end
                if entry.page == page or entry.page == "experimental" and experimental(page) then at = i end
            end
            local entry = f.column[(at - 1 + delta) % #f.column + 1]
            if entry.unit then return pick(entry.unit) end
            open(entry.page)
        end,
    })
    glyphs()
end

local function create()
    local f = CreateFrame("Frame", "MonraUIOptions", UIParent)
    f:SetSize(660, 560) -- the tallest page: the tab column and a board (46 + 460 + the bottom row)
    f:SetPoint("CENTER", 0, 80)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    UI.Fill(f, "BACKGROUND", STYLE.bg):SetAllPoints()
    for _, edge in ipairs(UI.Border(f)) do UI.Paint(edge, STYLE.border) end
    tinsert(UISpecialFrames, "MonraUIOptions")
    window = f

    local title = UI.Font(f, 16)
    title:SetPoint("TOPLEFT", 14, -12)
    title:SetText("Monra UI")
    UI.Color(title, STYLE.accent)
    local close = button(f, 28, 24, "X", function() f:Hide() end)
    close:SetPoint("TOPRIGHT", -8, -8)

    f.tabs, f.extra, f.boards, f.column = {}, {}, {}, {}
    f.prev = UI.Font(f, 12, "CENTER")
    f.prev:SetPoint("TOPLEFT", 14, -40)
    f.prev:SetWidth(150)
    local y = -68
    local function tab(label, onClick, entry)
        local b = button(f, 150, 28, label, onClick)
        b:SetPoint("TOPLEFT", 14, y)
        y = y - 32
        f.column[#f.column + 1] = entry
        return b
    end
    f.general = tab("General", function() open("general") end, { page = "general" })
    f.experimental = tab("Experimental", function() open("experimental") end, { page = "experimental" })
    if #order() > 0 then
        y = y - 8
        for _, unit in ipairs(order()) do
            f.tabs[unit] = tab(UI.Units.SPECS[unit].label, function() pick(unit) end, { unit = unit })
        end
    end
    y = y - 8
    if framesOn() then f.look = tab("Look and theme", function() open("look") end, { page = "look" }) end
    if UI.Bars and UI.ModuleOn("bars") then f.bars = tab("Action bars", function() open("bars") end, { page = "bars" }) end

    for _, info in ipairs(extraPages) do
        local module = PAGE_MODULE[info.key]
        if not module or UI.ModuleOn(module) then
            f.extra[info.key] = tab(info.label, function() open(info.key) end, { page = info.key })
            if info.build then
                local board = info.build(f)
                board:SetPoint("TOPLEFT", 178, -46)
                board:SetSize(468, 460)
                board:Hide()
                f.boards[info.key] = board
            end
        end
    end

    f.halves = { experimental = button(f, 150, 24, "Modules", function() open("experimental") end),
        windows = button(f, 150, 24, "Game windows", function() open("windows") end) }
    f.halves.experimental:SetPoint("TOPLEFT", 178, -46)
    f.halves.windows:SetPoint("LEFT", f.halves.experimental, "RIGHT", 9, 0)

    f.next = UI.Font(f, 12, "CENTER")
    f.next:SetPoint("BOTTOMLEFT", 14, 8)
    f.next:SetWidth(150)

    local stage = panel(f, STYLE.panel)
    stage:SetPoint("TOPLEFT", 178, -44)
    stage:SetSize(468, 160)
    f.stage = stage
    if UI.Units then
        f.preview = UI.Units.Preview(stage)
        f.preview:SetPoint("CENTER", 0, 12)
    end
    f.empty = UI.Font(stage, 12, "CENTER")
    f.empty:SetPoint("CENTER")
    f.empty:SetText("Turn on Unit frames on Experimental, then reload.")
    UI.Color(f.empty, STYLE.dim)

    f.pages = { frame = button(f, 150, 24, "Size and text", function() open("frame") end),
        marks = button(f, 150, 24, "Marks", function() open("marks") end) }
    f.pages.frame:SetPoint("TOPLEFT", 178, -212)
    f.pages.marks:SetPoint("LEFT", f.pages.frame, "RIGHT", 9, 0)

    f.note = UI.Font(f, 12)
    f.note:SetWidth(468)
    f.note:SetJustifyH("LEFT")
    f.note:SetText("A module switch takes effect after a reload.")
    UI.Color(f.note, STYLE.dim)

    f.list = CreateFrame("Frame", nil, f)
    f.list:SetPoint("TOPLEFT", 178, -244)
    f.list:SetSize(468, 243)
    f.rows = {}
    for i, info in ipairs(ROWS) do f.rows[i] = optionRow(f.list, info) end

    local reset = button(f, 150, 26, "Reset this frame", function()
        if page == "look" then
            UI.Frames.ResetLook()
        elseif not UI.Units.Reset(selected) then
            return UI.Say("Not in combat.")
        end
        refresh()
    end)
    f.reset = reset
    f.move = button(f, 150, 26, "", function()
        if not InCombatLockdown() and MonraEditMode then window:Hide() end
        UI.SetUnlocked(true)
    end)
    f.reload = button(f, 150, 26, "Reload now", function() ReloadUI() end)
    f.conflicts = button(f, 150, 26, "Who does what", function() UI.ShowConflicts() end)
    f.places = button(f, 150, 26, "Reset places", function() UI.ResetPlaces() end)

    -- the bottom row: the buttons on this page, evenly spaced over the right side, 14 above the bottom edge
    f.bottom = function()
        local row = {}
        if page == "general" or page == "experimental" then row = { f.conflicts, f.places } end
        if onFrames() or page == "look" then row[#row + 1] = f.reset end
        if not f.boards[page] and framesOn() then row[#row + 1] = f.move end
        if changed then row[#row + 1] = f.reload end
        for _, b in ipairs({ f.conflicts, f.places, f.reset, f.move, f.reload }) do b:Hide() end
        local n = #row
        local w = math.min(150, (468 - 9 * (n - 1)) / n)
        for i, b in ipairs(row) do
            b:SetSize(w, 26)
            b:ClearAllPoints()
            b:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 178 + (i - 1) * (w + 9), 14)
            b:Show()
        end
    end

    f:SetScript("OnShow", refresh)
    f:SetScript("OnHide", function(self)
        if not self:IsShown() then UI.AskReload() end -- (not when the whole interface is hidden)
    end)
    pad(f, close)
    -- the window size shared by the Monra addons, never past the screen
    if MonraScale then MonraScale.Register(f, { fit = true }) end
end

function Options.Toggle()
    if not window then
        create()
        local db = UI.DB()
        if not UI.Units or not (db.units or db.group) then page = "general" end
    end
    window:SetShown(not window:IsShown())
end

-- opens one page of a window already shown
function Options.Open(name)
    if window then open(name) end
end

function Options.Show()
    if not (window and window:IsShown()) then Options.Toggle() end
end
