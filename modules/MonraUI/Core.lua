-- Monra UI: the core the modules hang on - their saved settings, /mui, the settings window and "Who does what".
-- Each module is an addon of its own (EasyBags, Unit Frames, Raid Frames, Action Bars) and can be switched off whole.
local ns = { UI = {} }
MonraUI = ns

function ns.say(msg)
    print("|cff66ccffMonra UI:|r " .. msg)
end

-- Letters players read names and chat in: the game's title font lacks Polish and other Central European letters.
-- ARIALN has them and Cyrillic; CJK clients keep their own game fonts.
function ns.UI.ReadableFont()
    local locale = GetLocale and GetLocale() or "enUS"
    if locale == "koKR" then return "Fonts\\2002.TTF" end
    if locale == "zhCN" then return "Fonts\\ARKai_T.ttf" end
    if locale == "zhTW" then return "Fonts\\blei00d.TTF" end
    return "Fonts\\ARIALN.TTF"
end
ns.ReadableFont = ns.UI.ReadableFont

function ns.InitDB()
    if ns.db then return ns.db end
    MonraUIDB = MonraUIDB or {}
    local db = MonraUIDB
    -- the first builds lived inside Monra Utilities: take over what the player set there, once
    if not db.ui and type(MonraUtilitiesDB) == "table" and type(MonraUtilitiesDB.ui) == "table" then
        db.ui = CopyTable(MonraUtilitiesDB.ui)
    end
    ns.db = db
    return db
end

-- true once the saved settings are in (MonraConflicts asks before that)
function ns.Ready()
    return ns.db ~= nil
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, _, name)
    if (issecretvalue and issecretvalue(name)) or name ~= "MonraUI" then return end
    ns.InitDB()
    self:UnregisterEvent("ADDON_LOADED")
end)

SLASH_MONRAUI1 = "/mui"
SLASH_MONRAUI2 = "/monraui"
SlashCmdList.MONRAUI = function(msg)
    local typed = (msg or ""):match("^%s*(.-)%s*$")
    ns.UI.Command(typed:lower(), typed)
end
