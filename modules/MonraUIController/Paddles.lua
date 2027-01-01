-- Back paddles and button remapping (PADPADDLE1..4 natively, or Steam Input keys like F13-F16 via "Learn key").
--
-- Supports standard game commands, UI shortcuts (Quick Wheel, Chat Keyboard, Spell Ranks), and secure custom actions
-- (spell, item, macro) executed by SecureActionButtonTemplate buttons bound with SetOverrideBindingClick.
-- Safety rules learned from ControllerForever, EasyController and ControllerCompanion:
--   * Never bind commands carrying bindingContext="GamepadModeInGameCore" (ClearOverrideBindings cannot remove them).
--   * Always pass explicit "LeftButton" to SetOverrideBindingClick.
--   * Capture frames enable keyboard/gamepad listeners ONLY while open, and close cleanly on combat start.
--   * All override bindings and secure attributes are written out of combat only (queued for PLAYER_REGEN_ENABLED).
local UI = MonraUI.UI
local P = UI.Painted

local Paddles = {}
UI.Paddles = Paddles

-- WoW's PADPADDLE1-4 follow SDL order (matches ControllerForever & EasyController):
-- P1 upper right (R4), P2 upper left (L4), P3 lower right (R5), P4 lower left (L5).
local SLOTS = {
    { id = "L4", label = "Back paddle L4", defaultKey = "PADPADDLE2" },
    { id = "R4", label = "Back paddle R4", defaultKey = "PADPADDLE1" },
    { id = "L5", label = "Back paddle L5", defaultKey = "PADPADDLE4" },
    { id = "R5", label = "Back paddle R5", defaultKey = "PADPADDLE3" },
    -- the sticks' clicks: left as the game has them until something is put there
    { id = "L3", label = "Left stick press (L3)", defaultKey = "PADLSTICK" },
    { id = "R3", label = "Right stick press (R3)", defaultKey = "PADRSTICK" },
}
Paddles.SLOTS = SLOTS

-- Keep KEYS / default-key aliases for callers that address slots by PADPADDLE1..4.
local KEYS = { "PADPADDLE1", "PADPADDLE2", "PADPADDLE3", "PADPADDLE4" }
Paddles.KEYS = KEYS

-- WoW Forever triggers emulate Shift/Ctrl/Alt (GamePadEmulateShift/Ctrl/Alt), so a paddle pressed while
-- holding LT or RT arrives as e.g. SHIFT-PADPADDLE1. Bind all 8 modifier combinations on unprefixed keys.
local MOD_PREFIXES = {
    "", "SHIFT-", "CTRL-", "ALT-",
    "CTRL-SHIFT-", "ALT-SHIFT-", "ALT-CTRL-", "ALT-CTRL-SHIFT-",
}
Paddles.MOD_PREFIXES = MOD_PREFIXES

-- TOGGLEPINGSYSTEM leaves a full-screen listener stuck waiting for a second tap; TOGGLEPINGLISTENER is safe.
local COMMAND_REMAP = {
    TOGGLEPINGSYSTEM = "TOGGLEPINGLISTENER",
}

local SLOT_BY_ID = {}
local SLOT_BY_DEFAULT_KEY = {}
for _, slot in ipairs(SLOTS) do
    SLOT_BY_ID[slot.id] = slot
    SLOT_BY_DEFAULT_KEY[slot.defaultKey] = slot.id
end

-- Gamepad-context commands that ClearOverrideBindings fails to clear on face buttons (Blizzard_Gamepad/Bindings.xml).
-- TOGGLEPINGSYSTEM is safely remapped to TOGGLEPINGLISTENER instead of blocked.
local BLOCKED_COMMANDS = {
    OPENRADIAL = true,
    TOGGLEUIFOCUS = true,
    GAMEPADLEFTMOD = true,
    GAMEPADRIGHTMOD = true,
    GAMEPADLEFTTARGETMODIFIER = true,
    GAMEPADRIGHTTARGETMODIFIER = true,
}

local IGNORED_CAPTURE_KEYS = {
    LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true,
    LALT = true, RALT = true, LMETA = true, RMETA = true,
    UNKNOWN = true,
}

local CAPTURE_TIMEOUT = 15

-- Of the controller's own buttons only the back paddles (and spare PAD5/PAD6) may be learned; B leaves the popup.
local function learnable(key)
    if type(key) ~= "string" or key == "" or IGNORED_CAPTURE_KEYS[key] then return false end
    local base = key:match("([^%-]+)$") or key
    if IGNORED_CAPTURE_KEYS[base] then return false end
    return not base:find("^PAD") or base:find("^PADPADDLE%d$") ~= nil or base == "PAD5" or base == "PAD6"
end

