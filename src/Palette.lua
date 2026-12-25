-- MonraUIBags: theme palettes (painted Monra Bag System default plus a flat Dark theme).
local _, ns = ...

local COLORS = {
    bg = { 0.04, 0.04, 0.05 },
    panel = { 0.07, 0.07, 0.09 },
    slotBg = { 0.09, 0.10, 0.12 },
    border = { 0.16, 0.16, 0.19 },
    slotBorder = { 0.25, 0.25, 0.28 },
    text = { 0.94, 0.94, 0.96 },
    muted = { 0.65, 0.65, 0.69 },
    dim = { 0.45, 0.45, 0.49 },
    emerald = { 0.047, 0.824, 0.624 }, -- #0cd29f
    gold = { 1.0, 0.80, 0.25 },
    title = { 1.0, 0.82, 0.0 },
    good = { 0.30, 0.92, 0.45 },
    bad = { 1.0, 0.36, 0.32 },
    caution = { 1.0, 0.82, 0.30 },
    brand = { 0.047, 0.824, 0.624 },
    quest = { 1.0, 0.82, 0.0 },
}

local function HexOf(c)
    return string.format("%02x%02x%02x",
        math.floor((c[1] or 0) * 255 + 0.5),
        math.floor((c[2] or 0) * 255 + 0.5),
        math.floor((c[3] or 0) * 255 + 0.5))
end

local CODES = {}
for name, c in pairs(COLORS) do
    CODES[name] = "|cff" .. HexOf(c)
end

local function RGB(name)
    local c = COLORS[name]
    if not c then return 1, 1, 1 end
    return c[1], c[2], c[3]
end

-- Theme roles: bg/border = window, bar = header/footer/sidebar, field = inputs,
-- btn = buttons, sep = divider lines, edge/edge2 = neutral borders, text/muted/dim = text.
-- barAlpha (optional) thins the bars so a textured backdrop shows through them.
-- metal / ribbon (optional) tint the crest rings and their parchment ribbons; without them the
-- game's own gold and parchment show untouched. Caption ink on the ribbons is the border color.
-- textureGain (optional) scales the window texture's opacity, so a flat theme keeps its near-black look.
-- backdrop names the window texture (ns.BACKDROPS).
-- warmBackdrop keeps the window texture's own warm colors; other themes tint it with their background.
local THEME_ORDER = { "rustic", "dark" }
local THEMES = {
    -- Default: warm worn-leather browns with WoW gold, made to sit on a textured backdrop.
    rustic = {
        bg = { 0.13, 0.095, 0.065 }, border = { 0.05, 0.04, 0.03 }, bar = { 0.05, 0.038, 0.028 },
        field = { 0.035, 0.028, 0.022 }, btn = { 0.17, 0.13, 0.09 }, sep = { 0.45, 0.35, 0.22 },
        edge = { 0.46, 0.37, 0.25 }, edge2 = { 0.58, 0.47, 0.31 }, text = { 0.97, 0.93, 0.84 },
        muted = { 0.82, 0.75, 0.63 }, dim = { 0.58, 0.52, 0.43 }, accent = { 1.0, 0.78, 0.26 },
        barAlpha = 0.55, warmBackdrop = true, backdrop = "rock",
    },
    dark = {
        bg = { 0.04, 0.04, 0.05 }, border = { 0.16, 0.16, 0.19 }, bar = { 0.055, 0.065, 0.085 },
        field = { 0.04, 0.05, 0.06 }, btn = { 0.12, 0.14, 0.18 }, sep = { 0.27, 0.30, 0.35 },
        edge = { 0.34, 0.37, 0.43 }, edge2 = { 0.42, 0.46, 0.54 }, text = { 0.94, 0.96, 0.98 },
        muted = { 0.72, 0.76, 0.82 }, dim = { 0.50, 0.53, 0.58 }, accent = COLORS.emerald,
        metal = { 0.82, 0.85, 0.90 }, ribbon = { 0.80, 0.83, 0.88 }, textureGain = 0.6, backdrop = "rock",
    },
}

-- Window backdrop: the game's own tiling texture, so the windows look like part of WoW.
-- It lies over the theme background color; `gain` is its opacity at full strength and `warm`
-- tints grey stone toward the leather browns so it keeps its grain without turning cold.
local BACKDROPS = {
    rock = { file = "Interface\\FrameGeneral\\UI-Background-Rock", gain = 0.9, warm = true },
    -- the brush strokes of Monra UI's windows: one picture over the window, neutral grey
    canvas = { file = "Interface\\AddOns\\MonraUIBags\\media\\paint.tga", stretch = true,
        tint = { 0.42, 0.42, 0.44 }, alpha = 0.5 },
}
local BACKDROP_WARM = { 1, 0.86, 0.66 }
-- How strongly the window texture shows over the background color (0-1).
local TEXTURE_STRENGTH = 0.8

-- Ornate window titles; Morpheus has only Latin glyphs, other scripts fall back per alphabet.
local TITLE_FONT = "Fonts\\MORPHEUS.TTF"

local function ParseHex(hex)
    if type(hex) ~= "string" or not hex:match("^%x%x%x%x%x%x$") then
        return nil
    end
    return tonumber(hex:sub(1, 2), 16) / 255,
        tonumber(hex:sub(3, 4), 16) / 255,
        tonumber(hex:sub(5, 6), 16) / 255
end

ns.COLORS, ns.CODES, ns.RGB, ns.HexOf = COLORS, CODES, RGB, HexOf
ns.ParseHex = ParseHex
ns.THEMES, ns.THEME_ORDER = THEMES, THEME_ORDER
ns.BACKDROPS, ns.BACKDROP_WARM, ns.TITLE_FONT = BACKDROPS, BACKDROP_WARM, TITLE_FONT
ns.TEXTURE_STRENGTH = TEXTURE_STRENGTH
