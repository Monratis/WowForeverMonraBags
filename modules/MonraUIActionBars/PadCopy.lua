-- Skills from the keyboard bars to the gamepad's slots. The game keeps the two apart, so a pad starts out empty.
-- A window shows where everything would land before anything is moved, and the last move can be taken back.
local F = MonraUI
local UI = F.UI
local Copy = {}
UI.PadCopy = Copy

-- The pad's buttons by the game's numbers: 1-4 D-pad alone, 9-16 with LT, 17-24 with RT, 25-32 with both. In each
-- eight the first four are the D-pad (left, up, right, down), the last four the face buttons (X, Y, B, A).
-- Combat takes the easiest presses first: RT and a face button, then LT, then the D-pad under a trigger.
local COMBAT = { 24, 21, 23, 22, 16, 13, 15, 14, 12, 9, 11, 10, 20, 17, 19, 18, 32, 29, 31, 30, 28, 25, 27, 26,
    4, 1, 3, 2 }
-- items go where the thumb can take its time
local UTILITY = { 4, 1, 3, 2, 28, 25, 27, 26, 32, 29, 31, 30, 20, 17, 19, 18, 12, 9, 11, 10, 14, 15, 13, 16,
    22, 23, 21, 24 }
-- keyboard bars 2 to 8, after the main bar
local OTHER_BARS = { 61, 49, 25, 37, 145, 157, 169 }

local function available()
    return C_GamepadUI and C_GamepadUI.GetFirstGamepadActionStorageSlotIndex ~= nil
end

local function padPage()
    local unit = GamepadMainActionBarFrame and GamepadMainActionBarFrame.PageUnit
    local tracker = unit and unit.PageTracker
    local page = tracker and tracker.currentPage or 1
    return (page >= 1 and page <= 3) and page or 1
end

local function padSlot(page, id)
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

-- What a slot holds, in a form that can be picked up again. kind "other": something we will not touch.
local function read(slot)
    if not slot or not HasAction(slot) then return nil end
    local kind, id = GetActionInfo(slot)
    local what = { kind = kind, id = id, icon = GetActionTexture(slot) }
    if kind == "macro" then what.id = GetActionText(slot) end
    if not (kind == "spell" or kind == "item" or kind == "macro") or not what.id then what.kind = "other" end
    what.key = what.kind .. ":" .. tostring(what.id or slot)
    return what
end

local function pickUp(what)
    if what.kind == "spell" then
        ((C_Spell and C_Spell.PickupSpell) or PickupSpell)(what.id)
    elseif what.kind == "item" then
        ((C_Item and C_Item.PickupItem) or PickupItem)(what.id)
    elseif what.kind == "macro" then
        PickupMacro(what.id)
    end
end

-- what = nil empties the slot. False when the game would not take it.
local function put(slot, what)
    ClearCursor()
    if not what then
        if HasAction(slot) then PickupAction(slot) end
        ClearCursor()
        return true
    end
    pickUp(what)
    if not GetCursorInfo() then return false end
    PlaceAction(slot)
    ClearCursor()
    return HasAction(slot) and true or false
end

