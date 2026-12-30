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
local bareDriver, bareButtons, barePending
local bareEvents

-- Restricted state driver: bare X/Y/B/A (no trigger) bind only in combat so menus, jump and cancel stay intact.
-- A button with nothing in the current form is left to the game.
local BIND_SNIPPET = [=[
    self:ClearBindings()
    if self:GetAttribute("state-combat") == "combat" then
        for i = 5, 8 do
            local key = self:GetAttribute("key" .. i)
            local btn = self:GetFrameRef("b" .. i)
            if key and btn and btn:GetAttribute("type") then
                self:SetBindingClick(true, key, btn:GetName(), "LeftButton")
            end
        end
    end
]=]

-- A form may have its own four: the buttons are rewritten as it changes, which works in a fight too.
local FORM_SNIPPET = [=[
    local form = tonumber(newstate) or 0
    for i = 5, 8 do
        local btn = self:GetFrameRef("b" .. i)
        if btn then
            -- a form with a set of its own never borrows; the others fall back to the common button
            local k = (self:GetAttribute("own" .. form) or self:GetAttribute("t" .. form .. "-" .. i)) and form or 0
            local kind = self:GetAttribute("t" .. k .. "-" .. i)
            local value = self:GetAttribute("v" .. k .. "-" .. i)
            btn:SetAttribute("type", kind)
            btn:SetAttribute("spell", kind == "spell" and value or nil)
            btn:SetAttribute("item", kind == "item" and value or nil)
            btn:SetAttribute("macro", kind == "macro" and value or nil)
            btn:SetAttribute("monra-mo", self:GetAttribute("m" .. k .. "-" .. i))
        end
    end
]=]
local FORMS = 6
local FORM_DRIVER = "[form:1] 1; [form:2] 2; [form:3] 3; [form:4] 4; [form:5] 5; [form:6] 6; 0"

-- Vehicles, possess bars, pet battles, and override bars keep bare X/Y/B/A so those UIs stay playable.
local BARE_MODES = {
    { id = "target", label = "Hostile target or in combat",
        driver = "[vehicleui][possessbar][petbattle][overridebar] nocombat; [combat][@target,harm,nodead] combat; nocombat",
        note = "Combat / hostile target" },
    { id = "combat", label = "In combat only",
        driver = "[vehicleui][possessbar][petbattle][overridebar] nocombat; [combat] combat; nocombat",
        note = "Combat only" },
}

local MOUSEOVER_SNIPPET = [[
    local mo = self:GetAttribute("monra-mo")
    local unit
    if mo and UnitExists("mouseover") and (self:GetAttribute("monra-mo-any") or IsModifiedClick("MOUSEOVERCAST")) then
        if (mo == "help" and PlayerCanAssist("mouseover")) or (mo == "harm" and PlayerCanAttack("mouseover")) then
            unit = "mouseover"
        end
    end
    self:SetAttribute("unit", unit)
]]

local function mouseoverKind(kind, id)
    if not (type(_G.GetCVarBool) == "function" and _G.GetCVarBool("enableMouseoverCast")) then return nil end
    if not id then return nil end
    if kind == "spell" and _G.C_Spell then
        local okH, help = pcall(_G.C_Spell.IsSpellHelpful, id)
        if okH and help then return "help" end
        local okD, harm = pcall(_G.C_Spell.IsSpellHarmful, id)
        if okD and harm then return "harm" end
    elseif kind == "item" and _G.C_Item then
        local okH, help = pcall(_G.C_Item.IsHelpfulItem, id)
        if okH and help then return "help" end
        local okD, harm = pcall(_G.C_Item.IsHarmfulItem, id)
        if okD and harm then return "harm" end
    end
    return nil
end

-- the LB / RB layers cast at the crosshair the same way
Assign.MouseoverSnippet, Assign.MouseoverKind = MOUSEOVER_SNIPPET, mouseoverKind

function Assign.MouseoverAny()
    local mod = type(_G.GetModifiedClick) == "function" and _G.GetModifiedClick("MOUSEOVERCAST") or nil
    return (mod == nil or mod == "NONE") or nil
end
local BARE_MODE_BY_ID = {}
for _, mode in ipairs(BARE_MODES) do BARE_MODE_BY_ID[mode.id] = mode end

local function bareStore()
    if not UI.DB then return nil end
    local db = UI.DB()
    db.padBare = db.padBare or {}
    return db.padBare
