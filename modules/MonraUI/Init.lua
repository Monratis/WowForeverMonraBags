-- The modules and their switches, loading them, the build at login and /mui. What is on changes after /reload.
local F = MonraUI
local UI = F.UI

-- every module is an addon of its own; `flag`: the key in db.ui that says it draws (EasyBags has none)
local MODULES = {
    { key = "easybags", folder = "MonraUIBags", label = "Bags and bank" },
    { key = "units", folder = "MonraUIUnitFrames", label = "Unit frames", flag = true },
    { key = "group", folder = "MonraUIRaidFrames", label = "Party and raid frames", flag = true },
    { key = "healer", folder = "MonraUIHealer", label = "Healer", flag = true },
    { key = "buffs", folder = "MonraUIBuffs", label = "Buffs", flag = true },
    { key = "bars", folder = "MonraUIActionBars", label = "Action bars", flag = true },
    { key = "chat", folder = "MonraUIChat", label = "Chat", flag = true },
    { key = "plates", folder = "MonraUINameplates", label = "Nameplates", flag = true },
    { key = "autopad", folder = "MonraUIController", label = "Automatic Gamepad UI", flag = true },
    { key = "skinchar", folder = "MonraUICharacter", label = "New look: character windows", flag = true },
    { key = "skintrade", folder = "MonraUITrade", label = "New look: trading windows", flag = true },
    { key = "skinworld", folder = "MonraUIWorld", label = "New look: world windows", flag = true },
    { key = "skinsocial", folder = "MonraUISocial", label = "New look: social windows", flag = true },
    { key = "skinsystem", folder = "MonraUISystem", label = "New look: menus and tooltips", flag = true },
    { key = "skinhud", folder = "MonraUIHUD", label = "New look: minimap and buffs", flag = true },
    { key = "skinmail", folder = "MonraUIMail", label = "Mail: new look and helpers", flag = true },
}

-- the modules that only dress a game window
local SKINS = { "skinchar", "skintrade", "skinworld", "skinsocial", "skinsystem", "skinhud", "skinmail" }
local byKey = {}
for _, module in ipairs(MODULES) do byKey[module.key] = module end
UI.MODULES = MODULES

local builders = {}
UI.builders = builders
-- a module's addon hands in how it builds itself
function UI.Module(key, build)
    -- a module is one group file plus a file per window that needs more: all of them build, in load order
    local first = builders[key]
    builders[key] = first and function(...)
        first(...)
        build(...)
    end or build
end

-- the game's AddOns list names a character by GUID (a name does nothing there)
local function character()
    return UnitGUID("player")
end

-- switched on in the AddOns list, for this character (loaded or waiting for a reload)
local function enabledAddon(folder)
    if C_AddOns and C_AddOns.GetAddOnEnableState then
        local state = C_AddOns.GetAddOnEnableState(folder, character())
        return state == nil or state > 0
    end
    return true
end

function UI.ModuleOn(key)
    local module = byKey[key]
    if not enabledAddon(module.folder) then return false end
    return not module.flag or UI.DB()[key] and true or false
end

-- Off switches the module's whole addon off, so none of its code loads after the reload. quiet: no line in chat.
function UI.SwitchModule(key, on, quiet)
    local module = byKey[key]
    local change = C_AddOns and (on and C_AddOns.EnableAddOn or C_AddOns.DisableAddOn)
    if change then change(module.folder, character()) end
    if C_AddOns and C_AddOns.SaveAddOns then C_AddOns.SaveAddOns() end
    if module.flag then UI.DB()[key] = on end
    if on then UI.PartSwitchedOn(key) end
    -- the healer works on the group frames
    if on and key == "healer" and not UI.ModuleOn("group") then UI.SwitchModule("group", true, quiet) end
    if not quiet then UI.Say(module.label .. ": " .. (on and "on" or "off") .. " - reload the interface to apply.") end
end

-- The experimental modules (all but the bags) as one switch.
function UI.AllExperimentalOn()
    for _, module in ipairs(MODULES) do
        if module.flag and not UI.ModuleOn(module.key) then return false end
    end
    return true
end

function UI.SwitchExperimental(on)
    for _, module in ipairs(MODULES) do
        if module.flag then UI.SwitchModule(module.key, on, true) end
    end
    UI.Say("Experimental modules: " .. (on and "on" or "off") .. " - reload the interface to apply.")
end

-- Our controller handling, switched off for the game's own or another addon's (every Monra addon follows it).
function UI.PadOff()
    local G = MonraGamepad
    return G ~= nil and G.IsOff ~= nil and G.IsOff()
end

-- the game's gamepad interface is up, whether we handle it or not
local function padStyle()
    local G = MonraGamepad
    return G ~= nil and (G.IsPadInterface or G.IsGamepadStyle)() or false
end

local built
local function build()
    if built or InCombatLockdown() then return end
    local db = UI.DB()
    local skins = false
    for _, key in ipairs(SKINS) do skins = skins or db[key] end
    if not (db.units or db.group or db.bars or db.buffs or db.chat or db.autopad or db.plates or skins) then return end
    built = true
    local pad = padStyle()
    -- one module failing must not take the others with it
    local function run(key, ...)
        local ok, err = pcall(builders[key], ...)
        if not ok then geterrorhandler()(err) end
    end
    local cross = db.pad and not UI.PadOff() -- our gamepad cross bar
    if db.units and builders.units then run("units", pad and cross) end
    if db.group and builders.group then run("group") end
    if db.group and db.healer and builders.healer then run("healer") end
    -- after the frames and the healer: it borrows their left click
    if db.buffs and builders.buffs then run("buffs") end
    if db.chat and builders.chat then run("chat") end
    if db.plates and builders.plates then run("plates") end
    if db.autopad and builders.autopad and not UI.PadOff() then run("autopad") end
    for _, key in ipairs(SKINS) do
        if db[key] and builders[key] then run(key) end
    end
    -- the gamepad cross bar has its own switch beside the keyboard bars
    if builders.bars and db.bars and (not pad or cross) then run("bars", pad) end
