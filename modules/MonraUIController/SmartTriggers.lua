-- Tap vs Hold / Long-Press triggers for gamepad buttons (non-combat UI shortcuts only).
-- Configured buttons are captured out of combat via override-bound click buttons (all 8 modifier prefixes)
-- so the underlying game binding does not fire on tap while waiting for hold threshold.
-- Holding past the threshold fires the hold action once and suppresses the tap action on release.
local UI = MonraUI.UI

local Smart = {}
UI.SmartTriggers = Smart

local DEFAULT_HOLD = 0.35
local MIN_HOLD, MAX_HOLD = 0.20, 0.70
local STALE_AFTER = 3.0 -- expire stuck presses if a modal dialog swallowed OnGamePadButtonUp
local MOD_PREFIXES = {
    "", "SHIFT-", "CTRL-", "ALT-",
    "CTRL-SHIFT-", "ALT-SHIFT-", "ALT-CTRL-", "ALT-CTRL-SHIFT-",
}

local ACTIONS = {
    { id = "none", label = "None" },
    { id = "wheel", label = "Quick Wheel", run = function() if UI.QuickWheel then UI.QuickWheel.Toggle() end end },
    { id = "keyboard", label = "Chat Keyboard", run = function() if MonraKeyboard then MonraKeyboard.Toggle() end end },
    { id = "bags", label = "Toggle Bags", run = function() if ToggleAllBags then ToggleAllBags() end end },
    -- (no World Map here: opened from addon code it can taint the map for a later fight; a paddle has it)
    { id = "edit", label = "Edit UI", run = function() UI.SetUnlocked(not UI.IsUnlocked()) end },
    { id = "ranks", label = "Check Spell Ranks", run = function()
        if UI.SpellRanks then UI.SpellRanks.Report() end
    end },
    { id = "conflicts", label = "Who does what", run = function() UI.ShowConflicts() end },
}
Smart.ACTIONS = ACTIONS

local KEYS = {
    { "PADBACK", "Back / Select" },
    { "PADLSTICK", "Left Stick (L3)" },
    { "PADRSTICK", "Right Stick (R3)" },
    { "PADPADDLE1", "Paddle 1" },
    { "PADPADDLE2", "Paddle 2" },
    { "PADPADDLE3", "Paddle 3" },
    { "PADPADDLE4", "Paddle 4" },
}
Smart.KEYS = KEYS

local byAction = {}
for _, a in ipairs(ACTIONS) do byAction[a.id] = a end

local active = {} -- key -> { downAt = number, fired = boolean }
local listener, smartOwner, ready, hookHandler
local clickButtons = {}
local combatLocked = false
local hookedPanels = false
local hookedPopups = false
local hookedFrames = setmetatable({}, { __mode = "k" })

local POPUP_FRAMES = {
    "StaticPopup1", "StaticPopup2", "StaticPopup3", "StaticPopup4",
    "ReadyCheckFrame", "GuildInviteFrame", "GameMenuFrame", "GamepadRadial",
    "MonraKeyboardFrame", "QuestTrackerProAsk",
}

local function locked()
    return combatLocked or InCombatLockdown()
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

local function gameHasUI()
    local mg = _G.MonraGamepad
    if type(mg) == "table" and type(mg.IsGameUIFocused) == "function" then
        local ok, focused = pcall(mg.IsGameUIFocused, nil, false)
        if ok and focused == true then return true end
    end
    return false
end

local function db()
    local store = UI.DB()
    store.smartTriggers = store.smartTriggers or {}
    return store.smartTriggers
end

function Smart.Enabled()
    return db().enabled == true
end

local function stopUpdate()
    if listener and next(active) == nil then
        listener:SetScript("OnUpdate", nil)
    end
end

local function startUpdate()
    if listener then
        listener:SetScript("OnUpdate", function()
            Smart.Tick()
        end)
    end
end

local function unbindOverrides()
    if smartOwner and not InCombatLockdown() and ClearOverrideBindings then
        ClearOverrideBindings(smartOwner)
    end
end

local function smartButton(key)
    local b = clickButtons[key]
    if b then return b end
    b = CreateFrame("Button", "MonraUISmartBtn_" .. key, UIParent)
    b:SetSize(1, 1)
    b:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -60, 60)
    b:RegisterForClicks("AnyDown", "AnyUp")
    b:SetScript("OnClick", function(_, _, down)
        if down then
            Smart.Down(key)
        else
            Smart.Up(key)
        end
    end)
    clickButtons[key] = b
    return b