local PRESETS = {
    { id = "none", label = "None" },
    { id = "wheel", label = "Quick Wheel", run = function() if UI.QuickWheel then UI.QuickWheel.Toggle() end end },
    { id = "keyboard", label = "Chat Keyboard", run = function() if MonraKeyboard then MonraKeyboard.Toggle() end end },
    { id = "bags", label = "Toggle Bags", bind = "OPENALLBAGS" },
    { id = "map", label = "World Map", bind = "TOGGLEWORLDMAP" },
    { id = "jump", label = "Jump", bind = "JUMP" },
    { id = "interact", label = "Interact with Target", bind = "INTERACTTARGET" },
    { id = "targetenemy", label = "Target Nearest Enemy", bind = "TARGETNEARESTENEMY" },
    { id = "targetfriend", label = "Target Nearest Friend", bind = "TARGETNEARESTFRIEND" },
    { id = "assist", label = "Assist Target", bind = "ASSISTTARGET" },
    { id = "autorun", label = "Auto Run", bind = "TOGGLEAUTORUN" },
    { id = "ranks", label = "Check Spell Ranks", run = function()
        if UI.SpellRanks then UI.SpellRanks.Report() end
    end },
    { id = "spell", label = "Custom: Spell", custom = true },
    { id = "item", label = "Custom: Item", custom = true },
    { id = "macro", label = "Custom: Macro", custom = true },
    { id = "bind", label = "Custom: Keybind", custom = true },
}
Paddles.PRESETS = PRESETS

local byId = {}
for _, preset in ipairs(PRESETS) do byId[preset.id] = preset end

local owner, mapOwner, moHeader, captureFrame, captureText, captureHint, captureTarget, captureDone
local captureCandidate, captureTimer
local uiButtons = {}
local secureButtons = {}
local pending = false
local mapBound = false
local hookedEdit = false
local hookedPopups = false
local hookedPadPopups
local hookedPanels = false
local hookedFrames = setmetatable({}, { __mode = "k" })
local mapCombat = false
local pendingSignals = {}

local POPUP_FRAMES = {
    "StaticPopup1", "StaticPopup2", "StaticPopup3", "StaticPopup4",
    "ReadyCheckFrame", "GuildInviteFrame",
    "LFGDungeonReadyPopup", "LFGDungeonReadyDialog", "LFGDungeonReadyStatus",
    "LFGInvitePopup", "LFGListInviteDialog",
    "PVPReadyDialog", "PVPReadyPopup",
    "GameMenuFrame", "TradeFrame", "MonraBagFrame",
    "GamepadRadial", "LootFrame", "QuestFrame", "GossipFrame",
    "MerchantFrame", "StackSplitFrame", "SettingsPanel",
    "WorldMapFrame", "ContainerFrameCombinedBags", "CharacterFrame", "PlayerSpellsFrame",
    "MonraKeyboardFrame", "QuestTrackerProAsk",
}

-- Event -> signal slot and duration (seconds), nil duration clears the signal.
-- Covers WoW Forever popups even if a notification uses a custom frame name.
local SIGNAL_EVENTS = {
    PARTY_INVITE_REQUEST = { "party", 65 },
    PARTY_INVITE_CANCEL = { "party" },
    GROUP_JOINED = { "party" },
    GUILD_INVITE_REQUEST = { "guild", 65 },
    GUILD_INVITE_CANCEL = { "guild" },
    READY_CHECK = { "ready", 35 },
    READY_CHECK_FINISHED = { "ready" },
    LFG_PROPOSAL_SHOW = { "lfg", 45 },
    LFG_PROPOSAL_FAILED = { "lfg" },
    LFG_PROPOSAL_SUCCEEDED = { "lfg" },
    LFG_ROLE_CHECK_SHOW = { "role", 45 },
    LFG_ROLE_CHECK_HIDE = { "role" },
    TRADE_REQUEST = { "trade", 30 },
    TRADE_REQUEST_CANCEL = { "trade" },
    TRADE_SHOW = { "trade" },
    TRADE_CLOSED = { "trade" },
    DUEL_REQUESTED = { "duel", 30 },
    DUEL_FINISHED = { "duel" },
    DUEL_INBOUNDS = { "duel" },
    CONFIRM_SUMMON = { "summon", 125 },
    CANCEL_SUMMON = { "summon" },
    RESURRECT_REQUEST = { "rez", 65 },
    PLAYER_ALIVE = { "rez" },
    PLAYER_UNGHOST = { "rez" },
    NEW_MATCHMAKING_PARTY_INVITE = { "mm", 65 },
}

-- Popup dialog `which` values paired with signals so closing the dialog restores PADBACK immediately.
local WHICH_SIGNAL = {
    PARTY_INVITE = "party",
    PARTY_INVITE_XREALM = "party",
    GUILD_INVITE = "guild",
    CONFIRM_SUMMON = "summon",
    RESURRECT = "rez",
    RESURRECT_NO_TIMER = "rez",
    RESURRECT_NO_SICKNESS = "rez",
    DUEL_REQUESTED = "duel",
    DEATH = "rez",
}

local function normalizeSlot(idOrKey)
    if SLOT_BY_ID[idOrKey] then return idOrKey end
    if SLOT_BY_DEFAULT_KEY[idOrKey] then return SLOT_BY_DEFAULT_KEY[idOrKey] end
    return nil
end

local function store()
    local db = UI.DB()
    db.paddles = db.paddles or {}
    return db.paddles
end

-- Returns normalized table { key = string, action = string, value = string|nil } (migrates older string entries).
function Paddles.Config(idOrKey)
    local slotId = normalizeSlot(idOrKey)
    if not slotId then return nil end
    local s = store()
    local raw = s[slotId]
    local legacy = s[SLOT_BY_ID[slotId].defaultKey]
    if type(raw) ~= "table" then
        local actionId = type(raw) == "string" and raw or (type(legacy) == "string" and legacy or "none")
        if not byId[actionId] then actionId = "none" end
        raw = { action = actionId }
        s[slotId] = raw
        if legacy ~= nil then s[SLOT_BY_ID[slotId].defaultKey] = nil end
    end
    if not byId[raw.action] then raw.action = "none" end
    return raw
