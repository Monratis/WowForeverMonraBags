-- Puts one spell on a gamepad slot from our own windows: a pad cannot drag what is on the cursor, so the player holds
-- the trigger and presses the button that should cast it. That works straight from the focused spell; A opens the
-- same picture as a panel. The picture is large and shows one layer of the bar at a time, the one the triggers pick,
-- as the bar itself does in play. The game's binding mode is left alone: started from addon code it would taint the
-- pad's bars.
local F = MonraUI
local UI = F.UI
local Assign = {}
UI.PadAssign = Assign

-- The buttons by their place in a group of eight: D-pad left, up, right, down, then X, Y, B, A.
local KEYS = { "PADDLEFT", "PADDUP", "PADDRIGHT", "PADDDOWN", "PAD3", "PAD4", "PAD2", "PAD1" }
local PLACE = { { -1, 0 }, { 0, 1 }, { 1, 0 }, { 0, -1 } }
local LAYERS = {
    { base = 0, keys = {} },
    { base = 8, keys = { "PADLTRIGGER" } },
    { base = 16, keys = { "PADRTRIGGER" } },
    { base = 24, keys = { "PADLTRIGGER", "PADRTRIGGER" } },
}
local SLOT = 66
local PAGES = 3
local LINGER = 1.5 -- seconds the result stays on screen

local panel
local held = {}

function Assign.Available()
    return C_GamepadUI ~= nil and C_GamepadUI.GetFirstGamepadActionStorageSlotIndex ~= nil
end

local function currentPage()
    local unit = GamepadMainActionBarFrame and GamepadMainActionBarFrame.PageUnit
    local tracker = unit and unit.PageTracker
    local page = tracker and tracker.currentPage or 1
    return (page >= 1 and page <= PAGES) and page or 1
end

-- The action slot of button `id` (1-4, 9-32) on a page of the pad's bar.
function Assign.Slot(page, id)
    local util = GamepadActionBarBindingUtil
    if util and util.GetGamepadStorageSlotIndexFromPageAndPageUnitSlotID then
        return util.GetGamepadStorageSlotIndexFromPageAndPageUnitSlotID(page, id)
    end
    -- ids 5-8 are not slots, and each page holds 28
    local first = C_GamepadUI and C_GamepadUI.GetFirstGamepadActionStorageSlotIndex
        and C_GamepadUI.GetFirstGamepadActionStorageSlotIndex()
    if not first then return nil end
    return first + (page - 1) * 28 + id - 1 - (id > 8 and 4 or 0)
end

local function glyph(key, size)
    if MonraGamepad and MonraGamepad.ButtonGlyph then return (MonraGamepad.ButtonGlyph(key, size)) end
    return key
end

local function heldBase()
    local left, right = held.PADLTRIGGER, held.PADRTRIGGER
    return left and right and 24 or left and 8 or right and 16 or nil
end

