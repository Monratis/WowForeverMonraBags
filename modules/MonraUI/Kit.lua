-- The pieces of our own windows: painted canvas, header with page tabs, headings, value
-- rows, scrolling lists, bars, gamepad control, and opening by the game's own keys. Our frames only.
local UI = MonraUI.UI
local Kit = {}
UI.Kit = Kit

local MEDIA = "Interface\\AddOns\\MonraUI\\media\\"
local FLAT = "Interface\\Buttons\\WHITE8x8"
local GOLD, GOLD_TEXT = { 0.89, 0.75, 0.47 }, { 0.96, 0.87, 0.67 }
local TEXT, MUTED, DIM = { 0.91, 0.91, 0.93 }, { 0.68, 0.69, 0.74 }, { 0.48, 0.50, 0.56 }
Kit.GOLD, Kit.GOLD_TEXT, Kit.TEXT, Kit.MUTED, Kit.DIM, Kit.MEDIA = GOLD, GOLD_TEXT, TEXT, MUTED, DIM, MEDIA
Kit.W, Kit.H = 920, 600

local function tex(parent, layer, sub, r, g, b, a)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    if r then t:SetColorTexture(r, g, b, a or 1) end
    return t
end

local function fade(t, orient, r, g, b, from, to)
    t:SetTexture(FLAT)
    t:SetGradient(orient, CreateColor(r, g, b, from), CreateColor(r, g, b, to))
end

local function color(fs, c) fs:SetTextColor(c[1], c[2], c[3]) end

local function text(parent, size, c, justify)
    local f = UI.Font(parent, size, justify or "LEFT")
    color(f, c or TEXT)
    f:SetShadowColor(0, 0, 0, 0.9)
    f:SetShadowOffset(1, -1)
    f:SetWordWrap(false)
    return f
end

local function lines(f, r, g, b, a, size)
    local edges = {}
    for i = 1, 4 do edges[i] = tex(f, "OVERLAY", 0, r, g, b, a) end
    local s = size or 1
    edges[1]:SetPoint("TOPLEFT") edges[1]:SetPoint("TOPRIGHT") edges[1]:SetHeight(s)
    edges[2]:SetPoint("BOTTOMLEFT") edges[2]:SetPoint("BOTTOMRIGHT") edges[2]:SetHeight(s)
    edges[3]:SetPoint("TOPLEFT") edges[3]:SetPoint("BOTTOMLEFT") edges[3]:SetWidth(s)
    edges[4]:SetPoint("TOPRIGHT") edges[4]:SetPoint("BOTTOMRIGHT") edges[4]:SetWidth(s)
    return edges
end

Kit.Tex, Kit.Fade, Kit.Color, Kit.Text, Kit.Lines = tex, fade, color, text, lines

function Kit.Say(msg)
    if UIErrorsFrame then UIErrorsFrame:AddMessage(msg, 1, 0.3, 0.3) end
end

function Kit.Side()
    local group = UnitFactionGroup("player")
    if group == "Horde" then return group, 0.62, 0.13, 0.10 end
    return group or "Alliance", 0.14, 0.34, 0.70
end

---------------------------------------------------------------------------
-- Headings and value rows
---------------------------------------------------------------------------
function Kit.Heading(parent, x, y, width, title)
    -- a dry brush stroke under the words and a thin gold line that runs out: no boxes, no bars
    local stroke = tex(parent, "ARTWORK", 0)
    stroke:SetTexture(MEDIA .. "brush.tga")
    stroke:SetVertexColor(0.78, 0.58, 0.28, 0.6)
    stroke:SetPoint("TOPLEFT", x - 6, y + 2)
    stroke:SetSize(width * 0.8, 24)
    local line = tex(parent, "ARTWORK", 1)
    fade(line, "HORIZONTAL", GOLD[1], GOLD[2], GOLD[3], 0.85, 0)
    line:SetPoint("TOPLEFT", x, y - 22)
    line:SetSize(width, 1)
    local head = text(parent, 15, GOLD_TEXT)
    head:SetPoint("LEFT", parent, "TOPLEFT", x + 6, y - 11)
    head:SetShadowColor(0, 0, 0, 0.9)
    head:SetShadowOffset(1, -1)
    head:SetText(title or "")
    return head
end

-- A faint band for every other value row.
function Kit.Band(parent, x, y, width, height)
    local band = tex(parent, "ARTWORK", 0)
    fade(band, "HORIZONTAL", 1, 1, 1, 0.065, 0.015)
    band:SetPoint("TOPLEFT", x, y)
    band:SetSize(width, height)
    return band
end

-- A calm dark backing where a lot of text sits.
function Kit.Panel(parent, x, y, width, height, alpha)
    local back = tex(parent, "BACKGROUND", 2, 0.03, 0.035, 0.05, alpha or 0.72)
    back:SetPoint("TOPLEFT", x, y)
    back:SetSize(width, height)
    return back
end

