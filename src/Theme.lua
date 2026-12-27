-- MonraUIBags: themes, textured window backdrops, the theme accent, optional UI integration, and CJK/Cyrillic font support.
local _, ns = ...

local ParseHex = ns.ParseHex
local THEMES = ns.THEMES
local BACKDROPS, BACKDROP_WARM, TITLE_FONT = ns.BACKDROPS, ns.BACKDROP_WARM, ns.TITLE_FONT
local SetInsetBorderColor = ns.SetInsetBorderColor

local DEFAULT_FONT = "Fonts\\FRIZQT__.TTF"
local ALPHABETS = { "roman", "russian", "korean", "simplifiedchinese", "traditionalchinese" }
local FALLBACK_GLYPHS = {
    russian = "Fonts\\FRIZQT___CYR.TTF",
    korean = "Fonts\\2002.TTF",
    simplifiedchinese = "Fonts\\ARKai_T.ttf",
    traditionalchinese = "Fonts\\bLEI00D.TTF",
}
local CLIENT_CJK = ({
    koKR = "korean",
    zhCN = "simplifiedchinese",
    zhTW = "traditionalchinese",
})[GetLocale and GetLocale() or ""]
-- Without font families a Latin-only title face would leave these clients with missing glyphs.
local CLIENT_NON_LATIN = CLIENT_CJK ~= nil or (GetLocale and GetLocale() == "ruRU")

local families = {}
local familySet = setmetatable({}, { __mode = "k" })
local loadedPaths = {}
local familySeq = 0
local fontProbe
local euiSkin
local restyleHooks = {}
local restyling = false
-- How opaque the window body is: nearly solid, so text behind the window does not read through the items.
local WINDOW_OPACITY = 0.97

-- Everything painted through Paint*/ or SetFont is remembered here so a theme/font switch re-applies it.
local painted = setmetatable({}, { __mode = "k" })
local styledFonts = setmetatable({}, { __mode = "k" })
local Repaint

local function RunRestyleHooks()
    if restyling then return end
    restyling = true
    Repaint()
    for _, h in ipairs(restyleHooks) do
        local ok, err = pcall(h.fn)
        if not ok and geterrorhandler then
            geterrorhandler()(err)
        end
    end
    restyling = false
end

if type(EllesmereUI) == "table" and type(EllesmereUI.RegisterSkin) == "function" then
    pcall(EllesmereUI.RegisterSkin, "MonraUIBags", function(S)
        euiSkin = S
        if type(S.OnLooksChanged) == "function" then
            pcall(S.OnLooksChanged, RunRestyleHooks)
        end
        RunRestyleHooks()
    end)
end

local function ElvEngine()
    local registry = _G.ElvUI
    local E = type(registry) == "table" and registry[1]
    return type(E) == "table" and E or nil
end

local function TukEngine()
    local registry = _G.Tukui
    local T = type(registry) == "table" and registry[1]
    if type(T) ~= "table" then return nil end
    return T, type(registry[2]) == "table" and registry[2] or nil
end

local function Kind()
    if euiSkin and (type(euiSkin.IsEnabled) ~= "function" or euiSkin.IsEnabled()) then
        return "eui"
    end
    if ElvEngine() then return "elvui" end
    if TukEngine() then return "tukui" end
    return "standalone"
end

local function CurrentTheme()
    return THEMES[ns.db and ns.db.theme] or THEMES.dark
end

-- Colors the player picked on top of the theme (ns.db.colors, hex strings). One pick recolors a
-- whole part of the window: the roles drawn from it follow at these brightness factors.
-- The window background keeps its own older setting, ns.db.bgCustom.
local COLOR_PARTS = {
    bar = { bar = 1, field = 0.7, btn = 1.45 },
    edge = { edge = 1, edge2 = 1.25, sep = 1.1 },
    text = { text = 1, muted = 0.85, dim = 0.6 },
}
local PART_OF_ROLE = {}
for part, roles in pairs(COLOR_PARTS) do
    for role, factor in pairs(roles) do PART_OF_ROLE[role] = { part = part, factor = factor } end
end
-- Parts with no theme role of their own: the crest rings and their ribbons.
local ORNAMENTS = { metal = true, ribbon = true }
-- A tinted ribbon is darker than the bare parchment, so dark ink would sink into it: its caption
-- is light instead (this much white mixed into the ribbon color), with a dark shadow under it.
local LIGHT_INK_WHITE = 0.8
-- The ribbon art is about this much darker than the tint laid over it (measured on the rendered
-- Dark ribbon); above this luminance of the seen color dark ink reads better than light ink.
local RIBBON_ART_SHADE, DARK_INK_ABOVE = 0.72, 0.18

local function PickedColor(part)
    if part == "bg" then return ParseHex(ns.db and ns.db.bgCustom) end
    local colors = ns.db and ns.db.colors
    return ParseHex(type(colors) == "table" and colors[part] or nil)
end

local function Scaled(r, g, b, factor)
    -- A small lift keeps a lighter shade of black from staying black.
    local lift = factor > 1 and 0.02 or 0
    return math.min(1, r * factor + lift), math.min(1, g * factor + lift), math.min(1, b * factor + lift)