end

-- The stance or shape the player is in, 0 in none.
function Assign.Form()
    local form = GetShapeshiftForm and GetShapeshiftForm()
    if not form or (UI.Secret and UI.Secret(form)) or form < 0 or form > FORMS then return 0 end
    return form
end

-- What a form has of its own (the store is shared by characters, and forms are numbered per class).
local function formStore(form, create)
    if not (form and form > 0 and UI.DB) then return nil end
    local db = UI.DB()
    local class
    if UnitClass then class = select(2, UnitClass("player")) end
    local key = tostring(class) .. "-" .. form
    if create then
        db.padBareForm = db.padBareForm or {}
        db.padBareForm[key] = db.padBareForm[key] or {}
    end
    return db.padBareForm and db.padBareForm[key]
end

-- Classes whose form changes what they cast. Each of their forms has a whole set of its own: the face buttons and the
-- LB / RB layers. (A paladin's auras count as forms to the game and are left out.)
local FORM_CLASSES = { DRUID = true, WARRIOR = true, ROGUE = true, PRIEST = true }

-- A later rank of a form, or the form that takes its place, has a spell of its own: it keeps the first one's set.
local SAME_FORM = { [9634] = 5487, [1785] = 1784, [1786] = 1784, [1787] = 1784 }

local function classOf()
    return UnitClass and select(2, UnitClass("player")) or nil
end

-- How many forms have sets of their own.
function Assign.Forms()
    if not (FORM_CLASSES[classOf()] and GetNumShapeshiftForms) then return 0 end
    return math.min(GetNumShapeshiftForms() or 0, FORMS)
end

local function copy(from)
    local out = {}
    for k, v in pairs(from or {}) do out[k] = v end
    return out
end

-- The set of a form: nil for no form, for classes without them, and for a form the player has changed nothing in,
-- which keeps the common buttons. With create, it starts as a copy of them; from then on the two are separate.
function Assign.FormSet(form, create)
    if not (form and form > 0 and form <= Assign.Forms() and UI.DB) then return nil end
    local db = UI.DB()
    -- by the form's own spell: a form learned later must not move the others' sets along
    local spell = GetShapeshiftFormInfo and select(4, GetShapeshiftFormInfo(form))
    if UI.Secret(spell) or not spell then spell = form end
    local key = classOf() .. "-" .. (SAME_FORM[spell] or spell)
    db.padForms = db.padForms or {}
    local set = db.padForms[key]
    -- choices made per form before there were whole sets count as that form's own
    local old = db.padBareForm and db.padBareForm[classOf() .. "-" .. form]
    if not set and (create or (old and next(old))) then
        local bare = copy(db.padBare)
        for i, entry in pairs(old or {}) do bare[i] = entry end
        local layers = db.padLayers and db.padLayers.sets or {}
        set = { bare = bare, L = copy(layers.L), R = copy(layers.R), B = copy(layers.B) }
        db.padForms[key] = set
    end
    return set
end

function Assign.BareMode()
    local db = UI.DB and UI.DB()
    local mode = db and db.padBareMode
    return BARE_MODE_BY_ID[mode] and mode or "target"
end

function Assign.BareModeChoices()
    local list = {}
    for i, mode in ipairs(BARE_MODES) do list[i] = { mode.id, mode.label } end
    return list
end

function Assign.BareDriver()
    return BARE_MODE_BY_ID[Assign.BareMode()].driver
end

local function bareNoteText()
    return BARE_MODE_BY_ID[Assign.BareMode()].note
end

local function isHostileLiving(unit)
    if not (UnitExists and UnitCanAttack) then return false end
    local exists = UnitExists(unit)
    if (UI.Secret and UI.Secret(exists)) or not exists then return false end
    local canAttack = UnitCanAttack("player", unit)
    if (UI.Secret and UI.Secret(canAttack)) or not canAttack then return false end
    if UnitIsDeadOrGhost then
        local dead = UnitIsDeadOrGhost(unit)
        if (UI.Secret and UI.Secret(dead)) or dead then return false end
    end
    return true
end

function Assign.BareActive()
    if InCombatLockdown() then return true end
    if UnitAffectingCombat then
        local fighting = UnitAffectingCombat("player")
        if not (UI.Secret and UI.Secret(fighting)) and fighting then return true end
    end
    if Assign.BareMode() == "combat" then return false end
    return isHostileLiving("target")
end

function Assign.SetBareMode(mode)
    if not BARE_MODE_BY_ID[mode] or not UI.DB then return false end
    UI.DB().padBareMode = mode
    Assign.ApplyBare()
    return true
end

function Assign.IsBare(id)
    return id ~= nil and id >= 5 and id <= 8
end

function Assign.BareKey(id)
    return Assign.IsBare(id) and KEYS[id] or nil
end

local function valid(entry)
    return type(entry) == "table" and entry.kind and entry.id and entry or nil
end

-- What the button casts in a form (the current one when none is named): the form's own, else the common one.
function Assign.GetBare(id, form)
    if not Assign.IsBare(id) then return nil end
    local set = Assign.FormSet(form or Assign.Form())
    if set then return valid(set.bare[id]) end
    local own = formStore(form or Assign.Form())
    local entry = own and valid(own[id])
    if entry then return entry end
    local store = bareStore()
    return store and valid(store[id])
end

-- true when the current form has its own entry there
function Assign.BareIsOwn(id)
    if Assign.FormSet(Assign.Form()) then return true end
    local own = formStore(Assign.Form())
    return own ~= nil and valid(own[id]) ~= nil
end

function Assign.BareIcon(id)
    return Assign.EntryIcon(Assign.GetBare(id))
end

-- The picture of a spell, item or macro as it is now.
function Assign.EntryIcon(entry)
    if not entry then return nil end
    if entry.kind == "spell" then
        return (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(entry.id))
            or (GetSpellTexture and GetSpellTexture(entry.id)) or entry.icon
    elseif entry.kind == "item" then
        return (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(entry.id))
            or (GetItemIcon and GetItemIcon(entry.id)) or entry.icon
    elseif entry.kind == "macro" then
        local icon = GetMacroInfo and select(2, GetMacroInfo(entry.id))
        return icon or entry.icon
    end
    return entry.icon
end

function Assign.ReadCursor()
    local kind, a, _, c = GetCursorInfo()
    if not kind or (UI.Secret and UI.Secret(kind)) then return nil end
    if kind == "spell" then
        local id = c or a
        if not id then return nil end
        local icon = (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id))
            or (GetSpellTexture and GetSpellTexture(id))
        local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(id)
        local name = (info and info.name) or (GetSpellInfo and GetSpellInfo(id)) or tostring(id)
        return { kind = "spell", id = id, name = name, icon = icon }
    elseif kind == "item" then
        if not a then return nil end
        local icon = (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(a))
            or (GetItemIcon and GetItemIcon(a))
        local name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(a))
            or (GetItemInfo and GetItemInfo(a)) or tostring(a)
        return { kind = "item", id = a, name = name, icon = icon }
    elseif kind == "macro" then
        if not a or not GetMacroInfo then return nil end
        local name, icon = GetMacroInfo(a)
        if not name then return nil end
        return { kind = "macro", id = name, name = name, icon = icon }
    end
    return nil