-- A progress bar: :Set(value, max, text, r, g, b)
function Kit.Bar(parent, width, height)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetSize(width, height)
    local back = tex(bar, "BACKGROUND", 0, 0, 0, 0, 0.55)
    back:SetAllPoints()
    local fill = tex(bar, "ARTWORK", 0)
    fill:SetPoint("TOPLEFT")
    fill:SetPoint("BOTTOMLEFT")
    local label = text(bar, 10, TEXT, "CENTER")
    label:SetPoint("CENTER")
    function bar:Set(value, max, words, r, g, b)
        local part = (value and max and max > 0) and math.max(0, math.min(1, value / max)) or 0
        fill:SetShown(part > 0)
        fill:SetWidth(math.max(1, width * part))
        fill:SetColorTexture(r or GOLD[1], g or GOLD[2], b or GOLD[3], 0.75)
        label:SetText(words or "")
    end
    return bar
end

---------------------------------------------------------------------------
-- The picked row: a gold light from the left and a bar at its edge. :SetShown
function Kit.Picked(row)
    local glow = tex(row, "BACKGROUND", 1)
    fade(glow, "HORIZONTAL", GOLD[1], GOLD[2], GOLD[3], 0.30, 0.02)
    glow:SetAllPoints()
    local bar = tex(row, "BORDER", 0, GOLD_TEXT[1], GOLD_TEXT[2], GOLD_TEXT[3], 1)
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("BOTTOMLEFT")
    bar:SetWidth(2)
    return { SetShown = function(_, shown)
        glow:SetShown(shown)
        bar:SetShown(shown)
    end }
end