-- The keyboard's skills in the order they matter: the main bar as it is now (the form or stance you are in), then
-- bars 2 to 8.
local function keyboardSkills()
    local list, seen = {}, {}
    local offset = GetBonusBarOffset and GetBonusBarOffset() or 0
    local main = offset > 0 and (NUM_ACTIONBAR_PAGES or 6) + offset or (GetActionBarPage and GetActionBarPage() or 1)
    local firsts = { (main - 1) * 12 + 1 }
    for _, first in ipairs(OTHER_BARS) do firsts[#firsts + 1] = first end
    for _, first in ipairs(firsts) do
        for slot = first, first + 11 do
            local what = read(slot)
            if what and what.kind ~= "other" and not seen[what.key] then
                seen[what.key] = true
                list[#list + 1] = what
            end
        end
    end
    return list
end

-- replace: start from an empty page. Returns the page's new content by id, which ids are new, and the counts.
function Copy.Plan(replace)
    local page = padPage()
    local plan = { page = page, slots = {}, new = {}, added = 0, there = 0, over = 0 }
    local have = {}
    for _, id in ipairs(COMBAT) do
        local now = read(padSlot(page, id))
        if now and (not replace or now.kind == "other") then
            plan.slots[id] = now
            have[now.key] = true
        end
    end
    for _, what in ipairs(keyboardSkills()) do
        if have[what.key] then
            plan.there = plan.there + 1
        else
            local placed = false
            for _, id in ipairs(what.kind == "item" and UTILITY or COMBAT) do
                if not plan.slots[id] then
                    plan.slots[id], plan.new[id], placed = what, true, true
                    break
                end
            end
            if placed then plan.added = plan.added + 1 else plan.over = plan.over + 1 end
        end
    end
    return plan
end

local undo -- the page as it was before the last move

function Copy.Apply(replace)
    if InCombatLockdown() then return UI.Say("Not in combat.") end
    if GetCursorInfo() then return UI.Say("Put down what is on the cursor first.") end
    local plan = Copy.Plan(replace)
    local before, failed = { page = plan.page, slots = {} }, 0
    for _, id in ipairs(COMBAT) do
        local slot = padSlot(plan.page, id)
        if slot then
            local now, want = read(slot), plan.slots[id]
            before.slots[id] = now or false
            if (now and now.key) ~= (want and want.key) then
                if not put(slot, want) and want then failed = failed + 1 end
            end
        end
    end
    undo = before
    if failed > 0 then UI.Say(failed .. " skills could not be placed.") end
    return plan
end

function Copy.Undo()
    if not undo then return end
    if InCombatLockdown() then return UI.Say("Not in combat.") end
    if GetCursorInfo() then return UI.Say("Put down what is on the cursor first.") end
    for id, was in pairs(undo.slots) do
        local slot = padSlot(undo.page, id)
        if slot then
            local now = read(slot)
            if (now and now.key) ~= (was and was.key or nil) then put(slot, was or nil) end
        end
    end
    undo = nil
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local ICON = 30
local LAYERS = {
    { base = 8, keys = { "PADLTRIGGER" }, x = 20, y = -92 },
    { base = 16, keys = { "PADRTRIGGER" }, x = 262, y = -92 },
    { base = 0, keys = {}, x = 20, y = -212 },
    { base = 24, keys = { "PADLTRIGGER", "PADRTRIGGER" }, x = 262, y = -212 },
}
local PLACE = { { -1, 0 }, { 0, 1 }, { 1, 0 }, { 0, -1 } }

local function glyph(key, size)
    if MonraGamepad and MonraGamepad.ButtonGlyph then return (MonraGamepad.ButtonGlyph(key, size)) end
    return key
end

local function textButton(parent, label, width, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, 30)
    UI.Fill(b, "BACKGROUND", UI.STYLE.field, 1):SetAllPoints()
    UI.Border(b)
    local hover = b:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.08)
    b.text = UI.Font(b, 12, "CENTER")
    b.text:SetPoint("CENTER", 8, 0)
    b.text:SetText(label)
    b:SetScript("OnClick", onClick)
    return b
end

local window

local function cell(parent)
    local c = CreateFrame("Frame", nil, parent)
    c:SetSize(ICON, ICON)
    UI.Fill(c, "BACKGROUND", UI.STYLE.field, 1):SetAllPoints()
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetPoint("TOPLEFT", 2, -2)
    c.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    c.edges = UI.Border(c)
    return c
end

local function paint(replace)
    local plan = Copy.Plan(replace)
    for id, c in pairs(window.cells) do
        local what = plan.slots[id]
        c.icon:SetTexture(what and what.icon or nil)
        for _, edge in ipairs(c.edges) do
            if plan.new[id] then UI.Paint(edge, UI.STYLE.accent) else edge:SetColorTexture(0, 0, 0, 1) end
        end
    end
    local text = ("%d to add (framed)"):format(plan.added)
    if plan.there > 0 then text = text .. (", %d already there"):format(plan.there) end
    if plan.over > 0 then text = text .. (", %d do not fit"):format(plan.over) end
    window.status:SetText(text)
    window.page:SetText(("Keyboard bars > gamepad page %d. Change the page or your form for another set."):format(plan.page))
    window.undo:SetAlpha(undo and 1 or 0.4)
end

local function build()
    local f = CreateFrame("Frame", "MonraUIPadCopy", UIParent)
    window = f
    f:SetSize(504, 380)
    f:SetPoint("CENTER", 0, 60)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    UI.Fill(f, "BACKGROUND", UI.STYLE.bg, 0.97):SetAllPoints()
    UI.Border(f)
    local title = UI.Font(f, 16)
    title:SetPoint("TOPLEFT", 20, -14)
    title:SetText("Skills to the gamepad")
    f.page = UI.Font(f, 11)
    f.page:SetPoint("TOPLEFT", 20, -40)
    f.status = UI.Font(f, 12)
    f.status:SetPoint("BOTTOMLEFT", 20, 58)

    f.cells = {}
    for _, layer in ipairs(LAYERS) do
        local label = UI.Font(f, 12)
        label:SetPoint("TOPLEFT", layer.x, layer.y + 26)
        local names = {}
        for _, key in ipairs(layer.keys) do names[#names + 1] = glyph(key, 22) end
        label:SetText(#names > 0 and ("Hold " .. table.concat(names, " ")) or "No trigger")
        for i = 1, layer.base == 0 and 4 or 8 do
            local place = PLACE[(i - 1) % 4 + 1]
            local c = cell(f)
            c:SetPoint("TOPLEFT", layer.x + (i > 4 and 112 or 8) + (place[1] + 1) * ICON * 0.9,
                layer.y - (1 - place[2]) * ICON * 0.9)
            f.cells[layer.base + i] = c
        end
    end

    local function add() Copy.Apply(false) paint(false) end
    local function replace() Copy.Apply(true) paint(false) end
    local function back() Copy.Undo() paint(false) end
    f.add = textButton(f, "Add to empty slots", 160, add)
    f.add:SetPoint("BOTTOMLEFT", 20, 16)
    f.replace = textButton(f, "Replace all", 112, replace)
    f.replace:SetPoint("LEFT", f.add, "RIGHT", 6, 0)
    f.undo = textButton(f, "Undo", 80, back)
    f.undo:SetPoint("LEFT", f.replace, "RIGHT", 6, 0)
    f.close = textButton(f, "Close", 88, function() f:Hide() end)
    f.close:SetPoint("LEFT", f.undo, "RIGHT", 6, 0)
    -- "replace all" shows what it would do before it is pressed
    f.replace:SetScript("OnEnter", function() paint(true) end)
    f.replace:SetScript("OnLeave", function() paint(false) end)

    f:SetScript("OnShow", function()
        local pad = MonraGamepad and MonraGamepad.IsGamepadStyle() or false
        if MonraGamepad and MonraGamepad.MarkButton then
            local at = { point = "LEFT", x = 12, y = 0, size = 20 }
            MonraGamepad.MarkButton(f.add, pad and "PAD1" or nil, at)
            MonraGamepad.MarkButton(f.replace, pad and "PAD4" or nil, at)
            MonraGamepad.MarkButton(f.undo, pad and "PAD3" or nil, at)
            MonraGamepad.MarkButton(f.close, pad and "PAD2" or nil, at)
        end
        paint(false)
    end)
    local pendingPaint = false
    local function queuePaint()
        if pendingPaint then return end
        pendingPaint = true
        C_Timer.After(0, function()
            pendingPaint = false
            if f:IsShown() then paint(false) end
        end)
    end
    f:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    f:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_REGEN_DISABLED" then self:Hide() elseif self:IsShown() then queuePaint() end
    end)
    if MonraGamepad and MonraGamepad.AttachNav then
        MonraGamepad.AttachNav(f, { auto = true, onX = back, onY = replace })
    end
    tinsert(UISpecialFrames, "MonraUIPadCopy")
    f:Hide()
end

function Copy.Show()
    if not available() then return UI.Say("This game has no gamepad action slots.") end
    if InCombatLockdown() then return UI.Say("Not in combat.") end
    if not window then build() end
    window:Show()
end

-- Once, for a player who comes to the pad with skills on the keyboard bars and nothing on the pad.
function Copy.Offer()
    local db = UI.DB()
    if db.padCopyAsked or not available() or InCombatLockdown() then return end
    local plan = Copy.Plan(false)
    if plan.added == 0 then return end
    for id in pairs(plan.slots) do
        if not plan.new[id] then return end
    end
    db.padCopyAsked = true
    Copy.Show()
end