end

function Assign.PickUpEntry(entry)
    if not entry then return end
    if entry.kind == "spell" then
        local fn = (C_Spell and C_Spell.PickupSpell) or PickupSpell
        if fn then fn(entry.id) end
    elseif entry.kind == "item" then
        local fn = (C_Item and C_Item.PickupItem) or PickupItem
        if fn then fn(entry.id) end
    elseif entry.kind == "macro" and PickupMacro then
        PickupMacro(entry.id)
    end
end

function Assign.ApplyBare()
    if not RegisterStateDriver then return false end
    if InCombatLockdown() then
        barePending = true
        if bareEvents then bareEvents:RegisterEvent("PLAYER_REGEN_ENABLED") end
        return false
    end
    barePending = false
    if bareEvents then bareEvents:UnregisterEvent("PLAYER_REGEN_ENABLED") end

    local active = Assign.Available() and (not MonraGamepad or not MonraGamepad.IsGamepadStyle
        or MonraGamepad.IsGamepadStyle())
    local hasAny = false
    for form = 0, FORMS do
        for i = 5, 8 do
            if Assign.GetBare(i, form) then hasAny = true end
        end
    end
    if not bareDriver and (not active or not hasAny) then return true end

    if not bareDriver then
        bareDriver = CreateFrame("Frame", "MonraUIPadBareDriver", UIParent, "SecureHandlerStateTemplate")
        bareDriver:SetAttribute("_onstate-combat", BIND_SNIPPET)
        bareDriver:SetAttribute("_onstate-form", FORM_SNIPPET .. BIND_SNIPPET)
        bareButtons = {}
        for i = 5, 8 do
            local b = CreateFrame("Button", "MonraUIPadBareBtn" .. i, UIParent, "SecureActionButtonTemplate")
            b:SetSize(1, 1)
            b:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -30, 30)
            -- honor the client's ActionButtonUseKeyDown setting, like Blizzard/ControllerForever action buttons
            b:RegisterForClicks("AnyDown", "AnyUp")
            if type(_G.SecureHandlerWrapScript) == "function" then
                pcall(_G.SecureHandlerWrapScript, b, "OnClick", bareDriver, MOUSEOVER_SNIPPET)
            end
            bareButtons[i] = b
            if SecureHandlerSetFrameRef then SecureHandlerSetFrameRef(bareDriver, "b" .. i, b) end
        end
    end

    -- every form's choice goes on the driver; the buttons get the current one
    for form = 1, FORMS do bareDriver:SetAttribute("own" .. form, Assign.FormSet(form) ~= nil or nil) end
    local anyUnit = Assign.MouseoverAny()
    local current = Assign.Form()
    for i = 5, 8 do
        local b = bareButtons[i]
        b:SetAttribute("unit", nil)
        b:SetAttribute("monra-mo-any", anyUnit)
        local bound = false
        for form = 0, FORMS do
            local entry = active and Assign.GetBare(i, form) or nil
            local kind, value = entry and entry.kind, entry and entry.id
            if kind == "item" then value = "item:" .. value end
            bound = bound or entry ~= nil
            bareDriver:SetAttribute("t" .. form .. "-" .. i, kind)
            bareDriver:SetAttribute("v" .. form .. "-" .. i, value)
            bareDriver:SetAttribute("m" .. form .. "-" .. i, entry and mouseoverKind(kind, entry.id))
            if form == current then
                b:SetAttribute("type", kind)
                b:SetAttribute("spell", kind == "spell" and value or nil)
                b:SetAttribute("item", kind == "item" and value or nil)
                b:SetAttribute("macro", kind == "macro" and value or nil)
                b:SetAttribute("monra-mo", entry and mouseoverKind(kind, entry.id))
            end
        end
        bareDriver:SetAttribute("key" .. i, bound and KEYS[i] or nil)
        bareDriver:SetAttribute("btn" .. i, bound and b:GetName() or nil)
    end

    if ClearOverrideBindings then ClearOverrideBindings(bareDriver) end
    -- the driver sets the state only when it changes: forget it, or the cleared buttons are never bound again
    bareDriver:SetAttribute("state-combat", nil)
    bareDriver:SetAttribute("state-form", nil)
    if active and hasAny then
        RegisterStateDriver(bareDriver, "form", FORM_DRIVER)
        RegisterStateDriver(bareDriver, "combat", Assign.BareDriver())
    elseif UnregisterStateDriver then
        UnregisterStateDriver(bareDriver, "form")
        UnregisterStateDriver(bareDriver, "combat")
    end
    return true