end

function Paddles.KeyOf(idOrKey)
    local slotId = normalizeSlot(idOrKey)
    if not slotId then return nil end
    local cfg = Paddles.Config(slotId)
    return (cfg and cfg.key) or SLOT_BY_ID[slotId].defaultKey
end

function Paddles.Get(idOrKey)
    local cfg = Paddles.Config(idOrKey)
    return cfg and cfg.action or "none"
end

function Paddles.Value(idOrKey)
    local cfg = Paddles.Config(idOrKey)
    return cfg and cfg.value or ""
end

-- true while a paddle already does something on this button
function Paddles.Uses(key)
    for _, slot in ipairs(SLOTS) do
        if Paddles.KeyOf(slot.id) == key and Paddles.Get(slot.id) ~= "none" then return true end
    end
    return false
end

function Paddles.Preset(id)
    return byId[id] or byId.none
end

function Paddles.ChoiceList()
    local list = {}
    for i, preset in ipairs(PRESETS) do list[i] = { preset.id, preset.label } end
    return list
end

function Paddles.SlotChoices()
    local list = {}
    for i, slot in ipairs(SLOTS) do list[i] = { slot.id, slot.label } end
    return list
end

function Paddles.IsBlockedCommand(cmd)
    if type(cmd) ~= "string" then return true end
    local upper = cmd:upper()
    return BLOCKED_COMMANDS[upper] == true or upper:match("^GAMEPADACTIONBUTTON%d+$") ~= nil
end

-- Returns the binding occupying `key` in either normal overrides or GamepadModeInGameCore, or nil.
function Paddles.CoreBindingOf(key)
    if type(key) ~= "string" or key == "" then return nil end
    if type(_G.GetBindingAction) == "function" then
        local ok, action = pcall(_G.GetBindingAction, key, true)
        if ok and type(action) == "string" and action ~= "" then return action end
    end
    local kb = _G.C_KeyBindings
    local ctx = _G.Enum and _G.Enum.BindingContext and _G.Enum.BindingContext.GamepadModeInGameCore
    if type(kb) == "table" and type(kb.GetBindingByKey) == "function" and ctx ~= nil then
        local ok, action = pcall(kb.GetBindingByKey, key, ctx)
        if ok and type(action) == "string" and action ~= "" then return action end
    end
    return nil
end

local function bindWithMods(targetOwner, priority, key, target, isClick)
    if type(key) ~= "string" or key == "" then return end
    local prefixes = key:find("%-") and { "" } or MOD_PREFIXES
    for _, prefix in ipairs(prefixes) do
        local combo = prefix .. key
        if isClick then
            SetOverrideBindingClick(targetOwner, priority, combo, target, "LeftButton")
        else
            SetOverrideBinding(targetOwner, priority, combo, target)
        end
    end
end

-- Matches WoW's enableMouseoverCast on secure paddle spells/items (helpful/harmful units under the cursor).
local MOUSEOVER_SNIPPET = [[
    local mo = self:GetAttribute("monra-mo")
    local unit
    if mo and UnitExists("mouseover") and (self:GetAttribute("monra-mo-any") or IsModifiedClick("MOUSEOVERCAST")) then
        if (mo == "help" and PlayerCanAssist("mouseover")) or (mo == "harm" and PlayerCanAttack("mouseover")) then
            unit = "mouseover"
        end
    end
    self:SetAttribute("unit", unit)
]]

local function mouseoverKind(kind, value)
    if not (type(_G.GetCVarBool) == "function" and _G.GetCVarBool("enableMouseoverCast")) then return nil end
    if not value then return nil end
    if kind == "spell" and _G.C_Spell then
        local okH, help = pcall(_G.C_Spell.IsSpellHelpful, value)
        if okH and help then return "help" end
        local okD, harm = pcall(_G.C_Spell.IsSpellHarmful, value)
        if okD and harm then return "harm" end
    elseif kind == "item" and _G.C_Item then
        local okH, help = pcall(_G.C_Item.IsHelpfulItem, value)
        if okH and help then return "help" end
        local okD, harm = pcall(_G.C_Item.IsHarmfulItem, value)
        if okD and harm then return "harm" end
    end
    return nil
end

local function makeUIButton(slotId)
    local name = "MonraUIPaddleUIBtn_" .. slotId
    local b = CreateFrame("Button", name, UIParent)
    b:SetSize(1, 1)
    b:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -30, 30)
    b:RegisterForClicks("AnyUp")
    b:SetScript("OnClick", function()
        local preset = byId[Paddles.Get(slotId)]
        if preset and preset.run then preset.run() end
    end)
    uiButtons[slotId] = b
    return b
end

local function makeSecureButton(slotId)
    local name = "MonraUIPaddleSecBtn_" .. slotId
    local b = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
    b:SetSize(1, 1)
    b:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -30, 30)
    b:RegisterForClicks("AnyDown", "AnyUp")
    if type(_G.SecureHandlerWrapScript) == "function" then
        if not moHeader then
            moHeader = CreateFrame("Frame", "MonraUIPaddleMOHeader", UIParent, "SecureHandlerBaseTemplate")
        end
        pcall(_G.SecureHandlerWrapScript, b, "OnClick", moHeader, MOUSEOVER_SNIPPET)
    end
    secureButtons[slotId] = b
    return b