end

local function bindOverrides()
    if not (smartOwner and SetOverrideBindingClick and ClearOverrideBindings) then return end
    if locked() then return end
    ClearOverrideBindings(smartOwner)
    if not Smart.Enabled() or not inGamepadStyle() or gameHasUI() then return end
    for _, entry in ipairs(KEYS) do
        local key = entry[1]
        local slot = Smart.Slot(key)
        local usedByPaddle = UI.Paddles and UI.Paddles.Uses and UI.Paddles.Uses(key)
        if (slot.tap or slot.hold) and not usedByPaddle then
            local btn = smartButton(key)
            for _, prefix in ipairs(MOD_PREFIXES) do
                SetOverrideBindingClick(smartOwner, true, prefix .. key, btn:GetName(), "LeftButton")
            end
        end
    end
end

local function detach()
    wipe(active)
    stopUpdate()
    unbindOverrides()
    if not listener or InCombatLockdown() then return end
    if ready and listener.EnableGamePadButton then
        pcall(listener.EnableGamePadButton, listener, false)
        listener:SetScript("OnGamePadButtonDown", nil)
        listener:SetScript("OnGamePadButtonUp", nil)
        ready = false
    end
end

local function attach()
    if not Smart.Enabled() or locked() or not listener then return end
    bindOverrides()
    -- Fallback pass-through listener only when override bindings are unavailable (e.g. headless tests).
    if ready or (SetOverrideBindingClick and ClearOverrideBindings) then return end
    if not listener.EnableGamePadButton then return end
    if listener.SetPropagateKeyboardInput then pcall(listener.SetPropagateKeyboardInput, listener, true) end
    local ok = pcall(listener.EnableGamePadButton, listener, true)
    if not ok then return end
    listener:SetScript("OnGamePadButtonDown", function(_, key) Smart.Down(key) end)
    listener:SetScript("OnGamePadButtonUp", function(_, key) Smart.Up(key) end)
    ready = true
end

function Smart.SetEnabled(on)
    db().enabled = on and true or false
    if db().enabled then
        attach()
    else
        detach()
    end
    if UI.Paddles and UI.Paddles.Apply then UI.Paddles.Apply() end
end

function Smart.Threshold()
    local v = tonumber(db().threshold) or DEFAULT_HOLD
    if v < MIN_HOLD then return MIN_HOLD end
    if v > MAX_HOLD then return MAX_HOLD end
    return v
end

function Smart.SetThreshold(seconds)
    local v = tonumber(seconds)
    if not v then return false end
    db().threshold = math.max(MIN_HOLD, math.min(MAX_HOLD, v))
    return true
end

function Smart.Slot(key)
    local slots = db().slots or {}
    return slots[key] or {}
end

function Smart.SetSlot(key, kind, actionId)
    if kind ~= "tap" and kind ~= "hold" then return false end
    if not byAction[actionId] then return false end
    local store = db()
    store.slots = store.slots or {}
    store.slots[key] = store.slots[key] or {}
    store.slots[key][kind] = actionId ~= "none" and actionId or nil
    if not store.slots[key].tap and not store.slots[key].hold then
        store.slots[key] = nil
    end
    if key == "PADBACK" and UI.Paddles and UI.Paddles.Apply then UI.Paddles.Apply() end
    if Smart.Enabled() then bindOverrides() else unbindOverrides() end
    return true
end

function Smart.ActionChoices()
    local list = {}
    for i, a in ipairs(ACTIONS) do list[i] = { a.id, a.label } end
    return list
end

-- Test hook lets headless scenarios assert which action fired without requiring real frames.
function Smart.SetHandler(fn)
    hookHandler = fn
end

local function fire(actionId, kind, key)
    if hookHandler then hookHandler(actionId, kind, key) end
    local action = byAction[actionId]
    if action and action.run then action.run() end
end

function Smart.Reset()
    wipe(active)
    stopUpdate()
end

-- Pure state-machine entry points (also called directly by unit tests).
function Smart.Down(key, now)
    if not Smart.Enabled() or locked() then return false end
    -- one press, one action: the paddle set on this button comes first
    if UI.Paddles and UI.Paddles.Uses(key) then return false end
    local slot = Smart.Slot(key)
    if not slot.tap and not slot.hold then return false end
    local t = now or (GetTime and GetTime() or 0)
    local existing = active[key]
    if existing and (t - existing.downAt) <= STALE_AFTER then return false end
    active[key] = { downAt = t, fired = false }
    startUpdate()
    return true
