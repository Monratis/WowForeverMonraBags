-- MonraBagSystem: dark theme, accent resolution, optional UI integration, and CJK/Cyrillic font support.
local _, ns = ...

local ACCENTS, COLORS, ParseHex = ns.ACCENTS, ns.COLORS, ns.ParseHex
local THEMES = ns.THEMES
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

local function Role(role)
    if role == "bg" then
        local r, g, b = ParseHex(ns.db and ns.db.bgCustom)
        if r then return r, g, b end
    end
    local c = CurrentTheme()[role] or THEMES.dark[role]
    return c[1], c[2], c[3]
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

local function ApplyFont(obj, size, flagsOverride)
    if not obj then return obj end
    local path, flags = FontInfo()
    flags = flagsOverride or flags or ""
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
local function SetFont(obj, size, flagsOverride)
    if not obj then return obj end
    local f = styledFonts[obj]
    if f then
        f.size, f.flags = size, flagsOverride
    else
        styledFonts[obj] = { size = size, flags = flagsOverride }
    end
    return ApplyFont(obj, size, flagsOverride)
end

-- Callers pass either a 0-1 fraction or a 0-100 percentage; nil uses the saved setting.
local function NormalizeOpacity(value)
    if type(value) ~= "number" then
        value = (ns.db and ns.db.bgOpacity) or 95
    end
    if value > 1 then value = value / 100 end
    return math.max(0.1, math.min(1, value))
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
    frame._bg:SetVertexColor(r, g, b, NormalizeOpacity(opacity))
    if frame._brdT then
        r, g, b = Role("border")
        SetInsetBorderColor(frame, r, g, b, 1)
    end
end

local function Apply(obj, kind, role, alpha)
    local r, g, b = Role(role)
    if role == "bar" then
        alpha = alpha * math.max(0.2, math.min(1, (ns.db and ns.db.barOpacity) or 1))
    end
    if kind == "tex" then
        obj:SetColorTexture(r, g, b, alpha)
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

function Repaint()
    for obj, p in pairs(painted) do
        Apply(obj, p.kind, p.role, p.alpha)
    end
    for obj, f in pairs(styledFonts) do
        ApplyFont(obj, f.size, f.flags)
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
    PaintBorder = function(frame, role, alpha) return Paint(frame, "border", role, alpha) end,
    Role = Role,
    SetTheme = SetTheme,
    Kind = Kind,
    Accent = Accent,
    CompanionAccentChanged = CompanionAccentChanged,
    FontInfo = FontInfoTable,
    SetFont = SetFont,
    ApplyWindowBackground = ApplyWindowBackground,
    OnRestyle = OnRestyle,
    Restyle = Restyle,
}