end

local function clearSecure(b)
    if not b then return end
    b:SetAttribute("type", nil)
    b:SetAttribute("spell", nil)
    b:SetAttribute("item", nil)
    b:SetAttribute("macrotext", nil)
    b:SetAttribute("macro", nil)
    b:SetAttribute("monra-mo", nil)
    b:SetAttribute("monra-mo-any", nil)
    b:SetAttribute("unit", nil)
end

local function inGamepadStyle()
    local style = _G.C_InputInterfaceStyle
    local types = _G.Enum and _G.Enum.InputDeviceInterfaceType
    if type(style) == "table" and type(style.GetCurrentStyle) == "function"
        and type(types) == "table" and types.Gamepad ~= nil then
        local ok, current = pcall(style.GetCurrentStyle)
        if ok then return current == types.Gamepad end
    end
    return false
end

local function smartUses(key)
    local S = UI.SmartTriggers
    if not (S and S.Enabled and S.Enabled()) then return false end
    local slot = S.Slot and S.Slot(key)
    return slot ~= nil and ((slot.tap and slot.tap ~= "none") or (slot.hold and slot.hold ~= "none")) and true or false
end

local function editModeOpen()
    local E = _G.MonraEditMode
    return type(E) == "table" and type(E.IsOpen) == "function" and E.IsOpen() == true
end

function Paddles.ViewMap()
    return UI.DB().viewMap ~= false
end

-- The player's own buttons for the map and the party tools; as shipped View and LT + View.
Paddles.MAP_BUTTONS = {
    { "PADBACK", "View" },
    { "PADLSTICK", "Left stick press" },
    { "PADRSTICK", "Right stick press" },
}
Paddles.TOOL_COMBOS = {
    { "PADLTRIGGER PADBACK", "LT + View" },
    { "PADRTRIGGER PADBACK", "RT + View" },
    { "PADLTRIGGER PADLSTICK", "LT + left stick press" },
    { "PADRTRIGGER PADRSTICK", "RT + right stick press" },
    { "off", "Off" },
}

local function choice(list, value)
    for _, entry in ipairs(list) do
        if entry[1] == value then return value end
    end
    return list[1][1]
end

function Paddles.MapButton()
    return choice(Paddles.MAP_BUTTONS, UI.DB().mapButton)
end

function Paddles.ToolsChoice()
    return choice(Paddles.TOOL_COMBOS, UI.DB().toolsCombo)
end

-- trigger, button; nothing when switched off
function Paddles.ToolsCombo()
    return Paddles.ToolsChoice():match("^(%S+) (%S+)$")
end

local function hasPendingSignal()
    local now = GetTime and GetTime() or 0
    for key, expires in pairs(pendingSignals) do
        if expires > now then return true end
        pendingSignals[key] = nil
    end
    return false
end

local function popupWaiting()
    if hasPendingSignal() then return true end
    local mg = _G.MonraGamepad
    -- a pop-up of ours waits for View to be held: it goes before the map
    if type(mg) == "table" and type(mg.PopupWaiting) == "function" then
        local okP, waiting = pcall(mg.PopupWaiting)
        if okP and waiting == true then return true end
    end
    if type(mg) == "table" and type(mg.IsGameUIFocused) == "function" then
        local okF, focused = pcall(mg.IsGameUIFocused, nil, false)
        if okF and focused == true then return true end
    end
    if type(_G.StaticPopup_ForEachShownDialog) == "function" then
        local shown = false
        pcall(_G.StaticPopup_ForEachShownDialog, function() shown = true end)
        if shown then return true end
    end
    for _, name in ipairs(POPUP_FRAMES) do
        local f = _G[name]
        if f then
            local okV, vis = true, false
            if type(f.IsForbidden) == "function" then
                local okF, forb = pcall(f.IsForbidden, f)
                if not okF or forb then okV = false end
            end
            if okV then
                if type(f.IsVisible) == "function" then
                    okV, vis = pcall(f.IsVisible, f)
                elseif type(f.IsShown) == "function" then
                    okV, vis = pcall(f.IsShown, f)
                end
                if okV and vis then return true end
            end
        end
    end
    local mp = _G.MonraPopup
    if type(mp) == "table" and type(mp.Asking) == "function" then
        local ok, asking = pcall(mp.Asking)
        if ok and asking == true then return true end
    end
    return false
end

-- View is the game's own there: it returns to an open window
local function gameUsesView()
    local controls = _G.GamepadMode and _G.GamepadMode.FrameControlsManager
    if not (controls and controls.GetShownFrameCount) then return false end
    local ok, count = pcall(controls.GetShownFrameCount, controls)
    return ok and (count or 0) > 0
end

-- In a group the game would open the party tools with View. The map keeps View, the tools are LT + View.
local TOOLS = "CompactRaidFrameManagerToggleButtonForward"
local PREFIXES = { "", "SHIFT-", "CTRL-", "ALT-" } -- a held trigger may count as one of these

local function toolsAsked(trigger)
    local raid, pad = _G.CompactRaidFrameManager, _G.C_GamePad
    if not (raid and raid.IsShown and raid:IsShown()) then return false end
    if not (pad and pad.GetDeviceMappedState and pad.ButtonBindingToIndex) then return false end
    local state, index = pad.GetDeviceMappedState(), pad.ButtonBindingToIndex(trigger)
    return state ~= nil and index ~= nil and state.buttons[index + 1] == true
