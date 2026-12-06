local Wow = require("wow")

local c = Wow.new({ items = {} })
c.load(".")
local ns = c.ns

-- Default theme follows its own accent (emerald), same as the old default look.
local r = ns.Theme.Accent()
assert(math.abs(r - ns.COLORS.emerald[1]) < 0.001, "default accent should be the dark theme emerald")

-- Painted widgets are recolored when the theme changes.
local tex = c.env.UIParent:CreateTexture()
ns.Theme.Paint(tex, "bar", 0.9)
local before = ns.Theme.Role("bar")
ns.Theme.SetTheme("midnight")
assert(ns.db.theme == "midnight", "SetTheme should persist the theme id")
assert(ns.Theme.Role("bar") ~= before, "midnight theme should change the bar color")
local acc = ns.Theme.Accent()
assert(math.abs(acc - 0.35) < 0.001, "accent should follow the midnight theme")

ns.Theme.SetTheme("does-not-exist")
assert(ns.db.theme == "midnight", "unknown theme ids must be ignored")

-- Every shipped theme defines every role the painters ask for.
for _, id in ipairs(ns.THEME_ORDER) do
    for _, role in ipairs({ "bg", "border", "bar", "field", "btn", "sep", "edge", "edge2", "text", "muted", "dim", "accent" }) do
        assert(ns.THEMES[id][role], id .. " is missing role " .. role)
    end
end

-- Bag bar hiding must not error when Blizzard frames are absent.
ns.db.hideBagSlots, ns.db.hideReagentSlot, ns.db.hideBagBarToggle = true, true, true
ns.BagBar.Apply()
ns.db.hideBagSlots, ns.db.hideReagentSlot, ns.db.hideBagBarToggle = false, false, false
ns.BagBar.Apply()

-- Custom window background overrides the theme, and clearing it restores the theme color.
ns.db.bgCustom = "ff0000"
assert(ns.Theme.Role("bg") == 1, "custom background should override the theme")
ns.db.bgCustom = nil
assert(ns.Theme.Role("bg") ~= 1, "clearing the override should restore the theme background")

print("08 ok")
