-- Monra UI: the core the modules hang on - their saved settings, /mui, the settings window and "Who does what".
-- Each module is an addon of its own (EasyBags, Unit Frames, Raid Frames, Action Bars) and can be switched off whole.
local ns = { UI = {} }
MonraUI = ns

function ns.say(msg)
    print("|cff66ccffMonra UI:|r " .. msg)
end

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