end

local Role -- defined below; Legible reads the background through it

-- WCAG relative luminance and contrast ratio of sRGB colors (0-1 channels).
local function Luminance(r, g, b)
    local function lin(c)
        return c <= 0.03928 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4
    end
    return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
end

local function Contrast(r1, g1, b1, r2, g2, b2)
    local a, b = Luminance(r1, g1, b1), Luminance(r2, g2, b2)
    if a < b then a, b = b, a end
    return (a + 0.05) / (b + 0.05)
end

-- Black or white, whichever reads better on the given color (for marks and captions drawn on it).
local function InkOn(r, g, b)
    if Luminance(r, g, b) > 0.179 then return 0.04, 0.05, 0.06 end
    return 1, 1, 1
end

-- Contrast the roles must keep against the window once the player has picked a background, bar,
-- text or edge color; the theme's own colors are never touched. Text must stay readable, edges
-- only visible.
local READABLE = { text = 4.5, muted = 3.5, dim = 2.5, edge = 1.6, edge2 = 2, sep = 1.4 }
local EDGE_ROLES = { edge = true, edge2 = true, sep = true }

-- The background the player really sees: a translucent window lets the (assumed dark) world through.
local function SeenBackground()
    local r, g, b = Role("bg")
    local a = WINDOW_OPACITY
    return r * a, g * a, b * a
end

local function WorstContrast(r, g, b, refs)
    local worst = 99
    for i = 1, #refs, 3 do
        worst = math.min(worst, Contrast(r, g, b, refs[i], refs[i + 1], refs[i + 2]))
    end
    return worst
end

-- Moves a color toward black or white, whichever the background contrasts with more, until it
-- keeps its contrast with the background (and the picked bar, which carries text too).
local function Legible(role, r, g, b)
    local need = READABLE[role]
    if not need then return r, g, b end
    local picked = PickedColor("bg") or PickedColor("text") or PickedColor("bar") or PickedColor("edge")
    if not picked then return r, g, b end
    local refs = { SeenBackground() }
    if not EDGE_ROLES[role] and PickedColor("bar") then
        local br, bg, bb = Role("bar")
        refs[4], refs[5], refs[6] = br, bg, bb
    end
    if WorstContrast(r, g, b, refs) >= need then return r, g, b end
    local tone = Luminance(refs[1], refs[2], refs[3]) > 0.179 and 0 or 1
    for step = 1, 10 do
        local m = step / 10
        local nr, ng, nb = r + (tone - r) * m, g + (tone - g) * m, b + (tone - b) * m
        if m == 1 or WorstContrast(nr, ng, nb, refs) >= need then return nr, ng, nb end
    end
    return tone, tone, tone
end

-- r, g, b of a crest ornament ("metal" or "ribbon"), or nil for the game's own untinted art.
local function Ornament(part)
    local r, g, b = PickedColor(part)
    if r then return r, g, b end
    local c = CurrentTheme()[part]
    if c then return c[1], c[2], c[3] end
    return nil
end

function Role(role)
    if role == "bg" then
        local r, g, b = PickedColor("bg")
        if r then return r, g, b end
    elseif role == "ink" then
        local r, g, b = Ornament("ribbon")
        if r then
            -- The ribbon art shades the tint darker, so judge the color the player really sees:
            -- a light or silver ribbon gets dark ink, a dark one light ink.
            if Luminance(r * RIBBON_ART_SHADE, g * RIBBON_ART_SHADE, b * RIBBON_ART_SHADE) > DARK_INK_ABOVE then
                return 0.07, 0.08, 0.10
            end
            local w = LIGHT_INK_WHITE
            return w + (1 - w) * r, w + (1 - w) * g, w + (1 - w) * b
        end
        role = "border"
    elseif PART_OF_ROLE[role] then
        local from = PART_OF_ROLE[role]
        local r, g, b = PickedColor(from.part)
        if r then return Legible(role, Scaled(r, g, b, from.factor)) end
    end
    local c = CurrentTheme()[role] or THEMES.dark[role]
    return Legible(role, c[1], c[2], c[3])
end

-- The color the player sees for a part right now (picked or from the theme), for the color picker.
local function PartColor(part)
    if ORNAMENTS[part] then
        local r, g, b = Ornament(part)
        if r then return r, g, b end
        return 1, 0.82, 0.45 -- the game's gold and parchment, roughly
    end
    return Role(part)
end

local function SetPartColor(part, hex)
    if not ns.db then return end
    if part == "bg" then
        ns.db.bgCustom = hex
        return
    end
    if type(ns.db.colors) ~= "table" then ns.db.colors = {} end
    ns.db.colors[part] = hex
end

local function HasPickedColors()
    local colors = ns.db and ns.db.colors
    return (ns.db and ns.db.bgCustom ~= nil) or (type(colors) == "table" and next(colors) ~= nil)
end

-- Back to the theme's own colors for every part.
local function ResetPartColors()
    if not ns.db then return end
    ns.db.bgCustom = nil
    ns.db.colors = nil
end

local function Accent()
    return Role("accent")
