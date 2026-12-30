-- LB / RB as layers, the screen that fills every pad button, and the bar's layouts. The layer snippet is run as the
-- game runs it; everything else is the addon's own code with the game's functions stubbed.
local function check(cond, msg)
    if not cond then error("ASSERT FAILED: " .. msg, 2) end
end

local function widget(name)
    local w = { name = name, scripts = {}, attrs = {}, shown = true }
    return setmetatable(w, { __index = function(_, k)
        if k == "SetScript" then return function(self, s, fn) self.scripts[s] = fn end end
        if k == "SetAttribute" then return function(self, key, v) self.attrs[key] = v end end
        if k == "GetAttribute" then return function(self, key) return self.attrs[key] end end
        if k == "Show" then return function(self) self.shown = true end end
        if k == "Hide" then return function(self) self.shown = false end end
        if k == "SetShown" then return function(self, on) self.shown = on and true or false end end
        if k == "IsShown" then return function(self) return self.shown end end
        if k == "SetPoint" then return function(self, ...) self.point = { ... } end end
        if k == "SetScale" then return function(self, s) self.scale = s end end
        if type(k) == "string" and k:match("^%u") then return function() end end
    end })
end

local db, combat, gamepad, coreOnly = {}, false, true, true
local overrides, made, slots, cursor = {}, {}, {}, nil
local UI = { DB = function() return db end, PadOff = function() return false end, Say = function() end,
    Secret = function() return false end }
local env
env = setmetatable({
    MonraUI = { UI = UI }, UIParent = widget("UIParent"),
    CreateFrame = function(_, name)
        local f = widget(name)
        if name then made[name] = f end
        return f
    end,
    InCombatLockdown = function() return combat end,
    MonraGamepad = { IsGamepadStyle = function() return gamepad end },
    GamepadSharedUtility = { InputBindingManager = { IsOnlyCoreBindingSetActive = function() return coreOnly end } },
    SetOverrideBindingClick = function(_, _, key, button, mouse) overrides[key] = button .. ":" .. mouse end,
    ClearOverrideBindings = function() overrides = {} end,
    SecureHandlerExecute = function(frame) frame.attrs.layer, frame.attrs.heldL, frame.attrs.heldR = nil, nil, nil end,
    ClearCursor = function() cursor = nil end,
    GetCursorInfo = function() return cursor end,
    PlaceAction = function(slot) slots[slot], cursor = cursor, slots[slot] end,
    PickupAction = function(slot) cursor, slots[slot] = slots[slot], nil end,
    HasAction = function(slot) return slots[slot] ~= nil end,
    GetActionTexture = function() return 1 end,
}, { __index = _G })

local form = 0
env.UnitClass = function() return "Druid", "DRUID" end
env.GetNumShapeshiftForms = function() return 2 end
env.GetShapeshiftForm = function() return form end
env.RegisterStateDriver = function() end
env.SecureHandlerSetFrameRef = function(frame, label, ref) frame.refs = frame.refs or {} frame.refs[label] = ref end

local function load(path)
    assert(loadfile(path, "t", env))()
end
load("modules/MonraUI/PadAssign.lua")
load("modules/MonraUI/PadLayers.lua")
load("modules/MonraUI/PadBinds.lua")
local Assign, Layers, Binds = UI.PadAssign, UI.PadLayers, UI.PadBinds
Assign.ApplyBare = function() return true end

local function spell(id) return { kind = "spell", id = id, name = "Spell" .. id } end
Layers.Set("L", 1, spell(1))
Layers.SetOn("L", true)
check(Layers.Get("L", 1, 2).id == 1, "an untouched form has the common buttons")
local common = Layers.Get("L", 2, 2)
Layers.Set("L", 2, spell(9), 0)
check(not common and Layers.Get("L", 2, 2).id == 9, "and follows them")
Layers.Set("L", 1, spell(2), 2)
check(Layers.Get("L", 1, 0).id == 1 and Layers.Get("L", 1, 1).id == 1, "a form's change touches nothing else")
Layers.Set("L", 1, nil, 0)
check(Layers.Get("L", 1, 2).id == 2, "and the common one's change does not touch the form")
Assign.SetBare(5, spell(3), 1)
check(Assign.GetBare(5, 1).id == 3 and not Assign.GetBare(5, 0), "face buttons are apart too")

-- the change of form as the game runs it
local controller = made.MonraUIPadLayer
local function become(state)
    local self = {
        GetAttribute = function(_, k) return controller.attrs[k] end,
        SetAttribute = function(_, k, v) controller.attrs[k] = v end,
        GetFrameRef = function(_, label) return controller.refs[label] end,
    }
    assert(_G.load(controller.attrs["_onstate-form"], "form", "t", { self = self, newstate = state, tonumber = tonumber }))()
end
become("2")
check(made.MonraUIPadLayerL1.attrs.spell == 2, "the form's spell is on the button")
become("0")
check(made.MonraUIPadLayerL1.attrs.spell == nil, "out of the form it is gone")

-- reset and undo
local now = 100
env.GetTime = function() return now end
UI.Paddles = { Apply = function() end, Get = function() return "none" end }
Binds.AskReset()
check(Layers.Get("L", 1, 2).id == 2, "one press only asks")
Binds.AskReset()
check(not Layers.Get("L", 1, 2) and not Layers.On("L"), "the second puts everything back")
check(Binds.Undo() and Layers.Get("L", 1, 2).id == 2 and Layers.On("L"), "undo brings it back")

-- the second talent set has spells of its own
local group = 1
env.C_SpecializationInfo = { GetActiveSpecGroup = function() return group end }
Binds.FollowSpec()
group = 2
Binds.FollowSpec()
check(Layers.Get("L", 1, 2).id == 2, "a new talent set starts as a copy")
Layers.Set("L", 1, spell(7), 2)
group = 1
Binds.FollowSpec()
check(Layers.Get("L", 1, 2).id == 2, "the first set keeps its own")
group = 2
Binds.FollowSpec()
check(Layers.Get("L", 1, 2).id == 7, "and the second its own")

-- a form's later rank keeps its set
local bear = 5487
env.GetShapeshiftFormInfo = function() return 1, false, true, bear end
Layers.Set("L", 3, spell(11), 1)
bear = 9634
check(Layers.Get("L", 3, 1).id == 11, "Dire Bear has Bear's buttons")

-- the spell list of a form: the game's own requirement line, and no mana spells for a bear
env.GetNumShapeshiftForms = function() return 2 end
env.GetShapeshiftFormInfo = function(i) return 1, false, true, i == 1 and 5487 or 768 end
env.C_Spell = {
    GetSpellName = function(id) return id == 5487 and "Bear Form" or "Cat Form" end,
    GetSpellPowerCost = function(id) return id == 100 and { { type = 0, cost = 50 } } or { { type = 1, cost = 10 } } end,
}
env.C_TooltipInfo = { GetSpellByID = function(id)
    local need = id == 101 and "Requires Bear Form" or id == 102 and "Requires Cat Form" or "A spell"
    return { lines = { { leftText = need } } }
end }
check(Binds.UsableIn(101, 1) and not Binds.UsableIn(101, 2) and not Binds.UsableIn(101, 0), "a bear's spell")
check(Binds.UsableIn(102, 2) and not Binds.UsableIn(102, 1), "a cat's spell")
check(not Binds.UsableIn(100, 1) and Binds.UsableIn(100, 0), "no healing as a bear")
check(Binds.UsableIn(768, 1), "a form itself can be cast from any")