-- A scrolling list of pooled rows.
-- opts: x, y, width, rows, height; build(row), draw(row, item), click(item, row, button), enter(row, item)
---------------------------------------------------------------------------
function Kit.List(parent, opts)
    local list = CreateFrame("Frame", nil, parent)
    list:SetPoint("TOPLEFT", opts.x, opts.y)
    list:SetSize(opts.width, opts.rows * opts.height)
    list:EnableMouseWheel(true)
    list.padSkip = true
    list.items, list.offset, list.rows = {}, 0, {}
    local thumb = tex(list, "OVERLAY", 0, GOLD[1], GOLD[2], GOLD[3], 0.55)
    thumb:SetWidth(3)

    function list:Draw()
        local most = math.max(0, #self.items - opts.rows)
        self.offset = math.max(0, math.min(self.offset, most))
        for i = 1, opts.rows do
            local row, item = self.rows[i], self.items[i + self.offset]
            row.item = item
            row:SetShown(item ~= nil)
            row.index = i + self.offset
            -- the pad starts on the first row the window says is worth starting on
            row.padStart = item ~= nil and opts.start ~= nil and opts.start(item) or false
            if item then opts.draw(row, item, i + self.offset) end
        end
        thumb:SetShown(most > 0)
        if most > 0 then
            local full = opts.rows * opts.height
            local size = math.max(24, full * opts.rows / #self.items)
            thumb:SetHeight(size)
            thumb:ClearAllPoints()
            thumb:SetPoint("TOPRIGHT", 7, -(full - size) * self.offset / most)
        end
    end

    function list:Set(items)
        self.items = items or {}
        self:Draw()
    end

    function list:Scroll(by)
        local before = self.offset
        self.offset = self.offset + by
        self:Draw()
        return self.offset ~= before
    end

    -- the pad at the first or last row: the list moves under the focus
    function list:PadMove(widget, dir)
        if dir == "DOWN" and widget == self.rows[opts.rows] then return self:Scroll(1) end
        if dir == "UP" and widget == self.rows[1] then return self:Scroll(-1) end
        return false
    end

    list:SetScript("OnMouseWheel", function(self, delta) self:Scroll(-delta * 3) end)

    for i = 1, opts.rows do
        local row = CreateFrame("Button", nil, list)
        row:SetSize(opts.width, opts.height - 1)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * opts.height)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        -- a hairline under each row, no bands and no boxes (docs/ART_DIRECTION.md)
        local band = tex(row, "BACKGROUND", 0, 1, 1, 1, 0.07)
        band:SetPoint("BOTTOMLEFT", 4, -1)
        band:SetPoint("BOTTOMRIGHT", -4, -1)
        band:SetHeight(1)
        row.band = band
        local hi = tex(row, "HIGHLIGHT", 0, GOLD[1], GOLD[2], GOLD[3], 0.14)
        hi:SetAllPoints()
        row:SetScript("OnClick", function(self, button)
            if self.item and opts.click then opts.click(self.item, self, button) end
        end)
        row:SetScript("OnEnter", function(self)
            if self.item and opts.enter then opts.enter(self, self.item) end
        end)
        row:SetScript("OnLeave", GameTooltip_Hide)
        if opts.build then opts.build(row) end
        list.rows[i] = row
    end
    return list
end

---------------------------------------------------------------------------
-- Under every window of ours: the others, so each is reached by mouse or pad, not by its key alone
---------------------------------------------------------------------------
local ORDER = { MonraCharacterFrame = 1, MonraSpellFrame = 2, MonraSocialFrame = 3, MonraMacroFrame = 4 }
local NAMES = { MonraCharacterFrame = "Character", MonraSpellFrame = "Spellbook", MonraSocialFrame = "Social",
    MonraMacroFrame = "Macros" }
local made = {}
local linkVersion = 0

-- the talent trees are the game's own window
function Kit.OpenTalents()
    if InCombatLockdown() then return Kit.Say(ERR_NOT_IN_COMBAT or "Not in combat.") end
    if PlayerSpellsUtil and PlayerSpellsUtil.ToggleClassTalentOrSpecFrame then
        PlayerSpellsUtil.ToggleClassTalentOrSpecFrame()
    elseif ToggleTalentFrame then
        ToggleTalentFrame()
    end
end

local function links(window)
    if window.opts.alone or window.linkVersion == linkVersion then return end
    window.linkVersion = linkVersion
    local others = {}
    for name, other in pairs(made) do
        if other ~= window and NAMES[name] then others[#others + 1] = { name = name, window = other } end
    end
    others[#others + 1] = { name = "Talents", open = Kit.OpenTalents }
    local function rank(entry) return ORDER[entry.name] or ORDER.MonraSpellFrame + 0.5 end
    table.sort(others, function(a, b) return rank(a) < rank(b) end)
    window.links = window.links or {}
    local narrow = math.floor(((window.opts.width or Kit.W) + 4) / #others) - 4
    local wide = math.min(104, narrow)
    for i, entry in ipairs(others) do
        local button = window.links[i]
        if not button then
            button = Kit.Button(window, NAMES[entry.name] or entry.name, wide, function(self)
                window:Hide()
                if self.target.open then self.target.open() else self.target.window:Show() end
            end)
            local back = tex(button, "BACKGROUND", -1, 0.04, 0.045, 0.06, 0.95)
            back:SetAllPoints()
            window.links[i] = button
        end
        button.target = entry
        button:SetText(NAMES[entry.name] or entry.name)
        button:ClearAllPoints()
        button:SetPoint("TOPRIGHT", window, "BOTTOMRIGHT", -(#others - i) * (wide + 4), -4 - (window.opts.foot or 0))
        button:Show()
    end
    for i = #others + 1, #window.links do window.links[i]:Hide() end
end

---------------------------------------------------------------------------
-- The window
-- opts: name (global), pages = { { key, label, build(page), refresh(page), events = {}, onX(page, widget),
--   onCancel(page) -> handled, onPage(page, dir), onTab(page, dir), root(page), prompts, lists filled by build } },
--   title() -> name, subline
--   a window with a look of its own: height, dress(window) in place of the canvas and header (it sets title, sub,
--   close and tabs; a tab may have :SetOn(key)), foot = how far that look hangs below the window
---------------------------------------------------------------------------
local function canvas(window)
    local base = tex(window, "BACKGROUND", -8, 0.055, 0.062, 0.082, 0.98)
    base:SetAllPoints()
    local paint = tex(window, "BACKGROUND", -7)
    paint:SetTexture(MEDIA .. "paint.tga")
    paint:SetVertexColor(0.30, 0.30, 0.31, 0.30) -- neutral: the side's colour is the character page's only
    paint:SetPoint("TOPLEFT")
    paint:SetPoint("BOTTOMRIGHT", window, "BOTTOMLEFT", 630, 0)
    local calm = tex(window, "BACKGROUND", -6)
    fade(calm, "HORIZONTAL", 0.055, 0.062, 0.082, 0, 1)
    calm:SetPoint("TOPLEFT", 470, 0)
    calm:SetPoint("BOTTOMRIGHT", window, "BOTTOMLEFT", 630, 0)

    local glow = tex(window, "BACKGROUND", -5)
    glow:SetTexture(MEDIA .. "glow.tga")
    glow:SetVertexColor(0.30, 0.31, 0.34, 0.25)
    glow:SetSize(520, 600)
    glow:SetPoint("CENTER", window, "TOPLEFT", 320, -320)
    local header = tex(window, "BORDER", 0)
    fade(header, "VERTICAL", 0.015, 0.018, 0.027, 0.55, 0.96)
    header:SetPoint("TOPLEFT")
    header:SetPoint("TOPRIGHT")
    header:SetHeight(76)
    local stroke = tex(window, "BORDER", 1)
    stroke:SetTexture(MEDIA .. "stroke.tga")
    stroke:SetVertexColor(0.015, 0.018, 0.027, 0.9)
    stroke:SetPoint("TOPLEFT", 0, -62)
    stroke:SetPoint("TOPRIGHT", 0, -62)
    stroke:SetHeight(28)
    lines(window, 1, 1, 1, 0.13)

end

local function current(window) return window.pages[window.at] end

local function refresh(window)
    if window.opts.title then
        local name, sub = window.opts.title()
        window.title:SetText(name or "")
        window.sub:SetText(sub or "")
    end
    local page = current(window)
    if page.def.refresh then
        local ok, err = pcall(page.def.refresh, page)
        if not ok then geterrorhandler()(err) end
    end
end

local function unmark(window)
    if window.marked and MonraGamepad then MonraGamepad.MarkButton(window.marked, nil) end
    window.marked = nil
end

local function marks(window)
    local G = MonraGamepad
    if not G or not window.hints then return end
    local on = G.IsGamepadStyle() and true or false
    -- beside a window of the game the pad is theirs until View is held: our button pictures wait for it
    if window.opts.beside then on = on and G.HasPad and G.HasPad(window) and true or false end
    window.hints:SetShown(on)
    G.MarkButton(window.close, on and "PAD2" or nil, { size = 22, point = "BOTTOMLEFT", x = 0, y = 4 })
    for _, page in ipairs(window.pages) do
        if page.help then page.help:SetShown(on and page == current(window)) end
    end
    if not on then unmark(window) end
end

local function select(window, index, skipRefresh)
    unmark(window)
    window.at = index
    local key = window.pages[index].def.key
    for i, page in ipairs(window.pages) do
        page:SetShown(i == index)
        local tab = window.tabs[i]
        if tab then
            if tab.SetOn then
                tab:SetOn(key)
            else
                tab.on = i == index
                color(tab.label, tab.on and TEXT or MUTED)
                for _, line in ipairs(tab.under) do line:SetShown(tab.on) end
            end
        end
    end
    if not skipRefresh then refresh(window) end
    marks(window)
    if window.nav then window.nav.SetIndex(1) end
end

local function header(window)
    window.title = text(window, 24, TEXT)
    window.title:SetPoint("TOPLEFT", 22, -14)
    window.title:SetWidth(#window.opts.pages > 1 and 300 or math.min(700, window:GetWidth() - 70))
    window.sub = text(window, 12, MUTED)
    window.sub:SetPoint("TOPLEFT", 23, -46)

    local x = 408
    window.tabs = {}
    for i, def in ipairs(window.opts.pages) do
        local tab = CreateFrame("Button", nil, window)
        tab.label = text(tab, 13, MUTED, "CENTER")
        tab.label:SetPoint("CENTER")
        tab.label:SetText(def.label)
        local width = math.floor(tab.label:GetStringWidth()) + 22
        tab:SetSize(width, 30)
        tab:SetPoint("TOPLEFT", x, -24)
        x = x + width
        tab.under = {}
        for n, half in ipairs({ { "BOTTOMRIGHT", 0, 1 }, { "BOTTOMLEFT", 1, 0 } }) do
            local line = tex(tab, "ARTWORK", 0)
            fade(line, "HORIZONTAL", GOLD[1], GOLD[2], GOLD[3], half[2], half[3])
            line:SetPoint(half[1], tab, "BOTTOM")
            line:SetSize(width / 2, 2)
            tab.under[n] = line
        end
        tab:SetScript("OnEnter", function(self) color(self.label, GOLD_TEXT) end)
        tab:SetScript("OnLeave", function(self) color(self.label, self.on and TEXT or MUTED) end)
        tab:SetScript("OnClick", function() select(window, i) end)
        tab.padSkip = true -- LB / RB step through them
        tab:SetShown(#window.opts.pages > 1) -- one page needs no tab
        window.tabs[i] = tab
    end

    local close = CreateFrame("Button", nil, window)
    close:SetSize(30, 30)
    close:SetPoint("TOPRIGHT", -10, -12)
    local cross = text(close, 22, MUTED, "CENTER")
    cross:SetPoint("CENTER")
    cross:SetText("×")
    close:SetScript("OnEnter", function() color(cross, TEXT) end)
    close:SetScript("OnLeave", function() color(cross, MUTED) end)
    close:SetScript("OnClick", function() window:Hide() end)
    close.padSkip = true -- B closes
    window.close = close
end

local function pad(window)
    local G = MonraGamepad
    if not G then return end
    local hints = CreateFrame("Frame", nil, window)
    hints:SetAllPoints()
    hints.padSkip = true
    window.hints = hints
    local function glyph(key, point, tab, to, x)
        local f = text(hints, 12, TEXT, "CENTER")
        f:SetPoint(point, tab, to, x, 0)
        f:SetText(G.ButtonGlyph(key, 20))
    end
    if #window.tabs > 1 then
        glyph("PADLSHOULDER", "RIGHT", window.tabs[1], "LEFT", 4)
        glyph("PADRSHOULDER", "LEFT", window.tabs[#window.tabs], "RIGHT", -4)
    end
    for _, page in ipairs(window.pages) do
        local prompts = page.def.prompts or { { key = "A", label = "Select" }, { key = "B", label = "Close" } }
        page.help = G.CreatePromptBar(window, prompts, { height = 22, below = true })
        -- under the look's own tabs and the links to the other windows
        if page.help and window.opts.foot then
            page.help:ClearAllPoints()
            page.help:SetPoint("TOPLEFT", window, "BOTTOMLEFT", 0, -34 - window.opts.foot)
        end
    end
    window.nav = G.AttachNav(window, {
        auto = true,
        -- the A picture travels with the focus
        onFocus = function(widget)
            if window.opts.beside then marks(window) end
            if window.marked ~= widget then unmark(window) end
            window.marked = widget
            G.MarkButton(widget, "PAD1", { size = math.min(20, math.floor(widget:GetHeight())) })
        end,
        getRoot = function()
            local page = current(window)
            return page.def.root and page.def.root(page) or window
        end,
        onMove = function(dir)
            local widget = window.marked
            for _, list in ipairs(current(window).lists) do
                if list:IsVisible() and list:PadMove(widget, dir) then return true end
            end
            return false
        end,
        onX = function(widget)
            local page = current(window)
            if widget and page.def.onX then page.def.onX(page, widget) end
        end,
        -- beside a window of the game: B hands the pad back and ours stays; true keeps the pad (a question closed)
        beside = window.opts.beside,
        onCancel = function()
            local page = current(window)
            if page.def.onCancel and page.def.onCancel(page) then return true end
            if window.opts.beside then
                C_Timer.After(0, function() marks(window) end)
            else
                window:Hide()
            end
        end,
        onTab = function(dir)
            local page = current(window)
            if page.def.onTab then return page.def.onTab(page, dir) end -- a window of one page: LB / RB are its own
            select(window, (window.at - 1 + dir) % #window.pages + 1)
        end,
        onPage = function(dir)
            local page = current(window)
            if page.def.onPage then return page.def.onPage(page, dir) end
            for _, list in ipairs(page.lists) do
                if list:IsVisible() then list:Scroll(dir * 5) return end
            end
        end,
    })
    G.OnStyleChanged(function() marks(window) end)
end

-- A big window of ours does not stay over a fight: it closes as one starts. The event comes before the game locks
-- protected frames, so one with secure buttons can still be hidden.
local windows, fightWatch = {}, nil
local function closeForFight(window)
    windows[#windows + 1] = window
    if fightWatch then return end
    fightWatch = CreateFrame("Frame")
    fightWatch:RegisterEvent("PLAYER_REGEN_DISABLED")
    fightWatch:SetScript("OnEvent", function()
        for _, own in ipairs(windows) do
            if own:IsShown() then own:Hide() end
        end
    end)
end

function Kit.Window(opts)
    local window = CreateFrame("Frame", opts.name, UIParent)
    closeForFight(window)
    local width, height, foot = opts.width or Kit.W, opts.height or Kit.H, opts.foot or 0
    window:SetSize(width, height)
    window:SetPoint("CENTER")
    window:SetFrameStrata("HIGH")
    window:SetToplevel(true)
    window:EnableMouse(true)
    window:SetMovable(true)
    window:SetClampedToScreen(true)
    if foot > 0 then window:SetClampRectInsets(0, 0, 0, -foot) end
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    window:Hide()
    window.opts, window.at, window.pages = opts, 1, {}
    if opts.dress then
        opts.dress(window)
    else
        canvas(window)
        header(window)
    end

    local events = {}
    for i, def in ipairs(opts.pages) do
        local page = CreateFrame("Frame", nil, window)
        page:SetAllPoints(window)
        page.padSkip = true
        page.def, page.window, page.lists = def, window, {}
        local eventSet = {}
        window.pages[i] = page
        if def.build then def.build(page) end
        page:SetShown(i == 1)
        for _, event in ipairs(def.events or {}) do
            events[event] = true
            eventSet[event] = true
        end
        page.eventSet = eventSet
    end

    local dirty
    local function onDirtyTick(self)
        self:SetScript("OnUpdate", nil)
        if dirty then
            dirty = nil
            if self:IsShown() then refresh(self) end
        end
    end
    for event in pairs(events) do pcall(window.RegisterEvent, window, event) end
    window:SetScript("OnEvent", function(self, event, unit)
        if not self:IsShown() then return end
        local page = current(self)
        if not page.eventSet[event] then return end
        if event:sub(1, 5) == "UNIT_" and (UI.Secret(unit) or unit ~= "player") then return end
        if not dirty then
            dirty = true
            self:SetScript("OnUpdate", onDirtyTick)
        end
        if page.def.event then page.def.event(page, event) end
    end)
    made[opts.name] = window
    linkVersion = linkVersion + 1
    window:SetScript("OnShow", function(self)
        links(self)
        self:SetScale(math.max(0.5, math.min(1, (UIParent:GetHeight() - 110) / (height + foot), (UIParent:GetWidth() - 40) / width)))
        refresh(self)
        marks(self)
        PlaySound(SOUNDKIT.IG_CHARACTER_INFO_OPEN)
    end)
    window:SetScript("OnHide", function(self)
        self.closedAt, self.closedPage = GetTime(), self.at
        dirty = nil
        self:SetScript("OnUpdate", nil)
        unmark(self)
        for _, page in ipairs(self.pages) do
            if page.def.hidden then page.def.hidden(page) end
        end
        PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE)
    end)
    tinsert(UISpecialFrames, opts.name)
    pad(window)

    function window:Page(key)
        for i, page in ipairs(self.pages) do
            if page.def.key == key then return page, i end
        end
    end
    function window:Refresh() if self:IsShown() then refresh(self) end end
    function window:Go(key)
        local _, index = self:Page(key)
        select(self, index or 1)
    end
    -- The game's own function was asked for this page. Showing its window may already have closed ours a moment ago
    -- (the second press of a key): then it stays closed.
    function window:FromGame(key)
        local _, index = self:Page(key or self.pages[1].def.key)
        if not self:IsShown() and self.closedAt == GetTime() and self.closedPage == (index or 1) then return end
        self:Toggle(key)
    end
    -- open on a page; the same page again closes
    function window:Toggle(key)
        local _, index = self:Page(key or self.pages[1].def.key)
        index = index or 1
        if self:IsShown() and self.at == index then self:Hide() return end
        if self:IsShown() then
            select(self, index)
        else
            -- OnShow performs the refresh once the window is visible
            select(self, index, true)
            self:Show()
        end
    end
    select(window, 1, true)
    return window
end

-- The game's keys for a window open ours, in and out of combat. keys = { { "TOGGLECHARACTER0", "MonraXToggle", fn } }
---------------------------------------------------------------------------
-- A small window of ours (loot, a choice), sized to what it holds
-- opts: name, width, dress(window) (its surface and header), prompts, onHide, onX(widget)
---------------------------------------------------------------------------
function Kit.Small(opts)
    local window = CreateFrame("Frame", opts.name, UIParent)
    window:SetSize(opts.width, 160)
    window:SetFrameStrata("HIGH")
    window:SetToplevel(true)
    window:EnableMouse(true)
    window:SetClampedToScreen(true)
    window:Hide()
    tinsert(UISpecialFrames, opts.name)
    opts.dress(window)

    local G = MonraGamepad
    if G then
        local help = G.CreatePromptBar(window, opts.prompts, { height = 22, below = true })
        window.nav = G.AttachNav(window, {
            auto = true,
            promptBar = help, -- shown with the pad only, as the pad comes and goes
            onFocus = function(widget)
                if window.marked and window.marked ~= widget then G.MarkButton(window.marked, nil) end
                window.marked = widget
                G.MarkButton(widget, "PAD1", { size = math.min(20, math.floor(widget:GetHeight())) })
            end,
            onX = function(widget) if opts.onX then opts.onX(widget) end end,
            onCancel = function() window:Hide() end,
        })
    end
    window:SetScript("OnShow", function() PlaySound(SOUNDKIT.IG_CHARACTER_INFO_OPEN) end)
    window:SetScript("OnHide", function()
        if window.marked and G then G.MarkButton(window.marked, nil) window.marked = nil end
        if opts.onHide then opts.onHide() end
    end)
    return window
end

-- an entry's fourth value, when given, says whether the key is ours right now (asked again as settings change)
function Kit.Keys(keys)
    for _, entry in ipairs(keys) do
        local button = CreateFrame("Button", entry[2], UIParent)
        button:RegisterForClicks("AnyDown", "AnyUp")
        button:SetScript("OnClick", function(_, _, down)
            if not down then entry[3]() end
        end)
    end
    local owner = CreateFrame("Frame")
    local function bind()
        if InCombatLockdown() then return end
        ClearOverrideBindings(owner)
        for _, entry in ipairs(keys) do
            if not entry[4] or entry[4]() then
                for _, key in ipairs({ GetBindingKey(entry[1]) }) do
                    SetOverrideBindingClick(owner, false, key, entry[2])
                end
            end
        end
    end
    owner:RegisterEvent("UPDATE_BINDINGS")
    owner:RegisterEvent("PLAYER_REGEN_ENABLED")
    owner:RegisterEvent("PLAYER_ENTERING_WORLD")
    owner:RegisterEvent("CVAR_UPDATE")
    owner:SetScript("OnEvent", bind)
    bind()
    return bind -- for a fourth value that changes without one of these events
end

-- With the controller the game keeps track of its own windows: one shown or hidden from an addon's code taints that
-- list, and the game is then blocked (SetPreferredGamepadInteractTarget) and blames us.
function Kit.PadOwnsPanels()
    local G = MonraGamepad
    return G and (G.IsPadInterface or G.IsGamepadStyle)() and true or false
end

-- HideUIPanel called from an addon leaves taint behind in the game's panel bookkeeping, and the game menu's Exit Game
-- is then blocked and blamed on us. The game's own restricted code hides the window instead. The handler only holds a
-- reference to it: made a child of the window it would turn that window protected. Out of a fight only.
local hider
local function hideSecurely(frame)
    hider = hider or CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
    SecureHandlerSetFrameRef(hider, "theirs", frame)
    SecureHandlerExecute(hider, [[self:GetFrameRef("theirs"):Hide()]])
end

-- The game has just opened a window that ours stands for: theirs goes. In a fight only a window that is not protected
-- may be hidden by an addon, and with the controller none; false when theirs has to stay.
function Kit.Dismiss(frame)
    if Kit.PadOwnsPanels() or not (frame and frame:IsShown()) then return false end
    if not InCombatLockdown() then hideSecurely(frame)
    elseif frame:IsProtected() then return false
    else frame:Hide() end
    return true
end

-- With the controller ours still stands in for the game's window, without our code touching it: a secure child of the
-- game's window hides it from the game's own restricted code, in the middle of being shown. The game then never adds
-- it to the controller's list of windows (ShowUIPanel reports a window only if it is still shown). Not for a window
-- that adds itself to that list from its own OnShow (the spellbook): hidden like this it would stay in the list.
local SWAP = [[
    if self:GetAttribute("take") then
        self:GetParent():Hide()
        self:CallMethod("Open")
    end
]]
local swaps, swapWatch = {}, nil

-- (only out of a fight: the handler is protected, so what it is to do is settled beforehand)
local function syncSwaps()
    if InCombatLockdown() then return end
    local pad = Kit.PadOwnsPanels()
    for name, swap in pairs(swaps) do
        local theirs = _G[name]
        if theirs and not swap.handler and pad then
            local handler = CreateFrame("Frame", nil, theirs, "SecureHandlerShowHideTemplate")
            handler.Open = function() swap.open() end
            handler:SetAttribute("_onshow", SWAP)
            theirs:HookScript("OnHide", function()
                if swap.theirs then
                    swap.theirs = false
                    syncSwaps()
                end
            end)
            swap.handler = handler
        end
        if swap.handler then
            swap.handler:SetAttribute("take", pad and not swap.theirs and (not swap.when or swap.when()))
        end
    end
end

-- name: the game's window (it may load later); open: shows ours; when: asked as the pad comes and goes, whether to swap.
function Kit.PadSwap(name, open, when)
    swaps[name] = { open = open, when = when }
    if not swapWatch then
        swapWatch = CreateFrame("Frame")
        for _, event in ipairs({ "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED",
            "PLAYER_REGEN_ENABLED", "CVAR_UPDATE", "GAME_PAD_ACTIVE_CHANGED" }) do
            pcall(swapWatch.RegisterEvent, swapWatch, event)
        end
        swapWatch:SetScript("OnEvent", syncSwaps)
    end
    syncSwaps()
end

-- The next time the game shows this window it stays: for what only the game's window does. False in a fight.
function Kit.PadLetThrough(frame)
    if InCombatLockdown() then return false end
    for name, swap in pairs(swaps) do
        if _G[name] == frame then swap.theirs = true end
    end
    syncSwaps()
    return true
end

-- Closes one of the game's popups, only where that is safe: with the pad the player answers it (hiding it from here
-- taints the pad's bindings), and with another popup up, shifting the game's list of them taints what it reads on
-- Esc. Alone, the game starts the list afresh.
function Kit.HidePopup(which)
    if not StaticPopup_Hide or Kit.PadOwnsPanels() then return end
    if StaticPopup_ForEachShownDialog then
        local shown = 0
        StaticPopup_ForEachShownDialog(function() shown = shown + 1 end)
        if shown > 1 then return end
    end
    StaticPopup_Hide(which)
end

-- A micro menu button opens ours: a button of our own lies over it, so the game's function is never called and there
-- is nothing of the game's to close again, in a fight too. The game's tooltip still shows.
-- The pad's radial menu clicks the game's button itself, under the cover, so with a pad its click is ours too (the
-- game's window could not be taken away afterwards, see Kit.Dismiss).
-- keep: the button's own click is left to it (a window swapped by Kit.PadSwap needs no more)
function Kit.Cover(name, open, keep)
    local under = _G[name]
    if not under or InCombatLockdown() then return end
    -- controller handling switched off: under the gamepad interface the button stays the game's
    if Kit.PadOwnsPanels() and UI.PadOff() then return end
    if Kit.PadOwnsPanels() and not keep then under:SetScript("OnClick", open) end
    local over = CreateFrame("Button", nil, under)
    over:SetAllPoints()
    over:SetFrameLevel(under:GetFrameLevel() + 2)
    over:SetScript("OnClick", open)
    over:SetScript("OnEnter", function()
        under:LockHighlight()
        local enter = under:GetScript("OnEnter")
        if enter then enter(under) end
    end)
    over:SetScript("OnLeave", function()
        under:UnlockHighlight()
        local leave = under:GetScript("OnLeave")
        if leave then leave(under) end
    end)
    return over
end

-- A text button of ours: a flat plate with a gold line under the words. :SetText
function Kit.Button(parent, label, width, onClick)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, 26)
    UI.ButtonArt(button)
    local hi = tex(button, "HIGHLIGHT", 0, GOLD[1], GOLD[2], GOLD[3], 0.14)
    hi:SetPoint("TOPLEFT", 3, -3)
    hi:SetPoint("BOTTOMRIGHT", -3, 3)
    local words = text(button, 12, { 0.96, 0.89, 0.72 }, "CENTER")
    words:SetPoint("CENTER")
    words:SetWidth(width - 8)
    words:SetText(label)
    function button:SetText(value) words:SetText(value) end
    button:SetScript("OnClick", onClick)
    return button
end

-- A block of wrapped text.
function Kit.Paragraph(parent, size, width, c)
    local f = text(parent, size, c or MUTED)
    f:SetWordWrap(true)
    f:SetNonSpaceWrap(false)
    f:SetWidth(width)
    f:SetJustifyV("TOP")
    f:SetSpacing(3)
    return f
end

---------------------------------------------------------------------------
-- A scrolling sheet of styled lines: { kind, words }, kind = title / head / body / done / goal / note
---------------------------------------------------------------------------
local STYLES = {
    title = { 20, GOLD_TEXT, 4 }, head = { 14, GOLD_TEXT, 6 }, body = { 13, TEXT, 12 },
    done = { 13, { 0.45, 0.85, 0.45 }, 4 }, goal = { 13, TEXT, 4 }, note = { 11, MUTED, 10 },
}

-- body: the size of the running text, where a window is made for reading
function Kit.Sheet(parent, x, y, width, height, body)
    local scroll = CreateFrame("ScrollFrame", nil, parent)
    scroll:SetPoint("TOPLEFT", x, y)
    scroll:SetSize(width, height)
    scroll:EnableMouseWheel(true)
    scroll.padSkip = true
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(width, 10)
    scroll:SetScrollChild(child)
    local parts = {}
    scroll.at, scroll.range = 0, 0

    function scroll:Move(by)
        self.at = math.max(0, math.min(self.range, self.at + by))
        self:SetVerticalScroll(self.at)
    end

    function scroll:Write(entries)
        local top, used = 0, {}
        for _, line in ipairs(entries) do
            local kind, words = line[1], line[2]
            local style = STYLES[kind]
            if style and words and words ~= "" then
                parts[kind] = parts[kind] or {}
                used[kind] = (used[kind] or 0) + 1
                local f = parts[kind][used[kind]]
                if not f then
                    f = Kit.Paragraph(child, kind == "body" and body or style[1], width - 16, style[2])
                    parts[kind][used[kind]] = f
                end
                if kind == "head" then top = top + 8 end
                f:ClearAllPoints()
                f:SetPoint("TOPLEFT", 2, -top)
                f:SetText(words)
                f:Show()
                top = top + (f:GetStringHeight() or style[1]) + style[3]
            end
        end
        for kind, pool in pairs(parts) do
            for i = (used[kind] or 0) + 1, #pool do pool[i]:Hide() end
        end
        child:SetHeight(math.max(10, top))
        self.range = math.max(0, top - height)
        self:Move(0)
    end

    scroll:SetScript("OnMouseWheel", function(self, delta) self:Move(-delta * 40) end)
    return scroll
end

-- The chat line, under its new names: the old globals are there only with the game's fallbacks switched on.
function Kit.ActiveChat()
    local find = ChatFrameUtil and ChatFrameUtil.GetActiveWindow or ChatEdit_GetActiveWindow
    return find and find() or nil
end

function Kit.InsertLink(link)
    local insert = ChatFrameUtil and ChatFrameUtil.InsertLink or ChatEdit_InsertLink
    if insert then insert(link) end
end

function Kit.OpenChat(words)
    local open = ChatFrameUtil and ChatFrameUtil.OpenChat or ChatFrame_OpenChat
    if open then open(words) end
end

-- Casting, using an item and auto-cast are the game's own to do: a secure button does the right click from a macro.
-- It belongs to the screen and is only laid over the widget the mouse is on, out of a fight, so that our window
-- never becomes protected. Everything else done to it is passed on to the widget's own scripts.
function Kit.Secure(name)
    local over
    local secure = {}
    local function pass(script, ...)
        local fn = over.widget:GetScript(script)
        if fn then fn(over.widget, ...) end
    end
    local function make()
        over = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
        over:SetFrameStrata("FULLSCREEN")
        over:RegisterForClicks("AnyUp", "AnyDown")
        over:RegisterForDrag("LeftButton")
        over:SetAttribute("type2", "macro")
        local hi = over:CreateTexture(nil, "HIGHLIGHT")
        hi:SetAllPoints()
        hi:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.16)
        over:SetScript("PostClick", function(_, button, down)
            -- a shift or ctrl right click links or tries on; the macro is for the plain one
            -- (not where the left click is the macro's: then it has done its work)
            if button == "LeftButton" and not down and not over.plainClick then pass("OnClick", button) end
        end)
        over:SetScript("OnDragStart", function() pass("OnDragStart") end)
        over:SetScript("OnReceiveDrag", function() pass("OnReceiveDrag") end)
        over:SetScript("OnEnter", function() pass("OnEnter") end)
        over:SetScript("OnLeave", function(self)
            GameTooltip_Hide()
            if InCombatLockdown() then return end
            self:Hide()
            pass("OnLeave") -- after hiding: the widget asks whether it is still covered
        end)
        -- told just before the fight locks it
        over:RegisterEvent("PLAYER_REGEN_DISABLED")
        over:SetScript("OnEvent", function(self) self:Hide() end)
    end
    function secure.Covers(widget) return over ~= nil and over:IsShown() and over.widget == widget end
    -- plainClick: the left click runs the macro too, not only the right one
    function secure.Cover(widget, macro, plainClick)
        -- the pad clicks and leaves our widget itself, so a button laid over it would only be left behind
        if InCombatLockdown() or secure.Covers(widget) or Kit.PadOwnsPanels() then return end
        if not over then make() end
        local left, bottom, width, height = widget:GetRect()
        if not left then return end
        local scale = widget:GetEffectiveScale() / UIParent:GetEffectiveScale()
        over.widget = widget
        over.plainClick = plainClick
        over:SetAttribute("macrotext2", macro)
        over:SetAttribute("type1", plainClick and "macro" or nil)
        over:SetAttribute("macrotext1", plainClick and macro or nil)
        over:ClearAllPoints()
        over:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * scale, bottom * scale)
        over:SetSize(width * scale, height * scale)
        over:Show()
    end
    function secure.Uncover()
        if over and not InCombatLockdown() then over:Hide() end
    end
    return secure
end

function Kit.Coins(amount)
    local coins = C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString or GetMoneyString
    if coins then return coins(amount) end
    amount = math.floor(amount or 0)
    return ("%dg %ds %dc"):format(math.floor(amount / 10000), math.floor(amount / 100) % 100, amount % 100)
end
