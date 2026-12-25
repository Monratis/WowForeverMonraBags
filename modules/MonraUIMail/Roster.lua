-- Our characters: every character that logs in is written into MonraUIMailDB (account-wide), with its realm, faction
-- and class, so the recipient list can offer them. Recent recipients are kept there too.
local UI = MonraUI.UI
local ns = MonraUIMail

local RECENT_MAX = 10
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" then
        if name ~= "MonraUIMail" then return end
        MonraUIMailDB = MonraUIMailDB or {}
        MonraUIMailDB.alts = MonraUIMailDB.alts or {}
        MonraUIMailDB.recent = MonraUIMailDB.recent or {}
        self:UnregisterEvent("ADDON_LOADED")
    elseif event == "PLAYER_LOGIN" then
        ns.RecordSelf()
    end
end)

-- the realm as a mail address spells it ("Realm Name" -> "RealmName")
function ns.RealmName()
    local realm = GetNormalizedRealmName and GetNormalizedRealmName()
    if not realm or realm == "" then
        realm = (GetRealmName() or ""):gsub("%s", "")
    end
    return realm
end

-- this character's name as mail needs it: characters of this game have a surname
function ns.PlayerName()
    local first, surname = UnitName("player")
    if not first or first == "" or UI.Secret(first) then return nil end
    local name = first
    if NameUtil and NameUtil.GetFullNameWithoutRealm then name = NameUtil.GetFullNameWithoutRealm(first, surname) end
    return name, first
end

function ns.RecordSelf()
    local name, first = ns.PlayerName()
    if not name or not MonraUIMailDB then return end
    local realm = ns.RealmName()
    local _, class = UnitClass("player")
    local faction = UnitFactionGroup("player")
    if name ~= first then MonraUIMailDB.alts[first .. "-" .. realm] = nil end -- an earlier first-name-only entry
    MonraUIMailDB.alts[name .. "-" .. realm] = { name = name, realm = realm, faction = faction, class = class }
end

-- our characters, as a list of { name, realm, faction, class, key }
function ns.Alts()
    local out = {}
    if not MonraUIMailDB then return out end
    for key, a in pairs(MonraUIMailDB.alts) do
        out[#out + 1] = { name = a.name, realm = a.realm, faction = a.faction, class = a.class, key = key }
    end
    table.sort(out, function(x, y) return x.name < y.name end)
    return out
end

function ns.RemoveAlt(key)
    if MonraUIMailDB then MonraUIMailDB.alts[key] = nil end
end

-- names mailed to lately, newest first
function ns.Recent()
    return MonraUIMailDB and MonraUIMailDB.recent or {}
end

function ns.NoteRecent(name)
    if not name or name == "" or not MonraUIMailDB then return end
    local list = MonraUIMailDB.recent
    for i = #list, 1, -1 do
        if list[i]:lower() == name:lower() then table.remove(list, i) end
    end
    table.insert(list, 1, name)
    while #list > RECENT_MAX do table.remove(list) end
end
