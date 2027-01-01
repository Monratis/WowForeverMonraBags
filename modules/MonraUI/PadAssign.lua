-- What the pad's face buttons cast without a trigger, the sets of the forms, and the way from our windows to the one
-- screen that binds the pad (PadBinds): A on a spell opens it with the spell in hand, a held trigger and a button put
-- it there straight away. The game's binding mode is left alone: started from addon code it would taint the pad's bars.
local F = MonraUI
local UI = F.UI
local Assign = {}
UI.PadAssign = Assign

-- The buttons by their place in a group of eight: D-pad left, up, right, down, then X, Y, B, A.
local KEYS = { "PADDLEFT", "PADDUP", "PADDRIGHT", "PADDDOWN", "PAD3", "PAD4", "PAD2", "PAD1" }
local PAGES = 3

-- The spell Attack toggles, and takes nothing on its own: pressed as these lines it picks the enemy in front when you
-- have none, starts swinging and never stops it.
local ATTACK_ID, ATTACK = 6603, "/targetenemy [noexists][noharm][dead]\n/startattack"

local function isAttack(entry)
    return entry ~= nil and entry.kind == "spell" and entry.id == ATTACK_ID
end

-- A saved spell ID can stop working once a higher rank replaces it (e.g. Claw 1082 -> 3029 on WoW Forever).
-- When the saved ID is no longer known, cast by name so the button uses the player's current rank instead.
local function spellKnown(id)
    local checked = false
    if IsSpellKnown then
        local ok, yes = pcall(IsSpellKnown, id)
        if ok and not (UI.Secret and UI.Secret(yes)) then
            if yes then return true end
            checked = true
        end
    end
    if IsPlayerSpell then
        local ok, yes = pcall(IsPlayerSpell, id)
        if ok and not (UI.Secret and UI.Secret(yes)) then
            if yes then return true end
            checked = true
        end
    end
    return not checked
end

local function spellName(entry)
    if type(entry.name) == "string" and entry.name ~= "" and not (UI.Secret and UI.Secret(entry.name)) then
        return entry.name
    end
    if C_Spell and C_Spell.GetSpellName then
        local ok, name = pcall(C_Spell.GetSpellName, entry.id)
        if ok and type(name) == "string" and name ~= "" and not (UI.Secret and UI.Secret(name)) then return name end
    elseif GetSpellInfo then
        local ok, name = pcall(GetSpellInfo, entry.id)
        if ok and type(name) == "string" and name ~= "" and not (UI.Secret and UI.Secret(name)) then return name end
    end
    return nil
end

-- What a secure button is told for a choice: type, its spell / item, and the lines of a macro of ours.
function Assign.Secure(entry)
    if not entry then return nil end
    if isAttack(entry) then return "macro", nil, ATTACK end
    if entry.kind == "item" then
        -- an item that asks where to put it down is used by a macro: at your feet or at the crosshair
        local ground = UI.GroundItems
        local command = ground and ground.Command(entry.id)
        if command then return "macro", nil, command end
        return "item", "item:" .. entry.id
    end
    if entry.kind == "spell" and type(entry.id) == "number" and not spellKnown(entry.id) then
        local name = spellName(entry)
        if name then return "spell", name end
    end
    return entry.kind, entry.id
end

local held = {}
local bareDriver, bareButtons, barePending
local bareEvents

