-- How the gamepad bar stands on screen: a few ready layouts, the shape of its buttons, and each button moved and
-- sized by hand. It is our picture of the bar only, so nothing here touches what the buttons cast.
local F = MonraUI
local UI = F.UI
local Layout = {}
UI.PadLayout = Layout

Layout.PRESETS = {
    { "cross", "Cross" },
    { "wide", "Cross, halves apart" },
    { "row", "One row" },
    { "cross16", "Cross hotbar (LT and RT at the sides)" },
}
Layout.SHAPES = { { "game", "As the game has them" }, { "round", "All round" }, { "square", "All square" } }

local PLACE = { { -1, 0 }, { 0, 1 }, { 1, 0 }, { 0, -1 } }
local STEP = 4
local MIN_SCALE, MAX_SCALE = 0.5, 1.8

local function known(list, value, default)
    for _, entry in ipairs(list) do
        if entry[1] == value then return value end
    end
    return default
end

function Layout.Preset()
    return known(Layout.PRESETS, UI.DB().padLayout, "cross")
end

function Layout.Shape()
    return known(Layout.SHAPES, UI.DB().padShape, "game")
end

function Layout.Set(what, value)
    UI.DB()[what] = value
end

-- round or square for button i
function Layout.Round(i)
    local shape = Layout.Shape()
    if shape == "game" then return (i - 1) % 8 >= 4 end
    return shape == "round"
end

-- Where button i stands in its layout, from the middle of the bar's bottom edge.
function Layout.Home(i, size)
    local preset = Layout.Preset()
    if preset == "row" then
        return (i - 4.5) * (size + 6), size / 2
    end
    local place = PLACE[(i - 1) % 4 + 1]
    local side = i <= 4 and -1 or 1
    local apart = preset == "wide" and 4.5 * size or 1.5 * size + 8
    return side * apart + place[1] * size, (place[2] + 1.5) * size
end

local function own(i, create)
    local db = UI.DB()
    if create then
        db.padButtons = db.padButtons or {}
        db.padButtons[i] = db.padButtons[i] or { x = 0, y = 0, scale = 1 }
    end
    return db.padButtons and db.padButtons[i]
end

function Layout.Of(i)
    local moved = own(i)
    if not moved then return 0, 0, 1 end
    return moved.x or 0, moved.y or 0, moved.scale or 1
end

function Layout.Move(i, dx, dy)
    local moved = own(i, true)
    moved.x, moved.y = (moved.x or 0) + dx, (moved.y or 0) + dy
end

function Layout.Scale(i, by)
    local moved = own(i, true)
    moved.scale = math.max(MIN_SCALE, math.min(MAX_SCALE, (moved.scale or 1) + by))
end

function Layout.Reset(i)
    local db = UI.DB()
    if not i then
        db.padButtons = nil
    elseif db.padButtons then
        db.padButtons[i] = nil
    end
end

function Layout.Place(button, parent, i, size)
    local x, y = Layout.Home(i, size)
    local dx, dy, scale = Layout.Of(i)
    button:SetScale(scale)
    button:ClearAllPoints()
    -- the offsets of a scaled frame are in its own units
    button:SetPoint("CENTER", parent, "BOTTOM", (x + dx) / scale, (y + dy) / scale)
end

---------------------------------------------------------------------------
-- Arranging by hand: the mouse drags a button and the wheel sizes it; on the pad the D-pad moves the lit one,
-- LB / RB size it, A goes to the next, X puts it back, B is done.
---------------------------------------------------------------------------
local editor
local MOVES = { PADDLEFT = { -STEP, 0 }, PADDRIGHT = { STEP, 0 }, PADDUP = { 0, STEP }, PADDDOWN = { 0, -STEP } }

local function glyph(key, size)
    if MonraGamepad and MonraGamepad.ButtonGlyph then return (MonraGamepad.ButtonGlyph(key, size)) end
    return key
end

local function paint()
    local Pad = UI.Pad
    for i, handle in ipairs(editor.handles) do
        Layout.Place(Pad.buttons[i], Pad.root, i, Pad.SIZE)
        handle.lit:SetShown(i == editor.at)
    end
end