end

-- Another addon's button on a key (Who Won That's loot rolls, above all) is left on top of ours.
local function foreign(key)
    local now = GetBindingAction and GetBindingAction(key, true)
    return type(now) == "string" and now:match("^CLICK ") ~= nil
        and not now:match("^CLICK InputFunctionBindingButton") and not now:match("^CLICK " .. TOOLS)
end

local function recheckViewMap()
    if not mapOwner then return end
    if InCombatLockdown() then return end
    local free = inGamepadStyle() and not mapCombat and not editModeOpen() and not popupWaiting()
        and not gameUsesView()
    local function usable(key)
        return free and not smartUses(key) and not Paddles.Uses(key)
    end
    local map = Paddles.MapButton()
    if not (Paddles.ViewMap() and usable(map)) then map = "" end
    local trigger, tools = Paddles.ToolsCombo()
    if not (trigger and usable(tools) and toolsAsked(trigger)) then tools = "" end
    -- the same button: with its trigger held it is the tools
    if tools == map then map = "" end
    local want = map .. "|" .. tools
    if want == mapBound then return end
    ClearOverrideBindings(mapOwner)
    mapBound = want
    if map ~= "" and not foreign(map) then SetOverrideBinding(mapOwner, true, map, "TOGGLEWORLDMAP") end
    if tools ~= "" and not foreign(tools) then
        for _, prefix in ipairs(PREFIXES) do
            SetOverrideBindingClick(mapOwner, true, prefix .. tools, TOOLS, "LeftButton")
        end
    end
end

-- The trigger is asked often; and the game binds View again on its own, over ours, so ours is checked too.
local since = 0
local function watchView(_, elapsed)
    since = since + (elapsed or 0)
    if since < 0.1 or not mapBound or InCombatLockdown() then return end
    since = 0
    local map = mapBound:match("^([^|]+)|")
    if map and GetBindingAction and GetBindingAction(map, true) ~= "TOGGLEWORLDMAP" and not foreign(map) then
        mapBound = false
    end
    recheckViewMap()
end

-- A choice changed: bind again now (after a fight by itself).
function Paddles.SetShortcut(what, value)
    UI.DB()[what] = value
    recheckViewMap()
end

local function hookPopupFrames()
    for _, name in ipairs(POPUP_FRAMES) do
        local f = _G[name]
        if f and not hookedFrames[f] and type(f.HookScript) == "function" then
            hookedFrames[f] = true
            pcall(f.HookScript, f, "OnShow", function()
                recheckViewMap()
            end)
            pcall(f.HookScript, f, "OnHide", function(self)
                local sig = self and self.which and WHICH_SIGNAL[self.which]
                if sig then pendingSignals[sig] = nil end
                if _G.C_Timer and _G.C_Timer.After then
                    _G.C_Timer.After(0, recheckViewMap)
                else
                    recheckViewMap()
                end
            end)
        end
    end
    if not hookedPopups and type(_G.hooksecurefunc) == "function" then
        hookedPopups = true
        if type(_G.StaticPopup_Show) == "function" then
            pcall(_G.hooksecurefunc, "StaticPopup_Show", function()
                hookPopupFrames()
                recheckViewMap()
            end)
        end
        if type(_G.StaticPopup_Hide) == "function" then
            pcall(_G.hooksecurefunc, "StaticPopup_Hide", function(which)
                local sig = which and WHICH_SIGNAL[which]
                if sig then pendingSignals[sig] = nil end
                if _G.C_Timer and _G.C_Timer.After then
                    _G.C_Timer.After(0, recheckViewMap)
                else
                    recheckViewMap()
                end
            end)
        end
    end
end

local function onViewMapEvent(_, event)
    if event == "PLAYER_REGEN_DISABLED" then
        -- Last moment before combat lockdown: release PADBACK so mid-combat invites, rez and ready checks work.
        mapCombat = true
        recheckViewMap()
        return
    elseif event == "PLAYER_REGEN_ENABLED" then
        mapCombat = false
        hookPopupFrames()
        recheckViewMap()
        return
    elseif event == "INPUT_DEVICE_INTERFACE_TRANSITION" then
        hookPopupFrames()
        Paddles.Apply()
        return
    elseif event == "GROUP_ROSTER_UPDATE" then
        -- the raid manager shows or hides on this same event, maybe after us
        if _G.C_Timer and _G.C_Timer.After then _G.C_Timer.After(0, recheckViewMap) else recheckViewMap() end
        return
    end
    local info = SIGNAL_EVENTS[event]
    if info then
        local key, dur = info[1], info[2]
        if dur then
            local now = GetTime and GetTime() or 0
            local expires = now + dur
            pendingSignals[key] = expires
            if _G.C_Timer and _G.C_Timer.After then
                _G.C_Timer.After(dur + 0.1, function()
                    if pendingSignals[key] == expires then
                        pendingSignals[key] = nil
                        recheckViewMap()
                    end
                end)
                _G.C_Timer.After(0.05, function()
                    hookPopupFrames()
                    recheckViewMap()
                end)
            end
        else
            pendingSignals[key] = nil
        end
        hookPopupFrames()
        recheckViewMap()
    end
end

