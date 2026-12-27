-- "Who does what" knows our large group finder: another one picked leaves it the key and the button, and turns
-- none of our own settings off.
local sim = require("modules")
local widget = sim.widgets()

local db = { skinsocial = true }
local loaded = { LFGForever = true }
local env = sim.environment({
    CreateFrame = function() return widget() end,
    C_AddOns = { IsAddOnLoaded = function(name) return loaded[name] == true end },
})
env.MonraUI = { Ready = function() return true end,
    UI = { builders = { skinsocial = {} }, DB = function() return db end, Say = function() end } }
for _, file in ipairs({ "MonraConflicts", "../modules/MonraUI/Conflicts" }) do
    local path = file == "MonraConflicts" and "../MonraLibraries/Libs/MonraConflicts.lua" or "modules/MonraUI/Conflicts.lua"
    sim.load(path, env)
end

local UI = env.MonraUI.UI
assert(not UI.Yields("ui.groupfinder"), "ours works until the player picks")
local provider = env.MonraConflicts.providers.MonraUI
local id = "ui.groupfinder@LFGForever"
provider:Choose(id, "them")
assert(UI.Yields("ui.groupfinder"), "the other finder picked: ours steps aside")
assert(db.skinsocial == true and db.ui == nil, "the social windows stay on")
loaded.LFGForever = false
assert(not UI.Yields("ui.groupfinder"), "the other finder gone: ours is back")
loaded.LFGForever = true
provider:Choose(id, "us")
assert(not UI.Yields("ui.groupfinder"), "ours picked")
