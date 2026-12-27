-- With auto loot on, our loot window takes everything at once and only shows up for what is left.
local sim = require("modules")

local widget = sim.widgets()
local slots, taken, shown, timer, handler, speedy, grouped
local env = sim.environment({})
local function frame()
    local f = widget()
    f.SetScript = function(self, name, fn)
        self.scripts[name] = fn
        if name == "OnEvent" then handler = fn end
    end
    return f
end
local window = frame()
window.rows, window.title = {}, widget()
window.Show = function() shown = true end
window.Hide = function() shown = false end
window.IsShown = function() return shown end
local module
env.CreateFrame = frame
env.CreateColor = function() return {} end
env.UnitExists = function() return false end
env.GetNumLootItems = function() return #slots end
env.LootSlotHasItem = function(i) return not slots[i].gone end
env.GetLootSlotInfo = function(i) return 1, "item", 1, nil, slots[i].quality or 1, slots[i].locked, false end
env.GetLootSlotLink = function() end
env.LootSlot = function(i) taken[#taken + 1] = i end
env.CloseLoot = function() end
env.C_AddOns = { IsAddOnLoaded = function() return speedy end }
env.C_Timer = { NewTimer = function(_, fn)
    local t = { fn = fn }
    function t:Cancel() self.cancelled = true end
    timer = t
    return t
end }
env.IsInGroup = function() return grouped end
env.GetLootThreshold = function() return 2 end
env.C_PartyInfo = { GetLootMethod = function() return 3 end }
env.Enum = { LootMethod = { Masterlooter = 2, Group = 3, Needbeforegreed = 4 } }
env.ERR_INV_FULL = "full"
env.MonraUI = { UI = {
    Painted = { TEXT = { 1, 1, 1 }, MUTED = { 1, 1, 1 }, GOLD = { 1, 1, 1 }, words = function() return widget() end,
        slice = function() return widget() end, button = function() return widget() end },
    Shell = { BRUSH = { 1, 1, 1 }, img = function() return widget() end, words = function() return widget() end,
        canvas = function() end, close = function() end },
    Secret = function() return false end,
    Module = function(_, fn) module = fn end,
    Movable = function() end,
    HideGameFrame = function() end,
    Kit = { HidePopup = function() end, Small = function() return window end, Text = function() return widget() end,
        Tex = function() return widget() end, Button = function() return widget() end, TEXT = { 1, 1, 1 }, MUTED = { 1, 1, 1 } },
} }
sim.load("modules/MonraUITrade/LootWindow.lua", env)
module()

local function fire(event, a, b) handler(nil, event, a, b) end
local function corpse(list)
    fire("LOOT_CLOSED")
    slots, taken, shown, timer = list, {}, false, nil
end
local function settle()
    if timer and not timer.cancelled then timer.fn() end
end

slots = {}
corpse({ {}, {} })
fire("LOOT_READY", true)
fire("LOOT_READY", true)
fire("LOOT_OPENED", true)
assert(#taken == 2 and not shown, "auto loot takes everything once, with no window")
slots[1].gone, slots[2].gone = true, true
fire("LOOT_CLOSED")
settle()
assert(not shown, "nothing left, no window later either")

corpse({ {}, { locked = true } })
fire("LOOT_READY", true)
fire("LOOT_OPENED", true)
slots[1].gone = true
fire("LOOT_SLOT_CLEARED", 1)
assert(#taken == 1 and not shown, "a locked thing is left alone")
settle()
assert(shown, "and shown once the rest is taken")

corpse({ {} })
fire("LOOT_READY", true)
fire("LOOT_OPENED", true)
fire("UI_ERROR_MESSAGE", 1, "full")
assert(shown, "full bags: the window at once")

corpse({ {} })
fire("LOOT_READY", false)
fire("LOOT_OPENED", false)
assert(#taken == 0 and shown, "no auto loot: the window, nothing taken")

grouped = true
corpse({ { quality = 1 }, { quality = 3 } })
fire("LOOT_READY", true)
assert(#taken == 1 and taken[1] == 1, "what the group rolls for stays")
grouped = false

speedy = true
corpse({ {} })
fire("LOOT_READY", true)
fire("LOOT_OPENED", true)
assert(#taken == 0 and not shown, "SpeedyAutoLoot takes, we only wait")
print("PASS fast auto loot")
