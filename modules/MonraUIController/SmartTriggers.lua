-- Tap vs Hold / Long-Press triggers for gamepad buttons (non-combat UI shortcuts only).
-- Listens on a non-blocking pass-through frame so game and secure combat bindings stay untouched and untainted.
-- Holding a configured button past the threshold fires its hold action once and suppresses the tap action on release.
local UI = MonraUI.UI

local Smart = {}
UI.SmartTriggers = Smart

local DEFAULT_HOLD = 0.35
local MIN_HOLD, MAX_HOLD = 0.20, 0.70
local STALE_AFTER = 3.0 -- expire stuck presses if a modal dialog swallowed OnGamePadButtonUp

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
local listener, ready, hookHandler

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

local function detach()
    wipe(active)
    stopUpdate()
    if not listener or InCombatLockdown() then return end
    if ready and listener.EnableGamePadButton then
        pcall(listener.EnableGamePadButton, listener, false)
        listener:SetScript("OnGamePadButtonDown", nil)
        listener:SetScript("OnGamePadButtonUp", nil)
        ready = false
    end
end

local function attach()
    if ready or not Smart.Enabled() or InCombatLockdown() or not listener then return end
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
    if not Smart.Enabled() or InCombatLockdown() then return false end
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
    if not Smart.Enabled() or InCombatLockdown() then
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
    if state.fired or not Smart.Enabled() or InCombatLockdown() then return nil end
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

local function start()
    if listener then return end
    listener = CreateFrame("Frame", "MonraUISmartTriggerListener", UIParent)
    listener:SetFrameStrata("LOW")
    listener:RegisterEvent("PLAYER_REGEN_DISABLED")
    listener:RegisterEvent("PLAYER_REGEN_ENABLED")
    listener:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then
            detach()
        elseif Smart.Enabled() then
            attach()
        else
            detach()
        end
    end)
    -- Only listen to gamepad buttons when the user actually enables Tap / Hold triggers.
    if Smart.Enabled() then attach() end
end

UI.Module("autopad", start)