end

-- In a form the choice is that form's own; taking away removes the form's own first. scope: a form to write to,
-- 0 for the common four; nil picks by the form the player is in.
function Assign.SetBare(id, entry, scope)
    if not Assign.IsBare(id) then return false end
    local form = scope or Assign.Form()
    if not scope and not entry and not Assign.BareIsOwn(id) then form = 0 end
    local set = Assign.FormSet(form, true)
    local store = set and set.bare or form > 0 and formStore(form, true) or bareStore()
    if not store then return false end
    store[id] = entry or nil
    Assign.ApplyBare()
    return true
end

function Assign.Available()
    return C_GamepadUI ~= nil and C_GamepadUI.GetFirstGamepadActionStorageSlotIndex ~= nil
end

function Assign.CurrentPage()
    local unit = GamepadMainActionBarFrame and GamepadMainActionBarFrame.PageUnit
    local tracker = unit and unit.PageTracker
    local page = tracker and tracker.currentPage or 1
    return (page >= 1 and page <= PAGES) and page or 1
end

-- The game's stance bar (stealth, druid forms, warrior stances) overrides one bar of page 1
-- per the GamepadStanceBarOverride CVar ("left", "right", or "bottom").
local STANCE_BARS = { Page1LeftBar = "left", Page1RightBar = "right", Page1BottomBar = "bottom" }
local STANCE_VALUES = { [2] = "left", [3] = "right", [4] = "bottom" }
local BAR_KEY_BY_BASE = { [8] = "left", [16] = "right", [24] = "bottom" }

