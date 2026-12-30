-- Putting a spell from our spellbook on a gamepad slot: the trigger held picks the layer, the button the place.
-- Bare X/Y/B/A (no trigger, ids 5-8) have no Blizzard storage slots, so they save into db.padBare and bind only in combat.
local function check(cond, msg)
    if not cond then error("ASSERT FAILED: " .. msg, 2) end
end

local function widget(name)
    local w = { name = name, scripts = {}, attrs = {}, events = {} }
    return setmetatable(w, { __index = function(_, k)
        if k == "SetScript" then return function(self, sname, fn) self.scripts[sname] = fn end end
        if k == "GetName" then return function(self) return self.name end end
        if k == "SetAttribute" then return function(self, key, val) self.attrs[key] = val end end
        if k == "GetAttribute" then return function(self, key) return self.attrs[key] end end
        if k == "RegisterForClicks" then return function(self, ...) self.clicks = { ... } end end
        if k == "RegisterEvent" then return function(self, ev) self.events[ev] = true end end
        if k == "UnregisterEvent" then return function(self, ev) self.events[ev] = nil end end
        if k == "Show" then return function(self) self.shown = true end end
        if k == "Hide" then return function(self)
            self.shown = false
            if self.scripts.OnHide then self.scripts.OnHide(self) end
        end end
        if k == "SetShown" then return function(self, on) self.shown = on and true or false end end
        if k == "IsShown" then return function(self) return self.shown == true end end
        if k == "SetPropagateKeyboardInput" then return function(self, on) self.propagate = on end end
        if k == "CreateTexture" then return function() return widget() end end
        -- any other method does nothing; a field that was never set stays nil
        if k:match("^%u") then return function() end end
    end })
end

local db = {}
local UI = { STYLE = {}, PadOff = function() return false end, DB = function() return db end, Say = function(msg) _G.padSaid = msg end,
    Fill = widget, Font = widget, Border = function() return {} end }
-- the painted pieces the panel is drawn with: art only
UI.Painted = { slice = widget, fade = function() end, words = widget,
    button = function() local b = widget() b.words = widget() return b end }
UI.Shell = { ROUND = "round", ground = widget, img = widget, slot = function() return widget(), widget() end,
    head = function(window) window.title, window.sub = widget(), widget() end }
local cursor, slots, combat = nil, {}, false
local stateDrivers, clearedOverrides = {}, 0
local named = {}
local env
local function spellCursor(id, name) return { kind = "spell", id = id, name = name, icon = 100 + id } end
local function rawCursor()
    if not cursor then return nil end
    if type(cursor) == "table" then return cursor.kind, 1, "spell", cursor.id end
    return cursor
end
env = setmetatable({
    MonraUI = { UI = UI }, UIParent = widget("UIParent"), UISpecialFrames = {}, tinsert = table.insert,
    CreateFrame = function(_, name)
        local f = widget(name)
        if name then named[name] = f end
        return f
    end,
    C_Timer = { After = function(_, fn) _G.padTimer = fn end },
    wipe = function(t) for k in pairs(t) do t[k] = nil end return t end,
    InCombatLockdown = function() return combat end,
    C_GamepadUI = { GetFirstGamepadActionStorageSlotIndex = function() return 1000 end },
    C_Spell = {
        GetSpellTexture = function(id) return 100 + id end,
        GetSpellInfo = function(id) return { name = "Spell" .. id } end,
        PickupSpell = function(id) cursor = spellCursor(id, "Spell" .. id) end,
    },
    GetBindingKey = function() return nil end,
    HasAction = function(slot) return slots[slot] ~= nil end,
    GetActionTexture = function(slot)
        local v = slots[slot]
        return type(v) == "table" and v.icon or v
    end,
    ClearCursor = function() cursor = nil end,
    GetCursorInfo = rawCursor,
    PlaceAction = function(slot) slots[slot], cursor = cursor, slots[slot] end,
    RegisterStateDriver = function(frame, state, macro)
        stateDrivers[state] = { frame = frame, macro = macro }
        -- as the game: the state is set, and its snippet binds, only when the value changes
        if frame.attrs["state-" .. state] ~= state then
            frame.attrs["state-" .. state], frame.bound = state, true
        end
    end,
    UnregisterStateDriver = function(_, state) stateDrivers[state] = nil end,
    ClearOverrideBindings = function(frame)
        clearedOverrides = clearedOverrides + 1
        if frame then frame.bound = false end
    end,
}, { __index = _G })
env.MonraGamepad, env.GamepadMainActionBarFrame, env.GamepadActionBarBindingUtil = false, false, false
assert(loadfile("modules/MonraUI/PadAssign.lua", "t", env))()