-- Restricted state driver, the way Controller Forever does it: a face button with a choice is ours all the time (a
-- menu of the game binds its own over it, and while one holds the buttons "monra-menu" keeps a state from binding
-- ours over that again). Out of a fight and with no living enemy targeted two go back to the game:
-- A jumps, and X interacts while there is something to interact with. In a fight X never loots: with an enemy
-- targeted the game keeps its interact pick off.
-- A button with nothing in the current form is left to the game.
local BIND_SNIPPET = [=[
    if self:GetAttribute("monra-menu") then return end
    self:ClearBindings()
    if self:GetAttribute("state-combat") == "combat" then
        local beside = self:GetAttribute("state-loot")
        local yields = beside == "interact"
            or (beside == "idle" and self:GetAttribute("state-object") == "object")
        local jumps = beside == "idle" or beside == "interact"
        for i = 5, 8 do
            local key = self:GetAttribute("key" .. i)
            local btn = self:GetFrameRef("b" .. i)
            if key and btn and btn:GetAttribute("type")
                and not (i == 5 and yields) and not (i == 8 and jumps) then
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
            btn:SetAttribute("macrotext", self:GetAttribute("x" .. k .. "-" .. i))
            btn:SetAttribute("monra-mo", self:GetAttribute("m" .. k .. "-" .. i))
        end
    end
]=]
local FORMS = 6
-- A fight and a living enemy targeted keep X ours (a pull). World objects (chest, ore, herb) no condition can see:
-- they are marked from Lua out of a fight.
local LOOT_DRIVER = "[combat] fight; [@target,harm,nodead] fight; [@softinteract,exists,dead]"
    .. "[@softinteract,exists,noharm][@target,harm,dead] interact; idle"
local FORM_DRIVER = "[form:1] 1; [form:2] 2; [form:3] 3; [form:4] 4; [form:5] 5; [form:6] 6; 0"

