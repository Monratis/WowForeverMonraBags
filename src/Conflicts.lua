local _, ns = ...

local L = ns.L
local Print = ns.Print
local Data = ns.Data

-- Conflict handling (protocol 1 of the shared contract with Quest Tracker Pro and Who Won That): no feature runs
-- twice. Between our own three addons the owner list decides by itself; MonraBagSystem owns auto-sell, auto-repair
-- and the bank count tooltip line, and the other two step aside. With an external addon nothing is decided
-- alone: the player is asked once per character who does the feature (in the shared "Who does what" window of
-- libs/MonraConflictCenter.lua), and until they answer our default stays.
local Conflicts = {}
ns.Conflicts = Conflicts

local ME = "MonraBagSystem"
local CMD = "/mbs conflicts"
local TITLE = "Monra - EasyBags"

local function Loaded(folder)
    local isLoaded = C_AddOns.IsAddOnLoaded
    if not isLoaded then return false end
    local ok, loaded = pcall(isLoaded, folder)
    return ok and loaded and true or false
end

-- Follows a path of keys from a global inside pcall: another addon's settings may be missing, not loaded yet or
-- shaped differently in another version. nil when it cannot be read.
local function Read(global, ...)
    local keys = { ... }
    local ok, value = pcall(function()
        local t = _G[global]
        for i = 1, #keys do t = t[keys[i]] end
        return t
    end)
    if ok then return value end
end

local function Bool(value)
    if type(value) == "boolean" then return value end
end

local function OnUnlessOff(value)
    if value == nil then return true end
    return Bool(value)
end

local function LeatrixOn(key)
    return function()
        local v = Read("LeaPlusDB", key)
        if type(v) == "string" then return v == "On" end
    end
end

local function ElvUISellsGrays()
    local v = Bool(Read("ElvUI", 1, "db", "bags", "vendorGrays", "enable"))
    if v == nil then v = Bool(Read("ElvUI", 1, "db", "general", "vendorGrays")) end
    return v
end

local function ElvUIRepairs()
    local v = Read("ElvUI", 1, "db", "general", "autoRepair")
    if type(v) == "string" then return v ~= "NONE" end
end

local function SyndicatorTooltips()
    local ok, v = pcall(function() return _G.Syndicator.Config.Get("show_inventory_tooltips") end)
    if ok then return Bool(v) end
end

-- NDui keeps one settings table per profile; this character's profile is picked the way NDui picks it.
local function NDuiBags()
    local ok, v = pcall(function()
        local idx = _G.NDuiADB.ProfileIndex[UnitName("player") .. "-" .. GetRealmName()] or 1
        local t = idx == 1 and _G.NDuiDB or _G.NDuiPDB[idx - 1]
        return t.Bags.Enable
    end)
    if ok then return Bool(v) end
end

-- One EllesmereUI account setting that its own code reads live, so we can turn it off for a player who picked us
-- (and give its old value back later). onWhen: "notFalse" (on unless false) or "true" (on only when true).
local function EllesmereSwitch(key, onWhen)
    return {
        read = function()
            local db = _G.EllesmereUIDB
            if type(db) ~= "table" then return nil end
            if onWhen == "true" then return db[key] == true end
            return db[key] ~= false
        end,
        raw = function()
            local db = _G.EllesmereUIDB
            if type(db) == "table" then return db[key] end
        end,
        write = function(value)
            local db = _G.EllesmereUIDB
            if type(db) == "table" then db[key] = value end
        end,
    }
end

local function Option(fn)
    return { read = fn }
end

-- Our side of each feature: whether our copy is switched on in our own settings.
local FEATURES = {
    ["vendor.autoSell"] = { label = "conf_feat_sell", on = function() return Data.GetSetting("autoSellJunk") == true end },
    ["vendor.autoRepair"] = { label = "conf_feat_repair", on = function() return Data.GetSetting("autoRepair") == true end },
    ["tooltip.bankCount"] = { label = "conf_feat_bank_tip", on = function()
        return Data.GetSetting("bankSnapshotEnabled") ~= false
    end },
    ["bags.window"] = { label = "conf_feat_bags", core = true, on = function() return true end },
}