end

local function FontInfo()
    local kind = Kind()
    if kind == "eui" and type(euiSkin.GetFont) == "function" then
        local ok, path, flags = pcall(euiSkin.GetFont)
        if ok and type(path) == "string" and path ~= "" then
            return path, type(flags) == "string" and flags or ""
        end
    elseif type(EllesmereUI) == "table" and type(EllesmereUI.GetFontPath) == "function" then
        local ok, path = pcall(EllesmereUI.GetFontPath, "bags")
        local ok2, flags = pcall(EllesmereUI.GetFontOutlineFlag or function() return "" end, "bags")
        if ok and type(path) == "string" and path ~= "" then
            return path, (ok2 and type(flags) == "string" and flags) or ""
        end
    elseif kind == "elvui" then
        local E = ElvEngine()
        local path = type(E.media) == "table" and E.media.normFont
        if type(path) == "string" and path ~= "" then
            return path, ""
        end
    elseif kind == "tukui" then
        local _, C = TukEngine()
        local path = C and type(C.Medias) == "table" and C.Medias.Font
        if type(path) == "string" and path ~= "" then
            return path, ""
        end
    end
    return (type(STANDARD_TEXT_FONT) == "string" and STANDARD_TEXT_FONT) or DEFAULT_FONT, ""
end

local function FallbackFont()
    return (type(STANDARD_TEXT_FONT) == "string" and STANDARD_TEXT_FONT) or DEFAULT_FONT
end

local function FontPathLoads(path)
    if type(path) ~= "string" or path == "" then return false end
    if loadedPaths[path] then return true end
    if not CreateFrame then loadedPaths[path] = true; return true end
    if not fontProbe then
        local holder = CreateFrame("Frame")
        if holder and holder.Hide then holder:Hide() end
        fontProbe = holder and holder:CreateFontString()
    end
    if not (fontProbe and fontProbe.SetFont and fontProbe.GetFont) then
        loadedPaths[path] = true
        return true
    end
    local ok, loaded = pcall(fontProbe.SetFont, fontProbe, path, 12, "")
    local valid = ok and loaded ~= false and fontProbe:GetFont() ~= nil
    if valid then loadedPaths[path] = true end
    return valid
end

