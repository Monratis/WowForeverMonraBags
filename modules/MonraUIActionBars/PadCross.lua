-- The gamepad cross bar in our look. It only draws: the pad's buttons, pages, forms and layers stay the game's (and
-- Controller Forever's), and each of ours mirrors the game button in the same place, whose art is made see-through.
local F = MonraUI
local UI = F.UI
local Pad = {}
UI.Pad = Pad

local SIZE = 52
-- the game's own gamepad art: round slots for the face buttons, square ones for the D-pad
local ART = "gamepad-actionbar-"
local DIRECTION = { "dpadleft", "dpadup", "dpadright", "dpaddown" }
local FACES = {
    Letters = { "xbox-x", "xbox-y", "xbox-b", "xbox-a" },
    Reverse = { "xbox-y", "xbox-x", "xbox-a", "xbox-b" },
    Shapes = { "ps-square", "ps-triangle", "ps-circle", "ps-cross" },
}
-- within a group of four the game counts left, top, right, bottom
local PLACE = { { -1, 0 }, { 0, 1 }, { 1, 0 }, { 0, -1 } }
local KEYS = { "PADDLEFT", "PADDUP", "PADDRIGHT", "PADDDOWN", "PAD3", "PAD4", "PAD2", "PAD1" }

local buttons = {}

-- Binding and moving spells opens the game's editor, which has a bar of its own.
local function editor()
    local f = GamepadActionBarEditFrame
    if f and f:IsShown() and f.PageUnit then return f end
end

-- The page we draw: the editor's while it is open, so a spell is always bound on our bar.
local function pageUnit()
    local edit = editor()
    if edit then return edit.PageUnit end
    return GamepadMainActionBarFrame and GamepadMainActionBarFrame.PageUnit
end

local function gameButton(id)
    local unit = pageUnit()
    if not unit or not unit.GetControllerActionButtonFromSlot then return nil end
    local ok, button = pcall(unit.GetControllerActionButtonFromSlot, unit, id)
    return ok and button or nil
end

local function slotOf(id)
    local game = gameButton(id)
    if game and game.action then return game.action end
    local first = C_GamepadUI and C_GamepadUI.GetFirstGamepadActionStorageSlotIndex
        and C_GamepadUI.GetFirstGamepadActionStorageSlotIndex()
    if not first then return nil end
    local unit = pageUnit()
    local tracker = unit and unit.PageTracker
    local page = tracker and tracker.currentPage or 1
    if page < 1 or page > 3 then page = 1 end
    return first + (page - 1) * 28 + id - 1 - (id > 8 and 4 or 0)
end

local function glyph(key, size)
    if MonraGamepad and MonraGamepad.ButtonGlyph then return (MonraGamepad.ButtonGlyph(key, size or 20)) end
    return key
end

-- An empty slot shows the game's picture of the button that fills it.
local function emptyArt(i)
    local quad = (i - 1) % 8 + 1
    if quad <= 4 then return ART .. "squareslot-generic-" .. DIRECTION[quad] .. "-normal" end
    local manager, set = InputDeviceIconSetManager, nil
    if manager and manager.GetActiveInputDeviceIconSet then set = manager:GetActiveInputDeviceIconSet() end
    return ART .. "circleslot-" .. (FACES[set] or FACES.Letters)[quad - 4] .. "-normal"
end

-- The game's frame and empty picture in place of our flat edges; the icon is cut to the frame's shape.
local function shape(b, i)
    for _, edge in ipairs(b.edges) do edge:Hide() end
    b.bg:Hide()
    b.index = i
    b.round = (i - 1) % 8 >= 4
    b.slotShape = ART .. (b.round and "circleslot" or "squareslot")
    b.empty = b:CreateTexture(nil, "BACKGROUND")
    b.empty:SetAllPoints()
    b.border = b.top:CreateTexture(nil, "OVERLAY", nil, -1)
    b.border:SetAllPoints()
    local cut = b:CreateMaskTexture()
    if b.round then
        cut:SetTexture(UI.CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        b.cooldown:SetSwipeTexture(UI.CIRCLE)
    else
        cut:SetAtlas("SquareMask")
    end
    cut:SetPoint("TOPLEFT", 3, -3)
    cut:SetPoint("BOTTOMRIGHT", -3, 3)
    b.icon:AddMaskTexture(cut)
    b.icon:ClearAllPoints()
    b.icon:SetPoint("TOPLEFT", 3, -3)
    b.icon:SetPoint("BOTTOMRIGHT", -3, 3)
end

-- A full slot has its frame and a mark of what to press; an empty one the game's picture, which names the button.
local function art(texture, atlas)
    if texture.atlas == atlas then return end
    texture.atlas = atlas
    texture:SetAtlas(atlas)
end

local MARK_OPTS_ROUND = { size = 28, point = "BOTTOM", x = 0, y = 4 }
local MARK_OPTS_SQUARE = { size = 34, point = "BOTTOM", x = 0, y = 4 }

-- recheck: the pad or its icon set may have changed, so the mark is made again
local function dress(b, slot, recheck)
    local full = slot and HasAction(slot) or false
    if b.lastFull ~= full then
        b.lastFull = full
        b.empty:SetShown(not full)
        b.border:SetShown(full)
    end
    if full then
        local cur = IsCurrentAction(slot)
        art(b.border, b.slotShape .. ((not UI.Secret(cur) and cur) and "-border-selected" or "-border-normal"))
    else
        art(b.empty, emptyArt(b.index))
    end
    if (recheck or b.marked ~= full) and MonraGamepad and MonraGamepad.MarkButton then
        b.marked = full
        -- the D-pad arrows are small inside their picture: drawn larger
        MonraGamepad.MarkButton(b.top, full and b.key or nil, b.round and MARK_OPTS_ROUND or MARK_OPTS_SQUARE)
    end
end

-- The pad's buttons, once: the D-pad on the left, the face buttons on the right. What is on them changes with the
-- trigger held.
local function cross(parent)
    for i = 1, 8 do
        local b = CreateFrame("Frame", nil, parent)
        UI.Bars.Dress(b, SIZE, true)
        shape(b, i)
        local place = PLACE[(i - 1) % 4 + 1]
        local side = i <= 4 and -1 or 1
        b:SetPoint("CENTER", parent, "BOTTOM", side * (1.5 * SIZE + 8) + place[1] * SIZE, (place[2] + 1.5) * SIZE)
        b.key = KEYS[i]
        buttons[#buttons + 1] = b
    end
end

-- Which trigger is which side: lit while it is held.
local function trigger(parent, key, x)
    local text = UI.Font(parent, 14, "CENTER")
    text:SetPoint("BOTTOM", parent, "TOP", x, 2)
    text:SetText(glyph(key, 40))
    return text
end

local function inside(frame, bar)
    while frame and bar do
        if frame == bar then return true end
        frame = frame:GetParent()
    end
    return false
end

function Pad.Create()
    if not pageUnit() or not UI.Bars then return false end
    local root = CreateFrame("Frame", "MonraUI_PadCross", UIParent)
    root:SetSize(6 * SIZE + 16, 3 * SIZE)
    cross(root)
    local lt = trigger(root, "PADLTRIGGER", -(1.5 * SIZE + 8))
    local rt = trigger(root, "PADRTRIGGER", 1.5 * SIZE + 8)
    UI.Movable(root, "padcross", "Gamepad bar", 0, -430)
    UI.CreateXP()

    -- beside the game's own pad editor: fill it from the keyboard bars
    local copy = CreateFrame("Button", nil, UIParent)
    copy:SetSize(220, 30)
    copy:SetPoint("BOTTOM", root, "TOP", 0, 26)
    copy:SetFrameStrata("FULLSCREEN")
    UI.Fill(copy, "BACKGROUND", UI.STYLE.field, 1):SetAllPoints()
    UI.Border(copy)
    local label = UI.Font(copy, 12, "CENTER")
    label:SetPoint("CENTER")
    label:SetText("Copy keyboard skills...")
    copy:SetScript("OnClick", function() UI.PadCopy.Show() end)
    copy:Hide()
    if UI.PadCopy then C_Timer.After(3, UI.PadCopy.Offer) end

    local strata = root:GetFrameStrata()
    local lastStrata, lastCopyShown, lastLtAlpha, lastRtAlpha, lastTracker
    local cooldownDirty = true
    local cdEvents = CreateFrame("Frame")
    cdEvents:RegisterEvent("ACTIONBAR_UPDATE_COOLDOWN")
    cdEvents:RegisterEvent("SPELL_UPDATE_COOLDOWN")
    cdEvents:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
    cdEvents:SetScript("OnEvent", function() cooldownDirty = true end)

    local since, age = 1, 1
    root:SetScript("OnUpdate", function(_, elapsed)
        since, age = since + elapsed, age + elapsed
        if since < 0.1 then return end
        since = 0
        local unit = pageUnit()
        if not unit then return end
        local recheck = age >= 1
        if recheck then age = 0 end
        local alpha = unit:GetAlpha()
        if UI.Secret(alpha) or alpha ~= 0 then unit:SetAlpha(0) end
        -- the page number and how to change it stay the game's
        local tracker = unit.PageTracker
        if tracker and tracker ~= lastTracker then
            lastTracker = tracker
            if tracker.SetIgnoreParentAlpha then tracker:SetIgnoreParentAlpha(true) end
        end
        -- the editor dims the screen: our bar goes above it
        local edit = editor()
        local wantStrata = edit and "DIALOG" or strata
        if lastStrata ~= wantStrata then
            lastStrata = wantStrata
            root:SetFrameStrata(wantStrata)
        end
        local wantCopy = UI.PadCopy ~= nil and edit ~= nil
        if lastCopyShown ~= wantCopy then
            lastCopyShown = wantCopy
            copy:SetShown(wantCopy)
        end
        local active = unit.GetActiveBar and unit:GetActiveBar()
        local left, right, two = inside(gameButton(9), active), inside(gameButton(17), active),
            inside(gameButton(25), active)
        local ltAlpha = (left or two) and 1 or 0.35
        if lastLtAlpha ~= ltAlpha then
            lastLtAlpha = ltAlpha
            lt:SetAlpha(ltAlpha)
        end
        local rtAlpha = (right or two) and 1 or 0.35
        if lastRtAlpha ~= rtAlpha then
            lastRtAlpha = rtAlpha
            rt:SetAlpha(rtAlpha)
        end
        -- the game's numbering: 1-8 alone, 9-16 with LT, 17-24 with RT, 25-32 with both
        local layer = two and 24 or left and 8 or right and 16 or 0
        local doCd = cooldownDirty or recheck
        cooldownDirty = false
        for i, b in ipairs(buttons) do
            -- alone the face buttons are the game's (jump and the rest), not slots
            local slot = (layer > 0 or i <= 4) and slotOf(layer + i) or nil
            UI.Bars.ShowSlot(b, slot)
            if doCd or b.lastSlot ~= slot then
                b.lastSlot = slot
                UI.Bars.ShowCooldown(b, slot)
            end
            dress(b, slot, recheck)
        end
    end)
    return true
end

-- under the Gamepad UI the game's controller bars do the pressing; a switch of style reloads the interface
UI.Module("bars", function(padStyle)
    if padStyle then
        if UI.DB().pad then UI.Pad.Create() end
    else
        UI.Bars.Create()
    end
end)
