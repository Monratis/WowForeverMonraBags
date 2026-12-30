-- The whole of the pad's bar on one screen, to put what is already on it in another order: A takes an icon, A puts
-- it down, a full place gives its own back to where the first one was. The mouse drags.
local F = MonraUI
local UI = F.UI
local Arrange = {}
UI.PadArrange = Arrange

local KEYS = { "PADDLEFT", "PADDUP", "PADDRIGHT", "PADDDOWN", "PAD3", "PAD4", "PAD2", "PAD1" }
local PLACE = { { -1, 0 }, { 0, 1 }, { 1, 0 }, { 0, -1 } }
-- where each layer stands; alone, X/Y/B/A are combat-only override slots
local GROUPS = {
    { base = 8, keys = { "PADLTRIGGER" }, x = 30, y = -74 },
    { base = 16, keys = { "PADRTRIGGER" }, x = 390, y = -74 },
    { base = 0, keys = {}, x = 30, y = -264 },
    { base = 24, keys = { "PADLTRIGGER", "PADRTRIGGER" }, x = 390, y = -264 },
}
local SLOT, STEP = 48, 50
local PAGES = 3

local window

local function glyph(key, size)
    if MonraGamepad and MonraGamepad.ButtonGlyph then return (MonraGamepad.ButtonGlyph(key, size)) end
    return key
end

local function currentPage()
    local unit = GamepadMainActionBarFrame and GamepadMainActionBarFrame.PageUnit
    local tracker = unit and unit.PageTracker
    local page = tracker and tracker.currentPage or 1
    return (page >= 1 and page <= PAGES) and page or 1
end

local function slotOf(cell)
    if UI.PadAssign.LiveSlot then return UI.PadAssign.LiveSlot(window.page, cell.id) end
    return UI.PadAssign.Slot(window.page, cell.id)
end

-- The carried icon rides over the place the pad or the pointer is on.
local function ghost()
    local carry, over = window.carry, window.over
    window.ghost:SetShown(carry ~= nil and over ~= nil)
    if carry and over then
        window.ghost.icon:SetTexture(carry.icon)
        window.ghost:ClearAllPoints()
        window.ghost:SetPoint("BOTTOM", over, "CENTER", 14, 4)
    end
end

local function paint()
    local carry = window.carry
    for _, cell in ipairs(window.cells) do
        local full, icon
        if UI.PadAssign.IsBare(cell.id) then
            full = UI.PadAssign.GetBare(cell.id) ~= nil
            icon = full and UI.PadAssign.BareIcon(cell.id) or nil
        else
            local slot = slotOf(cell)
            full = slot and HasAction(slot) or false
            icon = full and GetActionTexture(slot) or nil
        end
        local source = carry ~= nil and carry.id == cell.id
        cell.icon:SetTexture(icon)
        cell.icon:SetAlpha(source and 0.35 or 1)
        cell.glow:SetShown(source)
        cell.middle:SetShown(not full)
        cell.corner:SetShown(full)
    end
    window.status:SetText(carry and ("Now go where it should be and press " .. glyph("PAD1", 24))
        or (glyph("PAD1", 24) .. " takes an icon, or drag it with the mouse"))
    window.pageText:SetText(("%s  Page %d of %d  %s"):format(glyph("PADLSHOULDER", 22), window.page, PAGES,
        glyph("PADRSHOULDER", 22)))
    window.cancel:SetText(glyph("PAD2", 24) .. (carry and "  Put it back" or "  Close"))
    ghost()
end

local function take(cell)
    if UI.PadAssign.IsBare(cell.id) then
        local entry = UI.PadAssign.GetBare(cell.id)
        if entry then window.carry = { id = cell.id, bare = true, entry = entry, icon = UI.PadAssign.BareIcon(cell.id) } end
    else
        local slot = slotOf(cell)
        if slot and HasAction(slot) then
            window.carry = { id = cell.id, slot = slot, icon = GetActionTexture(slot) }
        end
    end
    paint()
