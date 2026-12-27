-- The whole of the pad's bar on one screen, to put what is already on it in another order: A takes an icon, A puts
-- it down, a full place gives its own back to where the first one was. The mouse drags.
local F = MonraUI
local UI = F.UI
local Arrange = {}
UI.PadArrange = Arrange

local KEYS = { "PADDLEFT", "PADDUP", "PADDRIGHT", "PADDDOWN", "PAD3", "PAD4", "PAD2", "PAD1" }
local PLACE = { { -1, 0 }, { 0, 1 }, { 1, 0 }, { 0, -1 } }
-- where each layer stands; alone, only the D-pad holds icons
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

local function slotOf(cell) return UI.PadAssign.Slot(window.page, cell.id) end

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
        local slot = slotOf(cell)
        local full = slot and HasAction(slot) or false
        local source = carry ~= nil and carry.slot == slot
        cell.icon:SetTexture(full and GetActionTexture(slot) or nil)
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
    local slot = slotOf(cell)
    if slot and HasAction(slot) then window.carry = { slot = slot, icon = GetActionTexture(slot) } end
    paint()
end

local function drop(cell)
    local carry, slot = window.carry, slotOf(cell)
    if not carry or not slot or InCombatLockdown() then return end
    window.carry = nil
    if carry.slot ~= slot then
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
    paint()
end

local function cellAt(parent, group, i)
    local c = CreateFrame("Button", nil, parent)
    c.id = group.base + i
    c:SetSize(SLOT, SLOT)
    c.glow = UI.Fill(c, "BACKGROUND", 1, 0.8, 0.3, 1)
    c.glow:SetPoint("TOPLEFT", -4, 4)
    c.glow:SetPoint("BOTTOMRIGHT", 4, -4)
    UI.Fill(c, "BORDER", 0.17, 0.18, 0.21, 1):SetAllPoints()
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetPoint("TOPLEFT", 2, -2)
    c.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    UI.Border(c)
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
    UI.Fill(f, "BACKGROUND", 0.04, 0.045, 0.06, 1):SetAllPoints()
    UI.Border(f)
    local title = UI.Font(f, 22)
    title:SetPoint("TOPLEFT", 30, -20)
    title:SetText("Your gamepad bar")

    f.cells = {}
    for _, group in ipairs(GROUPS) do
        local label = UI.Font(f, 15, "CENTER")
        label:SetPoint("TOP", f, "TOPLEFT", group.x + 150, group.y)
        local names = {}
        for _, key in ipairs(group.keys) do names[#names + 1] = glyph(key, 28) end
        label:SetText(#names > 0 and ("Holding " .. table.concat(names, " + ")) or "No trigger")
        for i = 1, group.base == 0 and 4 or 8 do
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
    local close = CreateFrame("Button", nil, f)
    close:SetSize(130, 30)
    close:SetPoint("BOTTOMRIGHT", -20, 10)
    close.padSkip = true -- B does it
    close:SetScript("OnClick", cancel)
    f.cancel = UI.Font(close, 14, "RIGHT")
    f.cancel:SetPoint("RIGHT", -6, 0)

    f:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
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
