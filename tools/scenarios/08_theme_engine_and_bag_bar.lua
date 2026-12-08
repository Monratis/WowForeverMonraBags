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
assert(win._vignette and win._vignette[1]:IsShown(), "window edges should be shaded by default")
ns.db.windowTexture, ns.db.windowVignette = "none", false
ns.Theme.ApplyWindowBackground(win, 95)
assert(not win._backdrop:IsShown(), "the none texture must hide the backdrop")
assert(not win._vignette[1]:IsShown(), "turning the vignette off must hide it")
ns.db.windowTexture, ns.db.windowVignette = "rock", true

-- Profiles saved on the previous default theme move to Rustic once; other choices stay.
assert(ns.db.settingsRev >= 3, "settings revision 3 should be applied")

-- Windows are translucent by default: the old default opacity follows, a picked value stays.
assert(ns.db.bgOpacity == ns.DEFAULTS.bgOpacity and ns.DEFAULTS.bgOpacity < 95, "new profiles get the translucent default")
local newOpacity = ns.DEFAULTS.bgOpacity
for _, case in ipairs({ { 95, newOpacity }, { 0.95, newOpacity }, { 80, newOpacity }, { 70, 70 }, { 100, 100 } }) do
    local old = Wow.new({ items = {}, charDB = { settingsRev = 3, bgOpacity = case[1] } })
    old.load(".")
    assert(old.ns.db.bgOpacity == case[2], "saved opacity " .. case[1] .. " should become " .. case[2])
end
-- Rev 6: tighter rows and a more see-through window; only the old defaults (4, 80) follow.
assert(ns.db.slotSpacing == 3 and ns.DEFAULTS.slotSpacing == 3, "new profiles get spacing 3")
assert(ns.DEFAULTS.bgOpacity == 60, "new profiles get opacity 60")
for _, case in ipairs({ { 4, 80, 3, 60 }, { 6, 90, 6, 90 }, { 2, 75, 2, 75 } }) do
    local old = Wow.new({ items = {}, charDB = { settingsRev = 5, slotSpacing = case[1], bgOpacity = case[2] } })
    old.load(".")
    assert(old.ns.db.slotSpacing == case[3], "saved spacing " .. case[1] .. " should become " .. case[3])
    assert(old.ns.db.bgOpacity == case[4], "saved opacity " .. case[2] .. " should become " .. case[4])
    assert(old.ns.db.settingsRev >= 6, "settings revision 6 should be applied")
end
local keptRev6 = Wow.new({ items = {}, charDB = { settingsRev = 6, slotSpacing = 4, bgOpacity = 80 } })
keptRev6.load(".")
assert(keptRev6.ns.db.slotSpacing == 4 and keptRev6.ns.db.bgOpacity == 80, "values picked after rev 6 must stay")
local kept = Wow.new({ items = {}, charDB = { settingsRev = 4, bgOpacity = 95 } })
kept.load(".")
assert(kept.ns.db.bgOpacity == 95, "an opacity picked after the migration must stay")

-- The window texture shows more by default: the old default 50 follows, a picked value stays.
for _, case in ipairs({ { 50, ns.DEFAULTS.textureStrength }, { 30, 30 } }) do
    local old = Wow.new({ items = {}, charDB = { settingsRev = 4, textureStrength = case[1] } })
    old.load(".")
    assert(old.ns.db.textureStrength == case[2], "saved texture strength " .. case[1] .. " should become " .. case[2])
end
local keptTex = Wow.new({ items = {}, charDB = { settingsRev = 5, textureStrength = 50 } })
keptTex.load(".")
assert(keptTex.ns.db.textureStrength == 50, "a texture strength picked after the migration must stay")

-- Only main windows (with the dark seam) cast the small outer shadow; popups go without.
assert(win._shadow == nil, "a popup background must not get the outer shadow")
ns.Theme.CreateWindowSeam(win)
assert(win._shadow and #win._shadow == 8, "main windows should get an outer shadow")

-- Painted widgets are recolored when the theme changes.
local tex = c.env.UIParent:CreateTexture()
ns.Theme.Paint(tex, "bar", 0.9)
local br, bg, bb = ns.Theme.Role("bar")
ns.Theme.SetTheme("midnight")
assert(ns.db.theme == "midnight", "SetTheme should persist the theme id")
local mr, mg, mb = ns.Theme.Role("bar")
assert(mr ~= br or mg ~= bg or mb ~= bb, "midnight theme should change the bar color")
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