end

local function drop(cell)
    local carry = window.carry
    if not carry or InCombatLockdown() then return end
    window.carry = nil
    local targetBare = UI.PadAssign.IsBare(cell.id)
    -- a move stays in the store its spells live in: moving a common one in a form must not take it from the rest
    local assign = UI.PadAssign
    local scope = assign.Form and (assign.BareIsOwn(carry.id) or assign.BareIsOwn(cell.id)) and assign.Form() or 0
    if carry.id ~= cell.id then
        if carry.bare and targetBare then
            local other = UI.PadAssign.GetBare(cell.id)
            UI.PadAssign.SetBare(cell.id, carry.entry, scope)
            UI.PadAssign.SetBare(carry.id, other, scope)
        elseif carry.bare and not targetBare then
            local slot = slotOf(cell)
            if slot then
                local hadAction = HasAction(slot)
                ClearCursor()
                UI.PadAssign.PickUpEntry(carry.entry)
                if GetCursorInfo() then
                    PlaceAction(slot)
                    local displaced = UI.PadAssign.ReadCursor()
                    if hadAction and not displaced then
                        -- Displaced action is unsupported in bare slots (mount/flyout/set); restore it.
                        PlaceAction(slot)
                        ClearCursor()
                        UI.Say("That action cannot be moved to a bare face button.")
                    else
                        ClearCursor()
                        UI.PadAssign.SetBare(carry.id, displaced, scope)
                    end
                else
                    UI.Say("That icon could not be moved.")
                end
            end
        elseif not carry.bare and targetBare then
            ClearCursor()
            PickupAction(carry.slot)
            local moved = UI.PadAssign.ReadCursor()
            if moved then
                local displaced = UI.PadAssign.GetBare(cell.id)
                UI.PadAssign.SetBare(cell.id, moved, scope)
                ClearCursor()
                if displaced then
                    UI.PadAssign.PickUpEntry(displaced)
                    if GetCursorInfo() then PlaceAction(carry.slot) end
                    ClearCursor()
                end
            else
                if GetCursorInfo() then PlaceAction(carry.slot) end
                ClearCursor()
                UI.Say("That icon could not be moved.")
            end
        else
            local slot = slotOf(cell)
            if slot and carry.slot ~= slot then
                ClearCursor()
                PickupAction(carry.slot)
                if GetCursorInfo() then
                    PlaceAction(slot)
                    -- the other icon goes where ours was, or ours back when the game would not take it
                    if GetCursorInfo() then PlaceAction(carry.slot) end
                    ClearCursor()
                else
                    UI.Say("That icon could not be moved.")
                end
            end
        end
    end
    paint()
end

