-- The healer's two pages in the settings window.
local F = MonraUI
local UI = F.UI
local Healer = UI.Healer

local TRIGGERS = { "PADLTRIGGER", "PADRTRIGGER", "PADRSHOULDER" }
local NAMES = { PADLTRIGGER = "Left trigger", PADRTRIGGER = "Right trigger", PADRSHOULDER = "Right bumper" }
local function glyph(key) return MonraGamepad and MonraGamepad.ButtonGlyph(key, 20) or (NAMES[key] or key) end
local FACE = { "PAD1", "PAD2", "PAD3", "PAD4" }
local MOD_NAMES = { [""] = "Click", ["shift-"] = "Shift", ["ctrl-"] = "Ctrl", ["alt-"] = "Alt" }

local function nextOf(list, current)
    for i, value in ipairs(list) do
        if value == current then return list[i % #list + 1] end
    end
    return list[1]
end

local function written(value, empty)
    local name, sub = Healer.Describe(value)
    if not name then return empty end
    return (sub and sub ~= "Highest rank") and (name .. " (" .. sub .. ")") or name
end

---------------------------------------------------------------------------
-- The picker: a window over the settings for what one button does - spell, then rank
---------------------------------------------------------------------------
local PER_PAGE = 24
local picker

local function box(parent, w, h, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    UI.Fill(b, "BACKGROUND", UI.STYLE.panel):SetAllPoints()
    b.edges = UI.Border(b)
    for _, edge in ipairs(b.edges) do UI.Paint(edge, UI.STYLE.border) end
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(h - 8, h - 8)
    b.icon:SetPoint("LEFT", 4, 0)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.text = UI.Font(b, 11)
    b.sub = UI.Font(b, 9)
    UI.Color(b.sub, UI.STYLE.dim)
    function b:Set(text, sub, icon)
        self.icon:SetTexture(icon)
        self.icon:SetShown(icon ~= nil)
        local left = icon and h or 6
        self.text:ClearAllPoints()
        self.sub:ClearAllPoints()
        self.text:SetPoint("LEFT", left, sub and 6 or 0)
        self.text:SetPoint("RIGHT", -3, sub and 6 or 0)
        self.sub:SetPoint("LEFT", left, -8)
        self.sub:SetPoint("RIGHT", -3, -8)
        self.text:SetText(text)
        self.sub:SetText(sub or "")
    end
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", onClick)
    return b
end

local function take(value)
    picker:Hide()
    picker.done(value)
end

local showList

-- the class's heals lead the list, the rest stays by name
local function spellChoices()
    local first, rest, heals = {}, {}, {}
    for _, name in pairs(Healer.ClassHeals()) do heals[name] = true end
    for _, spell in ipairs(Healer.Spells()) do
        local into = heals[spell.name] and first or rest
        into[#into + 1] = spell
    end
    for _, spell in ipairs(rest) do first[#first + 1] = spell end
    return first
end

local function showRanks(spell)
    picker.title:SetText(spell.name .. ": which rank")
    for _, b in ipairs(picker.boxes) do b:Hide() end
    picker.prev:Hide()
    picker.next:Hide()
    local ranks = { { rank = "Highest rank" } }
    for _, entry in ipairs(spell.ranks) do ranks[#ranks + 1] = entry end
    for i, entry in ipairs(ranks) do
        local b = picker.boxes[i]
        if not b then break end
        b.pick = function() take({ kind = "spell", name = spell.name, id = entry.id, rank = entry.id and entry.rank }) end
        b:Set(entry.rank, nil, spell.icon)
        b:Show()
    end
end

function showList()
    local spells = picker.spells
    local pages = math.max(1, math.ceil(#spells / PER_PAGE))
    picker.page = math.max(1, math.min(picker.page, pages))
    picker.title:SetText(picker.name .. (pages > 1 and ("   " .. picker.page .. "/" .. pages) or ""))
    for i, b in ipairs(picker.boxes) do
        local spell = spells[(picker.page - 1) * PER_PAGE + i]
        b:SetShown(spell ~= nil)
        if spell and picker.tank then
            b.pick = function() take(spell.value) end
            b:Set(spell.name)
        elseif spell then
            b.pick = function()
                if #spell.ranks > 1 then return showRanks(spell) end
                take({ kind = "spell", name = spell.name })
            end
            b:Set(spell.name, #spell.ranks > 1 and (#spell.ranks .. " ranks") or nil, spell.icon)
        end
    end
    picker.prev:SetShown(pages > 1)
    picker.next:SetShown(pages > 1)
end

local function createPicker()
    picker = CreateFrame("Frame", nil, MonraHub.frame)
    picker:SetAllPoints()
    picker:SetFrameStrata("DIALOG")
    picker:EnableMouse(true)
    picker:Hide()
    UI.Fill(picker, "BACKGROUND", UI.STYLE.bg, 0.99):SetAllPoints()
    picker.title = UI.Font(picker, 15)
    picker.title:SetPoint("TOPLEFT", 16, -16)
    UI.Color(picker.title, UI.STYLE.accent)

    local function small(text, x, fn)
        local b = box(picker, 120, 28, fn)
        b:SetPoint("TOPLEFT", x, -48)
        b:Set(text)
        return b
    end
    picker.spellOnly = {
        small("Nothing", 16, function() take(nil) end),
        small("Target", 144, function() take({ kind = "target" }) end),
        small("Menu", 272, function() take({ kind = "menu" }) end),
    }
    small("Back", 516, function() picker:Hide() end)

    picker.boxes = {}
    for i = 1, PER_PAGE do
        local b = box(picker, 204, 36, function(self) self.pick() end)
        b:SetPoint("TOPLEFT", 16 + (i - 1) % 3 * 212, -90 - math.floor((i - 1) / 3) * 42)
        picker.boxes[i] = b
    end
    local hint = UI.Font(picker, 10)
    hint:SetPoint("BOTTOMLEFT", 16, 16)
    hint:SetText("Items and macros: drag them onto a box.")
    picker.spellOnly[#picker.spellOnly + 1] = hint
    picker.prev = box(picker, 90, 28, function() picker.page = picker.page - 1 showList() end)
    picker.prev:Set("Previous")
    picker.prev:SetPoint("BOTTOMRIGHT", -112, 12)
    picker.next = box(picker, 90, 28, function() picker.page = picker.page + 1 showList() end)
    picker.next:Set("Next")
    picker.next:SetPoint("BOTTOMRIGHT", -14, 12)
end

local function open(name, list, tank, done)
    if not picker then createPicker() end
    picker.name, picker.spells, picker.tank, picker.done, picker.page = name, list, tank, done, 1
    for _, widget in ipairs(picker.spellOnly) do widget:SetShown(not tank) end
    showList()
    picker:Show()
end

-- name: what is being set; done(value) gets the choice
function Healer.Pick(name, done)
    open(name, spellChoices(), false, done)
end

-- done(name) gets the member picked, nil for the role given by the group
function Healer.PickTank(done)
    local list = { { name = "Auto (role)" } }
    for _, name in ipairs(Healer.Names()) do list[#list + 1] = { name = name, value = name } end
    open("Who is the tank", list, true, done)
end

-- a click on a setting: what is on the cursor is taken, a right click empties, else the picker opens
local function choose(name, mouse, set, done)
    if InCombatLockdown() then return UI.Say("Not in combat.") end
    local held = Healer.FromCursor()
    if held or mouse == "RightButton" then
        set(held)
        return done()
    end
    Healer.Pick(name, function(value) set(value) done() end)
end

-- a board's box: the picture over the name, the rank under it when one was picked
local function draw(b, value)
    b.value = value
    local name, sub, icon = Healer.Describe(value)
    b.icon:SetTexture(icon)
    b.icon:SetShown(icon ~= nil)
    b.icon:ClearAllPoints()
    b.icon:SetPoint("TOP", 0, -3)
    b.text:ClearAllPoints()
    b.sub:ClearAllPoints()
    b.text:SetJustifyH("CENTER")
    b.sub:SetJustifyH("CENTER")
    local lift = icon and -26 or -16
    b.text:SetPoint("TOPLEFT", 2, lift)
    b.text:SetPoint("TOPRIGHT", -2, lift)
    b.text:SetText(name or b.empty)
    b.sub:SetPoint("TOPLEFT", 2, lift - 11)
    b.sub:SetPoint("TOPRIGHT", -2, lift - 11)
    b.sub:SetText(sub and sub ~= "Highest rank" and sub or "")
end

local function tip(b, title)
    local name, sub = Healer.Describe(b.value)
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    GameTooltip:SetText(title)
    GameTooltip:AddLine(name and (name .. (sub and (" - " .. sub) or "")) or "Nothing set", 1, 1, 1)
    GameTooltip:AddLine("Click to change, right click to clear.", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

local function cell(f, x, y, title, set)
    local b = box(f, 94, 46, function(_, mouse) choose(title, mouse, set, f.Refresh) end)
    b:SetScript("OnEnter", function(self) tip(self, self.title or title) end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetPoint("TOPLEFT", x, y)
    b:SetScript("OnReceiveDrag", function() choose(title, "LeftButton", set, f.Refresh) end)
    b.icon:SetSize(22, 22)
    return b
end

-- the button that sets up the class's heals on what is still empty
local function fillButton(f, x, fill)
    local b = box(f, 200, 28, function()
        if InCombatLockdown() then return UI.Say("Not in combat.") end
        if not next(Healer.ClassHeals()) then return UI.Say("No healing spells of your class found.") end
        if fill() == 0 then UI.Say("Nothing added: those buttons are already set.") end
        Healer.Refresh()
        f.Refresh()
    end)
    b:SetPoint("TOPLEFT", x, 0)
    b:Set("Fill in my heals")
    return b
end

local function note(f, y, text)
    local line = UI.Font(f, 11)
    line:SetPoint("TOPLEFT", 0, y)
    line:SetText(text)
    UI.Color(line, UI.STYLE.dim)
end

---------------------------------------------------------------------------
-- Clicks: a box for every mouse button and held key
---------------------------------------------------------------------------
local function board(parent)
    local f = CreateFrame("Frame", nil, parent)
    local boxes = {}
    local tank = box(f, 224, 28, function()
        if InCombatLockdown() then return UI.Say("Not in combat.") end
        Healer.PickTank(function(name)
            Healer.DB().tank = name
            Healer.Refresh()
            f.Refresh()
        end)
    end)
    tank:SetPoint("TOPLEFT", 0, 0)
    fillButton(f, 232, Healer.FillMouse)
    note(f, -34, "Click a box to pick a spell, right click clears it. Or drag one from the spellbook.")

    for c, mod in ipairs(Healer.MODS) do
        local head = UI.Font(f, 12, "CENTER")
        head:SetPoint("TOPLEFT", 82 + (c - 1) * 97, -56)
        head:SetWidth(94)
        head:SetText(MOD_NAMES[mod])
        UI.Color(head, UI.STYLE.accent)
    end
    for r, button in ipairs(Healer.BUTTONS) do
        local y = -74 - (r - 1) * 50
        local label = UI.Font(f, 11)
        label:SetPoint("TOPLEFT", 0, y - 16)
        label:SetText(button.label)
        for c, mod in ipairs(Healer.MODS) do
            local key = mod .. button.n
            local title = (mod ~= "" and (MOD_NAMES[mod] .. " + ") or "") .. button.label
            local function set(value)
                Healer.DB().clicks[key] = value
                Healer.Refresh()
            end
            local b = cell(f, 82 + (c - 1) * 97, y, title, set)
            b.key, b.empty = key, (key == "1" and "Target") or (key == "2" and "Menu") or "+"
            boxes[#boxes + 1] = b
        end
    end

    function f.Refresh()
        tank:Set("Tank: " .. (Healer.DB().tank or "Auto (role)"))
        for _, b in ipairs(boxes) do draw(b, Healer.DB().clicks[b.key]) end
    end
    return f
end

---------------------------------------------------------------------------
-- Pad: a box for every face button and held back button
---------------------------------------------------------------------------
local function padBoard(parent)
    local f = CreateFrame("Frame", nil, parent)
    local boxes, heads = {}, {}
    local hold = box(f, 300, 28, function(_, mouse)
        if InCombatLockdown() then return UI.Say("Not in combat.") end
        local pad = Healer.DB().pad
        if mouse == "RightButton" then pad.hold = nil else pad.hold = nextOf(TRIGGERS, pad.hold) end
        Healer.Refresh()
        f.Refresh()
    end)
    hold:SetPoint("TOPLEFT", 0, 0)
    fillButton(f, 308, Healer.FillPad)
    local buffs = box(f, 300, 28, function()
        if InCombatLockdown() then return UI.Say("Not in combat.") end
        local pad = Healer.DB().pad
        pad.buffs = pad.buffs == false
        Healer.Refresh()
        f.Refresh()
    end)
    buffs:SetPoint("TOPLEFT", 0, -280)
    for c = 1, 4 do
        heads[c] = UI.Font(f, 12, "CENTER")
        heads[c]:SetPoint("TOPLEFT", 82 + (c - 1) * 97, -56)
        heads[c]:SetWidth(94)
        UI.Color(heads[c], UI.STYLE.accent)
    end
    for r, face in ipairs(FACE) do
        local y = -74 - (r - 1) * 50
        local label = UI.Font(f, 14)
        label:SetPoint("TOPLEFT", 24, y - 14)
        for c = 1, 4 do
            local b = cell(f, 82 + (c - 1) * 97, y, "Controller button", function(value)
                Healer.DB().pad[c][r] = value
                Healer.Refresh()
            end)
            b.set, b.slot, b.empty = c, r, "+"
            b.title = "Controller: " .. glyph(face) .. (c > 1 and (" (set " .. c .. ")") or "")
            boxes[#boxes + 1] = b
        end
        f["label" .. r] = label
    end
    note(f, -34, "Hold the button above, pick who with the D-pad (left bumper: tank), press A B X Y.")
    note(f, -316, "On: out of a fight, someone missing your buffs gets those on the buttons first.")

    function f.Refresh()
        local pad, mods = Healer.DB().pad, UI.Selector.Modifiers()
        hold:Set("Hold to heal: " .. (pad.hold and NAMES[pad.hold] or "Off"))
        buffs:Set("Offer missing buffs: " .. (pad.buffs == false and "Off" or "On"))
        heads[1]:SetText("Alone")
        heads[2]:SetText("+ " .. glyph(mods[1]))
        heads[3]:SetText("+ " .. glyph(mods[2]))
        heads[4]:SetText("+ " .. glyph(mods[1]) .. " " .. glyph(mods[2]))
        for r, face in ipairs(FACE) do f["label" .. r]:SetText(glyph(face)) end
        for _, b in ipairs(boxes) do draw(b, pad[b.set][b.slot]) end
    end
    return f
end

-- Waits for the next key or turn of the wheel, over the settings window.
local catcher
local IGNORED = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true, UNKNOWN = true }
local function catch(slot, done)
    if InCombatLockdown() then return UI.Say("Not in combat.") end
    if not catcher then
        catcher = CreateFrame("Frame", nil, MonraHub.frame)
        catcher:SetAllPoints()
        catcher:SetFrameStrata("DIALOG")
        catcher:EnableMouse(true)
        catcher:EnableMouseWheel(true)
        catcher:EnableKeyboard(true)
        UI.Fill(catcher, "BACKGROUND", 0.02, 0.02, 0.02, 0.92):SetAllPoints()
        local text = UI.Font(catcher, 14, "CENTER")
        text:SetPoint("CENTER")
        text:SetText("Press a key or turn the wheel.  Esc or a click cancels.")
        catcher:SetScript("OnMouseDown", catcher.Hide)
        catcher:SetScript("OnHide", function(self)
            if not InCombatLockdown() then self:SetPropagateKeyboardInput(true) end
        end)
        catcher:RegisterEvent("PLAYER_REGEN_DISABLED")
        catcher:SetScript("OnEvent", function(self) self:Hide() end)
    end
    local function capture(key)
        if IGNORED[key] then return end
        if key ~= "ESCAPE" then
            slot.key = (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "")
                .. (IsShiftKeyDown() and "SHIFT-" or "") .. key
        end
        catcher:Hide()
        done()
    end
    catcher:SetScript("OnKeyDown", function(_, key) capture(key) end)
    catcher:SetScript("OnMouseWheel", function(_, delta) capture(delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN") end)
    catcher:SetPropagateKeyboardInput(false)
    catcher:Show()
end

local KEY_NAMES = { MOUSEWHEELUP = "Wheel up", MOUSEWHEELDOWN = "Wheel down" }

---------------------------------------------------------------------------
-- Keys: a key or a turn of the wheel, and what it casts on the frame under the mouse
---------------------------------------------------------------------------
local function keyBoard(parent)
    local f = CreateFrame("Frame", nil, parent)
    local lines = {}
    for i = 1, 8 do
        local function slot() return Healer.DB().keys[i] end
        local key = box(f, 190, 28, function(_, mouse)
            if mouse == "RightButton" then
                if InCombatLockdown() then return UI.Say("Not in combat.") end
                slot().key = nil
                Healer.Refresh()
                return f.Refresh()
            end
            catch(slot(), function()
                Healer.Refresh()
                f.Refresh()
            end)
        end)
        key:SetPoint("TOPLEFT", 0, -(i - 1) * 34)
        local function set(value)
            slot().spell = value
            Healer.Refresh()
        end
        local function pick(_, mouse)
            choose("Key " .. (slot().key or i), mouse, set, f.Refresh)
        end
        local spell = box(f, 260, 28, pick)
        spell:SetPoint("TOPLEFT", 200, -(i - 1) * 34)
        spell:SetScript("OnReceiveDrag", function() pick(nil, "LeftButton") end)
        lines[i] = { key = key, spell = spell, slot = slot }
    end

    function f.Refresh()
        for _, line in ipairs(lines) do
            local set = line.slot()
            line.key:Set(set.key and (KEY_NAMES[set.key] or set.key) or "Set a key")
            line.spell:Set(written(set.spell, "Nothing"))
        end
    end
    return f
end

---------------------------------------------------------------------------
-- Frames: what the group frames show a healer
---------------------------------------------------------------------------
local function frameBoard(parent)
    local f = CreateFrame("Frame", nil, parent)
    local switches = {}
    local function switch(y, what, label, help)
        local b = box(f, 300, 28, function()
            Healer.DB()[what] = not Healer.Shows(what)
            Healer.ShowFrames()
            f.Refresh()
        end)
        b:SetPoint("TOPLEFT", 0, y)
        note(f, y - 34, help)
        switches[#switches + 1] = { box = b, what = what, label = label }
    end
    switch(0, "hots", "My heals on the frames",
        "Your heals over time and shields, bottom left of each frame, with the seconds left.")
    switch(-62, "deficit", "Missing health",
        "How much health someone lacks, so you can pick the right heal. Not on raid frames.")
    note(f, -130, "Always shown: Dead, Offline, and Rez coming when someone is already raising them.")

    function f.Refresh()
        for _, s in ipairs(switches) do s.box:Set(s.label .. ": " .. (Healer.Shows(s.what) and "On" or "Off")) end
    end
    return f
end

-- one page with the boards behind buttons of its own, as the chat's page has them
local PART_H = 38 -- the row of those buttons

local function healerBoard(parent)
    local f = CreateFrame("Frame", nil, parent)
    local parts = { { label = "Mouse clicks", build = board }, { label = "Keys", build = keyBoard } }
    if not UI.PadOff() then parts[#parts + 1] = { label = "Controller", build = padBoard } end
    parts[#parts + 1] = { label = "Frames", build = frameBoard }
    local shown = 1
    for i, part in ipairs(parts) do
        part.button = box(f, 140, 28, function()
            shown = i
            f.Refresh()
        end)
        part.button:SetPoint("TOPLEFT", (i - 1) * 146, 0)
    end
    function f.Refresh()
        for i, part in ipairs(parts) do
            local on = i == shown
            part.button:Set(part.label)
            for _, edge in ipairs(part.button.edges) do UI.Paint(edge, on and UI.STYLE.accent or UI.STYLE.border) end
            if on and not part.board then
                part.board = part.build(f)
                part.board:SetPoint("TOPLEFT", 0, -PART_H)
                part.board:SetPoint("BOTTOMRIGHT")
            end
            if part.board then part.board:SetShown(on) end
            if on then part.board.Refresh() end
        end
    end
    return f
end

UI.HubPage(function(api, parent)
    UI.HubCanvas(api, parent, "Healer", 430 + PART_H, healerBoard)
end)
