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
local kept = {}
local others = {} -- small crosses of the layers not held: { base, root, buttons }
local SMALL = 30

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
    local unit = pageUnit()
    local tracker = unit and unit.PageTracker
    local page = tracker and tracker.currentPage or 1
    if page < 1 or page > 3 then page = 1 end
    if UI.PadAssign and UI.PadAssign.LiveSlot and not editor() then
        local live = UI.PadAssign.LiveSlot(page, id)
        if live then return live end
    end
    local game = gameButton(id)
    if game and game.action then return game.action end
    local first = C_GamepadUI and C_GamepadUI.GetFirstGamepadActionStorageSlotIndex
        and C_GamepadUI.GetFirstGamepadActionStorageSlotIndex()
    if not first then return nil end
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
    b.round = UI.PadLayout.Round(i)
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
local function dressState(b, full, cur, recheck)
    if b.lastFull ~= full then
        b.lastFull = full
        b.empty:SetShown(not full)
        b.border:SetShown(full)
    end
    if full then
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

local function dress(b, slot, recheck)
    local full = slot and HasAction(slot) or false
    dressState(b, full, full and IsCurrentAction(slot) or false, recheck)
end

-- The red ring of a face button that casts now.
local function ring(b, on)
    if on and not b.fight then
        b.fight = b.top:CreateTexture(nil, "OVERLAY")
        b.fight:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
        b.fight:SetBlendMode("ADD")
        b.fight:SetVertexColor(1, 0.35, 0.2)
        b.fight:SetPoint("CENTER", b, "CENTER")
    end
    if b.fight then
        if on then
            local size = b:GetWidth() * 1.8
            b.fight:SetSize(size, size)
        end
        b.fight:SetShown(on and true or false)
    end
end

-- A and X while they are the game's show what the game does with them: jump, and interact or loot.
local function native(b, button)
    if button and not b.native then
        b.native = b.top:CreateTexture(nil, "OVERLAY", nil, 1)
        b.native:SetPoint("CENTER", b, "CENTER")
    end
    if not b.native then return end
    if button then
        local size = b:GetWidth() * 0.65
        b.native:SetSize(size, size)
        if button == "bare8" then
            b.native:SetAtlas("gamepad-ability-icon-jump")
        else
            local loot = UnitHasLootInteraction and UnitHasLootInteraction("softinteract")
            if UI.Secret(loot) then loot = false end
            if not loot and UnitHasLootInteraction and UnitIsDead then
                local dead = UnitIsDead("target")
                local targetLoot = not UI.Secret(dead) and dead and UnitHasLootInteraction("target")
                if not UI.Secret(targetLoot) and targetLoot then loot = true end
            end
            b.native:SetTexture("Interface\\Cursor\\" .. (loot and "LootAll" or "Interact"))
        end
    end
    b.native:SetShown(button ~= nil)
end

-- The second choice of a face button, small in its corner.
local function holdMark(b, entry)
    if entry and not b.hold then
        b.hold = b.top:CreateTexture(nil, "OVERLAY", nil, 2)
        b.hold:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 4, -4)
    end
    if not b.hold then return end
    if entry then
        local size = b:GetWidth() * 0.45
        b.hold:SetSize(size, size)
        b.hold:SetTexture(UI.PadAssign.EntryIcon(entry))
    end
    b.hold:SetShown(entry ~= nil)
end

