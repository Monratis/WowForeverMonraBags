-- Our characters: every character that logs in is written into MonraUIMailDB (account-wide), with its realm, faction
-- and class, so the recipient list can offer them. Recent recipients are kept there too.
local UI = MonraUI.UI
local ns = MonraUIMail

local RECENT_MAX = 10
-- Written at login, not on our own ADDON_LOADED: MonraUI loads us from inside its ADDON_LOADED, and ours may never
-- reach a frame made during that load. The saved table is in by PLAYER_LOGIN either way.
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function() ns.RecordSelf() end)

-- the realm as a mail address spells it ("Realm Name" -> "RealmName")
function ns.RealmName()
    local realm = GetNormalizedRealmName and GetNormalizedRealmName()
    if UI.Secret(realm) or type(realm) ~= "string" or realm == "" then
        local raw = GetRealmName and GetRealmName()
        realm = (not UI.Secret(raw) and type(raw) == "string") and raw:gsub("%s", "") or ""
    end
    return realm
end

-- this character's name as mail needs it: characters of this game have a surname
function ns.PlayerName()
    local first, surname = UnitName("player")
    if UI.Secret(first) or type(first) ~= "string" or first == "" then return nil end
    local name = first
    if not UI.Secret(surname) and NameUtil and NameUtil.GetFullNameWithoutRealm then
        local full = NameUtil.GetFullNameWithoutRealm(first, surname)
        if not UI.Secret(full) and type(full) == "string" and full ~= "" then name = full end
    end
    return name, first
end

function ns.RecordSelf()
    MonraUIMailDB = MonraUIMailDB or {}
    MonraUIMailDB.alts = MonraUIMailDB.alts or {}
    MonraUIMailDB.recent = MonraUIMailDB.recent or {}
    local name, first = ns.PlayerName()
    if not name then return end
    local realm = ns.RealmName()
    local _, class = UnitClass("player")
    if UI.Secret(class) or type(class) ~= "string" then class = nil end
    local faction = UnitFactionGroup("player")
    if UI.Secret(faction) or type(faction) ~= "string" then faction = nil end
    if name ~= first then MonraUIMailDB.alts[first .. "-" .. realm] = nil end -- an earlier first-name-only entry
    MonraUIMailDB.alts[name .. "-" .. realm] = { name = name, realm = realm, faction = faction, class = class }
end

-- our characters, as a list of { name, realm, faction, class, key }
function ns.Alts()
    local out = {}
    if not (MonraUIMailDB and type(MonraUIMailDB.alts) == "table") then return out end
    for key, a in pairs(MonraUIMailDB.alts) do
        if type(a) == "table" and not UI.Secret(a.name) and type(a.name) == "string" then
            out[#out + 1] = { name = a.name, realm = a.realm, faction = a.faction, class = a.class, key = key }
        end
    end
    table.sort(out, function(x, y) return x.name < y.name end)
    return out
end

function ns.RemoveAlt(key)
    if MonraUIMailDB and type(MonraUIMailDB.alts) == "table" then MonraUIMailDB.alts[key] = nil end
end

-- names mailed to lately, newest first
function ns.Recent()
    return MonraUIMailDB and type(MonraUIMailDB.recent) == "table" and MonraUIMailDB.recent or {}
end

function ns.NoteRecent(name)
    if UI.Secret(name) or type(name) ~= "string" then return end
    name = name:match("^%s*(.-)%s*$") or ""
    if name == "" or not (MonraUIMailDB and type(MonraUIMailDB.recent) == "table") then return end
    local list = MonraUIMailDB.recent
    local low = name:lower()
    for i = #list, 1, -1 do
        local entry = list[i]
        if UI.Secret(entry) or type(entry) ~= "string" or entry:lower() == low then
            table.remove(list, i)
        end
    end
    table.insert(list, 1, name)
    while #list > RECENT_MAX do table.remove(list) end
end
