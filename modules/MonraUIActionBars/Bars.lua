-- Keyboard and mouse action bars: our own secure buttons on the game's own slots, so what is on them stays.
local F = MonraUI
local UI = F.UI
local BLACK = { 0, 0, 0, 1 }
local Bars = {}
UI.Bars = Bars

local SIZE, GAP = 40, 3
local buttons = {}
Bars.dressed = {} -- every button drawn by us, keyboard and pad alike

local function short(key)
    if not key then return "" end
    return (key:gsub("SHIFT%-", "s"):gsub("CTRL%-", "c"):gsub("ALT%-", "a"):gsub("MOUSEWHEELUP", "WU")
        :gsub("MOUSEWHEELDOWN", "WD"):gsub("BUTTON", "M"):gsub("NUMPAD", "N"))
end

-- Icon, cooldown, count, key and pressed edge: shared with the pet, stance and pad buttons.
function Bars.Dress(b, size, skipRegister)
    if not skipRegister then Bars.dressed[#Bars.dressed + 1] = b end
    b:SetSize(size, size)
    b.bg = UI.Fill(b, "BACKGROUND", 0.07, 0.07, 0.07, 0.85)
    b.bg:SetAllPoints()
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.cooldown = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cooldown:SetAllPoints(b.icon)
    local top = CreateFrame("Frame", nil, b)
    top:SetAllPoints()
    top:SetFrameLevel(b.cooldown:GetFrameLevel() + 2)
    b.edges = UI.Border(top)
    b.count = UI.Font(top, 12, "RIGHT")
    b.count:SetPoint("BOTTOMRIGHT", -2, 2)
    b.hotkey = UI.Font(top, 11, "RIGHT")
    b.hotkey:SetPoint("TOPRIGHT", -2, -2)
    b.top = top
end

function Bars.SetActive(b, active)
    active = active and true or false
    if b.active == active then return end -- the theme repaints what it painted by itself
    b.active = active
    if b.ring then
        UI.Paint(b.ring, active and UI.STYLE.accent or BLACK)
        return
    end
    for _, edge in ipairs(b.edges) do
        UI.Paint(edge, active and UI.STYLE.accent or BLACK)
    end
end

-- The icon's tint: usable, out of mana, out of range. Range has no event, so this is also asked on a clock.
function Bars.ShowUsable(b, slot)
    if not slot or not HasAction(slot) then return end
    local usable, noMana = IsUsableAction(slot)
    local inRange = IsActionInRange(slot)
    local state
    if UI.Secret(usable) or UI.Secret(noMana) then
        state = 1
    elseif not UI.Secret(inRange) and inRange == false then
        state = 2
    elseif usable then
        state = 1
    elseif noMana then
        state = 3
    else
        state = 4
    end
    if b.tintState == state then return end
    b.tintState = state
    if state == 1 then
        b.icon:SetVertexColor(1, 1, 1)
    elseif state == 2 then
        b.icon:SetVertexColor(0.9, 0.25, 0.2)
    elseif state == 3 then
        b.icon:SetVertexColor(0.35, 0.45, 0.95)
    else
        b.icon:SetVertexColor(0.4, 0.4, 0.4)
    end
end

-- Parts of a slot with something on it, so an event redraws only what it can have changed.
local function showCount(b, slot)
    if C_ActionBar.GetActionDisplayCount then
        b.count:SetText(C_ActionBar.GetActionDisplayCount(slot))
    else
        local n = GetActionCount(slot)
        b.count:SetText((not UI.Secret(n) and n and n > 1) and n or "")
    end
end

local function showActive(b, slot)
    local cur = IsCurrentAction(slot)
    local rep = IsAutoRepeatAction(slot)
    local active = (not UI.Secret(cur) and cur) or (not UI.Secret(rep) and rep) or false
    Bars.SetActive(b, active)
end

-- What an action slot shows right now.
function Bars.ShowSlot(b, slot)
    if not slot or not HasAction(slot) then
        b.icon:SetTexture(nil)
        b.count:SetText("")
        b.cooldown:Clear()
        b.tintState = nil
        Bars.SetActive(b, false)
        return
    end
    b.icon:SetTexture(GetActionTexture(slot))
    showCount(b, slot)
    Bars.ShowUsable(b, slot)
    showActive(b, slot)
end

function Bars.ShowCooldown(b, slot)
    if not slot or not HasAction(slot) then return b.cooldown:Clear() end
    if C_ActionBar.GetActionCooldownDuration then
        local info = C_ActionBar.GetActionCooldown(slot)
        local isActive = info and not UI.Secret(info.isActive) and info.isActive
        local duration = isActive and C_ActionBar.GetActionCooldownDuration(slot)
        if duration then b.cooldown:SetCooldownFromDurationObject(duration) else b.cooldown:Clear() end
    else
        local start, length = GetActionCooldown(slot)
        if start and length and not UI.Secret(start) and not UI.Secret(length) then
            b.cooldown:SetCooldown(start, length)
        end
    end
end

local function refresh(b)
    local slot = b:GetAttribute("action")
    Bars.ShowSlot(b, slot)
    Bars.ShowCooldown(b, slot)
end

-- How a slot of our bars answers: an empty one is still seen, the pointer lights it, a press sinks it.
local function lively(b)
    local inner = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    inner:SetPoint("TOPLEFT", 3, -3)
    inner:SetPoint("BOTTOMRIGHT", -3, 3)
    inner:SetColorTexture(1, 1, 1, 0.04)
    local hover = b:CreateTexture(nil, "HIGHLIGHT")
    hover:SetPoint("TOPLEFT", 1, -1)
    hover:SetPoint("BOTTOMRIGHT", -1, 1)
    hover:SetColorTexture(1, 0.85, 0.45, 0.22)
    hover:SetBlendMode("ADD")
    local pushed = b:CreateTexture(nil, "OVERLAY")
    pushed:SetAllPoints(b.icon)
    pushed:SetColorTexture(0, 0, 0, 0.45)
    b:SetPushedTexture(pushed)
end

-- The panel a bar sits on.
local function backdrop(header, x, y)
    local back = UI.Fill(header, "BACKGROUND", UI.STYLE.bg, 0.72)
    back:SetPoint("TOPLEFT", -(x or 4), y or 4)
    back:SetPoint("BOTTOMRIGHT", x or 4, -(y or 4))
end

local function actionButton(name, header, slot, command)
    local b = CreateFrame("Button", name, header, "SecureActionButtonTemplate")
    Bars.Dress(b, SIZE)
    lively(b)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:RegisterForDrag("LeftButton", "RightButton")
    b:SetAttribute("type", "action")
    b:SetAttribute("action", slot)
    b:SetAttribute("shift-type1", "") -- shift-drag moves the spell and casts nothing
    b.command = command
    b:SetScript("OnDragStart", function(self)
        if InCombatLockdown() then return end
        if GetCVarBool("lockActionBars") and not IsModifiedClick("PICKUPACTION") then return end
        PickupAction(self:GetAttribute("action"))
    end)
    b:SetScript("OnReceiveDrag", function(self)
        if not InCombatLockdown() then PlaceAction(self:GetAttribute("action")) end
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip_SetDefaultAnchor(GameTooltip, self)
        GameTooltip:SetAction(self:GetAttribute("action"))
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:HookScript("OnAttributeChanged", function(self, attribute)
        if attribute == "action" then refresh(self) end
    end)
    UI.Flyout.Attach(b)
    buttons[#buttons + 1] = b
    return b
end

local function bar(name, count)
    local header = CreateFrame("Frame", name, UIParent, "SecureHandlerStateTemplate")
    header:SetSize(count * (SIZE + GAP) - GAP, SIZE)
    header.buttons = {}
    -- the stance bar shows only as many buttons as there are forms: a panel would stick out past them
    if name ~= "MonraUI_Stance" then backdrop(header) end
    return header
end

---------------------------------------------------------------------------
-- The game's eight bars: what is on, how many buttons, how many in a row and how big are the player's choice.
---------------------------------------------------------------------------
-- slot: the first action slot; command: the game's key binding; x, y: where the bar starts out
local ACTION_BARS = {
    -- bars 1 and 2 stand above the game's micro menu and bags (their band reaches y -490 at the centre)
    { slot = 1, command = "ACTIONBUTTON", shown = true, x = 0, y = -434 },
    { slot = 61, command = "MULTIACTIONBAR1BUTTON", shown = true, size = 32, x = 0, y = -473 },
    { slot = 49, command = "MULTIACTIONBAR2BUTTON", shown = true, row = 1, x = -1040, y = 0 },
    { slot = 25, command = "MULTIACTIONBAR3BUTTON", row = 1, x = 1040, y = 0 },
    { slot = 37, command = "MULTIACTIONBAR4BUTTON", row = 1, x = 997, y = 0 },
    -- bars 6 to 8 stack above the pet and stance bars (the centre column's top)
    { slot = 145, command = "MULTIACTIONBAR5BUTTON", x = 0, y = -165 },
    { slot = 157, command = "MULTIACTIONBAR6BUTTON", x = 0, y = -122 },
    { slot = 169, command = "MULTIACTIONBAR7BUTTON", x = 0, y = -79 },
}
Bars.COUNT = #ACTION_BARS
local actionHeaders = {}

local function barDB(n)
    local db = UI.DB()
    db.barSettings = db.barSettings or {}
    local set = db.barSettings[n]
    if not set then
        local spec = ACTION_BARS[n]
        set = { shown = spec.shown or false, buttons = 12, row = spec.row or 12, size = spec.size or SIZE }
        db.barSettings[n] = set
    end
    return set
end

-- the pet and stance bars: only which way they run
local smallHeaders = {}
local function smallDB(key)
    local db = UI.DB()
    db.smallBars = db.smallBars or {}
    db.smallBars[key] = db.smallBars[key] or {}
    return db.smallBars[key]
end

function Bars.Settings(n)
    if type(n) == "number" then return barDB(n) end
    return smallDB(n)
end

local bindKeys -- below
local pendingApply = {}

-- Button i (from 1) of `count` shown, `row` in a row: turned, the rows become columns; reversed, the last one is first.
local function spot(set, i, count, row)
    local k = i - 1
    if set.reverse and i <= count then k = count - i end
    local column, line = k % row, math.floor(k / row)
    if set.vertical then return line, column end
    return column, line
end

local SMALL, STEP = 30, 33

local function applySmall(key)
    local header, set = smallHeaders[key], smallDB(key)
    local total = #header.buttons
    -- the stance bar holds only as many as there are forms: a reversed one must not start with holes
    local forms = key == "stance" and GetNumShapeshiftForms() or 0
    local count = forms > 0 and math.min(forms, total) or total
    local long = total * STEP - 3
    header:SetSize(set.vertical and SMALL or long, set.vertical and long or SMALL)
    for i, b in ipairs(header.buttons) do
        local column, line = spot(set, i, count, total)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", column * STEP, -line * STEP)
    end
end

function Bars.Apply(n)
    if smallHeaders[n] then
        if InCombatLockdown() then
            pendingApply[n] = true
            return
        end
        pendingApply[n] = nil
        applySmall(n)
        if MonraEditMode then MonraEditMode.Follow("MonraUI:" .. n .. "bar") end
        return
    end
    local header = actionHeaders[n]
    if not header then return end
    if InCombatLockdown() then
        pendingApply[n] = true
        return
    end
    pendingApply[n] = nil
    local set = barDB(n)
    local count, size = set.buttons, set.size
    local row = math.min(set.row, count)
    local rows = math.ceil(count / row)
    local across, down = row, rows
    if set.vertical then across, down = rows, row end
    header:SetSize(across * (size + GAP) - GAP, down * (size + GAP) - GAP)
    for i, b in ipairs(header.buttons) do
        b:SetSize(size, size)
        b:ClearAllPoints()
        local column, line = spot(set, i, count, row)
        b:SetPoint("TOPLEFT", column * (size + GAP), -line * (size + GAP))
        b:SetShown(i <= count)
    end
    header:SetShown(set.shown)
    if MonraEditMode then MonraEditMode.Follow("MonraUI:MonraUI_Bar" .. n) end
end

-- what: "vertical" or "reverse" (any bar), "on", "off", "buttons", "row" or "size" (the eight action bars).
-- Returns false for a value out of range.
function Bars.Set(n, what, value)
    local set = Bars.Settings(n)
    if what == "vertical" or what == "reverse" then
        set[what] = value and true or nil
    elseif what == "on" or what == "off" then
        set.shown = what == "on"
    else
        local low, high = 1, 12
        if what == "size" then low, high = 20, 64 end
        value = tonumber(value)
        if not set[what] or not value or value < low or value > high then return false end
        set[what] = math.floor(value)
    end
    Bars.Apply(n)
    if bindKeys and not InCombatLockdown() then bindKeys() end
    return true
end

local headers = {}

-- the edit mode's Turn and Reverse buttons for one bar
local function turns(n)
    local function toggle(what, text, key)
        return { text = text, key = key,
            get = function() return Bars.Settings(n)[what] or false end,
            set = function(value) Bars.Set(n, what, value) end }
    end
    return { toggle("vertical", "Rotate", "R"), toggle("reverse", "Reverse order", "F") }
end

function bindKeys()
    if InCombatLockdown() then return end
    for _, header in ipairs(headers) do
        ClearOverrideBindings(header)
        for i, b in ipairs(header.buttons) do
            -- a key never presses a button the player has taken off the screen
            local set = header.bar and barDB(header.bar)
            local used = not set or (set.shown and i <= set.buttons)
            local first, second = GetBindingKey(b.command)
            if used then
                -- its own click name: a key held with Shift must not read as the shift-drag above
                if first then SetOverrideBindingClick(header, false, first, b:GetName(), "Keybind") end
                if second then SetOverrideBindingClick(header, false, second, b:GetName(), "Keybind") end
            end
            b.hotkey:SetText(short(first))
        end
    end
end

-- the edit mode's "same width / height": the buttons get the size that fills it
local function sizeOf(header, n, wide)
    return {
        get = function()
            return (wide and header:GetWidth() or header:GetHeight()) * header:GetScale()
        end,
        set = function(value)
            local set = barDB(n)
            local row = math.min(set.row, set.buttons)
            local along = wide
            if set.vertical then along = not wide end
            local across = along and row or math.ceil(set.buttons / row)
            local size = math.floor((value / header:GetScale() + GAP) / across - GAP + 0.5)
            Bars.Set(n, "size", math.max(20, math.min(64, size)))
        end,
    }
end

local function actionBar(n)
    local spec, name = ACTION_BARS[n], "MonraUI_Bar" .. n
    local header = bar(name, 12)
    header.bar = n
    for i = 1, 12 do
        header.buttons[i] = actionButton(name .. "Button" .. i, header, spec.slot + i - 1, spec.command .. i)
    end
    actionHeaders[n] = header
    headers[#headers + 1] = header
    header:SetClampedToScreen(true) -- a turned bar near an edge must not stick out past it
    Bars.Apply(n)
    UI.Movable(header, "MonraUI_Bar" .. n, "Bar " .. n, spec.x, spec.y,
        { width = sizeOf(header, n, true), height = sizeOf(header, n, false), actions = turns(n) })
    return header
end

-- The main bar follows stances, forms, stealth, vehicles and the page keys, in a fight too.
local function pageMain(header)
    for i, b in ipairs(header.buttons) do header:SetFrameRef("b" .. i, b) end
    header:SetAttribute("_onstate-page", [[
        local page
        if HasVehicleActionBar() then page = GetVehicleBarIndex()
        elseif HasOverrideActionBar() then page = GetOverrideBarIndex()
        elseif HasTempShapeshiftActionBar() then page = GetTempShapeshiftBarIndex()
        elseif HasBonusActionBar() and GetActionBarPage() == 1 then page = GetBonusBarIndex()
        else page = GetActionBarPage() end
        for i = 1, 12 do
            self:GetFrameRef("b" .. i):SetAttribute("action", (page - 1) * 12 + i)
        end
    ]])
    RegisterStateDriver(header, "page", "[vehicleui] v; [overridebar] o; [shapeshift] s; [bar:2] 2; [bar:3] 3; "
        .. "[bar:4] 4; [bar:5] 5; [bar:6] 6; [bonusbar:1] b1; [bonusbar:2] b2; [bonusbar:3] b3; [bonusbar:4] b4; "
        .. "[bonusbar:5] b5; 1")
end

---------------------------------------------------------------------------
-- Pet and stance buttons
---------------------------------------------------------------------------
local pet, stance = {}, {}

local function updatePet()
    for i, b in ipairs(pet) do
        local name, texture, isToken, isActive, autoAllowed, autoOn = GetPetActionInfo(i)
        if not UI.Secret(isToken) and isToken and not UI.Secret(texture) and texture then texture = _G[texture] end
        b.icon:SetTexture((not UI.Secret(name) and name) and texture or nil)
        Bars.SetActive(b, not UI.Secret(isActive) and isActive)
        -- the game's own marks: corners on what may cast by itself, moving lights on what does
        b.autoCast:SetShown(not UI.Secret(autoAllowed) and autoAllowed and true or false)
        b.autoCast:ShowAutoCastEnabled(not UI.Secret(autoOn) and autoOn and true or false)
        local start, length = GetPetActionCooldown(i)
        if start and length and not UI.Secret(start) and not UI.Secret(length) then
            b.cooldown:SetCooldown(start, length)
        end
    end
end

local stanceForms
local function updateStance()
    if not InCombatLockdown() and stanceForms ~= GetNumShapeshiftForms() and smallHeaders.stance then
        stanceForms = GetNumShapeshiftForms()
        applySmall("stance")
    end
    for i, b in ipairs(stance) do
        local texture, active, castable = GetShapeshiftFormInfo(i)
        if not InCombatLockdown() then
            b:SetShown(i <= GetNumShapeshiftForms())
        end
        b.icon:SetTexture(texture)
        local desat = not UI.Secret(texture) and texture ~= nil and not UI.Secret(castable) and not castable
        b.icon:SetDesaturated(desat)
        Bars.SetActive(b, not UI.Secret(active) and active)
    end
end

local function smallBar(key, name, list, kind, count, command)
    local header = bar(name, count)
    for i = 1, count do
        local b = CreateFrame("Button", name .. "Button" .. i, header, "SecureActionButtonTemplate")
        Bars.Dress(b, SMALL)
        lively(b)
        b:RegisterForClicks("AnyUp", "AnyDown")
        b:SetAttribute("type", kind)
        if kind == "pet" then
            b:SetAttribute("action", i)
            b.autoCast = CreateFrame("Frame", nil, b, "AutoCastOverlayTemplate")
            b.autoCast:SetAllPoints(b.icon)
            b.autoCast:SetFrameLevel(b:GetFrameLevel() + 3)
            b.autoCast:Hide()
            -- right click switches auto-cast: the game's own (hidden) button does it, securely, in a fight too
            b:SetAttribute("*type2", "click")
            b:SetAttribute("*clickbutton2", _G["PetActionButton" .. i])
            b:SetAttribute("shift-type1", "") -- shift-drag moves the spell and casts nothing
            b:RegisterForDrag("LeftButton", "RightButton")
            b:SetScript("OnDragStart", function()
                if InCombatLockdown() then return end
                if GetCVarBool("lockActionBars") and not IsModifiedClick("PICKUPACTION") then return end
                PickupPetAction(i)
            end)
            b:SetScript("OnReceiveDrag", function()
                if not InCombatLockdown() and GetCursorInfo() == "petaction" then PickupPetAction(i) end
            end)
        end
        -- the game's own (hidden) button: casting the form's spell would never take the form off again
        if kind == "click" then b:SetAttribute("clickbutton", _G["StanceButton" .. i]) end
        b.command = command .. i
        b:SetScript("OnEnter", function(self)
            GameTooltip_SetDefaultAnchor(GameTooltip, self)
            if kind == "pet" then GameTooltip:SetPetAction(i) else GameTooltip:SetShapeshift(i) end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        header.buttons[i], list[i] = b, b
    end
    smallHeaders[key] = header
    -- the stance header is as long as seven forms: clamping it would push a shorter bar in from the edge
    if key ~= "stance" then header:SetClampedToScreen(true) end
    applySmall(key)
    headers[#headers + 1] = header
    return header
end

---------------------------------------------------------------------------
-- Bags
---------------------------------------------------------------------------
local function freeSlots()
    local free = 0
    for bag = 0, NUM_BAG_SLOTS or 4 do
        local slots, family = C_Container.GetContainerNumFreeSlots(bag)
        -- quivers and profession bags do not take ordinary loot
        if family == 0 then free = free + slots end
    end
    return free
end

-- Height of the micro menu / bag button panel.
local MICRO_PANEL = 32

-- The game's micro menu in our look: its ornate frame and the tile behind each button are made see-through, and
-- one flat panel lies under them all. The buttons themselves stay the game's. Do not write menu.childXPadding or
-- call menu:Layout(): both taint Blizzard's grid layout state and block MicroMenuContainer:SetSize() in combat.
local function styleMicroMenu()
    local menu = MicroMenu
    if not menu or Bars.microStyled then return end
    Bars.microStyled = true
    local function clear(frame, pattern)
        for _, region in ipairs({ frame:GetRegions() }) do
            local atlas = region.GetAtlas and region:GetAtlas()
            if atlas and atlas:find(pattern) then region:SetAlpha(0) end
        end
    end
    clear(menu, "UI%-HUD%-ActionBar")
    for _, button in ipairs({ menu:GetChildren() }) do
        clear(button, "ButtonBG")
        if button.Background then button.Background:SetAlpha(0) end
        if button.PushedBackground then button.PushedBackground:SetAlpha(0) end
    end
    backdrop(menu, 1, (MICRO_PANEL - 40) / 2)
end

local pendingMicro, pendingAdopt

-- The bag button and the micro menu are one block for the edit mode. The menu is moved into it; the game takes it
-- away for a vehicle or a pet battle and hands it back through ResetMicroMenuPosition.
local function layMicro(block)
    if InCombatLockdown() then
        pendingMicro = block
        return
    end
    pendingMicro = nil
    local menu, bags = MicroMenu, MonraUI_Bags
    local width = MICRO_PANEL
    bags:ClearAllPoints()
    bags:SetPoint("LEFT", block, "LEFT", 2, 0)
    if menu and menu:GetParent() == block then
        menu:ClearAllPoints()
        menu:SetPoint("LEFT", bags, "RIGHT", 3, 0)
        width = width + 4 + menu:GetWidth() * menu:GetScale()
    end
    block:SetSize(width + 2, MICRO_PANEL)
end

local function createMicroBlock(bags)
    local block = CreateFrame("Frame", "MonraUI_Micro", UIParent)
    block:SetSize(MICRO_PANEL, MICRO_PANEL)
    bags:SetParent(block)
    -- in the lower right corner until the player drags it, whatever the screen's shape
    local function corner()
        if block.docking or UI.DB().pos.micro then return end
        block.docking = true
        block:ClearAllPoints()
        block:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -6, 8)
        block.docking = false
    end
    local function adopt()
        if MicroMenu then
            if InCombatLockdown() then
                pendingAdopt = block
            else
                pendingAdopt = nil
                MicroMenu:SetParent(block)
            end
        end
        layMicro(block)
    end
    UI.Movable(block, "micro", "Menu and bags", 0, -530)
    hooksecurefunc(block, "SetPoint", corner)
    corner()
    adopt()
    if MicroMenu then
        if MicroMenu.ResetMicroMenuPosition then hooksecurefunc(MicroMenu, "ResetMicroMenuPosition", adopt) end
        for _, method in ipairs({ "Layout", "SetScale" }) do
            hooksecurefunc(MicroMenu, method, function() layMicro(block) end)
        end
    end
end

-- One button in place of the game's bag bar: opens the bags, takes a dragged item, shows the free slots.
function Bars.CreateBagButton()
    local b = CreateFrame("Button", "MonraUI_Bags", UIParent)
    b:SetSize(MICRO_PANEL, MICRO_PANEL)
    backdrop(b, 2, 0)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\Buttons\\Button-Backpack-Up")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", -1, 1)
    UI.Border(b)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    local count = UI.Font(b, 13, "RIGHT")
    count:SetPoint("BOTTOMRIGHT", -2, 2)

    local function update() count:SetText(freeSlots()) end
    b:SetScript("OnClick", function()
        if CursorHasItem() then PutItemInBackpack() else ToggleAllBags() end
    end)
    b:SetScript("OnReceiveDrag", function() PutItemInBackpack() end)
    b:SetScript("OnEnter", function(self)
        GameTooltip_SetDefaultAnchor(GameTooltip, self)
        GameTooltip:SetText("Bags")
        GameTooltip:AddLine(freeSlots() .. " free slots", 1, 1, 1)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:RegisterEvent("BAG_UPDATE_DELAYED")
    b:RegisterEvent("PLAYER_ENTERING_WORLD")
    b:SetScript("OnEvent", update)
    createMicroBlock(b)
    update()
end

-- What an event can have changed. One which is not listed redraws everything: slots, targets, forms, macros.
-- The stance buttons show what can be cast and which form is on, so those two events reach them too.
local PARTS = {
    ACTIONBAR_UPDATE_COOLDOWN = { "cooldown" },
    ACTIONBAR_UPDATE_USABLE = { "usable", "stance" },
    ACTIONBAR_UPDATE_STATE = { "active", "stance" },
    START_AUTOREPEAT_SPELL = { "active" },
    STOP_AUTOREPEAT_SPELL = { "active" },
    SPELL_UPDATE_CHARGES = { "count", "cooldown" },
    BAG_UPDATE_DELAYED = { "count", "cooldown" },
    UPDATE_SHAPESHIFT_USABLE = { "stance" },
    PET_BAR_UPDATE = { "pet", "active" }, -- a pet's spell can sit on our bars too
    PET_BAR_UPDATE_COOLDOWN = { "pet" },
}

function Bars.Create()
    for n = 1, #ACTION_BARS do actionBar(n) end
    styleMicroMenu()
    Bars.CreateBagButton()
    pageMain(actionHeaders[1])
    UI.CreateXP()

    local petBar = smallBar("pet", "MonraUI_Pet", pet, "pet", 10, "BONUSACTIONBUTTON")
    UI.Movable(petBar, "petbar", "Pet bar", 90, -331, { actions = turns("pet") })
    RegisterStateDriver(petBar, "visibility", "[@pet,exists] show; hide")
    local stanceBar = smallBar("stance", "MonraUI_Stance", stance, "click", 7, "SHAPESHIFTBUTTON")
    -- beside the pet bar, not over it: both can show at once
    UI.Movable(stanceBar, "stancebar", "Stances", -200, -333, { actions = turns("stance") })

    bindKeys()
    updatePet()
    updateStance()
    for _, b in ipairs(buttons) do refresh(b) end

    local events = CreateFrame("Frame")
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_UPDATE_COOLDOWN",
        "ACTIONBAR_UPDATE_STATE", "ACTIONBAR_UPDATE_USABLE", "SPELL_UPDATE_CHARGES", "BAG_UPDATE_DELAYED",
        "PLAYER_TARGET_CHANGED", "PET_BAR_UPDATE", "PET_BAR_UPDATE_COOLDOWN",
        "UPDATE_SHAPESHIFT_FORMS", "UPDATE_SHAPESHIFT_FORM", "UPDATE_BINDINGS", "PLAYER_REGEN_ENABLED",
        "UPDATE_MACROS", "MODIFIER_STATE_CHANGED", "SPELL_UPDATE_ICON", "UPDATE_SHAPESHIFT_USABLE",
        "START_AUTOREPEAT_SPELL", "STOP_AUTOREPEAT_SPELL" }) do
        pcall(events.RegisterEvent, events, event)
    end
    pcall(events.RegisterUnitEvent, events, "UNIT_PET", "player")
    local due = { all = true } -- what the next frame has to redraw
    for _, header in ipairs(headers) do
        header:HookScript("OnShow", function() due.all = true end)
    end
    events:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_ENABLED" then
            if pendingAdopt then
                local block = pendingAdopt
                pendingAdopt = nil
                if MicroMenu and MicroMenu:GetParent() == MicroMenuContainer then MicroMenu:SetParent(block) end
                pendingMicro = pendingMicro or block
            end
            if pendingMicro then UI.Try(layMicro, pendingMicro) end
            for n in pairs(pendingApply) do UI.Try(Bars.Apply, n) end
            bindKeys()
        elseif event == "UPDATE_BINDINGS" then
            bindKeys()
        end
        local parts = PARTS[event]
        if not parts then
            due.all = true
            return
        end
        for _, part in ipairs(parts) do due[part] = true end
    end)
    -- At most one redraw per frame, after an event, and only of what it changed; everything once a second anyway,
    -- for what has no event. Range has none either: only the tint is asked for, five times a second.
    local since, full = 0, 0
    events:SetScript("OnUpdate", function(_, elapsed)
        since, full = since + elapsed, full + elapsed
        if due.all or full >= 1 then
            since, full = 0, 0
            wipe(due)
            for _, b in ipairs(buttons) do
                if b:IsVisible() then UI.Try(refresh, b) end
            end
            UI.Try(updatePet)
            UI.Try(updateStance)
            return
        end
        if since >= 0.2 then due.usable = true end
        if not next(due) then return end
        local cooldown, count, active, usable = due.cooldown, due.count, due.active, due.usable
        local petDue, stanceDue = due.pet, due.stance
        wipe(due)
        if petDue then updatePet() end
        if stanceDue then updateStance() end
        -- other events must not put off the range check
        if usable then since = 0 end
        if not (cooldown or count or active or usable) then return end
        for _, b in ipairs(buttons) do
            if b:IsVisible() then
                local slot = b:GetAttribute("action")
                if (count or active) and slot and HasAction(slot) then
                    if count then showCount(b, slot) end
                    if active then showActive(b, slot) end
                end
                if usable then Bars.ShowUsable(b, slot) end
                if cooldown then Bars.ShowCooldown(b, slot) end
            end
        end
    end)

    for _, name in ipairs({ "MainActionBar", "MainMenuBar", "MultiBarBottomLeft", "MultiBarBottomRight", "StanceBar",
        "MultiBarRight", "MultiBarLeft", "MultiBar5", "MultiBar6", "MultiBar7", "PetActionBar",
        "MainStatusTrackingBarContainer", "BagsBar" }) do
        UI.HideGameFrame(name)
    end
end
