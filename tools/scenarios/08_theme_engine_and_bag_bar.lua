local Wow = require("wow")

local c = Wow.new({ items = {} })
c.load(".")
local ns = c.ns

-- Default theme (Rustic) follows its own accent: WoW gold.
assert(ns.db.theme == "rustic", "Rustic should be the default theme")
local r, g, b = ns.Theme.Accent()
local gold = ns.THEMES.rustic.accent
assert(r == gold[1] and g == gold[2] and b == gold[3], "default accent should be the Rustic gold")

-- Windows get the tiled game texture over the flat color, and "none" removes it.
local win = c.env.CreateFrame("Frame", nil, c.env.UIParent)
ns.Theme.ApplyWindowBackground(win, 95)
assert(win._backdrop and win._backdrop:IsShown(), "default window texture should be shown")
assert(win._backdrop:GetTexture() == ns.BACKDROPS.rock.file, "default window texture should be the rock tile")
assert(win._vignette and win._vignette[1]:IsShown(), "window edges should be shaded")
-- The backdrop belongs to the theme: both themes use the rock tile, so the window never goes without one.
for _, id in ipairs(ns.THEME_ORDER) do
    assert(ns.BACKDROPS[ns.THEMES[id].backdrop], id .. " names a known backdrop")
end

-- Profiles saved on the previous default theme move to Rustic once; other choices stay.
assert(ns.db.settingsRev >= 3, "settings revision 3 should be applied")

-- Windows are translucent by default and the opacity is no setting any more.
assert(ns.DEFAULTS.bgOpacity == nil and ns.db.bgOpacity == nil, "the window opacity is fixed")
assert(ns.Data.SLOT_SPACING == 3, "slots are 3 px apart")

-- Only main windows (with the dark seam) cast the small outer shadow; popups go without.
assert(win._shadow == nil, "a popup background must not get the outer shadow")
ns.Theme.CreateWindowSeam(win)
assert(win._shadow and #win._shadow == 8, "main windows should get an outer shadow")

-- Painted widgets are recolored when the theme changes.
local tex = c.env.UIParent:CreateTexture()
ns.Theme.Paint(tex, "bar", 0.9)
local br, bg, bb = ns.Theme.Role("bar")
ns.Theme.SetTheme("dark")
assert(ns.db.theme == "dark", "SetTheme should persist the theme id")
local mr, mg, mb = ns.Theme.Role("bar")
assert(mr ~= br or mg ~= bg or mb ~= bb, "dark theme should change the bar color")
local acc = ns.Theme.Accent()
assert(math.abs(acc - 0.047) < 0.001, "accent should follow the dark theme")

ns.Theme.SetTheme("does-not-exist")
assert(ns.db.theme == "dark", "unknown theme ids must be ignored")

-- Every shipped theme defines every role the painters ask for.
for _, id in ipairs(ns.THEME_ORDER) do
    for _, role in ipairs({ "bg", "border", "bar", "field", "btn", "sep", "edge", "edge2", "text", "muted", "dim", "accent" }) do
        assert(ns.THEMES[id][role], id .. " is missing role " .. role)
    end
end

-- Bag bar hiding must not error when Blizzard frames are absent.
ns.db.hideBagSlots = true
ns.BagBar.Apply()
ns.db.hideBagSlots = false
ns.BagBar.Apply()

-- Custom window background overrides the theme, and clearing it restores the theme color.
ns.db.bgCustom = "ff0000"
assert(ns.Theme.Role("bg") == 1, "custom background should override the theme")
ns.db.bgCustom = nil
assert(ns.Theme.Role("bg") ~= 1, "clearing the override should restore the theme background")

print("08 ok")