end
UI.Build = build

local function missing(part, name)
    if part then return false end
    UI.Say("The " .. name .. " module is switched off.")
    return true
end

function UI.Command(rest, typed)
    local word, value = rest:match("^(%S*)%s*(%S*)")
    local db = UI.DB()
    if word == "" or word == "config" then
        UI.OpenSettings()
    elseif byKey[word] then
        local on = value == "on" or (value ~= "off" and not UI.ModuleOn(word))
        UI.SwitchModule(word, on)
    elseif (word == "wheel" or word == "paddle" or word == "padback") and UI.PadOff() then
        UI.Say("Gamepad support is off (/mui).")
    elseif word == "pad" then
        if value == "on" or value == "off" then db.pad = value == "on" else db.pad = not db.pad end
        UI.Say("gamepad cross bar: " .. (db.pad and "on" or "off") .. " - /reload to apply.")
    elseif word == "padback" then
        if missing(UI.InputMode, "Automatic Gamepad UI") then return end
        if value == "on" or value == "off" then UI.InputMode.SetSwitchesBack(value == "on")
        else UI.InputMode.SetSwitchesBack(not UI.InputMode.SwitchesBack()) end
        UI.Say("back with the keyboard: " .. (UI.InputMode.SwitchesBack() and "on" or "off"))
    elseif word == "conflicts" then
        UI.ShowConflicts()
    elseif word == "wheel" then
        if missing(UI.QuickWheel, "Automatic Gamepad UI") then return end
        UI.QuickWheel.Toggle(value ~= "" and value or nil)
    elseif word == "binds" then
        UI.PadBinds.Show()
    elseif word == "ranks" then
        if missing(UI.SpellRanks, "Action Bars") then return end
        UI.SpellRanks.Report()
    elseif word == "paddle" then
        if missing(UI.Paddles, "Automatic Gamepad UI") then return end
        UI.Paddles.Command((typed or rest):match("^%S+%s*(.*)$") or "")
    elseif word == "bar" then
        -- /mui bar 4 on | off | buttons 8 | row 4 | size 36
        if missing(UI.Bars, "Action Bars") then return end
        local n, what, number = rest:match("^bar%s+(%d+)%s+(%a+)%s*(%d*)$")
        n = tonumber(n)
        if not n or n < 1 or n > UI.Bars.COUNT then return UI.Say("/mui bar 1-8 on | off | buttons N | row N | size N") end
        if InCombatLockdown() then return UI.Say("Not in combat.") end
        if not UI.Bars.Set(n, what, number) then
            return UI.Say("buttons and row take 1-12, size takes 20-64.")
        end
        local set = UI.Bars.Settings(n)
        UI.Say(("Bar %d: %s, %d buttons, %d in a row, size %d."):format(n, set.shown and "on" or "off", set.buttons,
            set.row, set.size))
    elseif word == "portraits" then
        if missing(UI.Frames, "frames") then return end
        if InCombatLockdown() then return UI.Say("Not in combat.") end
        if value == "on" or value == "off" then db.portraits = value == "on" else db.portraits = not db.portraits end
        UI.Frames.ShowPortraits(db.portraits)
        UI.Say("portraits: " .. (db.portraits and "on" or "off"))
    elseif word == "edit" or word == "move" then
        UI.SetUnlocked(not UI.IsUnlocked())
    elseif word == "reset" then
        UI.ResetPlaces()
    else
        UI.Say("/mui (settings) | easybags | units | group | healer | buffs | chat | plates | autopad | padback | wheel | paddle | binds | ranks | bars | skinchar | skintrade | skinworld | skinsocial | skinsystem | skinhud | skinmail | pad | portraits | bar N ... | edit | reset | conflicts")
    end
end

-- The modules are load-on-demand addons: only the ones switched on are loaded at all.
local function loadModules()
    if not (C_AddOns and C_AddOns.LoadAddOn) then return end
    local db = UI.DB()
    for _, module in ipairs(MODULES) do
        local wanted = module.flag and db[module.key]
        -- the healer works on the group frames (it would pull them in by itself)
        if module.key == "healer" then wanted = wanted and db.group end
        if wanted and enabledAddon(module.folder) then
            local loaded, reason = C_AddOns.LoadAddOn(module.folder)
            if not loaded then UI.Say(module.label .. " did not load: " .. tostring(reason)) end
        end
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
local waiting -- a login in a fight: build when it ends; anything switched on later takes a reload
events:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" then
        -- our saved switches are in; early enough for the modules to see PLAYER_LOGIN themselves
        if not UI.Secret(name) and name == "MonraUI" then
            self:UnregisterEvent("ADDON_LOADED")
            loadModules()
        end
    elseif event == "PLAYER_LOGIN" then
        self:UnregisterEvent("PLAYER_LOGIN")
        if InCombatLockdown() then
            waiting = true
        else
            self:UnregisterEvent("PLAYER_REGEN_ENABLED")
            build()
        end
    elseif waiting then
        waiting = false
        self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        build()
    end
end)