local function cellAt(parent, group, i)
    local c = CreateFrame("Button", nil, parent)
    c.id = group.base + i
    c:SetSize(SLOT, SLOT)
    c.glow = UI.Shell.slot(c)
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetPoint("TOPLEFT", 2, -2)
    c.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    c.middle = UI.Font(c, 18, "CENTER")
    c.middle:SetPoint("CENTER")
    c.middle:SetText(glyph(KEYS[i], 28))
    c.corner = UI.Font(c, 12, "CENTER")
    c.corner:SetPoint("BOTTOMRIGHT", 6, -6)
    c.corner:SetText(glyph(KEYS[i], 20))
    local hover = c:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 0.85, 0.45, 0.25)
    c:SetScript("OnClick", function(self)
        if window.carry then drop(self) else take(self) end
    end)
    c:RegisterForDrag("LeftButton")
    c:SetScript("OnDragStart", take)
    c:SetScript("OnDragStop", function()
        for _, other in ipairs(window.cells) do
            if other:IsMouseOver() then return drop(other) end
        end
        window.carry = nil
        paint()
    end)
    c:SetScript("OnEnter", function(self)
        window.over = self
        ghost()
        if UI.PadAssign.IsBare(self.id) then
            local entry = UI.PadAssign.GetBare(self.id)
            if entry then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                if entry.kind == "spell" and GameTooltip.SetSpellByID then
                    GameTooltip:SetSpellByID(entry.id)
                elseif entry.kind == "item" and GameTooltip.SetItemByID then
                    GameTooltip:SetItemByID(entry.id)
                else
                    GameTooltip:SetText(entry.name or tostring(entry.id))
                end
                GameTooltip:Show()
            end
            return
        end
        local slot = slotOf(self)
        if slot and HasAction(slot) then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetAction(slot)
            GameTooltip:Show()
        end
    end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return c
end

local function turn(dir)
    window.page = (window.page - 1 + dir) % PAGES + 1
    paint()
end

local function cancel()
    if window.carry then
        window.carry = nil
        paint()
    else
        window:Hide()
    end
end

local function build()
    local f = CreateFrame("Frame", "MonraUIPadArrange", UIParent)
    window = f
    f:SetSize(720, 540)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    local P, Shell = UI.Painted, UI.Shell
    Shell.head(f, 720, "pad", "canvas_wide.tga")
    f.title:SetText("Your gamepad bar")
    f.sub:SetText("Pick a spell up, put it down on another place")

    f.cells = {}
    for _, group in ipairs(GROUPS) do
        Shell.ground(f, group.x - 14, -group.y - 8, 328, 184)
        Shell.img(f, "brush.tga", group.x + 60, -group.y - 3, 180, 18, Shell.BRUSH, 0.6, "BORDER")
        local label = P.words(f, 13, P.CREAM, true, "CENTER")
        label:SetPoint("TOP", f, "TOPLEFT", group.x + 150, group.y)
        local names = {}
        for _, key in ipairs(group.keys) do names[#names + 1] = glyph(key, 28) end
        label:SetText(#names > 0 and ("Holding " .. table.concat(names, " + ")) or "No trigger (X/Y/B/A: active)")
        for i = 1, 8 do
            local place = PLACE[(i - 1) % 4 + 1]
            local c = cellAt(f, group, i)
            c:SetPoint("CENTER", f, "TOPLEFT", group.x + (i > 4 and 230 or 70) + place[1] * STEP,
                group.y - 104 + place[2] * STEP)
            f.cells[#f.cells + 1] = c
        end
    end

    f.ghost = CreateFrame("Frame", nil, f)
    f.ghost:SetSize(40, 40)
    f.ghost:SetFrameStrata("FULLSCREEN")
    f.ghost.icon = f.ghost:CreateTexture(nil, "ARTWORK")
    f.ghost.icon:SetAllPoints()

    f.status = UI.Font(f, 15, "CENTER")
    f.status:SetPoint("BOTTOM", 0, 52)
    f.pageText = UI.Font(f, 13)
    f.pageText:SetPoint("BOTTOMLEFT", 30, 18)
    local close = P.button(f, 550, 500, 150, 30, "", { click = cancel })
    close.padSkip = true -- B does it
    f.cancel = close.words

    f:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
    f:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    f:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_REGEN_DISABLED" then self:Hide() elseif self:IsShown() then paint() end
    end)
    f:SetScript("OnHide", function(self)
        self.carry, self.over = nil, nil
        -- back where the player came from
        local back = self.back
        self.back = nil
        if back and not InCombatLockdown() then back:Show() end
    end)
    if MonraGamepad and MonraGamepad.AttachNav then
        MonraGamepad.AttachNav(f, { auto = true, onCancel = cancel, onTab = turn })
    end
    tinsert(UISpecialFrames, "MonraUIPadArrange")
    f:Hide()
end

-- from: the window this was opened from; it steps aside and comes back
function Arrange.Show(from)
    if InCombatLockdown() then return UI.Say("Not in combat.") end
    if not window then build() end
    window.page = currentPage()
    if from then from:Hide() end
    window.back = from
    window:Show()
    paint()
end
