local _, ns = ...

local L = ns.L
local Print = ns.Print
local Data = ns.Data

-- What this addon does that others do too. Deciding, asking, turning theirs off and giving it back is Monra -
-- Libraries' job (MonraConflicts); here are only our features, the rules about other addons and our saved fields.
local Conflicts = {}
ns.Conflicts = Conflicts

local ME = "MonraUIBags"
local CMD = "/eb conflicts"
local TITLE = "Monra UI Bags"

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
    ["vendor.autoSell"] = { label = function() return L("conf_feat_sell") end, on = function() return Data.GetSetting("autoSellJunk") == true end },
    ["vendor.autoRepair"] = { label = function() return L("conf_feat_repair") end, on = function() return Data.GetSetting("autoRepair") == true end },
    ["tooltip.bankCount"] = { label = function() return L("conf_feat_bank_tip") end, on = function()
        return Data.GetSetting("bankSnapshotEnabled") ~= false
    end },
    ["bags.window"] = { label = function() return L("conf_feat_bags") end, core = true, on = function() return true end },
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
    { feature = "bags.window", folder = "ControllerForever_Bags", name = "Controller Forever Bags", whole = true },
    { feature = "bags.window", folder = "ControllerCompanion_Bags", name = "Controller Companion Bags", whole = true },
    { feature = "bags.window", folder = "ElvUI", name = "ElvUI", suite = "bags",
        option = Option(function() return Bool(Read("ElvUI", 1, "private", "bags", "enable")) end) },
    { feature = "bags.window", folder = "Tukui", name = "Tukui", suite = "bags",
        option = Option(function() return Bool(Read("Tukui", 2, "Bags", "Enable")) end) },
    { feature = "bags.window", folder = "GW2_UI", name = "GW2 UI", suite = "bags" },
    { feature = "vendor.autoSell", folder = "GW2_UI", name = "GW2 UI", suite = "sellJunk" },
    { feature = "vendor.autoRepair", folder = "GW2_UI", name = "GW2 UI", suite = "repair" },
    { feature = "bags.window", folder = "NDui", name = "NDui", option = Option(NDuiBags) },
}

