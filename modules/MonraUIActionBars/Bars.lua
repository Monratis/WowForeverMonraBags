-- Keyboard and mouse action bars: our own secure buttons on the game's own slots, so what is on them stays.
local F = MonraUI
local UI = F.UI
local BLACK = { 0, 0, 0, 1 }
local Bars = {}
UI.Bars = Bars

local SIZE, GAP = 40, 3
local buttons = {}

local function short(key)
    if not key then return "" end
    return (key:gsub("SHIFT%-", "s"):gsub("CTRL%-", "c"):gsub("ALT%-", "a"):gsub("MOUSEWHEELUP", "WU")
        :gsub("MOUSEWHEELDOWN", "WD"):gsub("BUTTON", "M"):gsub("NUMPAD", "N"))
end

-- Icon, cooldown, count, key and pressed edge: shared with the pet, stance and pad buttons.
function Bars.Dress(b, size)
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
    if UI.Secret(usable) or UI.Secret(noMana) then
        b.icon:SetVertexColor(1, 1, 1)
    elseif not UI.Secret(inRange) and inRange == false then
        b.icon:SetVertexColor(0.9, 0.25, 0.2)
    elseif usable then
        b.icon:SetVertexColor(1, 1, 1)
    elseif noMana then
        b.icon:SetVertexColor(0.35, 0.45, 0.95)
    else
        b.icon:SetVertexColor(0.4, 0.4, 0.4)
    end
end

-- What an action slot shows right now.
function Bars.ShowSlot(b, slot)
    if not slot or not HasAction(slot) then
        b.icon:SetTexture(nil)
        b.count:SetText("")
        b.cooldown:Clear()
        Bars.SetActive(b, false)
        return
    end
    b.icon:SetTexture(GetActionTexture(slot))
    if C_ActionBar.GetActionDisplayCount then
        b.count:SetText(C_ActionBar.GetActionDisplayCount(slot))
    else
        local n = GetActionCount(slot)
        b.count:SetText(n > 1 and n or "")
    end
    Bars.ShowUsable(b, slot)
    local active = IsCurrentAction(slot) or IsAutoRepeatAction(slot)
    Bars.SetActive(b, not UI.Secret(active) and active)
end

function Bars.ShowCooldown(b, slot)
    if not slot or not HasAction(slot) then return b.cooldown:Clear() end
    if C_ActionBar.GetActionCooldownDuration then
        local info = C_ActionBar.GetActionCooldown(slot)
        local duration = info and info.isActive and C_ActionBar.GetActionCooldownDuration(slot)
        if duration then b.cooldown:SetCooldownFromDurationObject(duration) else b.cooldown:Clear() end
    else
        local start, length = GetActionCooldown(slot)
        if start then b.cooldown:SetCooldown(start, length) end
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
local function backdrop(header)
    local back = UI.Fill(header, "BACKGROUND", UI.STYLE.bg, 0.72)
    back:SetPoint("TOPLEFT", -4, 4)
    back:SetPoint("BOTTOMRIGHT", 4, -4)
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
Bars.Settings = barDB

local bindKeys -- below

function Bars.Apply(n)
    local header = actionHeaders[n]
    if not header or InCombatLockdown() then return end
    local set = barDB(n)
    local count, size = set.buttons, set.size
    local row = math.min(set.row, count)
    local rows = math.ceil(count / row)
    header:SetSize(row * (size + GAP) - GAP, rows * (size + GAP) - GAP)
    for i, b in ipairs(header.buttons) do
        b:SetSize(size, size)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", (i - 1) % row * (size + GAP), -math.floor((i - 1) / row) * (size + GAP))
        b:SetShown(i <= count)
    end
    header:SetShown(set.shown)
    if MonraEditMode then MonraEditMode.Follow("MonraUI:MonraUI_Bar" .. n) end
end

-- what: "on", "off", "buttons", "row" or "size". Returns false for a value out of range.
function Bars.Set(n, what, value)
    local set = barDB(n)
    if what == "on" or what == "off" then
        set.shown = what == "on"
    else
        local low, high = 1, 12
        if what == "size" then low, high = 20, 64 end
        value = tonumber(value)
        if not set[what] or not value or value < low or value > high then return false end
        set[what] = math.floor(value)
    end
    Bars.Apply(n)
    if bindKeys then bindKeys() end
    return true
end

local headers = {}

function bindKeys()
    if InCombatLockdown() then return end
    for _, header in ipairs(headers) do
        ClearOverrideBindings(header)
        for i, b in ipairs(header.buttons) do
            -- a key never presses a button the player has taken off the screen
            local set = header.bar and barDB(header.bar)
            local used = not set or (set.shown and i <= set.buttons)
            local first, second = GetBindingKey(b.command)
            for _, key in ipairs(used and { first, second } or {}) do
                -- its own click name: a key held with Shift must not read as the shift-drag above
                SetOverrideBindingClick(header, false, key, b:GetName(), "Keybind")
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
            local across = wide and row or math.ceil(set.buttons / row)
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
    Bars.Apply(n)
    UI.Movable(header, "MonraUI_Bar" .. n, "Bar " .. n, spec.x, spec.y,
        { width = sizeOf(header, n, true), height = sizeOf(header, n, false) })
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
        local name, texture, isToken, isActive = GetPetActionInfo(i)
        if isToken then texture = _G[texture] end
        b.icon:SetTexture(name and texture or nil)
        Bars.SetActive(b, isActive)
        local start, length = GetPetActionCooldown(i)
        if start and not UI.Secret(start) then b.cooldown:SetCooldown(start, length) end
    end