-- A button that is ours, not an action slot: a bare face button or a place in an LB / RB layer.
local function showEntry(b, name, entry, fighting, doCd, recheck)
    local assign = UI.PadAssign
    local key = name .. ":" .. tostring(entry and entry.id)
    local games = (name == "bare8" or name == "bare5") and not (entry and fighting)
    native(b, games and name or nil)
    if games then entry = nil end
    local assignNow = UI.PadAssign
    holdMark(b, entry and name:sub(1, 4) == "bare" and assignNow.GetHold and assignNow.GetHold(tonumber(name:sub(5))) or nil)
    ring(b, entry ~= nil and fighting and name:sub(1, 4) == "bare")
    b.icon:SetDesaturated(not fighting)
    if not entry then
        b.icon:SetTexture(nil)
        b.icon:SetAlpha(1)
        b.count:SetText("")
        b.cooldown:Clear()
        b.tintState = nil
        b.lastSlot = key
        UI.Bars.SetActive(b, false)
        dressState(b, false, false, recheck)
        return
    end
    b.icon:SetTexture(entry.kind == "command" and UI.PadLayers.Icon(entry) or assign.EntryIcon(entry))
    b.icon:SetAlpha(fighting and 1 or 0.4)
    local countText = ""
    if entry.kind == "item" then
        local getCount = (C_Item and C_Item.GetItemCount) or GetItemCount
        local n = getCount and getCount(entry.id)
        if not UI.Secret(n) and n and n > 1 then countText = n end
    end
    b.count:SetText(countText)
    if entry.kind == "spell" then
        local usable, noMana
        if C_Spell and C_Spell.IsSpellUsable then
            usable, noMana = C_Spell.IsSpellUsable(entry.id)
        elseif IsUsableSpell then
            usable, noMana = IsUsableSpell(entry.id)
        end
        local state = 1
        if not UI.Secret(usable) and not UI.Secret(noMana) then
            if usable then state = 1 elseif noMana then state = 3 else state = 4 end
        end
        if b.tintState ~= state then
            b.tintState = state
            if state == 1 then b.icon:SetVertexColor(1, 1, 1)
            elseif state == 3 then b.icon:SetVertexColor(0.35, 0.45, 0.95)
            else b.icon:SetVertexColor(0.4, 0.4, 0.4) end
        end
    elseif b.tintState ~= 1 then
        b.tintState = 1
        b.icon:SetVertexColor(1, 1, 1)
    end
    if doCd or b.lastSlot ~= key then
        b.lastSlot = key
        if entry.kind == "spell" then
            if C_Spell and C_Spell.GetSpellCooldownDuration then
                local info = C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(entry.id)
                local isActive = info and not UI.Secret(info.isActive) and info.isActive
                local dur = isActive and C_Spell.GetSpellCooldownDuration(entry.id)
                if dur then b.cooldown:SetCooldownFromDurationObject(dur) else b.cooldown:Clear() end
            elseif C_Spell and C_Spell.GetSpellCooldown then
                local info = C_Spell.GetSpellCooldown(entry.id)
                if info and info.startTime and info.duration and not UI.Secret(info.startTime)
                    and not UI.Secret(info.duration) then
                    b.cooldown:SetCooldown(info.startTime, info.duration)
                else b.cooldown:Clear() end
            elseif GetSpellCooldown then
                local start, length = GetSpellCooldown(entry.id)
                if start and length and not UI.Secret(start) and not UI.Secret(length) then
                    b.cooldown:SetCooldown(start, length)
                else b.cooldown:Clear() end
            else
                b.cooldown:Clear()
            end
        elseif entry.kind == "item" then
            local getCd = (C_Item and C_Item.GetItemCooldown) or GetItemCooldown
            if getCd then
                local start, length = getCd(entry.id)
                if start and length and not UI.Secret(start) and not UI.Secret(length) then
                    b.cooldown:SetCooldown(start, length)
                else b.cooldown:Clear() end
            else
                b.cooldown:Clear()
            end
        else
            b.cooldown:Clear()
        end
    end
    UI.Bars.SetActive(b, false)
    dressState(b, true, false, recheck)
end