-- "RT + A": how a slot is pressed in play.
local function pressOf(id)
    local base = id > 4 and math.floor((id - 1) / 8) * 8 or 0
    local parts = {}
    for _, layer in ipairs(LAYERS) do
        if layer.base == base then
            for _, key in ipairs(layer.keys) do parts[#parts + 1] = glyph(key, 30) end
        end
    end
    parts[#parts + 1] = glyph(KEYS[id - base], 30)
    return table.concat(parts, " + ")
end

-- The layer on screen: the held one, else the one just filled, else the D-pad's own.
local function paint()
    local placed = panel.placed
    local base = heldBase() or placed and placed.base or 0
    panel.base = base
    for i, c in ipairs(panel.cells) do
        -- alone the face buttons are the game's (jump and the rest), not slots
        local usable = base > 0 or i <= 4
        local slot = usable and Assign.Slot(panel.page, base + i)
        local full = slot and HasAction(slot) or false
        c.icon:SetTexture(full and GetActionTexture(slot) or nil)
        c.middle:SetShown(not full)
        c.corner:SetShown(full)
        c:SetAlpha(usable and 1 or 0.25)
        local lit = placed and placed.id == base + i and placed.page == panel.page
        c.glow:SetShown(lit and true or false)
    end
    for _, chip in ipairs(panel.chips) do
        local on = chip.base == base
        chip.back:SetColorTexture(1, 0.78, 0.35, on and 0.3 or 0.06)
        chip.text:SetAlpha(on and 1 or 0.45)
    end
    if placed then
        panel.status:SetText("Done:  " .. pressOf(placed.id) .. "  casts " .. panel.name)
    elseif base > 0 then
        panel.status:SetText("Now press the button for " .. panel.name)
    else
        panel.status:SetText("Hold " .. glyph("PADLTRIGGER", 26) .. " or " .. glyph("PADRTRIGGER", 26)
            .. " and press a button, or use the D-pad alone")
    end
    panel.pageText:SetText(("%s  Page %d of %d  %s"):format(glyph("PADLSHOULDER", 22), panel.page, PAGES,
        glyph("PADRSHOULDER", 22)))
end

-- Out of combat only. False when the game would not take the spell.
local function place(id)
    if InCombatLockdown() then return false end
    local slot = Assign.Slot(panel.page, id)
    if not slot then return false end
    ClearCursor()
    panel.pickUp()
    if not GetCursorInfo() then return false end
    PlaceAction(slot)
    -- what was there before is now on the cursor: the player asked for the new one only
    ClearCursor()
    return true
end

local function baseOf(id)
    return id > 4 and math.floor((id - 1) / 8) * 8 or 0
end

-- Leaves the result readable for a moment, then closes, unless something else was done with the panel meanwhile.
local function closeSoon()
    panel.turnNo = panel.turnNo + 1
    local turnNo = panel.turnNo
    C_Timer.After(LINGER, function()
        if panel.turnNo == turnNo then panel:Hide() end
    end)
end

local function assign(id)
    if not place(id) then
        UI.Say(panel.name .. " could not be placed there.")
        return
    end
    panel.placed = { id = id, page = panel.page, base = baseOf(id) }
    paint()
    -- the picture under a held trigger stays as long as the trigger does
    if not panel.peek then closeSoon() end
end

local function buttonOf(key)
    for i = 1, 8 do
        if GetBindingKey("GAMEPADACTIONBUTTON" .. i) == key then return i end
    end
    for i, default in ipairs(KEYS) do
        if default == key then return i end
    end
end

local function turn(key)
    panel.page = (panel.page - 1 + (key == "PADLSHOULDER" and -1 or 1)) % PAGES + 1
    paint()
end

local function down(self, key)
    local used = true
    local button = buttonOf(key)
    if key == "PADLTRIGGER" or key == "PADRTRIGGER" then
        held[key] = true
        self.placed = nil
        self.turnNo = self.turnNo + 1
        paint()
    elseif key == "PADLSHOULDER" or key == "PADRSHOULDER" then
        turn(key)
    elseif button and (heldBase() or button <= 4) then
        assign((heldBase() or 0) + button)
    elseif key == "PAD2" then
        self:Hide()
    else
        -- the face buttons alone are not slots; the rest of the pad stays the game's
        used = button ~= nil
    end
    if not InCombatLockdown() then self:SetPropagateKeyboardInput(not used) end
end

local function up(_, key)
    if held[key] then
        held[key] = nil
        paint()
    end
end

local function cell(parent, i)
    local c = CreateFrame("Button", nil, parent)
    c:SetSize(SLOT, SLOT)
    c.glow = UI.Fill(c, "BACKGROUND", 1, 0.8, 0.3, 1)
    c.glow:SetPoint("TOPLEFT", -5, 5)
    c.glow:SetPoint("BOTTOMRIGHT", 5, -5)
    UI.Fill(c, "BORDER", 0.17, 0.18, 0.21, 1):SetAllPoints()
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetPoint("TOPLEFT", 3, -3)
    c.icon:SetPoint("BOTTOMRIGHT", -3, 3)
    c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    UI.Border(c)
    -- every place says which button it is: in the middle while empty, in the corner over a spell
    c.middle = UI.Font(c, 22, "CENTER")
    c.middle:SetPoint("CENTER")
    c.middle:SetText(glyph(KEYS[i], 38))
    c.corner = UI.Font(c, 14, "CENTER")
    c.corner:SetPoint("BOTTOMRIGHT", 8, -8)
    c.corner:SetText(glyph(KEYS[i], 28))
    local hover = c:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 0.85, 0.45, 0.25)
    -- the mouse can point at the place as well
    c:SetScript("OnClick", function()
        if panel.base > 0 or i <= 4 then assign(panel.base + i) end
    end)
    return c
end

local function build()
    local f = CreateFrame("Frame", "MonraUIPadAssign", UIParent)
    panel = f
    f:SetSize(620, 470)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f.padSkip = true -- the window underneath does not walk onto these places
    f.turnNo = 0
    UI.Fill(f, "BACKGROUND", 0.04, 0.045, 0.06, 1):SetAllPoints()
    UI.Border(f)

    f.spell = f:CreateTexture(nil, "ARTWORK")
    f.spell:SetSize(60, 60)
    f.spell:SetPoint("TOPLEFT", 24, -20)
    f.spell:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.title = UI.Font(f, 24)
    f.title:SetPoint("TOPLEFT", 98, -26)
    local sub = UI.Font(f, 13)
    sub:SetPoint("TOPLEFT", 99, -58)
    sub:SetText("Choose the buttons that will cast this spell")

    f.chips = {}
    for n, layer in ipairs(LAYERS) do
        local chip = CreateFrame("Frame", nil, f)
        chip:SetSize(137, 40)
        chip:SetPoint("TOPLEFT", 24 + (n - 1) * 145, -98)
        chip.base = layer.base
        chip.back = UI.Fill(chip, "BACKGROUND", 1, 1, 1, 0.06)
        chip.back:SetAllPoints()
        chip.text = UI.Font(chip, 15, "CENTER")
        chip.text:SetPoint("CENTER")
        local names = {}
        for _, key in ipairs(layer.keys) do names[#names + 1] = glyph(key, 28) end
        chip.text:SetText(#names > 0 and table.concat(names, " + ") or "No trigger")
        f.chips[n] = chip
    end

    f.cells = {}
    for i = 1, 8 do
        local place_ = PLACE[(i - 1) % 4 + 1]
        local c = cell(f, i)
        c:SetPoint("CENTER", f, "TOP", (i > 4 and 145 or -145) + place_[1] * (SLOT + 4),
            -250 + place_[2] * (SLOT + 4))
        f.cells[i] = c
    end

    f.status = UI.Font(f, 17, "CENTER")
    f.status:SetPoint("BOTTOM", 0, 58)
    f.pageText = UI.Font(f, 13)
    f.pageText:SetPoint("BOTTOMLEFT", 24, 20)
    f.cancel = UI.Font(f, 14, "RIGHT")
    f.cancel:SetPoint("BOTTOMRIGHT", -24, 20)

    f:SetScript("OnGamePadButtonDown", down)
    f:SetScript("OnGamePadButtonUp", up)
    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    f:SetScript("OnEvent", f.Hide)
    f:SetScript("OnHide", function(self)
        self.turnNo = self.turnNo + 1
        wipe(held)
    end)
    tinsert(UISpecialFrames, "MonraUIPadAssign")
    f:Hide()
end

-- peek: the picture under a held trigger; otherwise the panel that takes the pad
local function open(name, pickUp, icon, owner, peek)
    if not panel then build() end
    if not (panel:IsShown() and panel.name == name and panel.peek == peek) then
        panel.page, panel.placed = currentPage(), nil
    end
    panel:SetParent(owner)
    panel:SetFrameStrata("FULLSCREEN_DIALOG")
    panel:ClearAllPoints()
    panel:SetPoint("CENTER", owner, "CENTER", 0, -10)
    panel.name, panel.pickUp, panel.peek = name, pickUp, peek
    panel.turnNo = panel.turnNo + 1
    panel.spell:SetTexture(icon)
    panel.title:SetText(name)
    panel.cancel:SetText(peek and "Release the trigger to close" or (glyph("PAD2", 24) .. "  Close"))
    panel:Show()
    if panel.EnableGamePadButton then panel:EnableGamePadButton(not peek) end
end

-- name, icon: the spell's; pickUp: puts it on the cursor; owner: the window that closes the panel with itself
function Assign.Show(name, pickUp, icon, owner)
    if InCombatLockdown() then return UI.Say("Not in combat.") end
    wipe(held)
    if panel then panel:Hide() end
    open(name, pickUp, icon, owner, false)
    paint()
end

local function padStyle()
    return MonraGamepad and MonraGamepad.IsGamepadStyle() and Assign.Available()
end

-- Trigger and button straight from a window. focused() gives the name, the pick-up and the icon of the spell the pad
-- is on, or nothing. Whatever is not used goes on to the window's own navigation.
function Assign.Attach(owner, focused)
    local ear = CreateFrame("Frame", nil, owner)
    ear.padSkip = true
    ear:SetFrameStrata("FULLSCREEN")
    local taken = {} -- presses we kept: their release is ours too

    local function pass(on)
        if not InCombatLockdown() then ear:SetPropagateKeyboardInput(on) end
    end
    local function done()
        wipe(held)
        wipe(taken)
        if not (panel and panel.peek and panel:IsShown()) then return end
        if panel.placed then
            paint()
            closeSoon()
        else
            panel:Hide()
        end
    end
    local function press(key)
        local trigger = key == "PADLTRIGGER" or key == "PADRTRIGGER"
        local name, pickUp, icon
        if padStyle() then name, pickUp, icon = focused() end
        if not name then return false end
        if trigger then
            held[key] = true
            open(name, pickUp, icon, owner, true)
            panel.placed = nil
            paint()
            return true
        end
        local base = heldBase()
        if not base then return false end
        open(name, pickUp, icon, owner, true)
        if key == "PADLSHOULDER" or key == "PADRSHOULDER" then
            turn(key)
            return true
        end
        local button = buttonOf(key)
        if not button then return false end
        assign(base + button)
        return true
    end

    ear:SetScript("OnGamePadButtonDown", function(_, key)
        local used = not InCombatLockdown() and press(key)
        taken[key] = used or nil
        pass(not used)
    end)
    ear:SetScript("OnGamePadButtonUp", function(_, key)
        pass(not taken[key])
        taken[key] = nil
        if held[key] then
            held[key] = nil
            if next(held) then paint() else done() end
        end
    end)
    -- a hidden frame hears nothing: in a fight the pad is the game's alone
    ear:RegisterEvent("PLAYER_REGEN_DISABLED")
    ear:RegisterEvent("PLAYER_REGEN_ENABLED")
    ear:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_REGEN_DISABLED" then
            done()
            self:Hide()
        else
            self:Show()
        end
    end)
    ear:SetScript("OnShow", function(self)
        pass(true)
        if self.EnableGamePadButton then self:EnableGamePadButton(true) end
    end)
    ear:SetScript("OnHide", done)
    ear:Hide()
    ear:SetShown(not InCombatLockdown())
    return ear
end