end

local function updateStance()
    for i, b in ipairs(stance) do
        local texture, active, castable, spell = GetShapeshiftFormInfo(i)
        if not InCombatLockdown() then
            b:SetAttribute("spell", spell)
            b:SetShown(i <= GetNumShapeshiftForms())
        end
        b.icon:SetTexture(texture)
        b.icon:SetDesaturated(texture ~= nil and not castable)
        Bars.SetActive(b, active)
    end
end

local function smallBar(name, list, kind, count, command)
    local header = bar(name, count)
    header:SetSize(count * 33 - 3, 30)
    for i = 1, count do
        local b = CreateFrame("Button", name .. "Button" .. i, header, "SecureActionButtonTemplate")
        Bars.Dress(b, 30)
        lively(b)
        b:RegisterForClicks("AnyUp", "AnyDown")
        b:SetAttribute("type", kind)
        if kind == "pet" then b:SetAttribute("action", i) end
        b:SetPoint("LEFT", (i - 1) * 33, 0)
        b.command = command .. i
        b:SetScript("OnEnter", function(self)
            GameTooltip_SetDefaultAnchor(GameTooltip, self)
            if kind == "pet" then GameTooltip:SetPetAction(i) else GameTooltip:SetShapeshift(i) end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        header.buttons[i], list[i] = b, b
    end
    headers[#headers + 1] = header
    return header
end

---------------------------------------------------------------------------
-- Experience
---------------------------------------------------------------------------
-- A bar of our own along the bottom: how far into the level, rested experience on top of it, the numbers on hover.
-- The edit mode moves it and makes it shorter or longer.
local XP_HEIGHT, XP_MIN, XP_MAX = 12, 200, 2400

function Bars.CreateXP()
    if Bars.xp then return end
    local db = UI.DB()
    local frame = CreateFrame("Frame", "MonraUI_XP", UIParent)
    Bars.xp = frame
    frame:SetSize(db.xpWidth or 900, XP_HEIGHT)
    frame:EnableMouse(true)

    -- behind: where the rested experience reaches; in front (no backdrop of its own): what is earned
    local rested = UI.StatusBar(frame)
    rested:SetAllPoints()
    rested:SetStatusBarColor(0.20, 0.42, 0.80, 0.45)
    local xp = UI.StatusBar(frame)
    xp:SetAllPoints()
    xp.bg:Hide()
    xp:SetFrameLevel(rested:GetFrameLevel() + 1)
    local top = CreateFrame("Frame", nil, frame)
    top:SetAllPoints()
    top:SetFrameLevel(xp:GetFrameLevel() + 1)
    UI.Border(top)
    -- at the left end: the game's micro menu sits over the middle of the bottom edge
    local text = UI.Font(top, 11)
    text:SetPoint("LEFT", 6, 0)

    local function numbers()
        local now, max = UnitXP("player"), math.max(UnitXPMax("player"), 1)
        return now, max, GetXPExhaustion and GetXPExhaustion() or 0
    end
    local function update()
        local now, max, extra = numbers()
        local capped = GetMaxPlayerLevel and UnitLevel("player") >= GetMaxPlayerLevel()
        frame:SetShown(UnitXPMax("player") > 0 and not capped)
        rested:SetMinMaxValues(0, max)
        rested:SetValue(extra > 0 and math.min(now + extra, max) or 0)
        xp:SetMinMaxValues(0, max)
        xp:SetValue(now)
        if extra > 0 then
            xp:SetStatusBarColor(0.18, 0.45, 0.90)
            text:SetFormattedText("Level %d   %.1f%%   rested %d%%", UnitLevel("player"), now / max * 100, extra / max * 100)
        else
            xp:SetStatusBarColor(0.55, 0.25, 0.70)
            text:SetFormattedText("Level %d   %.1f%%", UnitLevel("player"), now / max * 100)
        end
    end
    frame:SetScript("OnEnter", function(self)
        local now, max, extra = numbers()
        GameTooltip_SetDefaultAnchor(GameTooltip, self)
        GameTooltip:SetText("Experience")
        GameTooltip:AddLine(("%d / %d"):format(now, max), 1, 1, 1)
        GameTooltip:AddLine(("%d to the next level"):format(max - now), 1, 1, 1)
        if extra > 0 then GameTooltip:AddLine(("%d rested"):format(extra), 0.4, 0.65, 1) end
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
    for _, event in ipairs({ "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "PLAYER_ENTERING_WORLD", "UPDATE_EXHAUSTION" }) do
        pcall(frame.RegisterEvent, frame, event)
    end
    frame:SetScript("OnEvent", update)

    UI.Movable(frame, "xp", "Experience bar", 0, -544, {
        width = {
            step = 20,
            get = function() return frame:GetWidth() * frame:GetScale() end,
            set = function(value)
                db.xpWidth = math.floor(math.max(XP_MIN, math.min(XP_MAX, value / frame:GetScale())) + 0.5)
                frame:SetWidth(db.xpWidth)
                if MonraEditMode then MonraEditMode.Follow("MonraUI:xp") end
            end,
        },
    })
    update()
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

-- The game's micro menu in our look: its ornate frame and the tile behind each button are made see-through, and
-- one flat panel lies under them all. The buttons themselves stay the game's.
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
    backdrop(menu)
end

-- Until the player drags it elsewhere, the bag button stands beside the micro menu, on whichever side has room.
local function dock(b)
    local menu = MicroMenuContainer
    if not menu or UI.DB().pos.bags then return end
    local right = menu:GetRight()
    local left = right and right * menu:GetEffectiveScale() + 56 * b:GetEffectiveScale()
        > UIParent:GetRight() * UIParent:GetEffectiveScale()
    b.docking = true
    b:ClearAllPoints()
    if left then b:SetPoint("RIGHT", menu, "LEFT", -12, 0) else b:SetPoint("LEFT", menu, "RIGHT", 12, 0) end
    b.docking = false
end

-- One button in place of the game's bag bar: opens the bags, takes a dragged item, shows the free slots.
function Bars.CreateBagButton()
    local b = CreateFrame("Button", "MonraUI_Bags", UIParent)
    b:SetSize(40, 40)
    backdrop(b)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\Icons\\INV_Misc_Bag_10")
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
    UI.Movable(b, "bags", "Bags", 930, -520)
    -- the mover puts it at its own place on load, on a scale change and on "reset block": dock it again each time
    hooksecurefunc(b, "SetPoint", function(self)
        if not self.docking then dock(self) end
    end)
    b:HookScript("OnEvent", dock)
    dock(b)
    update()
end

function Bars.Create()
    for n = 1, #ACTION_BARS do actionBar(n) end
    styleMicroMenu()
    Bars.CreateBagButton()
    pageMain(actionHeaders[1])
    Bars.CreateXP()

    local petBar = smallBar("MonraUI_Pet", pet, "pet", 10, "BONUSACTIONBUTTON")
    UI.Movable(petBar, "petbar", "Pet bar", 90, -331)
    RegisterStateDriver(petBar, "visibility", "[@pet,exists] show; hide")
    local stanceBar = smallBar("MonraUI_Stance", stance, "spell", 7, "SHAPESHIFTBUTTON")
    -- beside the pet bar, not over it: both can show at once
    UI.Movable(stanceBar, "stancebar", "Stances", -200, -333)

    bindKeys()
    updatePet()
    updateStance()
    for _, b in ipairs(buttons) do refresh(b) end

    local events = CreateFrame("Frame")
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_UPDATE_COOLDOWN",
        "ACTIONBAR_UPDATE_STATE", "ACTIONBAR_UPDATE_USABLE", "SPELL_UPDATE_CHARGES", "BAG_UPDATE_DELAYED",
        "PLAYER_TARGET_CHANGED", "PET_BAR_UPDATE", "PET_BAR_UPDATE_COOLDOWN", "UNIT_PET",
        "UPDATE_SHAPESHIFT_FORMS", "UPDATE_SHAPESHIFT_FORM", "UPDATE_BINDINGS", "PLAYER_REGEN_ENABLED",
        "UPDATE_MACROS", "MODIFIER_STATE_CHANGED" }) do
        pcall(events.RegisterEvent, events, event)
    end
    local dirty = true
    for _, header in ipairs(headers) do
        header:HookScript("OnShow", function() dirty = true end)
    end
    events:SetScript("OnEvent", function(_, event)
        if event == "UPDATE_BINDINGS" or event == "PLAYER_REGEN_ENABLED" then bindKeys() end
        dirty = true
    end)
    -- At most one full redraw per frame, after an event; once a second anyway, for what has none. Range has no
    -- event either: only the tint is asked for, five times a second.
    local since, full = 0, 0
    events:SetScript("OnUpdate", function(_, elapsed)
        since, full = since + elapsed, full + elapsed
        if dirty or full >= 1 then
            since, full, dirty = 0, 0, false
            for _, b in ipairs(buttons) do
                if b:IsVisible() then refresh(b) end
            end
            updatePet()
            updateStance()
        elseif since >= 0.2 then
            since = 0
            for _, b in ipairs(buttons) do
                if b:IsVisible() then Bars.ShowUsable(b, b:GetAttribute("action")) end
            end
        end
    end)

    for _, name in ipairs({ "MainActionBar", "MainMenuBar", "MultiBarBottomLeft", "MultiBarBottomRight", "StanceBar",
        "MultiBarRight", "MultiBarLeft", "MultiBar5", "MultiBar6", "MultiBar7", "PetActionBar",
        "MainStatusTrackingBarContainer", "BagsBar" }) do
        UI.HideGameFrame(name)
    end
end