local function applyViewMap()
    if not mapOwner then
        mapOwner = CreateFrame("Frame", "MonraUIViewMapOwner", UIParent)
        mapOwner:SetScript("OnEvent", onViewMapEvent)
        mapOwner:SetScript("OnUpdate", watchView)
        if mapOwner.RegisterEvent then
            pcall(mapOwner.RegisterEvent, mapOwner, "INPUT_DEVICE_INTERFACE_TRANSITION")
            pcall(mapOwner.RegisterEvent, mapOwner, "PLAYER_REGEN_DISABLED")
            pcall(mapOwner.RegisterEvent, mapOwner, "PLAYER_REGEN_ENABLED")
            pcall(mapOwner.RegisterEvent, mapOwner, "GROUP_ROSTER_UPDATE")
            for eventName in pairs(SIGNAL_EVENTS) do
                pcall(mapOwner.RegisterEvent, mapOwner, eventName)
            end
        end
    end
    if not hookedEdit and type(_G.MonraEditMode) == "table" and type(_G.MonraEditMode.OnToggle) == "function" then
        hookedEdit = true
        _G.MonraEditMode.OnToggle(function() recheckViewMap() end)
    end
    local mg = _G.MonraGamepad
    if not hookedPadPopups and type(mg) == "table" and type(mg.OnPopupChanged) == "function" then
        hookedPadPopups = true
        mg.OnPopupChanged(function() recheckViewMap() end)
    end
    if not hookedPanels and type(_G.hooksecurefunc) == "function" then
        hookedPanels = true
        local function scheduleRecheck()
            if _G.C_Timer and _G.C_Timer.After then
                _G.C_Timer.After(0, recheckViewMap)
            else
                recheckViewMap()
            end
        end
        if type(_G.ShowUIPanel) == "function" then
            pcall(_G.hooksecurefunc, "ShowUIPanel", scheduleRecheck)
        end
        if type(_G.HideUIPanel) == "function" then
            pcall(_G.hooksecurefunc, "HideUIPanel", scheduleRecheck)
        end
    end
    hookPopupFrames()
    recheckViewMap()
end

function Paddles.SetViewMap(on)
    UI.DB().viewMap = on and true or false
    local applied = Paddles.Apply()
    if not applied and InCombatLockdown() then
        UI.Say("View / Back map binding saved; will apply after combat.")
    end
    return true
end

function Paddles.Apply()
    if not (SetOverrideBinding and ClearOverrideBindings and SetOverrideBindingClick) then return false end
    -- Create owner before checking lockdown so PLAYER_REGEN_ENABLED is registered even on a first call in combat.
    if not owner then
        owner = CreateFrame("Frame", "MonraUIPaddleOwner", UIParent)
        owner:SetScript("OnEvent", function(self, event)
            if event == "PLAYER_REGEN_ENABLED" and pending and not InCombatLockdown() then
                pending = false
                self:UnregisterEvent("PLAYER_REGEN_ENABLED")
                Paddles.Apply()
            end
        end)
    end
    if InCombatLockdown() then
        pending = true
        owner:RegisterEvent("PLAYER_REGEN_ENABLED")
        return false
    end
    pending = false
    ClearOverrideBindings(owner)
    for _, slot in ipairs(SLOTS) do
        local slotId = slot.id
        local cfg = Paddles.Config(slotId)
        local key = Paddles.KeyOf(slotId)
        local preset = byId[cfg.action]
        local value = cfg.value
        local sec = secureButtons[slotId]
        if sec then clearSecure(sec) end
        if key and preset then
            if preset.bind and not Paddles.IsBlockedCommand(preset.bind) then
                bindWithMods(owner, true, key, COMMAND_REMAP[preset.bind] or preset.bind, false)
            elseif preset.run then
                local b = uiButtons[slotId] or makeUIButton(slotId)
                bindWithMods(owner, true, key, b:GetName(), true)
            elseif preset.custom and type(value) == "string" and value ~= "" then
                if cfg.action == "bind" then
                    -- a CLICK binding names a button, and those names keep their case
                    local cmd = value:match("^[Cc][Ll][Ii][Cc][Kk] ") and ("CLICK " .. value:sub(7)) or value:upper()
                    if not Paddles.IsBlockedCommand(cmd) then
                        bindWithMods(owner, true, key, COMMAND_REMAP[cmd] or cmd, false)
                    end
                else
                    sec = sec or makeSecureButton(slotId)
                    local moKind = nil
                    if cfg.action == "spell" then
                        sec:SetAttribute("type", "spell")
                        sec:SetAttribute("spell", value)
                        moKind = mouseoverKind("spell", value)
                    elseif cfg.action == "item" then
                        local ground = UI.GroundItems
                        local command = ground and ground.Command(value)
                        if command then
                            sec:SetAttribute("type", "macro")
                            sec:SetAttribute("macrotext", command)
                        else
                            sec:SetAttribute("type", "item")
                            sec:SetAttribute("item", value)
                        end
                        moKind = mouseoverKind("item", value)
                    elseif cfg.action == "macro" then
                        sec:SetAttribute("type", "macro")
                        -- typed lines, or the name of one of the player's macros
                        if value:find("^%s*[/#]") then
                            sec:SetAttribute("macrotext", (value:gsub("\\n", "\n")))
                        else
                            sec:SetAttribute("macro", value)
                        end
                    end
                    sec:SetAttribute("monra-mo", moKind)
                    local mod = type(_G.GetModifiedClick) == "function" and _G.GetModifiedClick("MOUSEOVERCAST") or nil
                    sec:SetAttribute("monra-mo-any", (mod == nil or mod == "NONE") or nil)
                    bindWithMods(owner, true, key, sec:GetName(), true)
                end
            end
        end
    end
    applyViewMap()
    if UI.SmartTriggers and UI.SmartTriggers.Refresh then UI.SmartTriggers.Refresh() end
    return true