-- Their option as the engine wants it: unreadable counts as on, and only a switch their code reads live is written.
local RULES = {}
for _, ext in ipairs(EXTERNAL) do
    local switch = ext.option
    local rule = { feature = ext.feature, addon = ext.folder, name = ext.name, whole = ext.whole }
    if switch then
        rule.on = function()
            local ok, on = pcall(switch.read)
            if not ok then return true end
            return on
        end
        if switch.write then
            rule.save = function()
                assert(type(_G.EllesmereUIDB) == "table")
                return switch.raw()
            end
            rule.off = function() switch.write(false) end
            rule.restore = function(_, value) switch.write(value) end
        end
    end
    -- a whole interface: its one switch for this is turned off and given back (MonraSuites)
    if ext.suite and MonraSuites then
        MonraSuites.Rule(ext.folder, ext.suite, rule)
        rule.perCharacter = ext.folder ~= "GW2_UI"
    end
    RULES[#RULES + 1] = rule
end

local VIEW = { choices = "conflictChoices", asked = "conflictAsked", told = "conflictTold", marks = "conflictMarks",
    center = "centerStore", migrated = "conflictMigrated" }
local ACCOUNT_VIEW = { marks = "conflictRestore", migrated = "conflictMigrated" }

local provider
provider = MonraConflicts:New({
    folder = ME, title = TITLE, command = CMD,
    store = function() return ns.db and MonraConflicts.View(ns.db, VIEW) end,
    accountStore = function() return ns.accountDB and MonraConflicts.View(ns.accountDB, ACCOUNT_VIEW) end,
    -- old values saved before the engine: { value = v }
    migrate = function(_, account)
        for _, mark in pairs(account.marks or {}) do mark.monra = true end
    end,
    features = FEATURES,
    rules = RULES,
    onChoose = function()
        if ns.BagWindow and ns.BagWindow.RefreshIfShown then ns.BagWindow.RefreshIfShown() end
    end,
    strings = {
        autoNote = function(owner, off) return L("conf_note_auto", off, owner) end,
        offNote = function(name) return L("conf_note_off", name) end,
        coreNote = function(name) return L("conf_note_core", name) end,
        yieldNote = function() return nil end,
        bothNote = function() return nil end,
        manualHint = function(name) return L("conf_hint_both", name) end,
    },
    -- Who owns the bags may have changed: hide or give back Blizzard's bag frames and keyring button.
    afterApply = function()
        if ns.BagWindow and ns.BagWindow.SyncBlizzardBags then ns.BagWindow.SyncBlizzardBags() end
        if ns.BagBar and ns.BagBar.Apply then ns.BagBar.Apply() end
    end,
    -- We own our hand-overs, so the engine has nothing to tell; we say once per character who stepped aside for us.
    notes = function()
        local notes = {}
        local signature = type(ns.db.conflictSignature) == "string" and ns.db.conflictSignature or ""
        local known, changed = {}, false
        for key in signature:gmatch("[^,]+") do known[key] = true end
        for _, e in ipairs(provider:SiblingEntries()) do
            local key = e.feature .. ">" .. e.off
            if not known[key] then
                known[key], changed = true, true
                notes[#notes + 1] = L("conf_note_new", provider:Label(e.feature), provider:Name(e.off),
                    provider:Name(e.owner))
            end
        end
        if changed then
            local keys = {}
            for key in pairs(known) do keys[#keys + 1] = key end
            table.sort(keys)
            ns.db.conflictSignature = table.concat(keys, ",")
        end
        return notes
    end,
})

-- True while the player gave this feature to an external addon whose copy really runs.
function Conflicts.Yields(feature) return provider:Yields(feature) end
function Conflicts.Entries() return provider:Handled() end
function Conflicts.CenterRows() return provider:Rows() end
function Conflicts.MarkAsked(id) provider:MarkAsked(id) end
function Conflicts.NewNotes() return provider:NewNotes() end

-- The player's answer from the window: "us", "them" or nil (ask again).
function Conflicts.Choose(id, choice) return provider:Choose(id, choice) end

function Conflicts.FeatureLabel(feature) return provider:Label(feature) end

-- What the settings page shows. state: "auto" (sibling), "them", "us", "both" or "ask".
function Conflicts.Rows()
    local rows = {}
    for _, e in ipairs(provider:Handled()) do
        if e.auto then rows[#rows + 1] = { feature = e.feature, owner = e.owner, off = e.off, state = "auto" } end
    end
    for _, rule in ipairs(provider.rules) do
        local state = provider:State(rule)
        if state and state ~= "idle" then
            local row = { feature = rule.feature, ext = { id = rule.id, name = rule.name, folder = rule.addon },
                state = state }
            if state == "them" then row.owner, row.off = rule.name, ME
            elseif state == "us" then row.owner, row.off = ME, rule.name
            elseif state == "both" then row.owner = ME end
            rows[#rows + 1] = row
        end
    end
    return rows
end

function Conflicts.RowText(row)
    local feature = Conflicts.FeatureLabel(row.feature)
    if row.state == "ask" then return L("conf_row_ask", feature, row.ext.name) end
    if row.state == "both" then return L("conf_row_both", feature, row.ext.name) end
    return L("conf_row_off", feature, provider:Name(row.off), provider:Name(row.owner))
end

function Conflicts.OpenCenter() MonraConflictCenter:Open() end

-- Forgets this character's answers (their settings get their old values back); the window asks again.
function Conflicts.Reset()
    provider:Reset()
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
function Conflicts.OnLogin() provider:Apply() end

Conflicts.EXTERNAL = EXTERNAL
for i, ext in ipairs(EXTERNAL) do ext.id = RULES[i].id end
