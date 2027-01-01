-- Turns WoW Forever's Gamepad UI on when the controller is used, and off again when the keyboard is played with
-- again. It only writes the game's own setting (InputDeviceInterfaceStyle, what Options > Gamepad does); the game
-- reloads the interface on a switch. Never in a fight.
-- The game refuses that setting from addon code ("Interface action failed because of an AddOn"). So the keys that are
-- about to be pressed are bound to a secure button beforehand, which runs /console: the press itself switches.
local UI = MonraUI.UI

local CVAR = "InputDeviceInterfaceStyle"
local COOLDOWN = 10 -- seconds between two switches, kept across the reload
local PAD_GRACE = 2 -- the pad's cursor clicks like a mouse and can send keys: not the keyboard right after it
local MKB_PRESSES, MKB_WINDOW = 3, 5 -- one stray key must not reload the interface
local PAD_PRESSES, PAD_WINDOW = 2, 4 -- one accidental pad bump must not reload the interface
local PAD_ARM_DELAY = 0.4 -- long enough for a tap to be let go: its release must not be what switches
local SWITCH = "MonraUIInputSwitch"

local PAD_KEYS = { "PAD1", "PAD2", "PAD3", "PAD4", "PAD5", "PAD6", "PADDUP", "PADDDOWN", "PADDLEFT", "PADDRIGHT",
    "PADLSHOULDER", "PADRSHOULDER", "PADLTRIGGER", "PADRTRIGGER", "PADLSTICK", "PADRSTICK", "PADFORWARD", "PADBACK" }
local MOVES = { "MOVEFORWARD", "MOVEBACKWARD", "STRAFELEFT", "STRAFERIGHT", "TURNLEFT", "TURNRIGHT", "JUMP",
    "SITORSTAND", "TOGGLEAUTORUN" }
