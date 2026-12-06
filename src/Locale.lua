-- MonraBagSystem: translations. Messages follow the chosen language in settings (default: game language).
-- Usage: L("id") or L("id", a, b) for format strings.
local _, ns = ...

ns.locales = {}

local SAME_AS = { enGB = "enUS", esMX = "esES" }

local LANGUAGES = {
    { "enUS", "English" },
    { "plPL", "Polski" },
    { "deDE", "Deutsch" },
    { "frFR", "Fran\195\167ais" },
    { "esES", "Espa\195\177ol" },
    { "itIT", "Italiano" },
    { "ptBR", "Portugu\195\170s" },
    { "ruRU", "\208\160\209\131\209\129\209\129\208\186\208\184\208\185" },
    { "koKR", "\237\149\156\234\181\173\236\150\180" },
    { "zhCN", "\231\174\128\228\189\147\228\184\173\230\150\135" },
    { "zhTW", "\231\185\129\233\171\148\228\184\173\230\150\135" },
}

local function GameLocale()
    local key = GetLocale and GetLocale() or "enUS"
    return SAME_AS[key] or key
end

local function Active()
    local chosen = ns.db and ns.db.language
    if not chosen or chosen == "auto" then
        chosen = GameLocale()
    end
    chosen = SAME_AS[chosen] or chosen
    return ns.locales[chosen] and chosen or "enUS"
end

local function Text(id)
    local texts = ns.locales[Active()]
    local text = texts and texts[id]
    if text == nil then
        text = ns.locales.enUS and ns.locales.enUS[id]
    end
    return text
end

local unpackArgs = table.unpack or unpack
local function Format(text, ...)
    local ok, result = pcall(string.format, text, ...)
    if ok then
        return result
    end
    local n, args = select("#", ...), { ... }
    for i = 1, n do
        if type(args[i]) == "number" then
            args[i] = math.floor(args[i] + 0.5)
        end
    end
    return string.format(text, unpackArgs(args, 1, n))
end

local L = setmetatable({}, {
    __call = function(_, id, ...)
        local text = Text(id)
        if text == nil then
            return id
        end
        if select("#", ...) > 0 then
            return Format(text, ...)
        end
        return text
    end,
})

ns.L, ns.LANGUAGES = L, LANGUAGES
