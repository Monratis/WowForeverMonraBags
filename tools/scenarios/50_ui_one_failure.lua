-- One failing part of Monra UI never takes the others with it, and a value the game keeps secret is never asked
-- anything (a comparison, a truth test) before it is known to be readable.
local sim = require("modules")

-- every script handler a file sets on its frames, by handler name
local function game(extra)
    local handlers, errors = {}, {}
    local widget = sim.widgets()
    local env = sim.environment(extra or {})
    env.CreateFrame = function()
        local f = widget()
        f.SetScript = function(self, name, fn)
            self.scripts[name] = fn
            handlers[#handlers + 1] = { frame = f, name = name, fn = fn }
        end
        return f
    end
    env.UIParent = widget()
    env.InCombatLockdown = function() return false end
    env.geterrorhandler = function() return function(e) errors[#errors + 1] = tostring(e) end end
    env.UnitFactionGroup = function() end
    env.GetLocale = function() return "enUS" end
    env.hooksecurefunc = function() end
    env.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
    return env, handlers, errors, widget
end

-- UI.Try: the error is told, once, and the caller goes on
local env, handlers, errors, widget = game()
local saved = { pos = {} }
env.MonraUI = { UI = {}, say = function() end, InitDB = function() return saved end }
sim.load("modules/MonraUI/Style.lua", env)
local UI = env.MonraUI.UI
assert(UI.Try(function() end) == true, "a part that works")
for _ = 1, 3 do assert(UI.Try(error, "broken part") == false, "a part that fails") end
assert(#errors == 1 and errors[1]:find("broken part", 1, true), "told once: " .. #errors)

-- a block that cannot be placed leaves the others placed (a new screen size)
env.MonraEditMode = nil
env.UIParent.GetHeight = function() return 1100 end
local first, second = widget(), widget()
UI.Movable(first, "first", "First", 0, 0)
UI.Movable(second, "second", "Second", 10, 20)
first.SetPoint = function() error("cannot be anchored") end
second.point = nil
for _, h in ipairs(handlers) do
    if h.name == "OnEvent" then h.fn(h.frame, "UI_SCALE_CHANGED") end
end
assert(second.point, "the block after the failing one is placed")
assert(#errors == 2, "and the failure is told: " .. #errors)

-- windows that wait for a frame of the game: a failing one, and one that waits for the next frame
handlers = {}
local env2, handlers2, errors2 = game()
env2.MonraUI = { UI = { Secret = function() return false end, Try = UI.Try,
    STYLE = setmetatable({}, { __index = function() return { 1, 1, 1, 1 } end }) } }
env2.geterrorhandler = function() return function(e) errors2[#errors2 + 1] = tostring(e) end end
sim.load("modules/MonraUI/Skin.lua", env2)
local Skin, ran = env2.MonraUI.UI.Skin, {}
Skin.When("LateFrame", function() error("bad dresser") end)
Skin.When("LateFrame", function()
    ran[#ran + 1] = "second"
    for i = 1, 40 do Skin.When("Later" .. i, function() end) end
end)
Skin.When("OtherFrame", function() ran[#ran + 1] = "other" end)
env2.LateFrame, env2.OtherFrame = {}, {}
for _, h in ipairs(handlers2) do
    if h.name == "OnEvent" then h.fn(h.frame, "ADDON_LOADED") end
end
assert(#ran == 2, "both others ran: " .. table.concat(ran, ","))

-- a secret value is asked for first: no file tests it for being there before that
local list = assert(io.popen(package.config:sub(1, 1) == "\\" and 'dir /b /s modules\\*.lua src\\*.lua'
    or "find modules src -name '*.lua'"))
local bad = {}
for path in list:lines() do
    local n = 0
    for line in io.lines(path) do
        n = n + 1
        local code = line:gsub("%-%-.*", "")
        for _, fn in ipairs({ "UI%.Secret", "IsSecret", "ns%.IsSecret", "Secret" }) do
            for before in code:gmatch("([%w_%.]+) and not " .. fn .. "%(%1%)") do bad[#bad + 1] = path .. ":" .. n .. " " .. before end
            for before in code:gmatch("not ([%w_%.]+) or " .. fn .. "%(%1%)") do bad[#bad + 1] = path .. ":" .. n .. " " .. before end
            for before in code:gmatch("([%w_%.]+) [~=]= nil %a+ n?o?t? ?" .. fn .. "%(%1%)") do bad[#bad + 1] = path .. ":" .. n .. " " .. before end
        end
    end
end
list:close()
assert(#bad == 0, "tested before it is known to be readable:\n" .. table.concat(bad, "\n"))