end

function Paddles.Set(idOrKey, actionId, value)
    local slotId = normalizeSlot(idOrKey)
    if not slotId or not byId[actionId] then return false end
    local trimmed
    if byId[actionId].custom and value ~= nil then
        trimmed = type(value) == "string" and value:match("^%s*(.-)%s*$") or ""
    end
    if actionId == "bind" and trimmed and trimmed ~= "" and Paddles.IsBlockedCommand(trimmed) then
        UI.Say("That command cannot be safely overridden on a gamepad button.")
        return false
    end
    local cfg = Paddles.Config(slotId)
    cfg.action = actionId
    if byId[actionId].custom then
        if trimmed ~= nil then
            cfg.value = trimmed ~= "" and trimmed or nil
        end
    else
        cfg.value = nil
    end
    local applied = Paddles.Apply()
    if not applied and InCombatLockdown() then
        UI.Say(slotId .. " saved; binding will apply after combat.")
    end
    return true
end

-- Assigns a learned key (e.g. "F13" from Steam Input or "PADPADDLE1"). Swaps keys if another paddle already uses it.
function Paddles.SetKey(idOrKey, newKey)
    local slotId = normalizeSlot(idOrKey)
    if not slotId then return false end
    local defaultKey = SLOT_BY_ID[slotId].defaultKey
    local normalized = (newKey == nil or newKey == "") and defaultKey or tostring(newKey):upper()
    -- the default needs no learning: a stick click could not be taken back otherwise
    if normalized ~= defaultKey and not learnable(normalized) then return false end
    local oldKey = Paddles.KeyOf(slotId)
    for _, other in ipairs(SLOTS) do
        if other.id ~= slotId and Paddles.KeyOf(other.id) == normalized then
            Paddles.Config(other.id).key = oldKey ~= other.defaultKey and oldKey or nil
        end
    end
    local cfg = Paddles.Config(slotId)
    cfg.key = normalized ~= defaultKey and normalized or nil
    Paddles.Apply()
    return true
end

function Paddles.ClearAll()
    wipe(store())
    return Paddles.Apply()
end

---------------------------------------------------------------------------
-- Key learning popup: enables keyboard/gamepad listening ONLY while open.
---------------------------------------------------------------------------
local function cancelCaptureTimer()
    if captureTimer and captureTimer.Cancel then
        captureTimer:Cancel()
    end
    captureTimer = nil
end

local function stopCapture(key)
    cancelCaptureTimer()
    local target = captureTarget
    local cb = captureDone
    captureTarget, captureDone, captureCandidate = nil, nil, nil
    if captureFrame then
        if not InCombatLockdown() and captureFrame.SetPropagateKeyboardInput then
            pcall(captureFrame.SetPropagateKeyboardInput, captureFrame, true)
        end
        captureFrame:EnableKeyboard(false)
        if captureFrame.EnableGamePadButton then
            pcall(captureFrame.EnableGamePadButton, captureFrame, false)
        end
        captureFrame:Hide()
    end
    if target and key then
        if Paddles.SetKey(target, key) then
            UI.Say(SLOT_BY_ID[target].label .. " bound to " .. tostring(key):upper() .. ".")
        end
    end
    if cb then cb(target, key) end
end

local function formatUsedWarning(key)
    local used = Paddles.CoreBindingOf(key)
    if not used then return "" end
    local named = _G["BINDING_NAME_" .. used]
    local label = (type(named) == "string" and named ~= "") and named or used:match("^CLICK ([^:]+)") or used
    return "\n|cffff8800Already used for: " .. label .. "|r"
end

local function resetCaptureTimer()
    cancelCaptureTimer()
    if _G.C_Timer and _G.C_Timer.NewTimer then
        captureTimer = _G.C_Timer.NewTimer(CAPTURE_TIMEOUT, function()
            captureTimer = nil
            if captureTarget then
                stopCapture(nil)
                UI.Say("Button learning timed out.")
            end
        end)
    end
end

local function handleCapturePress(rawKey)
    if not captureTarget or not learnable(rawKey) then return end
    local key = rawKey:upper()
    resetCaptureTimer()
    if captureCandidate == key then
        stopCapture(key)
    else
        captureCandidate = key
        if captureText then
            captureText:SetText("Press " .. key .. " again to bind to " .. SLOT_BY_ID[captureTarget].label
                .. formatUsedWarning(key))
        end
    end
end

local function makeChord(key)
    if type(_G.CreateKeyChordStringUsingMetaKeyState) == "function" then
        local ok, chord = pcall(_G.CreateKeyChordStringUsingMetaKeyState, key)
        if ok and type(chord) == "string" and chord ~= "" then return chord end
    end
    return key
end

function Paddles.CancelCapture()
    stopCapture(nil)
end

