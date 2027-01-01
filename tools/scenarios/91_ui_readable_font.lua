-- Letters for player names and chat: Latin and Cyrillic clients get ARIALN (Polish letters included), CJK clients
-- keep the game's own font for their alphabet.
local function check(cond, msg) if not cond then error("ASSERT FAILED: " .. msg, 2) end end

local expected = {
    enUS = "Fonts\\ARIALN.TTF", plPL = "Fonts\\ARIALN.TTF", deDE = "Fonts\\ARIALN.TTF", ruRU = "Fonts\\ARIALN.TTF",
    koKR = "Fonts\\2002.TTF", zhCN = "Fonts\\ARKai_T.ttf", zhTW = "Fonts\\blei00d.TTF",
}
local function stub() return setmetatable({}, { __index = function() return function() end end }) end
for locale, font in pairs(expected) do
    local env = setmetatable({
        GetLocale = function() return locale end,
        CreateFrame = function() return stub() end,
        SlashCmdList = {},
    }, { __index = _G })
    assert(loadfile("modules/MonraUI/Core.lua", "t", env))()
    check(type(env.MonraUI.UI.ReadableFont) == "function", "UI.ReadableFont is exposed on the UI table")
    check(env.MonraUI.UI.ReadableFont() == font, locale .. " gets " .. font)
end
print("PASS readable font")
