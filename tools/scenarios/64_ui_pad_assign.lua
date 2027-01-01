-- Putting a spell from our spellbook on the pad: A opens the one binding screen with the spell in hand, and a held
-- trigger with a button puts it there straight from the spellbook.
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
        if k == "HookScript" then return function(self, sname, fn)
            local old = self.scripts[sname]
            self.scripts[sname] = function(...) if old then old(...) end fn(...) end
        end end
        if k == "SetPropagateKeyboardInput" then return function(self, on) self.propagate = on end end
        if k == "CreateTexture" then return function() return widget() end end
        -- any other method does nothing; a field that was never set stays nil
        if k:match("^%u") then return function() end end
    end })
end

local db = {}
local UI = { STYLE = {}, PadOff = function() return false end, DB = function() return db end, Say = function(msg) _G.padSaid = msg end,
    Fill = widget, Font = widget, Border = function() return {} end }
-- the painted pieces the arranging window is drawn with: art only
UI.Painted = { slice = widget, fade = function() end, words = widget,
    button = function() local b = widget() b.words = widget() return b end }
UI.Shell = { ROUND = "round", ground = widget, img = widget, slot = function() return widget(), widget() end,
    head = function(window) window.title, window.sub = widget(), widget() end }
local cursor, slots, combat = nil, {}, false
local stateDrivers, clearedOverrides = {}, 0
local named, unnamed = {}, {}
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
        if name then named[name] = f else unnamed[#unnamed + 1] = f end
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
assert(loadfile("modules/MonraUI/GroundItems.lua", "t", env))()
assert(loadfile("modules/MonraUI/PadAssign.lua", "t", env))()
assert(loadfile("modules/MonraUI/PadBinds.lua", "t", env))()
-- the screen itself is drawn elsewhere; here it only has to come and go
local screen
UI.Kit = { Window = function()
    screen = widget("Binds")
    screen.Refresh, screen.Raise = function() end, function() end
    return screen
end }

local owner = widget("Owner")
local function open()
    UI.PadAssign.Show("Fireball", function() cursor = spellCursor(133, "Fireball") end, 233, owner)
end
local Binds = UI.PadBinds
-- A on a spell: the screen, with the spell in hand; then a button of it
local function put(layer, i)
    open()
    local ok, why = Binds.Put(Binds.LAYERS[layer], i, (Binds.Holding()))
    return ok, why
end

open()
local held, isOpen = Binds.Holding()
check(screen.shown and isOpen and held.id == 133 and held.name == "Spell133" and held.label == "Fireball",
    "A opens the binding screen with the spell in hand")
check(cursor == nil, "the cursor is left empty")

-- the window the spell came from steps aside and comes back after the binding screen closes
screen:Hide()
owner.shown = true
open()
check(not owner.shown and screen.shown, "the spellbook steps aside for the binding screen")
screen:Hide()
check(owner.shown and not screen.shown, "and comes back when the binding screen closes")
owner.shown = false

-- a fight starting (InCombatLockdown is still false on PLAYER_REGEN_DISABLED, the player is in combat) does not bring
-- the spellbook back on screen
owner.shown = true
open()
env.UnitAffectingCombat = function(unit) return unit == "player" end
screen:Hide()
check(not owner.shown and not screen.shown, "a fight leaves the spellbook closed")
env.UnitAffectingCombat = nil
owner.shown = false
open()

-- ground items on a pad button become macros: at your feet or at the crosshair
local gkind, gvalue, gtext = UI.PadAssign.Secure({ kind = "item", id = 211527 })
check(gkind == "macro" and gvalue == nil and gtext == "/use [@player] item:211527", "sleeping bag goes at your feet")
local skind, _, stext = UI.PadAssign.Secure({ kind = "item", id = 279981 })
check(skind == "macro" and stext == "/use [@cursor] item:279981", "campfire kit goes at the crosshair")
local ikind, ivalue, itext = UI.PadAssign.Secure({ kind = "item", id = 6948 })
check(ikind == "item" and ivalue == "item:6948" and itext == nil, "an ordinary item stays a direct item use")
local byId = {}
for _, layer in ipairs(Binds.LAYERS) do byId[layer.id] = layer end
local onBar, why = Binds.Put(byId.rt, 8, { kind = "item", id = 211527, name = "Cozy Sleeping Bag" })
check(onBar == false and why and why:find("asks where to place it", 1, true),
    "a ground item is not put on a game action bar slot as a plain item")

-- bare A is button 8 of the first layer: kept by us, not in a slot of the game
Binds.PlaceAt(8)
check(next(slots) == nil, "bare A must not write to Blizzard action slots")
check(db.padBare[8] and db.padBare[8].id == 133 and db.padBare[8].pickUp == nil and screen.shown,
    "bare A stores the spell itself in padBare[8] and lingers")
local driver = named.MonraUIPadBareDriver
local btn8 = named.MonraUIPadBareBtn8
check(UI.PadAssign.BareMode() == "always", "a face button with a choice casts all the time by default")
check(driver and stateDrivers.combat
    and stateDrivers.combat.macro
        == "[vehicleui][possessbar][petbattle][overridebar] nocombat; combat",
    "default state driver is always on while yielding vehicles/petbattle/overridebar")
check(driver.attrs.key8 == "PAD1" and driver.attrs.btn8 == "MonraUIPadBareBtn8", "driver binds PAD1 to btn8")
check(stateDrivers.loot and stateDrivers.loot.macro == "[combat] fight; [@target,harm,nodead] fight; [@softinteract,exists,dead][@softinteract,exists,noharm][@target,harm,dead] interact; idle",
    "a corpse to loot is watched for")
local kind, value, text = UI.PadAssign.Secure({ kind = "spell", id = 6603 })
check(kind == "macro" and value == nil and text:find("/targetenemy", 1, true) and text:find("/startattack", 1, true),
    "Attack picks an enemy and starts swinging")
-- an older rank replaced by a higher one casts by name instead of the stale ID
local prevKnown, prevPlayer = env.IsSpellKnown, env.IsPlayerSpell
env.IsSpellKnown = function(id) return id == 3029 end
env.IsPlayerSpell = function(id) return id == 3029 end
local rkind, rvalue = UI.PadAssign.Secure({ kind = "spell", id = 1082, name = "Claw" })
check(rkind == "spell" and rvalue == "Claw", "an unlearnt older spell rank casts by name")
local kkind, kvalue = UI.PadAssign.Secure({ kind = "spell", id = 3029, name = "Claw" })
check(kkind == "spell" and kvalue == 3029, "a known spell keeps its ID")
env.IsSpellKnown, env.IsPlayerSpell = prevKnown, prevPlayer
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

check(UI.PadAssign.BareActive(), "always: ours with no target")
check(UI.PadAssign.SetBareMode("target"), "SetBareMode('target') succeeds")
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
check(UI.PadAssign.SetBareMode("always"), "restore the default mode")
check(not UI.PadAssign.SetBareMode("soft"), "soft/mouseover state driver mode is rejected")
check(not UI.PadAssign.SetBareMode("bogus"), "invalid bare mode is rejected")
_G.padTimer()
check(not screen.shown, "then the screen closes")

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
-- out of a fight A jumps, and X is the game's beside something to interact with
driver.attrs.key5, driver.attrs.btn5 = "PAD3", "MonraUIPadBareBtn5"
local x = named.MonraUIPadBareBtn5
x.attrs.type = "spell"
for _, case in ipairs({ { "idle", nil, true }, { "idle", "object", false }, { "interact", nil, false },
    { "fight", "object", true } }) do
    driver.attrs["state-loot"], driver.attrs["state-object"] = case[1], case[2]
    assert(load(driver.attrs["_onstate-combat"], "snippet", "t", snippetEnv))()
    check((bound.PAD3 ~= nil) == case[3] and (bound.PAD1 ~= nil) == (case[1] == "fight"),
        "X beside " .. case[1] .. " / " .. tostring(case[2]))
end
driver.attrs["state-loot"], driver.attrs["state-object"] = nil, nil
driver.attrs.key5, driver.attrs.btn5, x.attrs.type = nil, nil, nil

-- a second spell on a held button: the tap casts the first at the release, a hold the second
check(UI.PadAssign.SetHold(8, { kind = "spell", id = 635, name = "Holy Light" }), "a hold choice is kept")
local hb = named.MonraUIPadBareBtn8
check(hb.attrs["type-hold"] == "spell" and hb.attrs["spell-hold"] == 635 and hb.attrs.useOnKeyDown == false,
    "the button gets its second spell and acts on release")
local clock = named.MonraUIPadHoldClock
local function handle(frame)
    return {
        GetAttribute = function(_, k) return frame.attrs[k] end,
        SetAttribute = function(_, k, v) frame.attrs[k] = v end,
        GetFrameRef = function(_, ref)
            if ref == "clock" then return snippetEnv.clock end
            return ref == "b8" and snippetEnv.b8 or nil
        end,
    }
end
snippetEnv.clock, snippetEnv.b8 = handle(clock), handle(hb)
local click = UI.PadAssign.ClickSnippet
local function press(down)
    local env2 = setmetatable({ self = snippetEnv.b8, down = down, UnitExists = function() return false end },
        { __index = _G })
    return assert(load(click, "click", "t", env2))()
end
local function looks(n)
    for _ = 1, n do
        local env2 = setmetatable({ self = snippetEnv.clock, newstate = "idle" }, { __index = _G })
        assert(load(clock.attrs["_onstate-monrahold"], "clock", "t", env2))()
    end
end
press(true)
looks(1)
check(press(false) == nil, "a tap casts the first spell")
press(true)
looks(3)
check(press(false) == "hold", "a hold casts the second")
UI.PadAssign.SetHold(8, nil)
check(hb.attrs["type-hold"] == nil and hb.attrs.useOnKeyDown == nil, "taken away, the button acts on the press again")

snippetEnv.newstate = "nocombat"
driver.attrs["state-combat"] = "nocombat"
assert(load(driver.attrs["_onstate-combat"], "snippet", "t", snippetEnv))()
check(next(bound) == nil and clears == 6, "snippet clears bindings out of combat")

-- the same screen serves every button: bare X, Y and B, and the game's own slots
for i = 5, 7 do
    check(put(1, i) and db.padBare[i].id == 133, "a face button stores the spell")
end
check(put(4, 8) and slots[1000 + 32 - 1 - 4].id == 133 and cursor == nil, "LT + RT + A is a slot of the game")
check(put(2, 2) and slots[1000 + 10 - 1 - 4].id == 133, "LT + D-pad up is id 10")
open()
Binds.TurnPage(1)
Binds.PlaceAt(1)
check(slots[1000 + 28] and slots[1000 + 28].id == 133, "D-pad left alone on page 2")
screen:Hide()
open()
check(select(1, Binds.Holding()) ~= nil, "in hand again")
owner.scripts.OnHide(owner)
check(not screen.shown, "the window it came from takes the screen along")
db.padBare[7] = nil

-- never in a fight
combat = true
open()
check(not screen.shown, "no screen in combat")

-- straight from the focused spell: the trigger shows the picture, the button places, the release takes it away
combat = false
env.MonraGamepad = { IsGamepadStyle = function() return true end }
slots = {}
local ear
local create = env.CreateFrame
env.CreateFrame = function() ear = widget() return ear end
local spell = "Frostbolt"
UI.PadAssign.Attach(owner, function()
    if spell then return spell, function() cursor = spellCursor(116, spell) end, 216 end
end)
env.CreateFrame = create
ear.scripts.OnShow(ear)
local function hit(key) ear.scripts.OnGamePadButtonDown(ear, key) end
local function lift(key) ear.scripts.OnGamePadButtonUp(ear, key) end

hit("PAD1")
check(next(slots) == nil and ear.propagate == true, "A without a trigger is the window's")
hit("PADDUP")
check(next(slots) == nil and ear.propagate == true, "the D-pad without a trigger moves the focus")

hit("PADRTRIGGER")
check(screen.shown and ear.propagate == false, "a held trigger shows the binding screen")
hit("PAD1")
check(slots[1000 + 19] and slots[1000 + 19].id == 116 and screen.shown, "RT + A places and the screen stays")
lift("PAD1")
check(ear.propagate == false, "the release of a kept press is kept")
lift("PADRTRIGGER")
_G.padTimer()
check(not screen.shown, "the screen goes after the trigger")

spell = nil
hit("PADLTRIGGER")
check(ear.propagate == true and not screen.shown, "no spell in focus: the trigger is the window's")

-- the screen opened by the player hears the same trigger and button for what it has in hand
open()
hit("PADLTRIGGER")
hit("PAD1")
lift("PADLTRIGGER")
check(slots[1000 + 16 - 1 - 4] and slots[1000 + 16 - 1 - 4].id == 133, "LT + A puts what is in hand")
_G.padTimer()
check(not screen.shown, "and the screen closes")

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

-- a menu of the game holds the face buttons: no state change takes them back until it is gone. The game's binding
-- stack is polled, never hooked: a hook on its Lua methods taints it and blocks the game menu in Gamepad UI.
local coreOnly, hooks = true, {}
env.GamepadSharedUtility = { InputBindingManager = {
    IsOnlyCoreBindingSetActive = function() return coreOnly end,
    AddBindingSet = function() end, RemoveSet = function() end,
    ClearBindings = function() end, AssumeCoreBindingsAreUsable = function() end,
} }
_G.GamepadSharedUtility = env.GamepadSharedUtility
env.hooksecurefunc = function(a, b, c)
    if type(a) == "table" then hooks[b] = c else hooks[a] = b end
end
combat = false
local poll
local prevCreate = env.CreateFrame
env.CreateFrame = function(kind, name)
    local f = prevCreate(kind, name)
    if not name and kind == "Frame" then poll = f end
    return f
end
UI.PadAssign.ApplyBare()
env.CreateFrame = prevCreate
check(not hooks.AddBindingSet and not hooks.RemoveSet and not hooks.ClearBindings
    and not hooks.AssumeCoreBindingsAreUsable, "the game's binding stack is not hooked")
check(poll and poll.scripts.OnUpdate, "the binding stack is looked at on a timer")
poll.scripts.OnUpdate(poll, 0.25) -- the first look remembers where the stack stands
coreOnly = false
poll.scripts.OnUpdate(poll, 0.25)
_G.padTimer()
check(driver.attrs["monra-menu"] == true, "an open menu is marked on the driver")
local cleared = clears
driver.attrs["state-combat"] = "combat"
driver.attrs.key7, driver.attrs.btn7 = "PAD2", "MonraUIPadBareBtn7"
named.MonraUIPadBareBtn7.attrs.type = "spell"
bound = {}
assert(load(driver.attrs["_onstate-loot"], "snippet", "t", snippetEnv))()
check(next(bound) == nil and clears == cleared, "a state change leaves an open menu its buttons")
coreOnly = true
poll.scripts.OnUpdate(poll, 0.25)
_G.padTimer()
check(driver.attrs["monra-menu"] == nil, "the menu gone, the buttons are ours again")
assert(load(driver.attrs["_onstate-loot"], "snippet", "t", snippetEnv))()
check(bound.PAD2, "and bound")

local watch
for _, f in ipairs(unnamed) do
    if f.events.PLAYER_SOFT_INTERACT_CHANGED then watch = f end
end
coreOnly = false
local beforeFight = clearedOverrides
watch.scripts.OnEvent(watch, "PLAYER_REGEN_ENABLED")
check(driver.attrs["monra-menu"] == true and clearedOverrides > beforeFight, "a menu still open after a fight gets its buttons")
watch.scripts.OnEvent(watch, "PLAYER_REGEN_DISABLED")
check(driver.attrs["monra-menu"] == nil, "a fight takes the buttons whatever is open")
_G.GamepadSharedUtility = nil