-- External addons that do one of our features too. option.read: true/false from their own setting, nil when it
-- cannot be read (then being loaded counts as on). option.write: only where their code reads the value live.
-- whole: the addon is made for this job alone, so picking us turns it off for this character (the shared window
-- does that and offers the reload).
local EXTERNAL = {
    { feature = "vendor.autoSell", folder = "EllesmereUIQoL", name = "EllesmereUI",
        option = EllesmereSwitch("autoSellJunk", "notFalse") },
    { feature = "vendor.autoSell", folder = "Leatrix_Plus", name = "Leatrix Plus", option = Option(LeatrixOn("AutoSellJunk")) },
    { feature = "vendor.autoSell", folder = "ElvUI", name = "ElvUI", option = Option(ElvUISellsGrays) },
    { feature = "vendor.autoSell", folder = "Scrap", name = "Scrap",
        option = Option(function() return OnUnlessOff(Read("Scrap_Sets", "sell")) end) },
    { feature = "vendor.autoSell", folder = "Vendor", name = "Vendor" },
    { feature = "vendor.autoSell", folder = "Dejunk", name = "Dejunk", whole = true },
    { feature = "vendor.autoSell", folder = "Peddler", name = "Peddler", whole = true },
    { feature = "vendor.autoRepair", folder = "EllesmereUIQoL", name = "EllesmereUI",
        option = EllesmereSwitch("autoRepair", "notFalse") },
    { feature = "vendor.autoRepair", folder = "Leatrix_Plus", name = "Leatrix Plus", option = Option(LeatrixOn("AutoRepairGear")) },
    { feature = "vendor.autoRepair", folder = "ElvUI", name = "ElvUI", option = Option(ElvUIRepairs) },
    { feature = "vendor.autoRepair", folder = "Scrap", name = "Scrap",
        option = Option(function() return OnUnlessOff(Read("Scrap_Sets", "repair")) end) },
    { feature = "tooltip.bankCount", folder = "EllesmereUIBags", name = "EllesmereUI Bags",
        option = EllesmereSwitch("bagTooltipCounts", "true") },
    { feature = "tooltip.bankCount", folder = "Syndicator", name = "Syndicator", option = Option(SyndicatorTooltips) },
    { feature = "tooltip.bankCount", folder = "BagSync", name = "BagSync" },
    { feature = "tooltip.bankCount", folder = "Altoholic", name = "Altoholic" },
    { feature = "bags.window", folder = "EllesmereUIBags", name = "EllesmereUI Bags", whole = true },
    { feature = "bags.window", folder = "Baganator", name = "Baganator", whole = true },
    { feature = "bags.window", folder = "Bagnon", name = "Bagnon", whole = true },
    { feature = "bags.window", folder = "Combuctor", name = "Combuctor", whole = true },
    { feature = "bags.window", folder = "AdiBags", name = "AdiBags", whole = true },
    { feature = "bags.window", folder = "ArkInventory", name = "ArkInventory", whole = true },
    { feature = "bags.window", folder = "BetterBags", name = "BetterBags", whole = true },
    { feature = "bags.window", folder = "ElvUI", name = "ElvUI",
        option = Option(function() return Bool(Read("ElvUI", 1, "private", "bags", "enable")) end) },
    { feature = "bags.window", folder = "Tukui", name = "Tukui",
        option = Option(function() return Bool(Read("Tukui", 2, "Bags", "Enable")) end) },
    { feature = "bags.window", folder = "NDui", name = "NDui", option = Option(NDuiBags) },
}

for _, ext in ipairs(EXTERNAL) do
    ext.id = ext.feature .. "@" .. ext.folder
end

local function Choices()
    if not ns.db then return {} end
    if type(ns.db.conflictChoices) ~= "table" then ns.db.conflictChoices = {} end
    return ns.db.conflictChoices
end