local function step(key)
    local i = editor.at
    local move = MOVES[key]
    if move then
        Layout.Move(i, move[1], move[2])
    elseif key == "PADLSHOULDER" or key == "PADRSHOULDER" then
        Layout.Scale(i, key == "PADLSHOULDER" and -0.05 or 0.05)
    elseif key == "PAD1" then
        editor.at = i % 8 + 1
    elseif key == "PAD3" then
        Layout.Reset(i)
    elseif key == "PAD4" then
        Layout.Reset()
    elseif key == "PAD2" then
        editor:Hide()
        return true
    else
        return false
    end
    paint()
    return true
end
Layout.Step = step

local function handle(i)
    local Pad = UI.Pad
    local h = CreateFrame("Button", nil, editor)
    h:SetAllPoints(Pad.buttons[i])
    -- an empty button is not drawn by the bar, so each is marked here
    local mark = h:CreateTexture(nil, "BACKGROUND")
    mark:SetAllPoints()
    mark:SetColorTexture(1, 1, 1, 0.14)
    local name = UI.Font(h, 14, "CENTER")
    name:SetPoint("CENTER")
    name:SetText(glyph(Pad.buttons[i].key, 22))
    h.lit = h:CreateTexture(nil, "OVERLAY")
    h.lit:SetAllPoints()
    h.lit:SetColorTexture(1, 0.85, 0.45, 0.45)
    h:EnableMouseWheel(true)
    h:RegisterForDrag("LeftButton")
    h:SetScript("OnEnter", function()
        editor.at = i
        paint()
    end)
    h:SetScript("OnMouseWheel", function(_, delta)
        Layout.Scale(i, delta * 0.05)
        paint()
    end)
    local fromX, fromY
    h:SetScript("OnDragStart", function()
        fromX, fromY = GetCursorPosition()
    end)
    h:SetScript("OnDragStop", function()
        if not fromX then return end
        local x, y = GetCursorPosition()
        local unit = Pad.root:GetEffectiveScale()
        Layout.Move(i, (x - fromX) / unit, (y - fromY) / unit)
        fromX = nil
        paint()
    end)
    return h
end

local function build()
    editor = CreateFrame("Frame", "MonraUIPadLayoutEditor", UIParent)
    editor:SetSize(620, 116)
    editor:SetPoint("TOP", 0, -150)
    editor:SetFrameStrata("FULLSCREEN_DIALOG")
    editor.padSkip = true
    UI.Fill(editor, "BACKGROUND", UI.STYLE.field, 0.96):SetAllPoints()
    UI.Border(editor)
    local title = UI.Font(editor, 16, "CENTER")
    title:SetPoint("TOP", 0, -12)
    title:SetText("Arrange the gamepad bar")
    local mouse = UI.Font(editor, 12, "CENTER")
    mouse:SetPoint("TOP", 0, -36)
    mouse:SetText("Mouse: drag a button, wheel to size it.")
    local help = UI.Font(editor, 12, "CENTER")
    help:SetPoint("TOP", 0, -56)
    help:SetText("D-pad moves, " .. glyph("PADLSHOULDER", 18) .. " " .. glyph("PADRSHOULDER", 18) .. " size, "
        .. glyph("PAD1", 18) .. " next, " .. glyph("PAD3", 18) .. " reset, " .. glyph("PAD4", 18) .. " reset all, "
        .. glyph("PAD2", 18) .. " done")
    local done = UI.Kit.Button(editor, "Done", 90, function() editor:Hide() end)
    done:SetPoint("BOTTOM", -50, 10)
    local all = UI.Kit.Button(editor, "Reset all", 90, function()
        Layout.Reset()
        paint()
    end)
    all:SetPoint("BOTTOM", 50, 10)
    editor.handles = {}
    for i = 1, 8 do editor.handles[i] = handle(i) end
    editor:SetScript("OnGamePadButtonDown", function(self, key)
        local used = step(key)
        if not InCombatLockdown() then self:SetPropagateKeyboardInput(not used) end
    end)
    editor:RegisterEvent("PLAYER_REGEN_DISABLED")
    editor:SetScript("OnEvent", editor.Hide)
    tinsert(UISpecialFrames, "MonraUIPadLayoutEditor")
    editor:Hide()
end

function Layout.Edit()
    if InCombatLockdown() then return UI.Say("Not in combat.") end
    if not (UI.Pad and UI.Pad.root) then
        return UI.Say("The gamepad cross bar is not on screen: switch it on and use the controller.")
    end
    if not editor then build() end
    editor.at = 1
    editor:Show()
    if editor.EnableGamePadButton then editor:EnableGamePadButton(true) end
    paint()
end