-- The pad's buttons, once: the D-pad on the left, the face buttons on the right. What is on them changes with the
-- trigger held.
local function cross(parent)
    for i = 1, 8 do
        local b = CreateFrame("Frame", nil, parent)
        UI.Bars.Dress(b, SIZE, true)
        shape(b, i)
        UI.PadLayout.Place(b, parent, i, SIZE)
        b.key = KEYS[i]
        buttons[#buttons + 1] = b
    end
end

-- The other layers beside the bar, to look at: which button casts what under which trigger. As a cross hotbar the
-- LT and RT layers stand full size at the two sides.
local function otherLayers(parent)
    local hotbar = UI.PadLayout.Preset() == "cross16"
    for n, layer in ipairs({ { 8, { "PADLTRIGGER" } }, { 24, { "PADLTRIGGER", "PADRTRIGGER" } },
        { 16, { "PADRTRIGGER" } } }) do
        local beside = hotbar and layer[1] ~= 24
        local size = beside and SIZE or SMALL
        local root = CreateFrame("Frame", nil, parent)
        root:SetSize(6 * size + 8, 3 * size)
        if beside then
            root:SetPoint("BOTTOM", parent, "BOTTOM", (n - 2) * (6 * SIZE + 46), 0)
        else
            root:SetPoint("BOTTOM", parent, "TOP", (n - 2) * (6 * SMALL + 30), 44)
        end
        local names = {}
        for _, key in ipairs(layer[2]) do names[#names + 1] = glyph(key, 24) end
        local text = UI.Font(root, 12, "CENTER")
        text:SetPoint("BOTTOM", root, "TOP", 0, 2)
        text:SetText(table.concat(names, " + "))
        local set = { base = layer[1], root = root, buttons = {} }
        for i = 1, 8 do
            local b = CreateFrame("Frame", nil, root)
            UI.Bars.Dress(b, size, true)
            local place = PLACE[(i - 1) % 4 + 1]
            local side = i <= 4 and -1 or 1
            b:SetPoint("CENTER", root, "BOTTOM", side * (1.5 * size + 4) + place[1] * size,
                (place[2] + 1.5) * size)
            set.buttons[i] = b
        end
        others[n] = set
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
    Pad.root, Pad.buttons, Pad.SIZE = root, buttons, SIZE
    if UI.DB().padAll or UI.PadLayout.Preset() == "cross16" then otherLayers(root) end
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
    local since, age = 1, 1
    local cdEvents = CreateFrame("Frame")
    cdEvents:RegisterEvent("ACTIONBAR_UPDATE_COOLDOWN")
    cdEvents:RegisterEvent("SPELL_UPDATE_COOLDOWN")
    cdEvents:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
    cdEvents:RegisterEvent("PLAYER_TARGET_CHANGED")
    cdEvents:RegisterEvent("PLAYER_REGEN_DISABLED")
    cdEvents:RegisterEvent("PLAYER_REGEN_ENABLED")
    cdEvents:SetScript("OnEvent", function(_, event)
        if event == "ACTIONBAR_UPDATE_COOLDOWN" or event == "SPELL_UPDATE_COOLDOWN"
            or event == "ACTIONBAR_SLOT_CHANGED" then
            cooldownDirty = true
        else
            since = 1
        end
    end)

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
        -- so do its own slots under LB + LT and RB + RT (forms, pets): we draw nothing in their place
        if not InCombatLockdown() then
            for _, name in ipairs({ "LeftClassAction", "RightClassAction", "LeftInputPrompt", "RightInputPrompt" }) do
                local part = unit[name]
                if part and part.SetIgnoreParentAlpha and not kept[part] then
                    kept[part] = true
                    part:SetIgnoreParentAlpha(true)
                end
            end
        end
        local tracker = unit.PageTracker
        if tracker and tracker ~= lastTracker and not InCombatLockdown() then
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
        -- LB / RB held: the bar shows that layer of ours
        local held = UI.PadLayers and UI.PadLayers.Held()
        for i, b in ipairs(buttons) do
            if held then
                showEntry(b, held .. i, UI.PadLayers.Get(held, i), true, doCd, recheck)
            -- alone, the face buttons (5-8) show our conditional override slots
            elseif layer == 0 and i >= 5 then
                local assign = UI.PadAssign
                local live = assign and assign.BareLive and assign.BareLive(i) or InCombatLockdown()
                showEntry(b, "bare" .. i, assign and assign.GetBare and assign.GetBare(i), live, doCd, recheck)
            else
                local slot = slotOf(layer + i)
                ring(b, false)
                native(b, nil)
                holdMark(b, nil)
                b.icon:SetDesaturated(false)
                b.icon:SetAlpha(1)
                UI.Bars.ShowSlot(b, slot)
                if doCd or b.lastSlot ~= slot then
                    b.lastSlot = slot
                    UI.Bars.ShowCooldown(b, slot)
                end
                dress(b, slot, recheck)
            end
        end
        for _, set in ipairs(others) do
            set.root:SetAlpha(set.base == layer and 0.3 or 1) -- the held one is on the bar itself
            for i, b in ipairs(set.buttons) do
                local slot = slotOf(set.base + i)
                UI.Bars.ShowSlot(b, slot)
                if doCd or b.lastSlot ~= slot then
                    b.lastSlot = slot
                    UI.Bars.ShowCooldown(b, slot)
                end
            end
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