function Assign.StanceBarKey()
    local getCVar = (C_CVar and C_CVar.GetCVar) or GetCVar
    if not getCVar then return nil end
    local ok, raw = pcall(getCVar, "GamepadStanceBarOverride")
    local value = ok and tonumber(raw) or nil
    if not value then return nil end
    local enum = Enum and Enum.GamepadStanceBarOverride
    if not enum then return STANCE_VALUES[value] end
    for name, bar in pairs(STANCE_BARS) do
        if enum[name] == value then return bar end
    end
    return nil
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

-- Like Assign.Slot, but returns the stance bar's live action slot when a stance/form/stealth overrides this bar on page 1.
function Assign.LiveSlot(page, id)
    if page == 1 and id and id > 8 then
        local base = math.floor((id - 1) / 8) * 8
        local barKey = BAR_KEY_BY_BASE[base]
        if barKey and barKey == Assign.StanceBarKey() then
            local main = GamepadMainActionBarFrame
            local bars = main and main.PageUnit and main.PageUnit.actionBars
            local sbar = bars and bars.stanceBar
            if sbar and sbar.isOverrideBarActive then
                local quad = (id - 1) % 8 + 1
                local group = sbar[quad <= 4 and "Left" or "Right"]
                local idx = quad <= 4 and quad or (quad - 4)
                local btn = group and group["ActionButton" .. idx]
                if btn and not (UI.Secret and UI.Secret(btn.action))
                    and type(btn.action) == "number" and btn.action > 0 then
                    return btn.action
                end
            end
        end
    end
    return Assign.Slot(page, id)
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
        local id = base + i
        local bare = Assign.IsBare(id)
        local full, icon
        if bare then
            full = Assign.GetBare(id) ~= nil
            icon = full and Assign.BareIcon(id) or nil
        else
            local slot = Assign.LiveSlot(panel.page, id)
            full = slot and HasAction(slot) or false
            icon = full and GetActionTexture(slot) or nil
        end
        c.icon:SetTexture(icon)
        c.middle:SetShown(not full)
        c.corner:SetShown(full)
        c:SetAlpha(1)
        local lit = placed and placed.id == id and (bare or placed.page == panel.page)
        c.glow:SetShown(lit and true or false)
    end
    if panel.bareNote then
        panel.bareNote:SetText(bareNoteText() .. " (right-click clears)")
        panel.bareNote:SetShown(base == 0)
    end
    for _, chip in ipairs(panel.chips) do
        local on = chip.base == base
        chip.light:SetShown(on)
        chip.edge:SetVertexColor(0.91, 0.76, 0.38, on and 0.85 or 0.3)
        chip.text:SetAlpha(on and 1 or 0.45)
    end
    if placed then
        local suffix = Assign.IsBare(placed.id)
            and (" (" .. (Assign.BareIsOwn(placed.id) and "this form only; " or "")
                .. bareNoteText():lower() .. "; otherwise the button does what it did)") or ""
        panel.status:SetText("Done:  " .. pressOf(placed.id) .. "  casts " .. panel.name .. suffix)
    elseif base > 0 then
        panel.status:SetText("Now press the button for " .. panel.name)
    else
        panel.status:SetText("Hold " .. glyph("PADLTRIGGER", 26) .. " / " .. glyph("PADRTRIGGER", 26)
            .. " or press D-pad / " .. glyph("PAD3", 24) .. " " .. glyph("PAD4", 24) .. " " .. glyph("PAD1", 24)
            .. " " .. glyph("PAD2", 24) .. " (" .. bareNoteText():lower() .. ")")
    end
    panel.pageText:SetText(("%s  Page %d of %d  %s"):format(glyph("PADLSHOULDER", 22), panel.page, PAGES,
        glyph("PADRSHOULDER", 22)))
end

