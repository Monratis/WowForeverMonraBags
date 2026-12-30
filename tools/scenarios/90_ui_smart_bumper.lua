-- RB held, then RT: Smart buff, out of a fight only; RT alone and RT in a fight stay the game's.
local function check(cond, msg)
    if not cond then error("ASSERT FAILED: " .. msg, 2) end
end

local held, binds, combat, core = {}, {}, false, true
local scripts = {}
local KEY = { PADRSHOULDER = 0, PADLSHOULDER = 1, PADLTRIGGER = 2, PADRTRIGGER = 3 }
local function widget()
    local part = setmetatable({}, { __index = function() return function() end end })
    return setmetatable({ CreateTexture = function() return part end, CreateFontString = function() return part end, SetScript = function(_, name, fn) scripts[name] = scripts[name] or {}
        table.insert(scripts[name], fn) end }, { __index = function() return function() end end })
end
local env = setmetatable({
    MonraUI = { UI = { PadOff = function() return false end, Secret = function() return false end,
        Movable = function() end, DB = function() return {} end,
        Buffs = { CanOffer = function() return true end, Known = function() return {} end,
            Missing = function() end, Order = function() return {} end, IsTank = function() return false end }, Say = function() end } },
    MonraGamepad = { IsGamepadStyle = function() return true end },
    CreateFrame = widget, UIParent = widget(),
    InCombatLockdown = function() return combat end,
    C_GamePad = {
        ButtonBindingToIndex = function(key) return KEY[key] end,
        GetDeviceMappedState = function() return { buttons = held } end,
    },
    GamepadSharedUtility = { InputBindingManager = { IsOnlyCoreBindingSetActive = function() return core end } },
    SetOverrideBindingClick = function(_, _, key, name) binds[key] = name end,
    ClearOverrideBindings = function() binds = {} end,
    UnitExists = function() return false end, IsInRaid = function() return false end, C_Spell = {},
}, { __index = _G })
env._G = env
assert(loadfile("modules/MonraUI/SmartMacros.lua", "t", env))()
local Smart = env.MonraUI.UI.SmartMacros

Smart.Bumper()
check(not binds.PADRTRIGGER, "RT alone is the game's")
held[1] = true
Smart.Bumper()
check(binds.PADRTRIGGER == "MonraUISmartBuffButton", "RB held: RT casts")
held[4] = true
Smart.Bumper()
check(binds.PADRTRIGGER, "and stays while pressed")
held[1], held[4] = false, false
Smart.Bumper()
check(not binds.PADRTRIGGER, "RB let go: given back")
held[4], held[1] = true, true
Smart.Bumper()
check(not binds.PADRTRIGGER, "RT first is a layer, left alone")
held[4] = false
core = false
Smart.Bumper()
check(not binds.PADRTRIGGER, "a window of the game has RB")
core = true
Smart.Bumper()
check(binds.PADRTRIGGER, "bound again")
scripts.OnEvent[1](nil, "PLAYER_REGEN_DISABLED")
combat = true
check(not binds.PADRTRIGGER, "given back for the fight")
Smart.Bumper()
check(not binds.PADRTRIGGER, "nothing is bound in a fight")

print("PASS smart bumper")