-- Vehicles, possess bars, pet battles, and override bars keep bare X/Y/B/A so those UIs stay playable.
local BARE_MODES = {
    { id = "always", label = "Always", driver = "[vehicleui][possessbar][petbattle][overridebar] nocombat; combat" },
    { id = "target", label = "Hostile target or in combat",
        driver = "[vehicleui][possessbar][petbattle][overridebar] nocombat; [combat][@target,harm,nodead] combat; nocombat" },
    { id = "combat", label = "In combat only",
        driver = "[vehicleui][possessbar][petbattle][overridebar] nocombat; [combat] combat; nocombat" },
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

-- A button with a second choice waits for its release: a tap does the first, a hold the second. Restricted code has no
-- clock of its own; the game's state driver looks at its drivers every 0.2 s, in a fight too, so a press sets the
-- clock's driver off its value and each look that puts it back is one tick. Three ticks (about half a second) are a
-- hold. The idea is Controller Forever's.
local HOLD_TICKS = 3
-- Without that, the button's own choice would be cast for LT / RT + X too: the game has one binding per face button
-- and tells the layers apart by the held trigger, so ours, lying over it, has to do the same. With a trigger held the
-- press casts that layer's slot of the game's bar.
local CLICK_SNIPPET = [[
    local pad = GetGamePadState and GetGamePadState()
    local held = pad and pad.buttons
    if held then
        local lt = held[self:GetAttribute("monra-lt") or 0]
        local rt = held[self:GetAttribute("monra-rt") or 0]
        local layer = (lt and rt and "ltrt") or (lt and "lt") or (rt and "rt")
        if layer and self:GetAttribute("type-" .. layer) then
            self:SetAttribute("monra-pending", nil)
            self:SetAttribute("unit", nil)
            return layer
        end
    end
    local pick
    local kindAt = "monra-mo"
    if self:GetAttribute("type-hold") then
        if down then
            self:SetAttribute("monra-ticks", 0)
            self:SetAttribute("monra-pending", 1)
            local clock = self:GetFrameRef("clock")
            if clock then clock:SetAttribute("state-monrahold", "tick") end
            return
        end
        if self:GetAttribute("monra-pending") and (self:GetAttribute("monra-ticks") or 0) >= ]] .. HOLD_TICKS .. [[ then
            pick, kindAt = "hold", "monra-mo-hold"
        end
        self:SetAttribute("monra-pending", nil)
    end
    local mo = self:GetAttribute(kindAt)
    local unit
    if mo and UnitExists("mouseover") and (self:GetAttribute("monra-mo-any") or IsModifiedClick("MOUSEOVERCAST")) then
        if (mo == "help" and PlayerCanAssist("mouseover")) or (mo == "harm" and PlayerCanAttack("mouseover")) then
            unit = "mouseover"
        end
    end
    self:SetAttribute("unit", unit)
    return pick
]]
local CLOCK_SNIPPET = [[
    if newstate ~= "idle" then return end
    local again
    for i = 5, 8 do
        local b = self:GetFrameRef("b" .. i)
        if b and b:GetAttribute("monra-pending") then
            local ticks = (b:GetAttribute("monra-ticks") or 0) + 1
            b:SetAttribute("monra-ticks", ticks)
            if ticks < ]] .. HOLD_TICKS .. [[ then again = true end
        end
    end
    if again then self:SetAttribute("state-monrahold", "tick") end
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
Assign.ClickSnippet = CLICK_SNIPPET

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
    return BARE_MODE_BY_ID[mode] and mode or "always"
end

function Assign.BareModeChoices()
    local list = {}
    for i, mode in ipairs(BARE_MODES) do list[i] = { mode.id, mode.label } end
    return list
end

function Assign.BareDriver()
    return BARE_MODE_BY_ID[Assign.BareMode()].driver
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
    if Assign.BareMode() == "always" or InCombatLockdown() then return true end
    if UnitAffectingCombat then
        local fighting = UnitAffectingCombat("player")
        if not (UI.Secret and UI.Secret(fighting)) and fighting then return true end
    end
    if Assign.BareMode() == "combat" then return false end
    return isHostileLiving("target")
end

-- the game's pick is a world object (its GUID says so)
local function softObject()
    local guid = UnitGUID and UnitGUID("softinteract")
    if not guid or (UI.Secret and UI.Secret(guid)) then return false end
    return guid:find("^GameObject%-") ~= nil
end

local function inputManager()
    local shared = _G.GamepadSharedUtility
    return shared and shared.InputBindingManager
end

-- Says on the driver whether a menu of the game holds the buttons: a later state change must leave them to it.
local function syncMenu()
    if not bareDriver or InCombatLockdown() then return false end
    local manager = inputManager()
    local open = false
    if manager and manager.IsOnlyCoreBindingSetActive then
        local ok, only = pcall(manager.IsOnlyCoreBindingSetActive, manager)
        if ok and not (UI.Secret and UI.Secret(only)) then open = not only end
    end
    bareDriver:SetAttribute("monra-menu", open or nil)
    -- what a fight bound over the menu goes too: the snippet leaves everything alone from here on
    if open and ClearOverrideBindings then ClearOverrideBindings(bareDriver) end
    return open
end

local function markObject()
    if not bareDriver or InCombatLockdown() then return end
    local now = softObject() and "object" or "none"
    if bareDriver:GetAttribute("state-object") ~= now then bareDriver:SetAttribute("state-object", now) end
end

local function onWatch(_, event)
    if event == "PLAYER_REGEN_DISABLED" then
        -- the last moment to write: a fight's buttons are ours, whatever menu is still open
        bareDriver:SetAttribute("monra-menu", nil)
        bareDriver:SetAttribute("state-loot", bareDriver:GetAttribute("state-loot"))
        return
    end
    if event == "PLAYER_REGEN_ENABLED" then syncMenu() end
    markObject()
end

-- Whether this face button is ours right now: what the driver says, so the bar shows what a press will do.
function Assign.BareLive(i)
    local state = bareDriver and bareDriver:GetAttribute("state-combat")
    if not state then return Assign.BareActive() end
    if i == 8 then
        local beside = bareDriver:GetAttribute("state-loot")
        if beside == "idle" or beside == "interact" then return false end
    end
    if i == 5 then
        local beside = bareDriver:GetAttribute("state-loot")
        if beside == "interact" or (beside == "idle" and bareDriver:GetAttribute("state-object") == "object") then
            return false
        end
    end
    return state == "combat"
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

-- What holding a face button does; the same in every form.
function Assign.GetHold(id)
    local db = Assign.IsBare(id) and UI.DB and UI.DB()
    local entry = db and db.padHold and db.padHold[id]
    return type(entry) == "table" and entry.kind and entry.id and entry or nil
end

function Assign.SetHold(id, entry)
    if not (Assign.IsBare(id) and UI.DB) then return false end
    local db = UI.DB()
    db.padHold = db.padHold or {}
    db.padHold[id] = entry or nil
    Assign.ApplyBare()
    return true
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

-- The game binds its own action over a face button again (a menu closed, its core set reloaded), and ours is only
-- written when a state changes: it is written once more then. Not while a menu of the game holds the buttons.
local rebinding, watched = false, false
local function rebind()
    rebinding = false
    if InCombatLockdown() or not bareDriver or syncMenu() then return end
    bareDriver:SetAttribute("state-loot", bareDriver:GetAttribute("state-loot"))
end

local function later()
    if rebinding then return end
    rebinding = true
    C_Timer.After(0, rebind)
end

local function taken(owner, _, key)
    if owner ~= UIParent then return end
    for i = 5, 8 do
        if KEYS[i] == key then return later() end
    end
end

-- A menu may come and go without touching a face button: the game's binding stack is asked. Taking hooks of its
-- Lua methods would taint it, and then the game menu's own SetPreferredGamepadInteractTarget is blocked as ours.
local menuElapsed, menuSeen
local function pollMenu(_, elapsed)
    menuElapsed = (menuElapsed or 0) + (elapsed or 0)
    if menuElapsed < 0.1 then return end
    menuElapsed = 0
    if InCombatLockdown() or not bareDriver then return end
    local manager = inputManager()
    local open = false
    if manager and manager.IsOnlyCoreBindingSetActive then
        local ok, only = pcall(manager.IsOnlyCoreBindingSetActive, manager)
        if ok and not (UI.Secret and UI.Secret(only)) then open = not only end
    end
    if menuSeen == nil then
        menuSeen = open
        if open then later() end
    elseif open ~= menuSeen then
        menuSeen = open
        later()
    end
end

local function watchBindings()
    if watched or not hooksecurefunc then return end
    watched = true
    for _, name in ipairs({ "SetOverrideBinding", "SetOverrideBindingClick" }) do
        if _G[name] then hooksecurefunc(name, taken) end
    end
    local poll = CreateFrame("Frame")
    poll:SetScript("OnUpdate", pollMenu)
end

-- the slots of the game's bar behind each trigger layer, on every one of our four
local LAYER_BASE = { lt = 8, rt = 16, ltrt = 24 }
local pageSeen
local function writeLayers()
    if not bareButtons or InCombatLockdown() then return end
    local index = C_GamePad and C_GamePad.ButtonBindingToIndex
    local lt, rt = index and index("PADLTRIGGER"), index and index("PADRTRIGGER")
    local page = Assign.CurrentPage()
    pageSeen = page
    for i, b in pairs(bareButtons) do
        b:SetAttribute("monra-lt", lt and lt + 1)
        b:SetAttribute("monra-rt", rt and rt + 1)
        for layer, base in pairs(LAYER_BASE) do
            local slot = Assign.LiveSlot(page, base + i)
            b:SetAttribute("type-" .. layer, slot and "action" or nil)
            b:SetAttribute("action-" .. layer, slot)
        end
    end
end

-- the game turns its own pages, and a form may swap a bar: the slots are read again. The game's bar is watched, not
-- hooked: hooking a method on its frame table would taint the game's own controller action bar.
local pagesWatched = false
local function watchPages()
    if pagesWatched then return end
    pagesWatched = true
    local forms = CreateFrame("Frame")
    pcall(forms.RegisterEvent, forms, "UPDATE_SHAPESHIFT_FORM")
    forms:RegisterEvent("PLAYER_REGEN_ENABLED")
    forms:SetScript("OnEvent", function()
        if C_Timer and C_Timer.After then C_Timer.After(0.1, writeLayers) else writeLayers() end
    end)
    local pages = CreateFrame("Frame")
    local since = 0
    pages:SetScript("OnUpdate", function(_, elapsed)
        since = since + (elapsed or 0)
        if since < 0.2 then return end
        since = 0
        if not bareButtons or InCombatLockdown() then return end
        local now = Assign.CurrentPage()
        if now ~= pageSeen then writeLayers() end
    end)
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
        bareDriver:SetAttribute("_onstate-loot", BIND_SNIPPET)
        bareDriver:SetAttribute("_onstate-object", BIND_SNIPPET)
        local watch = CreateFrame("Frame")
        pcall(watch.RegisterEvent, watch, "PLAYER_SOFT_INTERACT_CHANGED")
        watch:RegisterEvent("PLAYER_REGEN_ENABLED")
        watch:RegisterEvent("PLAYER_REGEN_DISABLED")
        watch:SetScript("OnEvent", onWatch)
        bareDriver:SetAttribute("_onstate-form", FORM_SNIPPET .. BIND_SNIPPET)
        bareButtons = {}
        local bareClock = CreateFrame("Frame", "MonraUIPadHoldClock", UIParent, "SecureHandlerStateTemplate")
        bareClock:SetAttribute("_onstate-monrahold", CLOCK_SNIPPET)
        RegisterStateDriver(bareClock, "monrahold", "idle")
        for i = 5, 8 do
            local b = CreateFrame("Button", "MonraUIPadBareBtn" .. i, UIParent, "SecureActionButtonTemplate")
            b:SetSize(1, 1)
            b:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -30, 30)
            -- honor the client's ActionButtonUseKeyDown setting, like Blizzard/ControllerForever action buttons
            b:RegisterForClicks("AnyDown", "AnyUp")
            if type(_G.SecureHandlerWrapScript) == "function" then
                pcall(_G.SecureHandlerWrapScript, b, "OnClick", bareDriver, CLICK_SNIPPET)
            end
            bareButtons[i] = b
            if SecureHandlerSetFrameRef then SecureHandlerSetFrameRef(b, "clock", bareClock) end
            if SecureHandlerSetFrameRef then SecureHandlerSetFrameRef(bareClock, "b" .. i, b) end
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
            local kind, value, text = Assign.Secure(entry)
            bound = bound or entry ~= nil
            bareDriver:SetAttribute("t" .. form .. "-" .. i, kind)
            bareDriver:SetAttribute("v" .. form .. "-" .. i, value)
            bareDriver:SetAttribute("x" .. form .. "-" .. i, text)
            bareDriver:SetAttribute("m" .. form .. "-" .. i, entry and mouseoverKind(kind, entry.id))
            if form == current then
                b:SetAttribute("type", kind)
                b:SetAttribute("spell", kind == "spell" and value or nil)
                b:SetAttribute("item", kind == "item" and value or nil)
                b:SetAttribute("macro", kind == "macro" and value or nil)
                b:SetAttribute("macrotext", text)
                b:SetAttribute("monra-mo", entry and mouseoverKind(kind, entry.id))
            end
        end
        local hold = active and Assign.GetHold(i) or nil
        local kind, value, text = Assign.Secure(hold)
        b:SetAttribute("type-hold", kind)
        b:SetAttribute("spell-hold", kind == "spell" and value or nil)
        b:SetAttribute("item-hold", kind == "item" and value or nil)
        b:SetAttribute("macro-hold", kind == "macro" and value or nil)
        b:SetAttribute("macrotext-hold", text)
        b:SetAttribute("monra-mo-hold", hold and mouseoverKind(kind, hold.id))
        -- a tap is told from a hold at the release, so such a button acts there
        if hold then
            b:SetAttribute("useOnKeyDown", false)
        else
            b:SetAttribute("useOnKeyDown", nil)
        end
        bareDriver:SetAttribute("key" .. i, bound and KEYS[i] or nil)
        bareDriver:SetAttribute("btn" .. i, bound and b:GetName() or nil)
    end

    watchPages()
    writeLayers()

    if ClearOverrideBindings then ClearOverrideBindings(bareDriver) end
    -- the driver sets the state only when it changes: forget it, or the cleared buttons are never bound again
    bareDriver:SetAttribute("state-combat", nil)
    bareDriver:SetAttribute("state-form", nil)
    bareDriver:SetAttribute("state-loot", nil)
    syncMenu()
    if active and hasAny then
        RegisterStateDriver(bareDriver, "form", FORM_DRIVER)
        RegisterStateDriver(bareDriver, "loot", LOOT_DRIVER)
        RegisterStateDriver(bareDriver, "combat", Assign.BareDriver())
        markObject()
        watchBindings()
    elseif UnregisterStateDriver then
        UnregisterStateDriver(bareDriver, "form")
        UnregisterStateDriver(bareDriver, "combat")
        UnregisterStateDriver(bareDriver, "loot")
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

local function heldBase()
    local left, right = held.PADLTRIGGER, held.PADRTRIGGER
    return left and right and 24 or left and 8 or right and 16 or nil
end

local function buttonOf(key)
    for i = 1, 8 do
        if GetBindingKey("GAMEPADACTIONBUTTON" .. i) == key then return i end
    end
    for i, default in ipairs(KEYS) do
        if default == key then return i end
    end
end

-- What is in hand for the binding screen: the thing itself, its name with the rank, and the way to pick it up again
-- (the game's own slots take more kinds than ours do: a pet's spell, say).
local function entryOf(name, pickUp, icon)
    ClearCursor()
    pickUp()
    local entry = Assign.ReadCursor()
    if not entry and GetCursorInfo() then entry = { kind = "cursor", name = name, icon = icon } end
    ClearCursor()
    if entry then entry.label, entry.pickUp = name, pickUp end
    return entry
end

-- name, icon: the spell's; pickUp: puts it on the cursor; owner: the window that takes the screen along as it closes
function Assign.Show(name, pickUp, icon, owner)
    if InCombatLockdown() then return UI.Say("Not in combat.") end
    wipe(held)
    local entry = entryOf(name, pickUp, icon)
    if not entry then return UI.Say(name .. " cannot be put on the controller.") end
    UI.PadBinds.Show(entry, owner)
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
        if UI.PadBinds then UI.PadBinds.Release() end
    end
    -- the screen the player has open says what is in hand; otherwise it is what the window's focus is on
    local function inHand()
        local binds = UI.PadBinds
        if not (binds and padStyle()) then return nil end
        local entry, open = binds.Holding()
        if open then return entry end
        local name, pickUp, icon = focused()
        return name and entryOf(name, pickUp, icon)
    end
    local function press(key)
        local trigger = key == "PADLTRIGGER" or key == "PADRTRIGGER"
        local base = heldBase()
        if not (trigger or base) then return false end
        local entry = inHand()
        if not entry then return false end
        if trigger then
            held[key] = true
            UI.PadBinds.Peek(entry, owner, heldBase())
            return true
        end
        if key == "PADLSHOULDER" or key == "PADRSHOULDER" then
            UI.PadBinds.Peek(entry, owner, base)
            UI.PadBinds.TurnPage(key == "PADLSHOULDER" and -1 or 1)
            return true
        end
        local button = buttonOf(key)
        if not button then return false end
        UI.PadBinds.Peek(entry, owner, base)
        UI.PadBinds.PlaceAt(button)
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
            if not next(held) then return done() end
            local entry = inHand()
            if entry then UI.PadBinds.Peek(entry, owner, heldBase()) end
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
