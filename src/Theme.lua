-- MonraBagSystem: themes, textured window backdrops, accent resolution, optional UI integration, and CJK/Cyrillic font support.
local _, ns = ...

local ACCENTS, COLORS, ParseHex = ns.ACCENTS, ns.COLORS, ns.ParseHex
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
-- Accents borrowed from a companion addon ("qtp", "wwt"): asked once per restyle, not on every hover or frame.
-- `resolving` stops a loop when that addon in turn follows our accent: the inner call falls back to the default.
local COMPANION_THEME_API = { qtp = "QuestTrackerProAPI", wwt = "WhoWonThatAPI" }
local companionAccent = {}
local resolving = {}

-- Everything painted through Paint*/ or SetFont is remembered here so a theme/font switch re-applies it.
local painted = setmetatable({}, { __mode = "k" })
local styledFonts = setmetatable({}, { __mode = "k" })
local Repaint

local function RunRestyleHooks()
    wipe(companionAccent)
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
    pcall(EllesmereUI.RegisterSkin, "MonraBagSystem", function(S)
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

local function ColorOf(c)
    if type(c) ~= "table" then return nil end
    local r, g, b = c.r or c[1], c.g or c[2], c.b or c[3]
    if type(r) == "number" and type(g) == "number" and type(b) == "number" then
        return r, g, b
    end
    return nil
end

local function UIAccent()
    local kind = Kind()
    if kind == "eui" and type(euiSkin.GetAccentColor) == "function" then
        local ok, r, g, b = pcall(euiSkin.GetAccentColor)
        if ok and type(r) == "number" and type(g) == "number" and type(b) == "number" then
            return r, g, b
        end
    elseif type(EllesmereUI) == "table" and type(EllesmereUI.GetAccentColor) == "function" then
        local ok, r, g, b = pcall(EllesmereUI.GetAccentColor)
        if ok and type(r) == "number" and type(g) == "number" and type(b) == "number" then
            return r, g, b
        end
    elseif kind == "elvui" then
        local E = ElvEngine()
        local r, g, b = ColorOf(type(E.media) == "table" and E.media.rgbvaluecolor)
        if r then return r, g, b end
    end
    return nil
end

-- r, g, b of the companion addon's accent, or nil when it is missing, broken or already being resolved.
local function CompanionAccent(id)
    local known = companionAccent[id]
    if known then
        if known.r then return known.r, known.g, known.b end
        return nil
    end
    if resolving[id] then return nil end
    local api = _G[COMPANION_THEME_API[id]]
    local found = {}
    if type(api) == "table" and type(api.GetTheme) == "function" then
        resolving[id] = true
        local ok, theme = pcall(api.GetTheme)
        resolving[id] = nil
        local a = ok and type(theme) == "table" and theme.accent
        if type(a) == "table" and type(a[1]) == "number" and type(a[2]) == "number" and type(a[3]) == "number" then
            found.r, found.g, found.b = a[1], a[2], a[3]
        end
    end
    companionAccent[id] = found
    return found.r, found.g, found.b
end

-- Forgets the cached accent of a companion; true when its accent now differs from the cached one (or none was cached).
local function CompanionAccentChanged(id)
    local known = companionAccent[id]
    companionAccent[id] = nil
    if not known then return true end
    local r, g, b = CompanionAccent(id)
    return r ~= known.r or g ~= known.g or b ~= known.b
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

-- r, g, b of a crest ornament ("metal" or "ribbon"), or nil for the game's own untinted art.
local function Ornament(part)
    local r, g, b = PickedColor(part)
    if r then return r, g, b end
    local c = CurrentTheme()[part]
    if c then return c[1], c[2], c[3] end
    return nil
end

local function Role(role)
    if role == "bg" then
        local r, g, b = PickedColor("bg")
        if r then return r, g, b end
    elseif role == "ink" then
        local r, g, b = Ornament("ribbon")
        if r then
            local w = LIGHT_INK_WHITE
            return w + (1 - w) * r, w + (1 - w) * g, w + (1 - w) * b
        end
        role = "border"
    elseif PART_OF_ROLE[role] then
        local from = PART_OF_ROLE[role]
        local r, g, b = PickedColor(from.part)
        if r then return Scaled(r, g, b, from.factor) end
    end
    local c = CurrentTheme()[role] or THEMES.dark[role]
    return c[1], c[2], c[3]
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

-- Back to the theme's own colors for every part (the accent has its own setting).
local function ResetPartColors()
    if not ns.db then return end
    ns.db.bgCustom = nil
    ns.db.colors = nil
end

local function Accent()
    local choice = ns.db and ns.db.accent
    if choice == "theme" then
        return Role("accent")
    elseif choice == "ui" then
        local r, g, b = UIAccent()
        if r then return r, g, b end
    elseif choice == "custom" then
        local r, g, b = ParseHex(ns.db and ns.db.accentCustom)
        if r then return r, g, b end
    elseif COMPANION_THEME_API[choice] then
        local r, g, b = CompanionAccent(choice)
        if r then return r, g, b end
    else
        for _, a in ipairs(ACCENTS) do
            if a.id == choice and a.rgb then
                return a.rgb[1], a.rgb[2], a.rgb[3]
            end
        end
    end
    return COLORS.emerald[1], COLORS.emerald[2], COLORS.emerald[3]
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
    if not (ns.db and ns.db.ornateTitles ~= false) then return nil end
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
        obj:SetFontObject(fam)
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

-- Callers pass either a 0-1 fraction or a 0-100 percentage; nil uses the saved setting.
local function NormalizeOpacity(value)
    if type(value) ~= "number" then
        value = (ns.db and ns.db.bgOpacity) or ns.DEFAULTS.bgOpacity
    end
    if value > 1 then value = value / 100 end
    return math.max(0.1, math.min(1, value))
end

-- Darkened window edges: four gradients from the rim inwards (corners darken twice, like a lens).
local WHITE8X8 = "Interface\\Buttons\\WHITE8X8"
local TEX_ARROW_LEFT = "Interface\\AddOns\\MonraBagSystem\\media\\arrow-left"
local TEX_ARROW_DOWN = "Interface\\AddOns\\MonraBagSystem\\media\\arrow-down"
local TEX_SHADOW_CORNER = "Interface\\AddOns\\MonraBagSystem\\media\\shadow-corner"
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

-- The chosen game texture tiled over the flat background color; strength = its opacity.
local function ApplyBackdropTexture(frame, alpha)
    local def = BACKDROPS[ns.db and ns.db.windowTexture or "rock"]
    local strength = math.max(0, math.min(100, (ns.db and ns.db.textureStrength) or ns.DEFAULTS.textureStrength)) / 100
    if not def or strength <= 0 then
        if frame._backdrop then frame._backdrop:Hide() end
        return
    end
    local tex = frame._backdrop
    if not tex then
        tex = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
        tex:SetAllPoints(frame)
        frame._backdrop = tex
    end
    tex:SetTexture(def.file, "REPEAT", "REPEAT")
    tex:SetHorizTile(true)
    tex:SetVertTile(true)
    local r, g, b = BackdropTint()
    tex:SetDesaturated(r ~= nil)
    if not r then
        r, g, b = 1, 1, 1
        if def.warm then r, g, b = BACKDROP_WARM[1], BACKDROP_WARM[2], BACKDROP_WARM[3] end
    end
    tex:SetVertexColor(r, g, b, strength * (def.gain or 1) * alpha)
    tex:Show()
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
    frame._bg:SetVertexColor(r, g, b, alpha)
    ApplyBackdropTexture(frame, alpha)
    SetVignette(frame, not (ns.db and ns.db.windowVignette == false), alpha)
    if frame._brdT then
        r, g, b = Role("border")
        SetInsetBorderColor(frame, r, g, b, frame._seamAlpha or 1)
    end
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
        alpha = alpha * math.max(0.2, math.min(1, (ns.db and ns.db.barOpacity) or 1))
            * (CurrentTheme().barAlpha or 1)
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

local function Restyle()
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
    RunRestyleHooks()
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
    SetTheme = SetTheme,
    Kind = Kind,
    Accent = Accent,
    CompanionAccentChanged = CompanionAccentChanged,
    FontInfo = FontInfoTable,
    SetFont = SetFont,
    SetTitleFont = SetTitleFont,
    ApplyWindowBackground = ApplyWindowBackground,
    CreateWindowSeam = CreateWindowSeam,
    OnRestyle = OnRestyle,
    Restyle = Restyle,
}
