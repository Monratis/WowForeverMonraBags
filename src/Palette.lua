-- MonraBagSystem: Dark flat palette and accent presets.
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
local THEME_ORDER = { "dark", "midnight", "graphite", "forest", "crimson", "violet" }
local THEMES = {
    dark = {
        bg = { 0.04, 0.04, 0.05 }, border = { 0.16, 0.16, 0.19 }, bar = { 0.055, 0.065, 0.085 },
        field = { 0.04, 0.05, 0.06 }, btn = { 0.12, 0.14, 0.18 }, sep = { 0.20, 0.22, 0.26 },
        edge = { 0.24, 0.26, 0.30 }, edge2 = { 0.28, 0.30, 0.36 }, text = { 0.94, 0.96, 0.98 },
        muted = { 0.72, 0.76, 0.82 }, dim = { 0.50, 0.53, 0.58 }, accent = COLORS.emerald,
    },
    midnight = {
        bg = { 0.03, 0.04, 0.08 }, border = { 0.12, 0.17, 0.30 }, bar = { 0.05, 0.07, 0.13 },
        field = { 0.03, 0.05, 0.10 }, btn = { 0.09, 0.13, 0.24 }, sep = { 0.14, 0.20, 0.34 },
        edge = { 0.18, 0.25, 0.42 }, edge2 = { 0.22, 0.30, 0.48 }, text = { 0.92, 0.95, 1.00 },
        muted = { 0.66, 0.74, 0.90 }, dim = { 0.42, 0.50, 0.68 }, accent = { 0.35, 0.70, 1.0 },
    },
    graphite = {
        bg = { 0.10, 0.10, 0.11 }, border = { 0.22, 0.22, 0.24 }, bar = { 0.14, 0.14, 0.15 },
        field = { 0.09, 0.09, 0.10 }, btn = { 0.20, 0.20, 0.22 }, sep = { 0.28, 0.28, 0.30 },
        edge = { 0.34, 0.34, 0.36 }, edge2 = { 0.40, 0.40, 0.43 }, text = { 0.95, 0.95, 0.96 },
        muted = { 0.72, 0.72, 0.75 }, dim = { 0.50, 0.50, 0.53 }, accent = { 0.84, 0.86, 0.90 },
    },
    forest = {
        bg = { 0.03, 0.05, 0.04 }, border = { 0.13, 0.24, 0.19 }, bar = { 0.05, 0.09, 0.07 },
        field = { 0.03, 0.06, 0.05 }, btn = { 0.09, 0.17, 0.13 }, sep = { 0.15, 0.27, 0.21 },
        edge = { 0.20, 0.35, 0.28 }, edge2 = { 0.25, 0.42, 0.33 }, text = { 0.94, 1.00, 0.96 },
        muted = { 0.68, 0.85, 0.75 }, dim = { 0.45, 0.60, 0.52 }, accent = { 0.35, 0.90, 0.45 },
    },
    crimson = {
        bg = { 0.06, 0.03, 0.03 }, border = { 0.26, 0.12, 0.13 }, bar = { 0.10, 0.05, 0.06 },
        field = { 0.05, 0.03, 0.03 }, btn = { 0.20, 0.09, 0.10 }, sep = { 0.30, 0.15, 0.16 },
        edge = { 0.38, 0.20, 0.22 }, edge2 = { 0.46, 0.26, 0.28 }, text = { 1.00, 0.95, 0.95 },
        muted = { 0.85, 0.68, 0.68 }, dim = { 0.60, 0.45, 0.46 }, accent = { 1.0, 0.42, 0.36 },
    },
    violet = {
        bg = { 0.05, 0.03, 0.07 }, border = { 0.20, 0.14, 0.30 }, bar = { 0.09, 0.06, 0.13 },
        field = { 0.05, 0.03, 0.08 }, btn = { 0.16, 0.11, 0.24 }, sep = { 0.24, 0.17, 0.35 },
        edge = { 0.30, 0.22, 0.44 }, edge2 = { 0.36, 0.27, 0.52 }, text = { 0.96, 0.94, 1.00 },
        muted = { 0.78, 0.70, 0.92 }, dim = { 0.55, 0.47, 0.68 }, accent = { 0.72, 0.52, 1.0 },
    },
}

local ACCENTS = {
    { id = "theme" },
    { id = "emerald", rgb = COLORS.emerald },
    { id = "gold", rgb = COLORS.gold },
    { id = "ui" },
    { id = "blue", rgb = { 0.35, 0.70, 1.0 } },
    { id = "green", rgb = { 0.35, 0.90, 0.45 } },
    { id = "purple", rgb = { 0.72, 0.52, 1.0 } },
    { id = "red", rgb = { 1.0, 0.42, 0.36 } },
    { id = "silver", rgb = { 0.84, 0.86, 0.90 } },
    -- Follow a companion addon's accent; listed only while that addon is loaded (`requires` = its API global).
    { id = "qtp", requires = "QuestTrackerProAPI" },
    { id = "wwt", requires = "WhoWonThatAPI" },
    { id = "custom" },
}

local function ParseHex(hex)
    if type(hex) ~= "string" or not hex:match("^%x%x%x%x%x%x$") then
        return nil
    end
    return tonumber(hex:sub(1, 2), 16) / 255,
        tonumber(hex:sub(3, 4), 16) / 255,
        tonumber(hex:sub(5, 6), 16) / 255
end

ns.COLORS, ns.CODES, ns.RGB, ns.HexOf = COLORS, CODES, RGB, HexOf
ns.ACCENTS, ns.ParseHex = ACCENTS, ParseHex
ns.THEMES, ns.THEME_ORDER = THEMES, THEME_ORDER
