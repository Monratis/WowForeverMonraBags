-- A timed craft is remembered for each character and named once when it can be made again, on any of them.
local sim = require("modules")

local now, name, lines, handler = 1000, "Tailor", {}, nil
local UI = {}
local env = sim.environment({
    MonraUI = { UI = UI },
    CreateFrame = function()
        return { RegisterEvent = function() end, SetScript = function(_, _, fn) handler = fn end }
    end,
    time = function() return now end,
    UnitName = function() return name end,
    GetRealmName = function() return "Realm" end,
    C_Spell = { GetSpellName = function() return "Mooncloth" end },
    DEFAULT_CHAT_FRAME = { AddMessage = function(_, words) lines[#lines + 1] = words end },
})
sim.load("modules/MonraUI/CraftCooldownData.lua", env)
sim.load("modules/MonraUI/CraftCooldowns.lua", env)
local Cooldowns = UI.CraftCooldowns

-- an open profession with nothing cooling down leaves nothing to announce
env.C_TradeSkillUI = {
    GetBaseProfessionInfo = function() return { professionID = 171 } end,
    GetRecipeInfo = function() return { learned = true } end,
    GetRecipeCooldown = function() return 0 end,
}
Cooldowns.Scan()
Cooldowns.Tell()
assert(#lines == 0, "a craft never on cooldown is not announced")

assert(Cooldowns.Every(18560) == 345600, "mooncloth has a wait")
handler(nil, "UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 18560)
Cooldowns.Tell()
assert(#lines == 0, "not ready yet")
name, now = "Other", now + 345600
Cooldowns.Tell()
Cooldowns.Tell()
assert(#lines == 1 and lines[1]:find("on Tailor - Realm", 1, true), "named once, on the other character")
sim.load("modules/MonraUI/CraftCooldowns.lua", env) -- the next login
UI.CraftCooldowns.Tell()
assert(#lines == 1, "not named again after a reload")
assert(Cooldowns.Span(345600) == "4 d" and Cooldowns.Span(5400) == "1 h 30 min")
print("PASS craft cooldowns")
