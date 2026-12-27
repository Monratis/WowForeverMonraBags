-- Putting a spell from our spellbook on a gamepad slot: the trigger held picks the layer, the button the place.
local function check(cond, msg)
    if not cond then error("ASSERT FAILED: " .. msg, 2) end
end

local function widget()
    local w = { scripts = {} }
    return setmetatable(w, { __index = function(_, k)
        if k == "SetScript" then return function(self, name, fn) self.scripts[name] = fn end end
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

local UI = { STYLE = {}, Say = function(msg) _G.padSaid = msg end,
    Fill = widget, Font = widget, Border = function() return {} end }
local cursor, slots, combat = nil, {}, false
local env = setmetatable({
    MonraUI = { UI = UI }, UIParent = widget(), UISpecialFrames = {}, tinsert = table.insert,
    CreateFrame = function() return widget() end,
    C_Timer = { After = function(_, fn) _G.padTimer = fn end },
    wipe = function(t) for k in pairs(t) do t[k] = nil end return t end,
    InCombatLockdown = function() return combat end,
    C_GamepadUI = { GetFirstGamepadActionStorageSlotIndex = function() return 1000 end },
    GetBindingKey = function() return nil end,
    HasAction = function(slot) return slots[slot] ~= nil end,
    GetActionTexture = function(slot) return slots[slot] end,
    ClearCursor = function() cursor = nil end,
    GetCursorInfo = function() return cursor end,
    PlaceAction = function(slot) slots[slot], cursor = cursor, slots[slot] end,
}, { __index = _G })
env.MonraGamepad, env.GamepadMainActionBarFrame, env.GamepadActionBarBindingUtil = false, false, false
assert(loadfile("modules/MonraUI/PadAssign.lua", "t", env))()

local owner = widget()
local function open()
    UI.PadAssign.Show("Fireball", function() cursor = "spell" end, 1, owner)
end
local panel
env.CreateFrame = function(_, name)
    local f = widget()
    if name == "MonraUIPadAssign" then panel = f end
    return f
end
open()
local function press(key) panel.scripts.OnGamePadButtonDown(panel, key) end
local function release(key) panel.scripts.OnGamePadButtonUp(panel, key) end

-- A alone is no slot: nothing is placed and the panel stays
press("PAD1")
check(next(slots) == nil and panel.shown, "a face button alone must place nothing")

-- RT + A is id 24: the 20th slot of the page, ids 5-8 not counting
press("PADRTRIGGER")
press("PAD1")
check(slots[1000 + 24 - 1 - 4] == "spell", "RT + A lands on id 24")
check(panel.shown and cursor == nil, "the result stays to be read, the cursor is empty")
_G.padTimer()
check(not panel.shown, "then the panel closes")

-- LT + D-pad up is id 10; a released trigger no longer counts
open()
press("PADRTRIGGER")
release("PADRTRIGGER")
press("PADLTRIGGER")
press("PADDUP")
check(slots[1000 + 10 - 1 - 4] == "spell", "LT + D-pad up lands on id 10")

-- the D-pad alone is a slot, on the page RB turned to
open()
press("PADRSHOULDER")
press("PADDLEFT")
check(slots[1000 + 28] == "spell", "D-pad left alone on page 2")

-- B cancels; a button the panel has no use for goes on to the game
open()
press("PADFORWARD")
check(panel.propagate == true, "Start stays the game's")
press("PAD2")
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
    if spell then return spell, function() cursor = spell end, 1 end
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
check(slots[1000 + 19] == "Frostbolt" and panel.shown, "RT + A places and the picture stays")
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

-- arranging the bar: a click takes an icon, the next puts it down, a full place swaps
combat = false
env.PickupAction = function(slot) cursor, slots[slot] = slots[slot], nil end
env.GameTooltip = widget()
local made, arrange = {}, nil
env.CreateFrame = function(kind, name)
    local f = widget()
    if name == "MonraUIPadArrange" then arrange = f elseif kind == "Button" then made[#made + 1] = f end
    return f
end
assert(loadfile("modules/MonraUI/PadArrange.lua", "t", env))()
slots = { [1000] = "left", [1001] = "up" }
owner:Show()
UI.PadArrange.Show(owner)
check(arrange.shown and not owner.shown, "the spellbook steps aside")
local cells = {}
for _, c in ipairs(made) do if c.id then cells[c.id] = c end end
local function click(id) cells[id].scripts.OnClick(cells[id]) end
click(1)
click(2)
check(slots[1000] == "up" and slots[1001] == "left" and cursor == nil, "two full places swap")
click(2)
click(20)
check(slots[1000 + 15] == "left" and slots[1001] == nil, "an icon moves to another layer")
click(3)
check(arrange.carry == nil, "an empty place gives nothing to carry")
arrange:Hide()
check(owner.shown, "and comes back")
