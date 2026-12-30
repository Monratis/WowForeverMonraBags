-- The large group finder and the raid planner in the player's language. Text is looked up by its English wording when
-- it is shown, so a language picked in the window is heard at once by whatever is drawn after it. The words themselves
-- are in FinderWords.lua.
local UI = MonraUI.UI

local words = {}
UI.FinderWords = words

-- (the two Spanish clients share one set)
local SAME = { esMX = "esES" }

local function picked()
    local db = UI.DB and UI.DB()
    return db and db.finderLanguage or nil
end

function UI.FinderLanguage()
    local code = picked() or (GetLocale and GetLocale()) or "enUS"
    return SAME[code] or code
end

function UI.FinderText(text)
    local set = words[UI.FinderLanguage()]
    return set and set[text] or text
end