local function BuildFamilyMembers(path, size, flags, fileKey)
    local members = {}
    for _, alpha in ipairs(ALPHABETS) do
        local face = path
        if alpha == "russian" then
            face = FALLBACK_GLYPHS.russian
        elseif alpha ~= "roman" then
            face = (alpha == CLIENT_CJK and FallbackFont()) or FALLBACK_GLYPHS[alpha] or path
        end
        local entry = { alphabet = alpha, height = size, flags = flags }
        entry[fileKey] = face
        members[#members + 1] = entry
    end
    return members
end

local function GetFontFamily(path, size, flags)
    local create = type(CreateFontFamily) == "function" and CreateFontFamily or nil
    if not create then return nil end
    if not FontPathLoads(path) then path = FallbackFont() end
    size = math.max(1, math.floor((size or 12) * 4 + 0.5) / 4)
    flags = type(flags) == "string" and flags or ""
    local byPath = families[path]
    if not byPath then byPath = {}; families[path] = byPath end
    local byFlags = byPath[flags]
    if not byFlags then byFlags = {}; byPath[flags] = byFlags end
    local font = byFlags[size]
    if font then return font end
    -- Blizzard FontDocumentation uses `file`, while some client builds use `font`.
    for _, key in ipairs({ "file", "font" }) do
        familySeq = familySeq + 1
        local ok, fam = pcall(create, "MonraBagFont_" .. familySeq, BuildFamilyMembers(path, size, flags, key))
        if ok and fam then
            byFlags[size] = fam
            familySet[fam] = true
            return fam
        end
    end
    return nil
end

local function TitleFontPath()
    if CLIENT_NON_LATIN and type(CreateFontFamily) ~= "function" then return nil end
    return TITLE_FONT
end

local function ApplyFont(obj, size, flagsOverride, isTitle)
    if not obj then return obj end
    local path, flags = FontInfo()
    flags = flagsOverride or flags or ""
    if isTitle then path = TitleFontPath() or path end
    local fam = GetFontFamily(path, size, flags)
    if fam and obj.SetFontObject then
        -- A font object brings its own (centred) alignment: keep the one the label already had,
        -- or a theme change would re-centre every left-aligned label.
        local jh = obj.GetJustifyH and obj:GetJustifyH()
        local jv = obj.GetJustifyV and obj:GetJustifyV()
        obj:SetFontObject(fam)
        if jh and obj.SetJustifyH then obj:SetJustifyH(jh) end
        if jv and obj.SetJustifyV then obj:SetJustifyV(jv) end
    elseif obj.SetFont then
        if not FontPathLoads(path) then path = FallbackFont() end
        pcall(obj.SetFont, obj, path, size or 12, flags)
    end
    if obj.SetShadowOffset and not flags:find("OUTLINE", 1, true) then
        pcall(obj.SetShadowOffset, obj, 1, -1)
        if obj.SetShadowColor then pcall(obj.SetShadowColor, obj, 0, 0, 0, 0.8) end
    end
    return obj
end

-- Slot buttons are styled on every refresh, so their remembered entries are reused rather than rebuilt.
local function SetFont(obj, size, flagsOverride, isTitle)
    if not obj then return obj end
    local f = styledFonts[obj]
    if f then
        f.size, f.flags, f.title = size, flagsOverride, isTitle
    else
        styledFonts[obj] = { size = size, flags = flagsOverride, title = isTitle }
    end
    return ApplyFont(obj, size, flagsOverride, isTitle)
end

-- Window titles: the ornate title face when enabled, otherwise the normal UI font.
local function SetTitleFont(obj, size)
    return SetFont(obj, size, "", true)
end

-- Callers pass either a 0-1 fraction or a 0-100 percentage; nil uses the bag windows' own opacity.
local function NormalizeOpacity(value)
    if type(value) ~= "number" then value = WINDOW_OPACITY end
    if value > 1 then value = value / 100 end
    return math.max(0.1, math.min(1, value))
end

-- Darkened window edges: four gradients from the rim inwards (corners darken twice, like a lens).
local WHITE8X8 = "Interface\\Buttons\\WHITE8X8"
local TEX_ARROW_LEFT = "Interface\\AddOns\\MonraUIBags\\media\\arrow-left"
local TEX_ARROW_DOWN = "Interface\\AddOns\\MonraUIBags\\media\\arrow-down"
local TEX_SHADOW_CORNER = "Interface\\AddOns\\MonraUIBags\\media\\shadow-corner"
local VIGNETTE_PX, VIGNETTE_ALPHA, TOP_LIGHT_ALPHA = 42, 0.45, 0.08
local VIGNETTE_SIDES = {
    { "TOPLEFT", "TOPRIGHT", "VERTICAL", false },
    { "BOTTOMLEFT", "BOTTOMRIGHT", "VERTICAL", true },
    { "TOPLEFT", "BOTTOMLEFT", "HORIZONTAL", true },
    { "TOPRIGHT", "BOTTOMRIGHT", "HORIZONTAL", false },
}

-- How much of the window background's hue a grey backdrop takes (the rest stays neutral grey).
local BACKDROP_HUE = 0.6

-- r, g, b for a backdrop turned grey and tinted with the window background's hue, or nil when it
-- keeps its own colors: the warm Rustic look, unless the player picked a background color.
local function BackdropTint()
    if not PickedColor("bg") and CurrentTheme().warmBackdrop then return nil end
    local r, g, b = Role("bg")
    local top = math.max(r, g, b, 0.001)
    -- The hue at full brightness, so a dark background still tints the texture visibly.
    return 1 - BACKDROP_HUE + BACKDROP_HUE * r / top, 1 - BACKDROP_HUE + BACKDROP_HUE * g / top,
        1 - BACKDROP_HUE + BACKDROP_HUE * b / top
end

-- SetGradient's first color is the bottom (vertical) or left (horizontal) end.
local function SetEdgeGradient(tex, orient, darkAtMin, r, g, b, alpha)
    local clear, dark = CreateColor(r, g, b, 0), CreateColor(r, g, b, alpha)
    if darkAtMin then
        tex:SetGradient(orient, dark, clear)
    else
        tex:SetGradient(orient, clear, dark)
    end
end

local function CreateVignette(frame)
    local edges = {}
    for i, side in ipairs(VIGNETTE_SIDES) do
        local p1, p2, orient = side[1], side[2], side[3]
        local tex = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
        tex:SetTexture(WHITE8X8)
        tex:SetPoint(p1, frame, p1, 0, 0)
        tex:SetPoint(p2, frame, p2, 0, 0)
        if orient == "VERTICAL" then tex:SetHeight(VIGNETTE_PX) else tex:SetWidth(VIGNETTE_PX) end
        tex._side = side
        edges[i] = tex
    end
    -- A faint warm light over the upper half, as if the window were lit from above.
    local light = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
    light:SetTexture(WHITE8X8)
    light:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    light:SetPoint("BOTTOMRIGHT", frame, "RIGHT", 0, 0)
    edges[#edges + 1] = light
    return edges
end

-- The vignette darkens the window body, so it fades together with the background opacity:
-- a translucent window gets a lighter rim instead of an opaque black frame.
local function SetVignette(frame, shown, alpha)
    if type(CreateColor) ~= "function" then return end
    if shown and not frame._vignette then
        frame._vignette = CreateVignette(frame)
    end
    for _, tex in ipairs(frame._vignette or {}) do
        local side = tex._side
        if side then
            SetEdgeGradient(tex, side[3], side[4], 0, 0, 0, VIGNETTE_ALPHA * alpha)
        else
            -- Warm on Rustic; otherwise the same hue the window texture takes.
            local r, g, b = BackdropTint()
            if not r then r, g, b = 1, 0.85, 0.6 end
            SetEdgeGradient(tex, "VERTICAL", false, r, g, b, TOP_LIGHT_ALPHA * alpha)
        end
        tex:SetShown(shown)
    end
end

-- A soft drop shadow just outside the window, so a translucent window still stands off the
-- world behind it. Edges are gradients; the four corners share one radial falloff texture.
local SHADOW_PX, SHADOW_ALPHA = 5, 0.45
local SHADOW_EDGES = {
    { "BOTTOMLEFT", "TOPLEFT", "BOTTOMRIGHT", "TOPRIGHT", "VERTICAL", true },
    { "TOPLEFT", "BOTTOMLEFT", "TOPRIGHT", "BOTTOMRIGHT", "VERTICAL", false },
    { "TOPRIGHT", "TOPLEFT", "BOTTOMRIGHT", "BOTTOMLEFT", "HORIZONTAL", false },
    { "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT", "HORIZONTAL", true },
}
-- corner point, x/y direction away from the window, texcoords (the art's dark point is bottom-right)
local SHADOW_CORNERS = {
    { "TOPLEFT", -1, 1, 0, 1, 0, 1 },
    { "TOPRIGHT", 1, 1, 1, 0, 0, 1 },
    { "BOTTOMLEFT", -1, -1, 0, 1, 1, 0 },
    { "BOTTOMRIGHT", 1, -1, 1, 0, 1, 0 },
}

local function CreateShadow(frame)
    local parts = {}
    for _, e in ipairs(SHADOW_EDGES) do
        local tex = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
        tex:SetTexture(WHITE8X8)
        tex:SetPoint(e[1], frame, e[2], 0, 0)
        tex:SetPoint(e[3], frame, e[4], 0, 0)
        if e[5] == "VERTICAL" then tex:SetHeight(SHADOW_PX) else tex:SetWidth(SHADOW_PX) end
        SetEdgeGradient(tex, e[5], e[6], 0, 0, 0, SHADOW_ALPHA)
        parts[#parts + 1] = tex
    end
    for _, c in ipairs(SHADOW_CORNERS) do
        local tex = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
        tex:SetTexture(TEX_SHADOW_CORNER)
        tex:SetTexCoord(c[4], c[5], c[6], c[7])
        tex:SetSize(SHADOW_PX, SHADOW_PX)
        tex:SetPoint("CENTER", frame, c[1], c[2] * SHADOW_PX / 2, c[3] * SHADOW_PX / 2)
        tex:SetVertexColor(0, 0, 0, SHADOW_ALPHA)
        parts[#parts + 1] = tex
    end
    return parts
end

local function EnsureShadow(frame)
    if frame._shadow or type(CreateColor) ~= "function" then return end
    frame._shadow = CreateShadow(frame)
end

-- The theme's game texture tiled over the flat background color; strength = its opacity.
local function ApplyBackdropTexture(frame, alpha)
    local def = BACKDROPS[CurrentTheme().backdrop]
    local strength = ns.TEXTURE_STRENGTH
    local tex = frame._backdrop
    if not tex then
        tex = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
        tex:SetAllPoints(frame)
        frame._backdrop = tex
    end
    local tile = not def.stretch
    tex:SetTexture(def.file, tile and "REPEAT" or "CLAMP", tile and "REPEAT" or "CLAMP")
    tex:SetHorizTile(tile)
    tex:SetVertTile(tile)
    local r, g, b = BackdropTint()
    tex:SetDesaturated(r ~= nil)
    if not r then
        r, g, b = 1, 1, 1
        if def.warm then r, g, b = BACKDROP_WARM[1], BACKDROP_WARM[2], BACKDROP_WARM[3] end
    end
    tex:SetVertexColor(r, g, b, strength * (def.gain or 1) * (CurrentTheme().textureGain or 1) * alpha)
    if def.tint then
        tex:SetDesaturated(true)
        tex:SetVertexColor(def.tint[1], def.tint[2], def.tint[3], def.alpha)
    end
    tex:Show()
end

-- The Canvas look's main windows: a torn canvas in place of the flat plate, its seam and shadow.
local function DressWindow(frame)
    if not (frame._seamAlpha and ns.Painted) then return end
    local on = ns.Painted.Window(frame)
    -- (never painted: the plain window's own art is left as it was made)
    if not (on or frame._torn) then return end
    frame._bg:SetShown(not on)
    if frame._backdrop and on then frame._backdrop:Hide() end
    for _, list in ipairs({ frame._vignette or {}, frame._shadow or {} }) do
        for _, tex in ipairs(list) do tex:SetAlpha(on and 0 or 1) end
    end
    if on and frame._brdT then
        SetInsetBorderColor(frame, 0, 0, 0, 0)
    end
end

local function ApplyWindowBackground(frame, opacity)
    if not (frame and frame.CreateTexture) then return end
    if not frame._bg then
        local tex = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
        tex:SetAllPoints(frame)
        tex:SetColorTexture(1, 1, 1, 1)
        frame._bg = tex
    end
    local r, g, b = Role("bg")
    local alpha = NormalizeOpacity(opacity)
    if CurrentTheme().canvas then alpha = 1 end
    frame._bg:SetVertexColor(r, g, b, alpha)
    if CurrentTheme().canvas then
        ApplyBackdropTexture(frame, alpha)
        SetVignette(frame, false, alpha)
    else
        ApplyBackdropTexture(frame, alpha)
        SetVignette(frame, true, alpha)
    end
    if frame._brdT then
        r, g, b = Role("border")
        SetInsetBorderColor(frame, r, g, b, frame._seamAlpha or 1)
    end
    DressWindow(frame)
end

-- Main windows get no bright frame line: a dark 1px seam in the theme's border color,
-- with the darkened rim and the outer shadow defining the edge.
local WINDOW_SEAM_ALPHA = 0.8
local function CreateWindowSeam(frame)
    ns.CreateInsetBorder(frame, 1)
    frame._seamAlpha = WINDOW_SEAM_ALPHA
    local r, g, b = Role("border")
    SetInsetBorderColor(frame, r, g, b, WINDOW_SEAM_ALPHA)
    -- Only the main windows cast the (small) outer shadow; popups and menus go without.
    EnsureShadow(frame)
    if frame._bg then DressWindow(frame) end
end

-- Crest art keeps its own shading: tinted, it is first turned grey so the color reads true.
local function ApplyOrnament(tex, part, alpha)
    local r, g, b = Ornament(part)
    if tex.SetDesaturated then tex:SetDesaturated(r ~= nil) end
    tex:SetVertexColor(r or 1, g or 1, b or 1, alpha)
end

local function Apply(obj, kind, role, alpha)
    if kind == "ornament" then
        ApplyOrnament(obj, role, alpha)
        return
    end
    local r, g, b = Role(role)
    if role == "bar" then
        alpha = alpha * (CurrentTheme().barAlpha or 1)
    end
    if kind == "tex" then
        obj:SetColorTexture(r, g, b, alpha)
    elseif kind == "fade" then
        -- A line that melts into the background instead of ending in a hard edge.
        if type(CreateColor) == "function" and obj.SetGradient then
            obj:SetTexture(WHITE8X8)
            local solid, clear = CreateColor(r, g, b, alpha), CreateColor(r, g, b, 0)
            if obj._fadeToMax then
                obj:SetGradient(obj._fadeOrient, solid, clear)
            else
                obj:SetGradient(obj._fadeOrient, clear, solid)
            end
        else
            obj:SetColorTexture(r, g, b, alpha * 0.6)
        end
    elseif kind == "text" then
        obj:SetTextColor(r, g, b, alpha)
    elseif kind == "vertex" then
        obj:SetVertexColor(r, g, b, alpha)
    else
        SetInsetBorderColor(obj, r, g, b, alpha)
    end
end

local function Paint(obj, kind, role, alpha)
    if not obj then return obj end
    alpha = alpha or 1
    local p = painted[obj]
    if p then
        p.kind, p.role, p.alpha = kind, role, alpha
    else
        painted[obj] = { kind = kind, role = role, alpha = alpha }
    end
    Apply(obj, kind, role, alpha)
    return obj
end

-- A theme-colored texture that fades out along `orient` ("HORIZONTAL" or "VERTICAL").
-- fadeToMax: solid at the left/bottom end and transparent at the right/top end.
local function PaintFade(tex, role, alpha, orient, fadeToMax)
    tex._fadeOrient, tex._fadeToMax = orient or "HORIZONTAL", fadeToMax == true
    return Paint(tex, "fade", role, alpha)
end

-- A 1px divider that is solid in the middle and melts away at both ends; the caller anchors
-- the returned frame and sets its thickness.
local function CreateFadeLine(parent, role, alpha, vertical)
    local line = CreateFrame("Frame", nil, parent)
    local first = line:CreateTexture(nil, "ARTWORK")
    local second = line:CreateTexture(nil, "ARTWORK")
    if vertical then
        first:SetPoint("TOPLEFT", line, "TOPLEFT", 0, 0)
        first:SetPoint("BOTTOMRIGHT", line, "RIGHT", 0, 0)
        second:SetPoint("TOPLEFT", line, "LEFT", 0, 0)
        second:SetPoint("BOTTOMRIGHT", line, "BOTTOMRIGHT", 0, 0)
        PaintFade(first, role, alpha, "VERTICAL", true)
        PaintFade(second, role, alpha, "VERTICAL", false)
    else
        first:SetPoint("TOPLEFT", line, "TOPLEFT", 0, 0)
        first:SetPoint("BOTTOMRIGHT", line, "BOTTOM", 0, 0)
        second:SetPoint("TOPLEFT", line, "TOP", 0, 0)
        second:SetPoint("BOTTOMRIGHT", line, "BOTTOMRIGHT", 0, 0)
        PaintFade(first, role, alpha, "HORIZONTAL", false)
        PaintFade(second, role, alpha, "HORIZONTAL", true)
    end
    return line
end

-- Section toggle arrow: points down while the section is open and right while it is collapsed.
local function SetChevronCollapsed(tex, collapsed)
    if collapsed then
        tex:SetTexture(TEX_ARROW_LEFT)
        tex:SetTexCoord(1, 0, 0, 1) -- mirrored: points right
    else
        tex:SetTexture(TEX_ARROW_DOWN)
        tex:SetTexCoord(0, 1, 0, 1)
    end
end

local function CreateChevron(parent, size)
    local tex = parent:CreateTexture(nil, "OVERLAY")
    tex:SetSize(size or 10, size or 10)
    Paint(tex, "vertex", "muted", 1)
    tex.SetCollapsed = SetChevronCollapsed
    tex:SetCollapsed(false)
    return tex
end

-- A quiet section caption for the item grids: a small muted chevron and label with a faint
-- line trailing off to the right, so the sections still read as one grid.
-- Sets h._chevron, h._label and h._line; the caller sets the header's height.
local captions = setmetatable({}, { __mode = "k" }) -- frame -> dress, repainted when the theme changes
local function CreateSectionCaption(h)
    local chevron = CreateChevron(h, 8)
    chevron:SetPoint("LEFT", 2, 0)
    Paint(chevron, "vertex", "dim", 0.9)
    h._chevron = chevron

    local lbl = h:CreateFontString(nil, "OVERLAY")
    SetFont(lbl, 10, "")
    lbl:SetPoint("LEFT", chevron, "RIGHT", 4, 0)
    Paint(lbl, "text", "muted", 0.85)
    h._label = lbl

    local line = h:CreateTexture(nil, "BORDER")
    line:SetHeight(1)
    line:SetPoint("LEFT", lbl, "RIGHT", 8, 0)
    line:SetPoint("RIGHT", h, "RIGHT", -2, 0)
    PaintFade(line, "edge2", 0.30, "HORIZONTAL", true)
    h._line = line

    -- the Canvas look: Monra UI's section heading, a brush stroke and a gold line that runs out
    local stroke = h:CreateTexture(nil, "BACKGROUND")
    stroke:SetTexture("Interface\\AddOns\\MonraUIBags\\media\\brush.tga")
    stroke:SetVertexColor(0.78, 0.58, 0.28, 0.6)
    stroke:SetPoint("TOPLEFT", -6, 1)
    stroke:SetPoint("BOTTOMRIGHT", h, "BOTTOMRIGHT", -40, 1)
    local mark = h:CreateTexture(nil, "BORDER")
    mark:SetPoint("BOTTOMLEFT")
    mark:SetPoint("BOTTOMRIGHT")
    mark:SetHeight(1)
    mark:SetTexture(WHITE8X8)
    if mark.SetGradient and CreateColor then
        mark:SetGradient("HORIZONTAL", CreateColor(0.89, 0.75, 0.47, 0.85), CreateColor(0.89, 0.75, 0.47, 0))
    end
    local function dress()
        local on = CurrentTheme().canvas and true or false
        stroke:SetShown(on)
        mark:SetShown(on)
        line:SetAlpha(on and 0 or 1)
        chevron:ClearAllPoints()
        chevron:SetPoint("LEFT", on and 6 or 2, 0)
        SetFont(lbl, on and 13 or 10, "")
        -- the painted windows: a gold stroke as long as its heading, in place of the dark brush and the line
        if ns.Painted and ns.Painted.On() then
            SetFont(lbl, 15, "")
            stroke:SetTexture(ns.Painted.SHARED .. "stroke.tga")
            stroke:SetVertexColor(0.90, 0.65, 0.24, 0.48)
            stroke:ClearAllPoints()
            stroke:SetPoint("LEFT", h, "LEFT", -8, 0)
            stroke:SetPoint("RIGHT", lbl, "RIGHT", 62, 0)
            stroke:SetHeight(30)
            stroke:Show()
            mark:Hide()
            line:SetAlpha(0)
            chevron:SetPoint("LEFT", 2, 0)
        end
        if on then
            painted[lbl] = nil
            lbl:SetTextColor(0.96, 0.87, 0.67, 1)
        else
            Paint(lbl, "text", "muted", 0.85)
        end
    end
    captions[h] = dress
    dress()
    return h
end

-- A black gradient for depth; minAlpha is the left/bottom end, maxAlpha the right/top end.
local function Shade(tex, orient, minAlpha, maxAlpha)
    if type(CreateColor) == "function" and tex.SetGradient then
        tex:SetTexture(WHITE8X8)
        tex:SetGradient(orient, CreateColor(0, 0, 0, minAlpha), CreateColor(0, 0, 0, maxAlpha))
    else
        tex:SetColorTexture(0, 0, 0, (minAlpha + maxAlpha) / 2)
    end
    return tex
end

function Repaint()
    for obj, p in pairs(painted) do
        Apply(obj, p.kind, p.role, p.alpha)
    end
    for obj, f in pairs(styledFonts) do
        ApplyFont(obj, f.size, f.flags, f.title)
    end
end

local function OnRestyle(tag, fn)
    if type(tag) == "function" then
        fn = tag
        tag = nil
    end
    if type(fn) ~= "function" then return end
    if tag then
        for _, h in ipairs(restyleHooks) do
            if h.tag == tag then
                h.fn = fn
                return
            end
        end
    end
    restyleHooks[#restyleHooks + 1] = { tag = tag, fn = fn }
end

local function DressCaptions()
    for _, dress in pairs(captions) do dress() end
end

local function Restyle()
    DressCaptions()
    RunRestyleHooks()
end

-- Callers read `.path`; the internal FontInfo returns (path, flags).
local function FontInfoTable()
    local path, flags = FontInfo()
    return { path = path, flags = flags }
end

local function SetTheme(id)
    if not (ns.db and THEMES[id]) then return end
    ns.db.theme = id
    DressCaptions()
    RunRestyleHooks()
end

-- A theme's name: the shared ones are proper names, the same in every language.
function ns.ThemeName(id)
    if id == "shared" then return "Monra Addons" end
    if id == "rustic" and MonraTheme then return "Monra UI" end -- (the full name does not fit a card)
    local shared = id ~= "rustic" and id ~= "dark" and MonraTheme and MonraTheme.THEMES[id]
    return shared and shared.name or ns.L("theme_" .. id)
end

-- Beside the bags' own two looks: the themes the Monra addons share (MonraLibraries), and "shared", the one Monra
-- Addons has. The choice is the bags' own; an older library has none of these.
if MonraTheme then
    local dark = THEMES.dark
    local function rgb(c, k)
        k = k or 1
        return { math.min(1, c[1] * k), math.min(1, c[2] * k), math.min(1, c[3] * k) }
    end
    local function make(id)
        local c = MonraTheme.Colors(id)
        local canvas = (id or MonraTheme.Get()) == "canvas"
        local out = {
            bg = rgb(c.bg), border = rgb(c.border, 0.7), bar = rgb(c.bar), field = rgb(c.field), btn = rgb(c.panelHi),
            sep = rgb(c.sep), edge = rgb(c.edge), edge2 = rgb(c.edge, 1.2), text = rgb(c.text), muted = rgb(c.muted),
            dim = rgb(c.dim), accent = rgb(c.accent), metal = dark.metal, ribbon = dark.ribbon,
            textureGain = dark.textureGain, backdrop = dark.backdrop,
            canvas = canvas or nil,
        }
        if canvas then
            -- Monra UI's surface: its near black, quiet grey lines, brush strokes
            out.bar = { 0.015, 0.018, 0.027 }
            out.edge, out.edge2 = { 0.24, 0.25, 0.28 }, { 0.26, 0.27, 0.30 }
            out.sep, out.border = { 0.17, 0.18, 0.20 }, { 0.20, 0.21, 0.23 }
            out.barAlpha = 0.45
            out.backdrop = "canvas"
        end
        return out
    end
    local function follow()
        local order = ns.THEME_ORDER
        wipe(order)
        order[1], order[2], order[3] = "rustic", "dark", "shared"
        THEMES.shared = make(nil)
        for _, id in ipairs(MonraTheme.ORDER) do
            if id ~= "rustic" and id ~= "dark" then -- the bags' own two are the richer ones
                order[#order + 1] = id
                THEMES[id] = make(id)
            end
        end
    end
    local function changed()
        follow()
        DressCaptions()
        RunRestyleHooks()
    end
    follow()
    MonraTheme.OnChanged(changed)
    -- the saved settings are in by now
    local login = CreateFrame("Frame")
    login:RegisterEvent("PLAYER_LOGIN")
    login:SetScript("OnEvent", changed)
end

ns.Theme = {
    Paint = function(tex, role, alpha) return Paint(tex, "tex", role, alpha) end,
    PaintText = function(fs, role, alpha) return Paint(fs, "text", role, alpha) end,
    PaintVertex = function(tex, role, alpha) return Paint(tex, "vertex", role, alpha) end,
    PaintOrnament = function(tex, part, alpha) return Paint(tex, "ornament", part, alpha) end,
    PartColor = PartColor,
    -- True when the crest ribbons are tinted, so their captions are light text with a shadow.
    RibbonTinted = function() return (Ornament("ribbon")) ~= nil end,
    SetPartColor = SetPartColor,
    HasPickedColors = HasPickedColors,
    ResetPartColors = ResetPartColors,
    PaintBorder = function(frame, role, alpha) return Paint(frame, "border", role, alpha) end,
    PaintFade = PaintFade,
    CreateFadeLine = CreateFadeLine,
    CreateChevron = CreateChevron,
    CreateSectionCaption = CreateSectionCaption,
    Shade = Shade,
    Role = Role,
    Luminance = Luminance,
    Contrast = Contrast,
    InkOn = InkOn,
    SetTheme = SetTheme,
    Canvas = function() return CurrentTheme().canvas and true or false end,
    Kind = Kind,
    Accent = Accent,
    FontInfo = FontInfoTable,
    SetFont = SetFont,
    SetTitleFont = SetTitleFont,
    ApplyWindowBackground = ApplyWindowBackground,
    CreateWindowSeam = CreateWindowSeam,
    OnRestyle = OnRestyle,
    Restyle = Restyle,
}

-- The idx-th section heading of a window's pool, created on first use.
function ns.Theme.AcquireSectionHeader(pool, parent, idx, height)
    local h = pool[idx]
    if h then return h end
    h = CreateFrame("Button", nil, parent)
    h:SetHeight(height)
    CreateSectionCaption(h)
    pool[idx] = h
    return h
end