local function buildCapture()
    captureFrame = CreateFrame("Frame", "MonraUIPaddleCapture", UIParent)
    captureFrame:SetSize(400, 146)
    captureFrame:SetPoint("CENTER", 0, 80)
    captureFrame:SetFrameStrata("FULLSCREEN_DIALOG")
    captureFrame:EnableMouse(true)
    captureFrame:Hide()

    local bg = P.slice(captureFrame, "box6.tga", 8, "BACKGROUND", -6)
    bg:SetAllPoints()
    bg:SetVertexColor(0.06, 0.055, 0.052, 0.96)
    local line = P.slice(captureFrame, "box6line.tga", 8, "BORDER", 0)
    line:SetAllPoints()
    line:SetVertexColor(0.89, 0.75, 0.47, 0.65)

    local title = P.words(captureFrame, 14, P.CREAM, true, "CENTER")
    title:SetPoint("TOP", 0, -18)
    title:SetText("Learn button key")

    captureText = P.words(captureFrame, 12, P.TEXT, false, "CENTER")
    captureText:SetPoint("CENTER", 0, 2)

    captureHint = P.words(captureFrame, 10.5, P.MUTED, false, "CENTER")
    captureHint:SetPoint("BOTTOM", 0, 14)
    captureHint:SetText("PADPADDLE1-4, Steam keys (F13-F16, chords), Mouse3-5. Press twice to confirm. Esc/B cancels.")

    captureFrame:SetScript("OnKeyDown", function(_, key)
        if key == "ESCAPE" then return stopCapture(nil) end
        -- Guard against duplicate delivery when a gamepad button also fires OnKeyDown.
        if type(key) == "string" and key:find("^PAD") then return end
        handleCapturePress(makeChord(key))
    end)
    captureFrame:SetScript("OnGamePadButtonDown", function(_, button)
        if button == "PAD2" then return stopCapture(nil) end
        handleCapturePress(button)
    end)
    captureFrame:SetScript("OnMouseDown", function(_, button)
        local num = button == "MiddleButton" and "3" or (type(button) == "string" and button:match("^Button(%d+)$"))
        if num then handleCapturePress(makeChord("BUTTON" .. num)) end
    end)
    captureFrame:SetScript("OnHide", function()
        if captureTarget then stopCapture(nil) end
    end)
    captureFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
    captureFrame:SetScript("OnEvent", function()
        if captureTarget then
            stopCapture(nil)
            UI.Say("Button learning cancelled by combat.")
        end
    end)
end

function Paddles.StartCapture(idOrKey, onDone)
    local slotId = normalizeSlot(idOrKey)
    if not slotId then return false end
    if InCombatLockdown() then
        UI.Say("Buttons cannot be learned in combat.")
        return false
    end
    if not captureFrame then buildCapture() end
    captureTarget = slotId
    captureDone = onDone
    captureCandidate = nil
    captureText:SetText("Press the key for " .. SLOT_BY_ID[slotId].label .. "...")
    captureFrame:Show()
    if captureFrame.SetPropagateKeyboardInput then
        pcall(captureFrame.SetPropagateKeyboardInput, captureFrame, false)
    end
    captureFrame:EnableKeyboard(true)
    if captureFrame.EnableGamePadButton then
        pcall(captureFrame.EnableGamePadButton, captureFrame, true)
    end
    resetCaptureTimer()
    return true
end

function Paddles.Describe()
    local parts = {}
    for _, slot in ipairs(SLOTS) do
        local cfg = Paddles.Config(slot.id)
        local action = cfg.action
        if byId[action].custom and cfg.value then
            action = action .. ":" .. cfg.value
        end
        parts[#parts + 1] = string.format("%s [%s] -> %s", slot.id, Paddles.KeyOf(slot.id), action)
    end
    return table.concat(parts, " | ")
end

function Paddles.Command(rest)
    local slotId, action, value = rest:match("^(%S+)%s*(%S*)%s*(.*)$")
    if not slotId or slotId == "" then
        UI.Say("Paddles: " .. Paddles.Describe() .. " | viewmap: " .. (Paddles.ViewMap() and "on" or "off"))
        return
    end
    if slotId:lower() == "viewmap" then
        action = (action or ""):lower()
        local on = action == "on" or (action ~= "off" and not Paddles.ViewMap())
        Paddles.SetViewMap(on)
        UI.Say("View / Back button -> World Map: " .. (on and "on" or "off"))
        return
    end
    slotId = slotId:upper()
    if not normalizeSlot(slotId) then
        UI.Say("/mui paddle viewmap on|off | L4|R4|L5|R5 learn | reset | <preset> | spell/item/macro/bind <value>")
        return
    end
    action = (action or ""):lower()
    if action == "learn" then
        Paddles.StartCapture(slotId)
    elseif action == "reset" then
        Paddles.SetKey(slotId, nil)
        Paddles.Set(slotId, "none", nil)
        UI.Say(slotId .. " reset.")
    elseif byId[action] then
        local trimmed = (value or ""):match("^%s*(.-)%s*$")
        if Paddles.Set(slotId, action, trimmed ~= "" and trimmed or nil) then
            UI.Say(slotId .. " [" .. Paddles.KeyOf(slotId) .. "] -> " .. action
                .. (trimmed ~= "" and (": " .. trimmed) or ""))
        end
    else
        UI.Say("/mui paddle L4|R4|L5|R5 learn | reset | wheel | keyboard | jump | spell/item/macro/bind <value>")
    end
end

UI.Module("autopad", Paddles.Apply)
