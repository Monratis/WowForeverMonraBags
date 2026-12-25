local Wow = require("wow")

-- Scenario 26: player colors on top of the theme (bars, borders, text, background) and the crest
-- rings and ribbons following the theme or a picked color.
local c = Wow.new({ faction = "Horde" })
c.load(".")
local ns = c.ns
local Theme = ns.Theme

ns.BagWindow.Show()
local bf = ns.BagWindow.GetFrame()
local hdr
for _, f in ipairs(c.frames) do
    if f.UpdateEmblems and f:GetParent() == bf then hdr = f end
end
assert(hdr, "The bag window header must carry crests")
local crest = hdr._factionCrest
local ring, ribbon, caption = crest._ring, crest._ribbon, crest._caption

local function Near(a, b) return math.abs(a - b) < 0.01 end
local function NearRGB(t, r, g, b) return Near(t[1], r) and Near(t[2], g) and Near(t[3], b) end

-- 1. Rustic keeps the game's own gold ring and parchment ribbon, untinted.
assert(ns.db.theme == "rustic", "Rustic is the default theme")
assert(ring._desat ~= true and NearRGB(ring._vcolor, 1, 1, 1), "Rustic ring keeps the game's gold")
assert(ribbon._desat ~= true and NearRGB(ribbon._vcolor, 1, 1, 1), "Rustic ribbon keeps the parchment")

-- 2. Another theme tints the rings and ribbons with its own colors.
Theme.SetTheme("dark")
local m = ns.THEMES.dark
assert(ring._desat == true and NearRGB(ring._vcolor, m.metal[1], m.metal[2], m.metal[3]), "Dark ring color expected")
assert(ribbon._desat == true and NearRGB(ribbon._vcolor, m.ribbon[1], m.ribbon[2], m.ribbon[3]), "Dark ribbon color expected")
assert(caption._tcolor[1] < 0.2, "Caption on the silver Dark ribbon is dark text, white would be only 3:1 on it")

-- 3. Picked colors win over the theme, and the roles drawn from them follow.
Theme.SetPartColor("metal", "ff0000")
Theme.SetPartColor("ribbon", "ffffff")
Theme.SetPartColor("bar", "804020")
Theme.SetPartColor("text", "ffffff")
Theme.SetPartColor("bg", "102030")
Theme.Restyle()
assert(NearRGB(ring._vcolor, 1, 0, 0), "Picked ring color must show")
assert(NearRGB(ribbon._vcolor, 1, 1, 1) and ribbon._desat == true, "Picked ribbon color must show")
assert(caption._tcolor[1] < 0.2, "Caption on a very light ribbon is dark text, white would vanish on it")
Theme.SetPartColor("ribbon", "404040")
Theme.Restyle()
assert(NearRGB(caption._tcolor, 0.8 + 0.2 * 0x40 / 255, 0.8 + 0.2 * 0x40 / 255, 0.8 + 0.2 * 0x40 / 255)
    and caption._tcolor[1] > 0.8, "Caption on a tinted dark ribbon is light text")
local br, bg, bb = Theme.Role("bar")
assert(Near(br, 0x80 / 255) and Near(bg, 0x40 / 255) and Near(bb, 0x20 / 255), "Picked bar color expected")
local fr = Theme.Role("field")
assert(fr < br, "Search field is a darker shade of the bar color")
local tr = Theme.Role("text")
local mr = Theme.Role("muted")
assert(Near(tr, 1) and mr < tr, "Muted text is a dimmer shade of the picked text color")
assert(Near((Theme.Role("bg")), 0x10 / 255), "Picked window background expected")
assert(Theme.HasPickedColors(), "Picked colors are remembered")
local pr = Theme.PartColor("metal")
assert(Near(pr, 1), "The picker starts from the color shown now")

-- 4. Reset goes back to the theme for every part.
Theme.ResetPartColors()
Theme.Restyle()
assert(not Theme.HasPickedColors(), "Reset forgets every picked color")
assert(NearRGB(ring._vcolor, m.metal[1], m.metal[2], m.metal[3]), "Ring back to the theme color")
br = Theme.Role("bar")
assert(Near(br, m.bar[1]), "Bar back to the theme color")
Theme.SetTheme("rustic")
assert(ring._desat ~= true and NearRGB(ring._vcolor, 1, 1, 1), "Back on Rustic the ring is gold again")
local border = ns.THEMES.rustic.border
assert(NearRGB(caption._tcolor, border[1], border[2], border[3]), "Back on Rustic the caption is dark ink again")

-- 4b. Roles stay legible whatever was picked: text is pushed toward black or white until it holds
-- its contrast with the picked background, and edges never melt into it.
Theme.SetPartColor("bg", "f2f2f2")
Theme.SetPartColor("text", "f4f4f4")
Theme.SetPartColor("edge", "f0f0f0")
local function Ratio(role)
    local rr, rg, rb = Theme.Role(role)
    local ar = 0.97 -- the opacity of the window body
    local r0, g0, b0 = Theme.Role("bg")
    return Theme.Contrast(rr, rg, rb, r0 * ar, g0 * ar, b0 * ar)
end
assert(Ratio("text") >= 4.5, "Light text on a light background is darkened to 4.5:1")
assert(Ratio("muted") >= 3.5, "Muted text keeps 3.5:1")
assert(Ratio("edge") >= 1.6, "A light edge on a light background stays visible")
Theme.SetPartColor("bg", "000000")
Theme.SetPartColor("text", "101010")
assert(Ratio("text") >= 4.5, "Dark text on a black background is lightened to 4.5:1")
local ir = Theme.InkOn(0.05, 0.05, 0.05)
assert(ir == 1, "White mark on a dark accent")
assert(Theme.InkOn(0.9, 0.9, 0.9) < 0.1, "Dark mark on a light accent")
Theme.ResetPartColors()
Theme.Restyle()
local dr = Theme.Role("text")
assert(Near(dr, ns.THEMES.rustic.text[1]), "Without picks the theme's text color is untouched")

-- 5. Settings > Colors: one button per part, the accent and a reset.
local colorsPage
for _, sub in ipairs(c.settingsSubCats) do
    if sub._name == ns.L("colors_page_title") then colorsPage = sub end
end
assert(colorsPage and colorsPage._parent == c.settingsCats[1], "Colors subpage registered")
assert(colorsPage._inits and #colorsPage._inits == 1 + 6 + 1, "Custom colors page: a header, a button per part and the reset")
print("26 ok")