local owner = widget("Owner")
local function open()
    UI.PadAssign.Show("Fireball", function() cursor = spellCursor(133, "Fireball") end, 233, owner)
end
local panel, panelCells = nil, {}
env.CreateFrame = function(kind, name)
    local f = widget(name)
    if name then named[name] = f end
    if name == "MonraUIPadAssign" then panel = f
    elseif kind == "Button" and not name then panelCells[#panelCells + 1] = f end
    return f
end
open()
local function press(key) panel.scripts.OnGamePadButtonDown(panel, key) end
local function release(key) panel.scripts.OnGamePadButtonUp(panel, key) end

-- Bare A (PAD1) assigns conditional slot 8 without touching Blizzard action slots
press("PAD1")
check(next(slots) == nil, "bare A must not write to Blizzard action slots")
check(db.padBare[8] and db.padBare[8].id == 133 and panel.shown, "bare A stores spell in padBare[8] and lingers")
local driver = named.MonraUIPadBareDriver
local btn8 = named.MonraUIPadBareBtn8
check(UI.PadAssign.BareMode() == "target", "default bare mode is hostile target or in combat")
check(driver and stateDrivers.combat
    and stateDrivers.combat.macro
        == "[vehicleui][possessbar][petbattle][overridebar] nocombat; [combat][@target,harm,nodead] combat; nocombat",
    "default state driver arms on combat or living hostile target while yielding vehicles/petbattle/overridebar")
check(driver.attrs.key8 == "PAD1" and driver.attrs.btn8 == "MonraUIPadBareBtn8", "driver binds PAD1 to btn8")
check(btn8 and btn8.attrs.type == "spell" and btn8.attrs.spell == 133 and btn8.attrs.macrotext == nil,
    "btn8 uses direct spell binding")
check(btn8.attrs.useOnKeyDown == nil and btn8.clicks and btn8.clicks[1] == "AnyDown" and btn8.clicks[2] == "AnyUp",
    "bare button registers AnyDown/AnyUp and honors ActionButtonUseKeyDown")
check(driver.attrs.key5 == nil and driver.attrs.key6 == nil and driver.attrs.key7 == nil,
    "unassigned bare buttons stay unbound")

-- Switching bare modes updates the state driver and BareActive() safely
local units = {}
env.UnitExists = function(u) return units[u] ~= nil end
env.UnitCanAttack = function(_, u) return units[u] and units[u].harm or false end
env.UnitIsDeadOrGhost = function(u) return units[u] and units[u].dead or false end
env.UnitAffectingCombat = function() return false end
env.UI = env.UI or UI
UI.Secret = function(v) return v == "SECRET" end

check(not UI.PadAssign.BareActive(), "out of combat with no target -> inactive")
units.target = { harm = true, dead = false }
check(UI.PadAssign.BareActive(), "target mode activates on living hostile target")
units.target = { harm = true, dead = true }
check(not UI.PadAssign.BareActive(), "dead hostile target stays inactive out of combat")
units.target = { harm = false, dead = false }
check(not UI.PadAssign.BareActive(), "friendly target stays inactive out of combat")
units.target = { harm = "SECRET", dead = false }
check(not UI.PadAssign.BareActive(), "secret UnitCanAttack is ignored safely")
units.target = nil
units.mouseover = { harm = true, dead = false }
check(not UI.PadAssign.BareActive(), "target mode ignores mouseover")
units.mouseover = nil
units.softenemy = { harm = true, dead = false }
check(not UI.PadAssign.BareActive(), "target mode ignores softenemy")
units.softenemy = nil

check(UI.PadAssign.SetBareMode("combat"), "SetBareMode('combat') succeeds")
check(driver.bound, "changing an armed driver binds its buttons again")
check(stateDrivers.combat.macro
    == "[vehicleui][possessbar][petbattle][overridebar] nocombat; [combat] combat; nocombat",
    "combat mode driver is strictly [combat] while yielding vehicles/petbattle/overridebar")
units.target = { harm = true, dead = false }
check(not UI.PadAssign.BareActive(), "combat mode stays inactive on hostile target")
units.target = nil
check(UI.PadAssign.SetBareMode("target"), "restore default target mode")
check(not UI.PadAssign.SetBareMode("soft"), "soft/mouseover state driver mode is rejected")
check(not UI.PadAssign.SetBareMode("bogus"), "invalid bare mode is rejected")
_G.padTimer()
check(not panel.shown, "then the panel closes")

-- Verify the restricted state snippet itself binds on combat and clears on nocombat
local bound, clears = {}, 0
local snippetEnv = {
    self = {
        GetAttribute = function(_, k) return driver.attrs[k] end,
        ClearBindings = function() clears = clears + 1; bound = {} end,
        SetBindingClick = function(_, prio, key, btn, mouse) bound[key] = { prio = prio, btn = btn, mouse = mouse } end,
        GetFrameRef = function(_, ref) return named["MonraUIPadBareBtn" .. ref:sub(2)] end,
    },
    newstate = "combat",
}
driver.attrs["state-combat"] = "combat" -- the game writes it before the snippet runs
assert(load(driver.attrs["_onstate-combat"], "snippet", "t", snippetEnv))()
check(bound.PAD1 and bound.PAD1.prio == true and bound.PAD1.btn == "MonraUIPadBareBtn8" and bound.PAD1.mouse == "LeftButton",
    "snippet binds bare PAD1 in combat")
snippetEnv.newstate = "nocombat"
driver.attrs["state-combat"] = "nocombat"
assert(load(driver.attrs["_onstate-combat"], "snippet", "t", snippetEnv))()
check(next(bound) == nil and clears == 2, "snippet clears bindings out of combat")

-- Bare X (PAD3) and Y (PAD4) assign slots 5 and 6
open()
press("PAD3")
check(db.padBare[5] and db.padBare[5].id == 133, "bare X stores spell in padBare[5]")
open()
press("PAD4")
check(db.padBare[6] and db.padBare[6].id == 133, "bare Y stores spell in padBare[6]")

-- A tap of B (PAD2) closes the panel, holding it takes the spell; clicking cell 7 binds B too, right-click clears
open()
press("PAD2")
panel.scripts.OnGamePadButtonUp(panel, "PAD2")
check(not panel.shown and db.padBare[7] == nil, "a tap of bare B still closes PadAssign")
open()
press("PAD2")
_G.padTimer()
check(db.padBare[7] and db.padBare[7].id == 133, "holding bare B stores spell in padBare[7]")
panel.scripts.OnGamePadButtonUp(panel, "PAD2")
check(panel.shown, "letting go after a hold does not close at once")
db.padBare[7] = nil
open()
panelCells[7].scripts.OnClick(panelCells[7], "LeftButton")
check(db.padBare[7] and db.padBare[7].id == 133, "clicking B cell stores spell in padBare[7]")
panelCells[7].scripts.OnClick(panelCells[7], "RightButton")
check(db.padBare[7] == nil, "right-clicking B cell clears padBare[7]")

-- RT + A is id 24: the 20th slot of the page, ids 5-8 not counting
open()
press("PADRTRIGGER")
press("PAD1")
check(slots[1000 + 24 - 1 - 4] and slots[1000 + 24 - 1 - 4].id == 133, "RT + A lands on id 24")
check(panel.shown and cursor == nil, "the result stays to be read, the cursor is empty")
_G.padTimer()
check(not panel.shown, "then the panel closes")

-- LT + D-pad up is id 10; a released trigger no longer counts
open()
press("PADRTRIGGER")
release("PADRTRIGGER")
press("PADLTRIGGER")
press("PADDUP")
check(slots[1000 + 10 - 1 - 4] and slots[1000 + 10 - 1 - 4].id == 133, "LT + D-pad up lands on id 10")

-- the D-pad alone is a slot, on the page RB turned to
open()
press("PADRSHOULDER")
press("PADDLEFT")
check(slots[1000 + 28] and slots[1000 + 28].id == 133, "D-pad left alone on page 2")

-- a button the panel has no use for goes on to the game
open()
press("PADFORWARD")
check(panel.propagate == true, "Start stays the game's")
press("PAD2")
release("PAD2")
check(not panel.shown and panel.propagate == false, "B closes and is kept")

-- never in a fight
combat = true
open()
check(not panel.shown, "no panel in combat")

-- straight from the focused spell: the trigger shows the picture, the button places, the release takes it away
combat = false
env.MonraGamepad = { IsGamepadStyle = function() return true end }
slots = {}
local ear
env.CreateFrame = function() ear = widget() return ear end
local spell = "Frostbolt"
UI.PadAssign.Attach(owner, function()
    if spell then return spell, function() cursor = spellCursor(116, spell) end, 216 end
end)
ear.scripts.OnShow(ear)
local function hit(key) ear.scripts.OnGamePadButtonDown(ear, key) end
local function lift(key) ear.scripts.OnGamePadButtonUp(ear, key) end

hit("PAD1")
check(next(slots) == nil and ear.propagate == true, "A without a trigger is the window's")
hit("PADDUP")
check(next(slots) == nil and ear.propagate == true, "the D-pad without a trigger moves the focus")

hit("PADRTRIGGER")
check(panel.shown and ear.propagate == false, "a held trigger shows the bar")
hit("PAD1")
check(slots[1000 + 19] and slots[1000 + 19].id == 116 and panel.shown, "RT + A places and the picture stays")
lift("PAD1")
check(ear.propagate == false, "the release of a kept press is kept")
lift("PADRTRIGGER")
_G.padTimer()
check(not panel.shown, "the picture goes after the trigger")

spell = nil
hit("PADLTRIGGER")
check(ear.propagate == true and not panel.shown, "no spell in focus: the trigger is the window's")

spell = "Frostbolt"
combat = true
ear.scripts.OnEvent(ear, "PLAYER_REGEN_DISABLED")
check(not ear.shown, "deaf in a fight")

-- Mkb style clears bare bindings out of combat
combat = false
env.MonraGamepad = { IsGamepadStyle = function() return false end }
local clearsBefore = clearedOverrides
UI.PadAssign.ApplyBare()
check(stateDrivers.combat == nil and clearedOverrides > clearsBefore, "Mkb mode unregisters combat driver")
env.MonraGamepad = { IsGamepadStyle = function() return true end }
UI.PadAssign.ApplyBare()
check(stateDrivers.combat ~= nil, "Gamepad mode re-registers combat driver")

-- arranging the bar: normal <-> normal, bare <-> bare, and bare <-> normal swaps
env.PickupAction = function(slot) cursor, slots[slot] = slots[slot], nil end
env.GameTooltip = widget()
local made, arrange = {}, nil
env.CreateFrame = function(kind, name)
    local f = widget(name)
    if name == "MonraUIPadArrange" then arrange = f elseif kind == "Button" then made[#made + 1] = f end
    return f
end
assert(loadfile("modules/MonraUI/PadArrange.lua", "t", env))()
slots = { [1000] = spellCursor(1, "left"), [1001] = spellCursor(2, "up") }
db.padBare = { [5] = spellCursor(10, "bareX"), [8] = spellCursor(20, "bareA") }
owner:Show()
UI.PadArrange.Show(owner)
check(arrange.shown and not owner.shown, "the spellbook steps aside")
local cells = {}
for _, c in ipairs(made) do if c.id then cells[c.id] = c end end
check(cells[5] and cells[6] and cells[7] and cells[8], "PadArrange includes all four bare face buttons")
local function click(id) cells[id].scripts.OnClick(cells[id]) end
click(1)
click(2)
check(slots[1000].id == 2 and slots[1001].id == 1 and cursor == nil, "two full normal places swap")
click(2)
click(20)
check(slots[1000 + 15].id == 1 and slots[1001] == nil, "an icon moves to another layer")
click(3)
check(arrange.carry == nil, "an empty place gives nothing to carry")
-- bare <-> bare swap (X <-> Y)
click(5)
click(6)
check(db.padBare[5] == nil and db.padBare[6].id == 10, "bare X moves to empty bare Y")
click(6)
click(8)
check(db.padBare[6].id == 20 and db.padBare[8].id == 10, "two bare slots swap")
-- normal -> bare swap (id 1 -> bare A)
click(1)
click(8)
check(db.padBare[8].id == 2 and slots[1000].id == 10, "normal slot swaps with bare slot")
-- bare -> empty normal (bare Y -> id 2)
click(6)
click(2)
check(db.padBare[6] == nil and slots[1001].id == 20, "bare slot moves to empty normal slot")
arrange:Hide()
check(owner.shown, "and comes back")
