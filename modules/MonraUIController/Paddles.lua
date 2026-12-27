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

local SLOTS = {
    { id = "L4", label = "Back paddle L4", defaultKey = "PADPADDLE1" },
    { id = "R4", label = "Back paddle R4", defaultKey = "PADPADDLE2" },
    { id = "L5", label = "Back paddle L5", defaultKey = "PADPADDLE3" },
    { id = "R5", label = "Back paddle R5", defaultKey = "PADPADDLE4" },
}
Paddles.SLOTS = SLOTS

-- Keep KEYS / default-key aliases for callers that address slots by PADPADDLE1..4.
local KEYS = { "PADPADDLE1", "PADPADDLE2", "PADPADDLE3", "PADPADDLE4" }
Paddles.KEYS = KEYS

local SLOT_BY_ID = {}
local SLOT_BY_DEFAULT_KEY = {}
for _, slot in ipairs(SLOTS) do
    SLOT_BY_ID[slot.id] = slot
    SLOT_BY_DEFAULT_KEY[slot.defaultKey] = slot.id
end

-- Gamepad-context commands that ClearOverrideBindings fails to clear on face buttons (Blizzard_Gamepad/Bindings.xml).
local BLOCKED_COMMANDS = {
    OPENRADIAL = true,
    TOGGLEUIFOCUS = true,
    TOGGLEPINGSYSTEM = true,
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

-- Of the controller's own buttons only the back paddles may be learned; B leaves the popup.
local function learnable(key)
    if IGNORED_CAPTURE_KEYS[key] then return false end
    return not key:find("^PAD") or key:find("^PADPADDLE%d$") ~= nil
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

local owner, captureFrame, captureText, captureTarget, captureDone
local uiButtons = {}
local secureButtons = {}
local pending = false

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
    secureButtons[slotId] = b
    return b
end

local function clearSecure(b)
    if not b then return end
    b:SetAttribute("type", nil)
    b:SetAttribute("spell", nil)
    b:SetAttribute("item", nil)
    b:SetAttribute("macrotext", nil)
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
                SetOverrideBinding(owner, true, key, preset.bind)
            elseif preset.run then
                local b = uiButtons[slotId] or makeUIButton(slotId)
                SetOverrideBindingClick(owner, true, key, b:GetName(), "LeftButton")
            elseif preset.custom and type(value) == "string" and value ~= "" then
                if cfg.action == "bind" then
                    -- a CLICK binding names a button, and those names keep their case
                    local cmd = value:match("^[Cc][Ll][Ii][Cc][Kk] ") and ("CLICK " .. value:sub(7)) or value:upper()
                    if not Paddles.IsBlockedCommand(cmd) then
                        SetOverrideBinding(owner, true, key, cmd)
                    end
                else
                    sec = sec or makeSecureButton(slotId)
                    if cfg.action == "spell" then
                        sec:SetAttribute("type", "spell")
                        sec:SetAttribute("spell", value)
                    elseif cfg.action == "item" then
                        sec:SetAttribute("type", "item")
                        sec:SetAttribute("item", value)
                    elseif cfg.action == "macro" then
                        sec:SetAttribute("type", "macro")
                        sec:SetAttribute("macrotext", (value:gsub("\\n", "\n")))
                    end
                    SetOverrideBindingClick(owner, true, key, sec:GetName(), "LeftButton")
                end
            end
        end
    end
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
    if IGNORED_CAPTURE_KEYS[normalized] then return false end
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
local function stopCapture(key)
    local target = captureTarget
    local cb = captureDone
    captureTarget, captureDone = nil, nil
    if captureFrame then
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

function Paddles.CancelCapture()
    stopCapture(nil)
end

local function buildCapture()
    captureFrame = CreateFrame("Frame", "MonraUIPaddleCapture", UIParent)
    captureFrame:SetSize(360, 126)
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
    captureText:SetPoint("CENTER", 0, -2)

    local hint = P.words(captureFrame, 10.5, P.MUTED, false, "CENTER")
    hint:SetPoint("BOTTOM", 0, 14)
    hint:SetText("Works with PADPADDLE1-4 and Steam Input keys (F13-F16). Esc or B cancels.")

    captureFrame:SetScript("OnKeyDown", function(_, key)
        if key == "ESCAPE" then return stopCapture(nil) end
        if not learnable(key) then return end
        stopCapture(key)
    end)
    captureFrame:SetScript("OnGamePadButtonDown", function(_, button)
        if button == "PAD2" then return stopCapture(nil) end
        if not learnable(button) then return end
        stopCapture(button)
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
    captureText:SetText("Press the key for " .. SLOT_BY_ID[slotId].label .. "...")
    captureFrame:Show()
    captureFrame:EnableKeyboard(true)
    if captureFrame.EnableGamePadButton then
        pcall(captureFrame.EnableGamePadButton, captureFrame, true)
    end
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
        UI.Say("Paddles: " .. Paddles.Describe())
        return
    end
    slotId = slotId:upper()
    if not normalizeSlot(slotId) then
        UI.Say("/mui paddle L4|R4|L5|R5 learn | reset | <preset> | spell/item/macro/bind <value>")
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