end

function Smart.Tick(now)
    if not Smart.Enabled() or locked() then
        Smart.Reset()
        return
    end
    local t = now or (GetTime and GetTime() or 0)
    local limit = Smart.Threshold()
    for key, state in pairs(active) do
        if (t - state.downAt) > STALE_AFTER then
            active[key] = nil
        elseif not state.fired and (t - state.downAt) >= limit then
            state.fired = true
            local slot = Smart.Slot(key)
            if slot.hold then fire(slot.hold, "hold", key) end
        end
    end
    stopUpdate()
end

function Smart.Up(key, now)
    local state = active[key]
    if not state then return nil end
    active[key] = nil
    stopUpdate()
    if state.fired or not Smart.Enabled() or locked() then return nil end
    local slot = Smart.Slot(key)
    local t = now or (GetTime and GetTime() or 0)
    if (t - state.downAt) >= Smart.Threshold() then
        if slot.hold then
            fire(slot.hold, "hold", key)
            return "hold"
        end
        return nil
    end
    if slot.tap then
        fire(slot.tap, "tap", key)
        return "tap"
    end
    return nil
end

function Smart.Refresh()
    if Smart.Enabled() then
        bindOverrides()
    else
        unbindOverrides()
    end
end

local function hookPopupFrames()
    local function resync()
        if _G.C_Timer and _G.C_Timer.After then
            _G.C_Timer.After(0, Smart.Refresh)
        else
            Smart.Refresh()
        end
    end
    for _, name in ipairs(POPUP_FRAMES) do
        local f = _G[name]
        if f and not hookedFrames[f] and type(f.HookScript) == "function" then
            hookedFrames[f] = true
            pcall(f.HookScript, f, "OnShow", resync)
            pcall(f.HookScript, f, "OnHide", resync)
        end
    end
    if not hookedPopups and type(_G.hooksecurefunc) == "function" then
        hookedPopups = true
        if type(_G.StaticPopup_Show) == "function" then
            pcall(_G.hooksecurefunc, "StaticPopup_Show", function()
                hookPopupFrames()
                resync()
            end)
        end
        if type(_G.StaticPopup_Hide) == "function" then
            pcall(_G.hooksecurefunc, "StaticPopup_Hide", resync)
        end
    end
end

local function start()
    if listener then return end
    listener = CreateFrame("Frame", "MonraUISmartTriggerListener", UIParent)
    smartOwner = CreateFrame("Frame", "MonraUISmartOwner", UIParent)
    listener:SetFrameStrata("LOW")
    listener:RegisterEvent("PLAYER_REGEN_DISABLED")
    listener:RegisterEvent("PLAYER_REGEN_ENABLED")
    pcall(listener.RegisterEvent, listener, "PLAYER_ENTERING_WORLD")
    pcall(listener.RegisterEvent, listener, "INPUT_DEVICE_INTERFACE_TRANSITION")
    listener:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then
            combatLocked = true
            detach()
        elseif event == "PLAYER_REGEN_ENABLED" then
            combatLocked = false
            hookPopupFrames()
            if Smart.Enabled() then attach() else detach() end
        elseif event == "PLAYER_ENTERING_WORLD" or event == "INPUT_DEVICE_INTERFACE_TRANSITION" then
            hookPopupFrames()
            if Smart.Enabled() then attach() else detach() end
        end
    end)
    if not hookedPanels and type(_G.hooksecurefunc) == "function" then
        hookedPanels = true
        local function resync()
            if _G.C_Timer and _G.C_Timer.After then
                _G.C_Timer.After(0, Smart.Refresh)
            else
                Smart.Refresh()
            end
        end
        if type(_G.ShowUIPanel) == "function" then pcall(_G.hooksecurefunc, "ShowUIPanel", resync) end
        if type(_G.HideUIPanel) == "function" then pcall(_G.hooksecurefunc, "HideUIPanel", resync) end
    end
    hookPopupFrames()
    -- Only listen/bind when the user actually enables Tap / Hold triggers.
    if Smart.Enabled() then attach() end
end

UI.Module("autopad", start)