-- Out of combat only. False when the game would not take the spell.
local function place(id)
    if InCombatLockdown() then return false end
    if Assign.IsBare(id) then
        ClearCursor()
        panel.pickUp()
        local entry = Assign.ReadCursor()
        ClearCursor()
        if not entry then return false end
        return Assign.SetBare(id, entry)
    end
    local slot = Assign.LiveSlot(panel.page, id)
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
    local base = heldBase()
    if key == "PADLTRIGGER" or key == "PADRTRIGGER" then
        held[key] = true
        self.placed = nil
        self.turnNo = self.turnNo + 1
        paint()
    elseif key == "PADLSHOULDER" or key == "PADRSHOULDER" then
        turn(key)
    elseif button and base then
        assign(base + button)
    elseif key == "PADBACK" then
        -- B takes spells like any other button, so View is what leaves without one
        self:Hide()
    elseif button then
        -- D-pad alone (1-4) uses Blizzard's bar; X/Y/A alone (5, 6, 8) use combat-only override slots
        assign(button)
    else
        used = false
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
    c.glow = UI.Shell.slot(c)
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetPoint("TOPLEFT", 3, -3)
    c.icon:SetPoint("BOTTOMRIGHT", -3, 3)
    c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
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
    -- the mouse can point at the place as well; right-click clears a bare combat slot
    c:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    c:SetScript("OnClick", function(_, mouseButton)
        local id = panel.base + i
        if mouseButton == "RightButton" then
            if Assign.IsBare(id) and Assign.GetBare(id) and not InCombatLockdown() then
                Assign.SetBare(id, nil)
                panel.placed = nil
                paint()
            end
            return
        end
        assign(id)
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
    local P, Shell = UI.Painted, UI.Shell
    Shell.head(f, 620, "picture")
    f.spell = f:CreateTexture(nil, "BORDER", nil, 3)
    f.spell:SetSize(46, 46)
    f.spell:SetPoint("TOPLEFT", 10, -10)
    f.spell:SetMask(Shell.ROUND)
    f.sub:SetText("Choose the buttons that will cast this spell")
    Shell.ground(f, 14, 148, 592, 236)

    f.chips = {}
    for n, layer in ipairs(LAYERS) do
        local chip = CreateFrame("Frame", nil, f)
        chip:SetSize(137, 40)
        chip:SetPoint("TOPLEFT", 24 + (n - 1) * 145, -98)
        chip.base = layer.base
        local back = P.slice(chip, "box4.tga", 6, "BACKGROUND", -6)
        back:SetAllPoints()
        back:SetVertexColor(0.035, 0.038, 0.052, 0.8)
        chip.light = chip:CreateTexture(nil, "BACKGROUND", nil, -5)
        chip.light:SetPoint("TOPLEFT", 1, -1)
        chip.light:SetPoint("BOTTOMRIGHT", -1, 1)
        P.fade(chip.light, "HORIZONTAL", 0.46, 0.05)
        chip.edge = P.slice(chip, "box4line.tga", 6, "BORDER", 0)
        chip.edge:SetAllPoints()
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
    f.bareNote = UI.Font(f, 11, "CENTER")
    f.bareNote:SetPoint("TOP", f, "TOP", 145, -360)
    f.bareNote:SetText(bareNoteText() .. " (right-click clears)")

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
        panel.page, panel.placed = Assign.CurrentPage(), nil
    end
    panel:SetParent(owner)
    panel:SetFrameStrata("FULLSCREEN_DIALOG")
    panel:ClearAllPoints()
    panel:SetPoint("CENTER", owner, "CENTER", 0, -10)
    panel.name, panel.pickUp, panel.peek = name, pickUp, peek
    panel.turnNo = panel.turnNo + 1
    panel.spell:SetTexture(icon)
    panel.title:SetText(name)
    panel.cancel:SetText(peek and "Release the trigger to close" or (glyph("PADBACK", 24) .. "  Close"))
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
    if UI.PadOff() then return end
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

bareEvents = CreateFrame("Frame")
if bareEvents.RegisterEvent then
    bareEvents:RegisterEvent("PLAYER_LOGIN")
    -- the forms are learned, or only now known: the driver needs their sets
    bareEvents:RegisterEvent("UPDATE_SHAPESHIFT_FORMS")
    bareEvents:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_LOGIN" or event == "UPDATE_SHAPESHIFT_FORMS" or (event == "PLAYER_REGEN_ENABLED" and barePending) then
            Assign.ApplyBare()
        end
    end)
end
if MonraGamepad and MonraGamepad.OnStyleChanged then
    MonraGamepad.OnStyleChanged(function() Assign.ApplyBare() end)
end