for i = 1, 12 do MOVES[#MOVES + 1] = "ACTIONBUTTON" .. i end
-- The keys one plays with, aligned with MOVES so counted presses match the bindings that arm the switch.
local PLAYING = { "^MOVEFORWARD$", "^MOVEBACKWARD$", "^STRAFELEFT$", "^STRAFERIGHT$", "^TURNLEFT$", "^TURNRIGHT$",
    "^JUMP$", "^SITORSTAND$", "^TOGGLEAUTORUN$", "^ACTIONBUTTON%d+$" }

local InputMode = {}
UI.InputMode = InputMode

local getCVar = (C_CVar and C_CVar.GetCVar) or GetCVar
local setCVar = (C_CVar and C_CVar.SetCVar) or SetCVar

local listener, button, target, ready
local lastPad, presses, padPresses = 0, {}, {}
local padArmPending = false
local combatLocked = false

local function settings()
    local db = UI.DB()
    db.inputMode = db.inputMode or {}
    return db.inputMode
end

-- Off: the pad turns the Gamepad UI on and it stays, whatever is done with the keyboard.
function InputMode.SwitchesBack()
    return settings().back ~= false
end

local function fighting()
    return combatLocked or InCombatLockdown() or UnitAffectingCombat("player") or UnitAffectingCombat("pet")
end

local function current()
    return C_InputInterfaceStyle.GetCurrentStyle()
end

local function disarm()
    if not button or InCombatLockdown() then return end
    target = nil
    ClearOverrideBindings(button)
end

local function bind(key)
    if key then SetOverrideBindingClick(button, true, key, SWITCH, "LeftButton") end
end

-- From now on the next of these presses switches to `style`.
local function arm(style)
    if fighting() or current() == style or time() - (settings().switchedAt or 0) < COOLDOWN then return end
    disarm()
    target = style
    button:SetAttribute("macrotext", "/console " .. CVAR .. " " .. style)
    if style == Enum.InputDeviceInterfaceType.Gamepad then
        for _, key in ipairs(PAD_KEYS) do bind(key) end
    else
        for _, action in ipairs(MOVES) do
            local first, second = GetBindingKey(action)
            bind(first)
            bind(second)
        end
    end
end

-- With the keyboard and mouse, the pad switch is armed a moment after a first press (PAD_PRESSES = 2).
local function watch()
    disarm()
    wipe(presses)
    wipe(padPresses)
    padArmPending = false
end

function InputMode.SetSwitchesBack(on)
    settings().back = on and true or false
    wipe(presses)
    if not on and target == Enum.InputDeviceInterfaceType.Mkb then disarm() end
end

-- Leaving the Gamepad UI, the game puts Edit Mode on its "Modern" preset. The layout in use before the pad is
-- remembered and put back.
local function rememberLayout()
    if not (C_EditMode and C_EditMode.GetLayouts) then return end
    local info = C_EditMode.GetLayouts()
    if info and info.activeLayout then settings().mkbLayout = info.activeLayout end
end

local function restoreLayout()
    local layout = settings().mkbLayout
    if not layout or InCombatLockdown() or current() ~= Enum.InputDeviceInterfaceType.Mkb then return end
    settings().mkbLayout = nil
    if C_EditMode and C_EditMode.SetActiveLayout then pcall(C_EditMode.SetActiveLayout, layout) end
end

local function createButton()
    button = CreateFrame("Button", SWITCH, UIParent, "SecureActionButtonTemplate")
    -- a bound key counts as a key press: without this the template waits for the key going down (the game's
    -- default), which is not registered, and nothing runs
    button:RegisterForClicks("AnyUp")
    button:SetAttribute("useOnKeyDown", false)
    button:SetAttribute("type", "macro")
    -- around the secure click, never in its way
    button:SetScript("PreClick", function()
        if not target then return end
        -- (a pet can fight alone, without the lockdown)
        if fighting() then
            if not InCombatLockdown() then button:SetAttribute("macrotext", "") end
            return
        end
        button:SetAttribute("macrotext", "/console " .. CVAR .. " " .. target)
        settings().switchedAt = time()
        if target == Enum.InputDeviceInterfaceType.Gamepad and current() ~= target then rememberLayout() end
    end)
end

-- The game reports a pad button going down to the listener, never its release: a timer stands in for it.
local function armPad()
    if not padArmPending then return end
    padArmPending = false
    if current() ~= Enum.InputDeviceInterfaceType.Mkb or fighting() then return end
    if time() - (settings().switchedAt or 0) < COOLDOWN then return end
    if #padPresses == 0 then return end
    arm(Enum.InputDeviceInterfaceType.Gamepad)
    local first = padPresses[1]
    C_Timer.After(PAD_WINDOW, function()
        if padPresses[1] == first and target == Enum.InputDeviceInterfaceType.Gamepad then
            wipe(padPresses)
            disarm()
        end
    end)
end

local function padUsed()
    local now = GetTime()
    lastPad = now
    wipe(presses)
    if target == Enum.InputDeviceInterfaceType.Mkb then disarm() end
    -- In Mkb style, the 1st press only arms the switch, so a single bump cannot reload the UI.
    if current() ~= Enum.InputDeviceInterfaceType.Mkb or fighting() then return end
    if time() - (settings().switchedAt or 0) < COOLDOWN then return end
    padPresses[#padPresses + 1] = now
    while now - padPresses[1] > PAD_WINDOW do table.remove(padPresses, 1) end
    if #padPresses < PAD_PRESSES - 1 then return end
    if target ~= Enum.InputDeviceInterfaceType.Gamepad and not padArmPending then
        padArmPending = true
        C_Timer.After(PAD_ARM_DELAY, armPad)
    end
end

local function isPlayingKey(key)
    local prefix = (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "")
        .. (IsShiftKeyDown() and "SHIFT-" or "")
    local action = GetBindingAction(prefix .. key)
    -- (a held modifier with nothing of its own bound: the plain key, as when walking with Shift down)
    if not action or action == "" then action = GetBindingAction(key) end
    if not action or action == "" then return false end
    for _, pattern in ipairs(PLAYING) do
        if action:find(pattern) then return true end
    end
    return false
end

-- An edit box has the keyboard: chat, the auction search, a mail.
local function typing()
    return GetCurrentKeyBoardFocus ~= nil and GetCurrentKeyBoardFocus() ~= nil
end

local function keyDown(_, key)
    if not InputMode.SwitchesBack() or current() ~= Enum.InputDeviceInterfaceType.Gamepad then return end
    local now = GetTime()
    if now - lastPad < PAD_GRACE or typing() or not isPlayingKey(key) then return end
    presses[#presses + 1] = now
    while now - presses[1] > MKB_WINDOW do table.remove(presses, 1) end
    -- one short of enough: the next one switches
    if #presses < MKB_PRESSES - 1 then return end
    arm(Enum.InputDeviceInterfaceType.Mkb)
    local first = presses[1]
    C_Timer.After(MKB_WINDOW, function()
        if presses[1] == first and target == Enum.InputDeviceInterfaceType.Mkb then
            wipe(presses)
            disarm()
        end
    end)
end

-- A frame that sees every key and pad button and passes it on. Passing on can only be set out of combat, and
-- without it the frame would swallow the whole keyboard, so after a reload in combat this waits for its end.
local function listen()
    if ready or InCombatLockdown() then return end
    ready = true
    listener:SetPropagateKeyboardInput(true)
    listener:SetScript("OnKeyDown", keyDown)
    listener:EnableKeyboard(true)
    if listener.EnableGamePadButton then
        listener:SetScript("OnGamePadButtonDown", padUsed)
        listener:EnableGamePadButton(true)
    end
end

-- Optional: turn off WoW Forever's native gamepad enemy auto-targeting temp CVars while in Gamepad UI
-- (SoftTargetEnemy, TargetEnemyAttacker, TargetAutoEnemy). Off by default so Blizzard's behavior stays untouched.
local SoftEnemy = {}
UI.SoftEnemy = SoftEnemy

local AUTO_TARGET_CVARS = { "SoftTargetEnemy", "TargetEnemyAttacker", "TargetAutoEnemy" }
local AUTO_TARGET_MANAGED = {}
for _, name in ipairs(AUTO_TARGET_CVARS) do AUTO_TARGET_MANAGED[name:lower()] = true end
local softBusy, softApplied, softPending, softTold = false, false, false, false

local function inGamepadStyle()
    return C_InputInterfaceStyle ~= nil and Enum ~= nil and Enum.InputDeviceInterfaceType ~= nil
        and current() == Enum.InputDeviceInterfaceType.Gamepad
end

function SoftEnemy.Disabled()
    return UI.DB().noSoftEnemy == true
end

function SoftEnemy.Apply()
    if softBusy or not (C_CVar and C_CVar.SetTempCVar and C_CVar.RemoveTempCVar) then return end
    local db = UI.DB()
    -- the game refuses these changes in a fight: PLAYER_REGEN_ENABLED finishes the job
    if InCombatLockdown() then
        softPending = softPending or softApplied or SoftEnemy.Disabled() or db.softEnemyTemp == true
        return
    end
    softBusy = true
    local pad = inGamepadStyle()
    if SoftEnemy.Disabled() and pad then
        local refused = false
        for _, name in ipairs(AUTO_TARGET_CVARS) do
            if getCVar(name) ~= nil and getCVar(name) ~= "0" then
                pcall(C_CVar.SetTempCVar, name, 0)
                if getCVar(name) ~= "0" then refused = true end
            end
        end
        -- the temporary values outlive a reload, our memory does not: remember them in saved variables
        db.softEnemyTemp = true
        softApplied = not refused
        softPending = refused
        if refused and not softTold then
            softTold = true
            UI.Say("Game refused to disable gamepad auto-targeting.")
        end
    elseif softApplied or softPending or db.softEnemyTemp then
        local cleared = true
        for _, name in ipairs(AUTO_TARGET_CVARS) do
            if getCVar(name) ~= nil and not pcall(C_CVar.RemoveTempCVar, name) then cleared = false end
        end
        if cleared then db.softEnemyTemp = nil end
        softApplied, softPending = false, false
    end
    softBusy = false
end

function SoftEnemy.SetDisabled(on)
    UI.DB().noSoftEnemy = on and true or false
    softTold = false
    SoftEnemy.Apply()
    if softPending and InCombatLockdown() then
        UI.Say("Auto-targeting change saved; will apply after combat.")
    end
    return true
end

local function startSoftEnemy()
    if not (C_CVar and C_CVar.SetTempCVar and C_CVar.RemoveTempCVar) then return end
    local f = CreateFrame("Frame", "MonraUISoftEnemyWatcher", UIParent)
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "VARIABLES_LOADED", "INPUT_DEVICE_INTERFACE_TRANSITION",
        "PLAYER_REGEN_ENABLED", "CVAR_UPDATE" }) do
        pcall(f.RegisterEvent, f, event)
    end
    f:SetScript("OnEvent", function(_, event, name)
        if event == "PLAYER_REGEN_ENABLED" then
            if softPending then SoftEnemy.Apply() end
        elseif event == "CVAR_UPDATE" then
            if type(name) == "string" and AUTO_TARGET_MANAGED[name:lower()] and SoftEnemy.Disabled() then
                SoftEnemy.Apply()
            end
        else
            SoftEnemy.Apply()
            C_Timer.After(0, SoftEnemy.Apply)
            if event == "PLAYER_ENTERING_WORLD" then C_Timer.After(1, SoftEnemy.Apply) end
        end
    end)
    SoftEnemy.Apply()
end

-- A pad button reaches the interface only with the game's controller support on, and the keyboard-and-mouse
-- interface can have it off: the pad would never be heard. Turning this module on is asking for it to be heard.
local function hearPad()
    if getCVar("GamePadEnable") == "0" then pcall(setCVar, "GamePadEnable", "1") end
end

local function start()
    if not (C_InputInterfaceStyle and Enum.InputDeviceInterfaceType and getCVar(CVAR) ~= nil) then return end
    startSoftEnemy()
    createButton()
    listener = CreateFrame("Frame", "MonraUIInputListener", UIParent)
    listener:SetFrameStrata("TOOLTIP")
    listener:RegisterEvent("PLAYER_REGEN_DISABLED")
    listener:RegisterEvent("PLAYER_REGEN_ENABLED")
    listener:RegisterEvent("PLAYER_ENTERING_WORLD")
    listener:RegisterEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
    listener:RegisterEvent("ADDON_ACTION_BLOCKED")
    listener:RegisterEvent("ADDON_ACTION_FORBIDDEN")
    listener:SetScript("OnEvent", function(_, event, who, what)
        if event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
            -- the game only says "an addon": name what it refused, and keep it
            if who == "MonraUIController" then
                settings().blocked = tostring(what)
                UI.Say("the game refused: " .. tostring(what))
            end
        elseif event == "PLAYER_REGEN_DISABLED" then
            -- the last moment to give the keys back
            combatLocked = true
            disarm()
            if ready then listener:SetPropagateKeyboardInput(true) end
        elseif event == "PLAYER_REGEN_ENABLED" then
            combatLocked = false
            listen()
            watch()
            C_Timer.After(1, restoreLayout)
        else
            hearPad()
            listen()
            watch()
            -- a moment later: the game's own switch to "Modern" comes first
            C_Timer.After(1, restoreLayout)
        end
    end)
    hearPad()
    listen()
    watch()
    C_Timer.After(1, restoreLayout)
end

UI.Module("autopad", start)