-- Old values of external settings we turned off, kept account-wide like those settings themselves.
local function Restore()
    if not ns.accountDB then return {} end
    if type(ns.accountDB.conflictRestore) ~= "table" then ns.accountDB.conflictRestore = {} end
    return ns.accountDB.conflictRestore
end

-- Whether their copy of the feature runs now: loaded, and their own option on (or not readable).
local function TheirsOn(ext)
    if not Loaded(ext.folder) then return false end
    local read = ext.option and ext.option.read
    if not read then return true end
    local ok, on = pcall(read)
    if not ok or on == nil then return true end
    return on == true
end

-- True while the player gave this feature to an external addon whose copy really runs: ours stays off then,
-- and comes back by itself as soon as that addon or its option is gone.
function Conflicts.Yields(feature)
    local choices = Choices()
    for _, ext in ipairs(EXTERNAL) do
        if ext.feature == feature and choices[ext.id] == "them" and TheirsOn(ext) then
            return true
        end
    end
    return false
end

-- Puts external settings in line with this character's choices: turned off where the player picked us (the old
-- value kept), given back where the player picked them or no longer has a choice. Their settings are account-wide,
-- so this runs on every login.
function Conflicts.ApplyChoices()
    local choices, restore = Choices(), Restore()
    for _, ext in ipairs(EXTERNAL) do
        local switch = ext.option
        if switch and switch.write and Loaded(ext.folder) then
            if choices[ext.id] == "us" then
                if restore[ext.id] == nil then restore[ext.id] = { value = switch.raw() } end
                pcall(switch.write, false)
            elseif restore[ext.id] ~= nil then
                pcall(switch.write, restore[ext.id].value)
                restore[ext.id] = nil
            end
        end
    end
    -- Who owns the bags may have changed: hide or give back Blizzard's bag frames and keyring button.
    if ns.BagWindow and ns.BagWindow.SyncBlizzardBags then ns.BagWindow.SyncBlizzardBags() end
    if ns.BagBar and ns.BagBar.Apply then ns.BagBar.Apply() end
end

local function Entry(feature, owner, off, auto, note)
    return { feature = feature, owner = owner, off = off, auto = auto, note = note }
end

-- Our features a sibling leaves to us (the owner list of the contract), with whoever really does it now.
local function SiblingEntries(list)
    local function doer(feature)
        if not Conflicts.Yields(feature) then return ME end
        local choices = Choices()
        for _, ext in ipairs(EXTERNAL) do
            if ext.feature == feature and choices[ext.id] == "them" and TheirsOn(ext) then return ext.folder end
        end
    end
    if Loaded("QuestTrackerPro") then
        if FEATURES["vendor.autoSell"].on() then
            list[#list + 1] = Entry("vendor.autoSell", doer("vendor.autoSell"), "QuestTrackerPro", true,
                "QuestTrackerPro leaves selling junk to Monra - EasyBags while its auto-sell is on.")
        end
        if FEATURES["vendor.autoRepair"].on() then
            list[#list + 1] = Entry("vendor.autoRepair", doer("vendor.autoRepair"), "QuestTrackerPro", true,
                "QuestTrackerPro leaves repairs to Monra - EasyBags while its auto-repair is on.")
        end
    end
    local off = ns.Offline
    if Loaded("WhoWonThat") and off and off.ShowsBankCountTooltip and off.ShowsBankCountTooltip() then
        list[#list + 1] = Entry("tooltip.bankCount", doer("tooltip.bankCount") or ME, "WhoWonThat", true,
            "WhoWonThat's Loot Book leaves out its bank line while item tooltips already show one.")
    end
end

-- External conflicts the player settled. "them": ours is off while theirs runs. "us": theirs is off when we could
-- turn their option off; otherwise both still run, which Rows() shows with a hint instead.
local function ChoiceEntries(list)
    local choices, restore = Choices(), Restore()
    for _, ext in ipairs(EXTERNAL) do
        local choice = choices[ext.id]
        if choice == "them" and TheirsOn(ext) then
            list[#list + 1] = Entry(ext.feature, ext.folder, ME, false,
                "Player chose " .. ext.name .. "; Monra - EasyBags's copy is off.")
        elseif choice == "us" and restore[ext.id] ~= nil and Loaded(ext.folder) then
            list[#list + 1] = Entry(ext.feature, ME, ext.folder, false,
                "Player chose Monra - EasyBags; " .. ext.name .. "'s option is off.")
        end
    end
