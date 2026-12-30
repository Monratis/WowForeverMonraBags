-- A spell on a bare face button must not take the trigger layers with it: with LT / RT held the press is the layer's.
local function check(cond, msg)
    if not cond then error("ASSERT FAILED: " .. msg, 2) end
end

local snippet
local made = {}
local function widget()
    local attrs = {}
    return setmetatable({
        SetAttribute = function(_, k, v) attrs[k] = v end,
        GetAttribute = function(_, k) return attrs[k] end,
    }, { __index = function() return function() end end })
end
local db = { padBare = { [5] = { kind = "spell", id = 1, name = "Ferocious Bite" } } }
local env = setmetatable({
    MonraUI = { UI = { STYLE = {}, DB = function() return db end, PadOff = function() return false end,
        Secret = function() return false end, Say = function() end } },
    UIParent = widget(),
    CreateFrame = function(_, name)
        local f = widget()
        if name then made[name] = f end
        return f
    end,
    InCombatLockdown = function() return false end,
    RegisterStateDriver = function() end,
    UnregisterStateDriver = function() end,
    ClearOverrideBindings = function() end,
    SecureHandlerSetFrameRef = function() end,
    SecureHandlerWrapScript = function(_, _, _, body) snippet = body end,
    C_GamepadUI = { GetFirstGamepadActionStorageSlotIndex = function() return 100 end },
    C_GamePad = { ButtonBindingToIndex = function(key) return key == "PADLTRIGGER" and 6 or 7 end },
    MonraGamepad = false,
    C_Timer = { After = function(_, fn) fn() end },
    GetShapeshiftForm = function() return 0 end,
    GetShapeshiftFormInfo = function() end,
    GetNumShapeshiftForms = function() return 0 end,
    UnitClass = function() return "Druid", "DRUID" end,
    C_CVar = { GetCVar = function() end },
    hooksecurefunc = function() end,
    C_Spell = {},
}, { __index = _G })
env._G = env

assert(loadfile("modules/MonraUI/PadAssign.lua", "t", env))()
check(env.MonraUI.UI.PadAssign.ApplyBare(), "the buttons are built")
local b = made.MonraUIPadBareBtn5
check(b and snippet, "the X button is wrapped")

local held = {}
local function press()
    local run = assert(load("local self, down = ...\n" .. snippet, "click", "t", {
        GetGamePadState = function() return { buttons = held } end, UnitExists = function() return false end,
        IsModifiedClick = function() return false end,
    }))
    return run(b, true)
end
check(press() == nil, "no trigger: the button's own spell")
held[7] = true
check(press() == "lt" and b:GetAttribute("type-lt") == "action" and b:GetAttribute("action-lt") ~= nil,
    "LT held: the LT slot")
held[8] = true
check(press() == "ltrt" and b:GetAttribute("action-ltrt") ~= b:GetAttribute("action-lt"), "both: the LT + RT slot")
held[7] = nil
check(press() == "rt", "RT alone")

print("PASS pad bare triggers")
