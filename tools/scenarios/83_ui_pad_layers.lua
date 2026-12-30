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

local bare = {}
UI.PadAssign = {
    Secure = function(entry)
        if entry.kind == "item" then return "item", "item:" .. entry.id end
        return entry.kind, entry.id
    end,
    EntryIcon = function(entry) return entry.icon end,
    IsBare = function(id) return id >= 5 and id <= 8 end,
    GetBare = function(id) return bare[id] end,
    SetBare = function(id, entry) bare[id] = entry return true end,
    BareIcon = function() return 1 end,
    LiveSlot = function(_, id) return 1000 + id end,
    CurrentPage = function() return 1 end,
    PickUpEntry = function(entry) cursor = entry.kind end,
}

local function load(path)
    assert(loadfile(path, "t", env))()
end
load("modules/MonraUI/PadLayers.lua")
load("modules/MonraUI/PadBinds.lua")
local Layers, Binds = UI.PadLayers, UI.PadBinds

-- off until asked for: nothing is made and nothing is bound
Layers.Refresh()
check(not made.MonraUIPadLayer and next(overrides) == nil, "no layer, no controller, no bindings")

check(Layers.Set("L", 8, { kind = "spell", id = 133, name = "Fireball" }), "a layer takes a spell")
check(Layers.Set("L", 1, { kind = "command", id = "TARGETSELF", name = "Target yourself" }), "and a game action")
check(next(overrides) == nil, "filling a layer does not turn it on")
Layers.SetOn("L", true)
check(overrides.PADLSHOULDER == "MonraUIPadLayer:L" and not overrides.PADRSHOULDER, "only LB is taken")
check(made.MonraUIPadLayerL8.attrs.type == "spell" and made.MonraUIPadLayerL8.attrs.spell == 133, "secure spell button")

-- the snippet as the game runs it: self, button, down
local controller, bound = made.MonraUIPadLayer, {}
local function press(side, down)
    local self = {
        GetAttribute = function(_, k) return controller.attrs[k] end,
        SetAttribute = function(_, k, v) controller.attrs[k] = v end,
        ClearBindings = function() bound = {} end,
        SetBindingClick = function(_, _, key, name) bound[key] = name end,
        SetBinding = function(_, _, key, command) bound[key] = command end,
    }
    assert(_G.load(controller.attrs._onclick, "layer", "t", { self = self, button = side, down = down }))()
end
press("L", true)
check(bound.PAD1 == "MonraUIPadLayerL8" and bound.PADDLEFT == "TARGETSELF", "LB held binds its layer")
check(bound.PADDUP == nil and bound.PAD2 == nil, "empty places stay the game's")
check(Layers.Held() == "L", "the bar can ask which layer is held")
press("R", true)
check(Layers.Held() == "B" and next(bound) == nil, "LB + RB is the third layer")
press("R", false)
press("L", false)
check(Layers.Held() == nil and next(bound) == nil, "letting go gives everything back")

-- a window of the game takes the shoulders back; a fight keeps them for the layer
coreOnly = false
Layers.Refresh()
check(next(overrides) == nil, "a focused game window has LB")
coreOnly, gamepad = true, false
Layers.Refresh()
check(next(overrides) == nil, "keyboard and mouse: nothing bound")
gamepad = true
Layers.Refresh()
combat = true
check(Layers.Set("L", 2, { kind = "spell", id = 1 }) == false, "nothing changes in a fight")
combat = false
Layers.SetOn("L", false)
check(next(overrides) == nil, "off again: LB is the game's")

-- the screen's writes
local byId = {}
for _, layer in ipairs(Binds.LAYERS) do byId[layer.id] = layer end
check(Binds.Put(byId.rt, 8, { kind = "spell", id = 133 }) and slots[1024] == "spell", "RT + A is an action slot")
check(Binds.Put(byId.rt, 8, nil) and slots[1024] == nil and cursor == nil, "and can be emptied")
check(Binds.Put(byId.none, 8, { kind = "spell", id = 5 }) and bare[8].id == 5, "bare A keeps our own store")
local ok, why = Binds.Put(byId.lt, 1, { kind = "command", id = "JUMP" })
check(ok == false and why, "a game action does not go on an action slot")
check(Binds.Put(byId.rb, 3, { kind = "command", id = "JUMP" }) and Layers.Get("R", 3).id == "JUMP", "it goes on RB")
combat = true
check(Binds.Put(byId.rb, 3, nil) == false, "no writes in combat")
combat = false

-- layouts: the cross as before, a row, and a button moved by hand
load("modules/MonraUIActionBars/PadLayout.lua")
local Layout = UI.PadLayout
local x, y = Layout.Home(1, 52)
check(x == -(1.5 * 52 + 8) - 52 and y == 1.5 * 52, "the cross keeps its old places")
db.padLayout = "row"
local x1, x2 = Layout.Home(1, 52), Layout.Home(8, 52)
check(x1 == -x2, "a row is centred")
db.padLayout = "nonsense"
check(Layout.Preset() == "cross", "an unknown layout falls back")
check(Layout.Round(5) and not Layout.Round(1), "the game's shapes")
db.padShape = "square"
check(not Layout.Round(5), "all square")
Layout.Move(1, 8, -4)
Layout.Scale(1, 5)
local dx, dy, scale = Layout.Of(1)
check(dx == 8 and dy == -4 and scale == 1.8, "moved, and the size is held in range")
local b = widget()
Layout.Place(b, widget(), 1, 52)
check(b.scale == 1.8 and math.abs(b.point[4] * 1.8 - (x + 8)) < 0.01, "offsets are in the button's own units")
Layout.Reset(1)
check(Layout.Of(1) == 0, "put back")

print("PASS pad layers, bindings and layout")