end

-- The entries in effect now, as the contract's GetHandledConflicts() returns them (a new array every call).
function Conflicts.Entries()
    local list = {}
    if not ns.db then return list end
    SiblingEntries(list)
    ChoiceEntries(list)
    return list
end

-- What the player sees (chat list and settings page): every conflict we know of, settled or not.
-- state: "auto" (sibling), "them", "us", "both" (we kept ours, theirs cannot be turned off from here), "ask".
function Conflicts.Rows()
    local rows = {}
    for _, e in ipairs(Conflicts.Entries()) do
        if e.auto then rows[#rows + 1] = { feature = e.feature, owner = e.owner, off = e.off, state = "auto" } end
    end
    local choices, restore = Choices(), Restore()
    for _, ext in ipairs(EXTERNAL) do
        if Loaded(ext.folder) then
            local choice, theirs = choices[ext.id], TheirsOn(ext)
            local row = { feature = ext.feature, ext = ext }
            if choice == "them" and theirs then
                row.state, row.owner, row.off = "them", ext.name, ME
            elseif choice == "us" and restore[ext.id] ~= nil then
                row.state, row.owner, row.off = "us", ME, ext.name
            elseif choice == "us" and theirs then
                row.state, row.owner = "both", ME
            elseif choice == nil and theirs and FEATURES[ext.feature].on() then
                row.state = "ask"
            end
            if row.state then rows[#rows + 1] = row end
        end
    end
    return rows
end

function Conflicts.FeatureLabel(feature)
    local f = FEATURES[feature]
    return f and L(f.label) or feature
end

local NAMES = { [ME] = TITLE, QuestTrackerPro = "Monra - Quest Buddy", WhoWonThat = "Monra - Who Won That" }

local function NameOf(folder)
    return NAMES[folder] or folder
end

function Conflicts.RowText(row)
    local feature = Conflicts.FeatureLabel(row.feature)
    if row.state == "ask" then return L("conf_row_ask", feature, row.ext.name) end
    if row.state == "both" then return L("conf_row_both", feature, row.ext.name) end
    return L("conf_row_off", feature, NameOf(row.off), NameOf(row.owner))
end

-------------------------------------------------------------------------------
--  The shared "Who does what" window (libs/MonraConflictCenter.lua) shows these rows; it asks the player, prints
--  the one login chat line and opens itself when a new question waits. We only give it data and take answers.
-------------------------------------------------------------------------------

local function Asked()
    if not ns.db then return {} end
    if type(ns.db.conflictAsked) ~= "table" then ns.db.conflictAsked = {} end
    return ns.db.conflictAsked
end

-- A sibling settlement as a window row: our id is the same key the chat signature uses.
local function AutoRow(row)
    return { id = row.feature .. ">" .. row.off, label = Conflicts.FeatureLabel(row.feature), auto = true,
        feature = row.feature, owner = NameOf(row.owner), off = NameOf(row.off),
        note = L("conf_note_auto", NameOf(row.off), NameOf(row.owner)) }
end

local function ExternalRow(row, asked)
    local ext = row.ext
    local out = { id = ext.id, label = Conflicts.FeatureLabel(ext.feature), us = TITLE, them = ext.name,
        choice = Choices()[ext.id], asked = asked[ext.id] == true }
    -- a whole addon made for this job: picking us turns it off for this character (the shared window does it)
    if ext.whole then out.offFolder = ext.folder end
    if row.state == "them" then
        out.note = L("conf_note_off", TITLE)
    elseif row.state == "us" then
        out.note = L("conf_note_off", ext.name)
    elseif row.state == "both" and not ext.whole then
        out.hint = L("conf_hint_both", ext.name)
    elseif FEATURES[ext.feature].core then
        out.note = L("conf_note_core", ext.name)
    end
    return out
end

-- Every conflict in effect now, in the window's row format.
function Conflicts.CenterRows()
    local rows, asked = {}, Asked()
    for _, row in ipairs(Conflicts.Rows()) do
        rows[#rows + 1] = row.ext and ExternalRow(row, asked) or AutoRow(row)
    end
    return rows
end

-- The player's answer from the window: "us", "them" or nil (ask again). Their settings follow at once and ours is
-- read live; only the bag window wants a reload, since the stock bags were already moved out of sight at login.
function Conflicts.Choose(id, choice)
    local choices = Choices()
    local changed = choices[id] ~= choice
    choices[id] = choice
    if choice == nil then Asked()[id] = nil end
    Conflicts.ApplyChoices()
    if ns.BagWindow and ns.BagWindow.RefreshIfShown then ns.BagWindow.RefreshIfShown() end
    for _, ext in ipairs(EXTERNAL) do
        if ext.id == id then return changed and FEATURES[ext.feature].core == true end
    end
    return false
end

function Conflicts.MarkAsked(id)
    if ns.db then Asked()[id] = true end
end

-- New sibling settlements as short notes for the window's login chat line, once per character: the keys already
-- told are kept as a signature.
function Conflicts.NewNotes()
    local notes = {}
    if not ns.db then return notes end
    local signature = type(ns.db.conflictSignature) == "string" and ns.db.conflictSignature or ""
    local known, changed = {}, false
    for key in signature:gmatch("[^,]+") do known[key] = true end
    for _, e in ipairs(Conflicts.Entries()) do
        local key = e.feature .. ">" .. e.off
        if e.auto and not known[key] then
            known[key], changed = true, true
            notes[#notes + 1] = L("conf_note_new", Conflicts.FeatureLabel(e.feature), NameOf(e.off), NameOf(e.owner))
        end
    end
    if changed then
        local keys = {}
        for key in pairs(known) do keys[#keys + 1] = key end
        table.sort(keys)
        ns.db.conflictSignature = table.concat(keys, ",")
    end
    return notes
end

local function Center()
    local center = _G.MonraConflictCenter
    if type(center) == "table" then return center end
end

-- Registered at load, long before the window's login question (PLAYER_LOGIN + 6 s).
do
    local center = Center()
    if center and center.Register then
        center:Register({
            folder = ME,
            title = TITLE,
            command = CMD,
            Rows = Conflicts.CenterRows,
            Choose = Conflicts.Choose,
            MarkAsked = Conflicts.MarkAsked,
            NewNotes = Conflicts.NewNotes,
            -- the window's own questions (an EllesmereUI module against a whole addon) remember here, per character
            Store = function()
                if not ns.db then return nil end
                if type(ns.db.centerStore) ~= "table" then ns.db.centerStore = {} end
                return ns.db.centerStore
            end,
        })
    end
end

function Conflicts.OpenCenter()
    local center = Center()
    if center and center.Open then center:Open() end
end

-- Forgets this character's answers (their settings get their old values back); the window asks again.
function Conflicts.Reset()
    if ns.db then
        ns.db.conflictChoices = {}
        ns.db.conflictAsked = {}
    end
    Conflicts.ApplyChoices()
    Print(L("conf_reset_done"))
    for _, row in ipairs(Conflicts.Rows()) do
        if row.state == "ask" then
            Conflicts.OpenCenter()
            return
        end
    end
end

function Conflicts.PrintList()
    local rows = Conflicts.Rows()
    Print(L("conf_list_hdr"))
    if #rows == 0 then
        Print("  " .. L("conf_none"))
    end
    for _, row in ipairs(rows) do
        Print("  " .. Conflicts.RowText(row))
    end
    Print("  " .. L("conf_list_reset"))
end

-- At login, before the window's question: external settings are put in line with this character's choices.
function Conflicts.OnLogin()
    Conflicts.ApplyChoices()
end

Conflicts.EXTERNAL = EXTERNAL
