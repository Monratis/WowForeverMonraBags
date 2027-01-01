-- Covers the new controller and action-bar features: Back Paddles, Tap/Hold SmartTriggers, QuickWheel, and SpellRanks.
local function check(cond, msg)
    if not cond then error("ASSERT FAILED: " .. msg, 2) end
end

_G.wipe = _G.wipe or function(t)
    for k in pairs(t) do t[k] = nil end
    return t
end
_G.CreateFrame = _G.CreateFrame or function(_, name)
    local scripts = {}
    local f = {
        _name = name,
        scripts = scripts,
        GetName = function(self) return self._name end,
        RegisterEvent = function() end,
        UnregisterEvent = function() end,
        SetScript = function(_, k, fn) scripts[k] = fn end,
        HookScript = function(_, k, fn) scripts[k] = fn end,
        SetSize = function() end,
        SetPoint = function() end,
        SetAllPoints = function() end,
        ClearAllPoints = function() end,
        SetFrameStrata = function() end,
        SetClampedToScreen = function() end,
        EnableMouse = function() end,
        EnableKeyboard = function() end,
        EnableGamePadButton = function() end,
        SetPropagateKeyboardInput = function() end,
        RegisterForClicks = function() end,
        Show = function(self) self._shown = true end,
        Hide = function(self) self._shown = false end,
        IsShown = function(self) return self._shown == true end,
        CreateTexture = function()
            return {
                SetAllPoints = function() end,
                SetVertexColor = function() end,
                SetColorTexture = function() end,
                SetTexture = function() end,
                SetTexCoord = function() end,
                SetSize = function() end,
                SetWidth = function() end,
                SetHeight = function() end,
                SetPoint = function() end,
            }
        end,
        CreateFontString = function()
            return {
                SetPoint = function() end,
                SetText = function() end,
                SetTextColor = function() end,
                SetWordWrap = function() end,
            }
        end,
        SetAttribute = function(self, k, v)
            self._attrs = self._attrs or {}
            self._attrs[k] = v
        end,
        GetAttribute = function(self, k)
            if self._attrs then return self._attrs[k] end
            return nil
        end,
    }
    if name then _G[name] = f end
    return f
end
_G.UIParent = _G.UIParent or _G.CreateFrame("Frame", "UIParent")

local savedCombat = false
_G.InCombatLockdown = function() return savedCombat end
_G.UnitAffectingCombat = function() return savedCombat end
_G.C_InputInterfaceStyle = { GetCurrentStyle = function() return 1 end }
_G.Enum = _G.Enum or {}
_G.Enum.InputDeviceInterfaceType = { Mkb = 0, Gamepad = 1 }
_G.Enum.SpellBookSpellBank = { Player = 0 }
_G.Enum.SpellBookItemType = { Spell = 0 }
_G.MonraUI = _G.MonraUI or nil

local overrides = {}
_G.ClearOverrideBindings = function(owner) overrides[owner] = {} end
_G.SetOverrideBinding = function(owner, _, key, cmd)
    overrides[owner] = overrides[owner] or {}
    overrides[owner][key] = cmd
end
_G.SetOverrideBindingClick = function(owner, _, key, btn)
    overrides[owner] = overrides[owner] or {}
    overrides[owner][key] = "CLICK:" .. tostring(btn)
end

-- Load MonraUI core + new feature files in module order
local function runFile(path)
    local fn, err = loadfile(path)
    if not fn then error("Failed to load " .. path .. ": " .. tostring(err), 2) end
    return fn()
end

-- Minimal MonraUI bootstrap when running standalone in scenario runner
local root = "modules/"
if not _G.MonraUI then
    _G.MonraUI = {
        InitDB = function()
            _G.MonraUIDB = _G.MonraUIDB or {}
            return _G.MonraUIDB
        end,
        say = function() end,
        UI = {},
    }
    local UI = _G.MonraUI.UI
    UI.DB = function()
        local db = _G.MonraUI.InitDB()
        db.ui = db.ui or {}
        return db.ui
    end
    UI.Say = function(msg) UI._lastSay = msg end
    UI.Secret = function(v) return type(v) == "table" and v._secret == true end
    UI.Module = function(_, fn) if fn then fn() end end
    UI.Painted = {
        CREAM = { 1, 0.93, 0.73 },
        TEXT = { 0.88, 0.86, 0.82 },
        MUTED = { 0.59, 0.565, 0.52 },
        slice = function(parent) return parent:CreateTexture(nil, "BACKGROUND") end,
        words = function(parent) return parent:CreateFontString(nil, "OVERLAY") end,
        color = function() end,
    }
    UI.SetUnlocked = function() end
    UI.IsUnlocked = function() return false end
    UI.ShowConflicts = function() end
end

local UI = _G.MonraUI.UI
runFile(root .. "MonraUIController/QuickWheel.lua")
runFile(root .. "MonraUIController/Paddles.lua")
runFile(root .. "MonraUIController/SmartTriggers.lua")
runFile(root .. "MonraUIActionBars/SpellRanks.lua")

-- 1. Back Paddles (native PADPADDLE1-4, Steam Input F13-F16, key swap, custom spell/macro, blocked commands)
do
    local P = UI.Paddles
    -- Legacy string migration (SDL order: R4=PADPADDLE1, L4=PADPADDLE2, R5=PADPADDLE3, L5=PADPADDLE4)
    UI.DB().paddles = { PADPADDLE2 = "jump" }
    check(P.Get("L4") == "jump", "legacy PADPADDLE2 string migrates to L4")
    check(P.KeyOf("L4") == "PADPADDLE2", "default L4 key is PADPADDLE2 (SDL order)")
    check(P.KeyOf("R4") == "PADPADDLE1", "default R4 key is PADPADDLE1 (SDL order)")
    check(P.KeyOf("L5") == "PADPADDLE4", "default L5 key is PADPADDLE4 (SDL order)")
    check(P.KeyOf("R5") == "PADPADDLE3", "default R5 key is PADPADDLE3 (SDL order)")
    check(P.Set("PADPADDLE1", "wheel") == true, "assign wheel to paddle 1 (R4)")
    check(P.Set("PADPADDLE9", "jump") == false, "reject invalid paddle key")
    check(P.Set("PADPADDLE2", "bogus") == false, "reject invalid preset id")
    check(P.Get("PADPADDLE2") == "jump", "paddle 2 returns jump")
    check(P.Get("PADPADDLE1") == "wheel", "paddle 1 returns wheel")
    local owner = _G.MonraUIPaddleOwner
    check(owner and overrides[owner]["PADPADDLE2"] == "JUMP", "binding set for jump")
    check(overrides[owner]["SHIFT-PADPADDLE2"] == "JUMP", "LT modifier binding set for jump")
    check(overrides[owner]["CTRL-PADPADDLE2"] == "JUMP", "CTRL modifier binding set for jump")
    check(overrides[owner]["CTRL-SHIFT-PADPADDLE2"] == "JUMP", "combo modifier binding set for jump")
    check(overrides[owner]["PADPADDLE1"] == "CLICK:MonraUIPaddleUIBtn_R4", "click binding set for wheel")

    -- Steam Input learned key + ignored modifier + automatic swap
    check(P.SetKey("L4", "LSHIFT") == false, "modifier key cannot be learned as paddle")
    check(P.SetKey("L4", "f13") == true, "learn Steam Input key F13 on L4")
    check(P.KeyOf("L4") == "F13", "learned key normalized to uppercase F13")
    check(overrides[owner]["F13"] == "JUMP", "override binding follows learned key F13")
    check(overrides[owner]["SHIFT-F13"] == "JUMP", "learned key also binds with trigger modifiers")
    check(P.SetKey("R4", "F13") == true, "learning F13 on R4 swaps with L4")
    check(P.KeyOf("R4") == "F13" and P.KeyOf("L4") == "PADPADDLE1", "keys swapped cleanly between R4 and L4")

    -- Custom spell / macro / blocked GamepadModeInGameCore command
    check(P.Set("L5", "spell", "Healing Touch") == true, "custom spell accepted on L5")
    check(overrides[owner]["PADPADDLE4"] == "CLICK:MonraUIPaddleSecBtn_L5", "custom spell uses secure click button")
    check(P.Set("L5", "macro", "/targetenemy\\n/startattack") == true, "custom macro accepted on L5")
    check(P.Value("L5") == "/targetenemy\\n/startattack", "custom macro value trimmed and saved")
    check(P.Set("R5", "bind", "OPENRADIAL") == false, "blocked GamepadModeInGameCore command rejected")
    check(P.Set("R5", "bind", " openradial ") == false, "untrimmed blocked command rejected")
    check(P.Set("R5", "bind", "GAMEPADACTIONBUTTON1") == false, "gamepad action buttons rejected")
    check(P.Set("R5", "bind", "TOGGLEPINGSYSTEM") == true, "TOGGLEPINGSYSTEM accepted and safely remapped")
    check(overrides[owner]["PADPADDLE3"] == "TOGGLEPINGLISTENER", "TOGGLEPINGSYSTEM remapped to TOGGLEPINGLISTENER")
    check(P.Set("R5", "bind", "TOGGLECHARACTER0") == true, "safe custom bind command accepted")
    check(overrides[owner]["PADPADDLE3"] == "TOGGLECHARACTER0", "safe custom bind applied")

    -- Resetting R4 to default PADPADDLE1 while L4 holds PADPADDLE1 must swap, never duplicate
    check(P.SetKey("R4", nil) == true, "reset R4 key to default")
    check(P.KeyOf("R4") ~= P.KeyOf("L4"), "reset never creates duplicate key with L4")

    -- Capture mode opens out of combat, suppresses propagation, confirms on second press, and blocks in combat
    check(P.StartCapture("L4") == true, "capture opens out of combat")
    local capture = _G.MonraUIPaddleCapture
    local pressed = capture.scripts.OnGamePadButtonDown
    pressed(capture, "PAD1")
    check(P.KeyOf("L4") ~= "PAD1", "a face button is not learned")
    pressed(capture, "PAD2")
    check(capture:IsShown() == false, "B cancels learning")
    P.StartCapture("L4")
    capture.scripts.OnKeyDown(capture, "F15")
    check(capture:IsShown() == true and P.KeyOf("L4") ~= "F15", "first press asks for confirmation")
    capture.scripts.OnKeyDown(capture, "F15")
    check(capture:IsShown() == false and P.KeyOf("L4") == "F15", "second press confirms learned key F15")
    P.StartCapture("L4")
    P.CancelCapture()
    savedCombat = true
    check(P.StartCapture("L4") == false, "capture refuses to open in combat")
    check(P.Apply() == false, "apply defers in combat")
    savedCombat = false
    check(P.ClearAll() == true, "clear paddles out of combat")
    check(P.Get("PADPADDLE2") == "none", "paddle 2 cleared")

    -- View / Back button (PADBACK) opens World Map (TOGGLEWORLDMAP) safely
    local mapOwner = _G.MonraUIViewMapOwner
    check(mapOwner and P.ViewMap() == true, "viewmap defaults to on")
    check(overrides[mapOwner] and overrides[mapOwner]["PADBACK"] == "TOGGLEWORLDMAP",
        "PADBACK bound to TOGGLEWORLDMAP in Gamepad style")
    P.SetViewMap(false)
    check(overrides[mapOwner]["PADBACK"] == nil, "toggling viewmap off clears PADBACK")
    P.SetViewMap(true)
    check(overrides[mapOwner]["PADBACK"] == "TOGGLEWORLDMAP", "toggling viewmap on restores PADBACK")

    -- Edit Mode yields PADBACK for resizing, then restores it when closed
    local editOpen = true
    local editCb
    _G.MonraEditMode = {
        IsOpen = function() return editOpen end,
        OnToggle = function(fn) editCb = fn end,
    }
    P.Apply()
    check(overrides[mapOwner]["PADBACK"] == nil, "PADBACK released while Edit Mode is open")
    editOpen = false
    editCb(false)
    check(overrides[mapOwner]["PADBACK"] == "TOGGLEWORLDMAP", "PADBACK restored when Edit Mode closes")
    _G.MonraEditMode = nil

    -- Mkb style releases PADBACK so Controller.lua can use it to switch back
    local oldGetStyle = _G.C_InputInterfaceStyle.GetCurrentStyle
    _G.C_InputInterfaceStyle.GetCurrentStyle = function() return 0 end
    P.Apply()
    check(overrides[mapOwner]["PADBACK"] == nil, "PADBACK released in Mkb style")
    _G.C_InputInterfaceStyle.GetCurrentStyle = oldGetStyle
    P.Apply()
    check(overrides[mapOwner]["PADBACK"] == "TOGGLEWORLDMAP", "PADBACK restored in Gamepad style")

    -- Combat defers SetViewMap until PLAYER_REGEN_ENABLED
    savedCombat = true
    P.SetViewMap(false)
    check(overrides[mapOwner]["PADBACK"] == "TOGGLEWORLDMAP", "viewmap does not touch bindings in combat")
    savedCombat = false
    _G.MonraUIPaddleOwner.scripts.OnEvent(_G.MonraUIPaddleOwner, "PLAYER_REGEN_ENABLED")
    check(overrides[mapOwner]["PADBACK"] == nil, "viewmap applies after combat ends")
    P.SetViewMap(true)
    check(overrides[mapOwner]["PADBACK"] == "TOGGLEWORLDMAP", "viewmap restored after test")

    -- A pop-up waiting for View to be held goes before the map
    local was = _G.MonraGamepad
    _G.MonraGamepad = setmetatable({ PopupWaiting = function() return true end }, { __index = was })
    P.Apply()
    check(overrides[mapOwner]["PADBACK"] == nil, "viewmap yields to a waiting pop-up of ours")
    _G.MonraGamepad = was
    P.Apply()
    check(overrides[mapOwner]["PADBACK"] == "TOGGLEWORLDMAP", "viewmap back once it is gone")

    -- SmartTriggers assigned to PADBACK takes priority when enabled
    local S = UI.SmartTriggers
    S.SetEnabled(true)
    S.SetSlot("PADBACK", "tap", "wheel")
    check(overrides[mapOwner]["PADBACK"] == nil, "PADBACK yielded to enabled SmartTriggers slot")
    S.SetSlot("PADBACK", "tap", "none")
    check(overrides[mapOwner]["PADBACK"] == "TOGGLEWORLDMAP", "PADBACK restored when SmartTriggers clears it")
    S.SetEnabled(false)

    -- Party invites, ready checks, popups, and combat release PADBACK back to Blizzard UI focus
    local mapEvent = mapOwner.scripts.OnEvent
    local oldGetTime = _G.GetTime
    _G.GetTime = function() return 100 end
    mapEvent(mapOwner, "PARTY_INVITE_REQUEST")
    check(overrides[mapOwner]["PADBACK"] == nil, "PADBACK released on PARTY_INVITE_REQUEST")
    mapEvent(mapOwner, "PARTY_INVITE_CANCEL")
    check(overrides[mapOwner]["PADBACK"] == "TOGGLEWORLDMAP", "PADBACK restored on PARTY_INVITE_CANCEL")

    mapEvent(mapOwner, "PARTY_INVITE_REQUEST")
    check(overrides[mapOwner]["PADBACK"] == nil, "PADBACK released on second PARTY_INVITE_REQUEST")
    mapEvent(mapOwner, "GROUP_JOINED")
    check(overrides[mapOwner]["PADBACK"] == "TOGGLEWORLDMAP", "PADBACK restored on GROUP_JOINED")

    mapEvent(mapOwner, "READY_CHECK")
    check(overrides[mapOwner]["PADBACK"] == nil, "PADBACK released on READY_CHECK")
    mapEvent(mapOwner, "READY_CHECK_FINISHED")
    check(overrides[mapOwner]["PADBACK"] == "TOGGLEWORLDMAP", "PADBACK restored on READY_CHECK_FINISHED")

    -- StaticPopup shown yields PADBACK
    local popupShown = true
    _G.StaticPopup_ForEachShownDialog = function(fn) if popupShown then fn({}) end end
    P.Apply()
    check(overrides[mapOwner]["PADBACK"] == nil, "PADBACK released while StaticPopup is shown")
    popupShown = false
    P.Apply()
    check(overrides[mapOwner]["PADBACK"] == "TOGGLEWORLDMAP", "PADBACK restored after StaticPopup hides")
    _G.StaticPopup_ForEachShownDialog = nil

    -- Entering combat releases PADBACK right before lockdown so mid-combat invites/rez work
    mapEvent(mapOwner, "PLAYER_REGEN_DISABLED")
    check(overrides[mapOwner]["PADBACK"] == nil, "PADBACK released on PLAYER_REGEN_DISABLED")
    mapEvent(mapOwner, "PLAYER_REGEN_ENABLED")
    check(overrides[mapOwner]["PADBACK"] == "TOGGLEWORLDMAP", "PADBACK restored on PLAYER_REGEN_ENABLED")
    -- In a group the game opens the raid manager with View, and with a window open it returns to that window
    local raidShown = true
    _G.CompactRaidFrameManager = { IsShown = function() return raidShown end }
    mapEvent(mapOwner, "GROUP_ROSTER_UPDATE")
    if _G.C_Timer and _G.C_Timer.After then P.Apply() end
    check(overrides[mapOwner]["PADBACK"] == "TOGGLEWORLDMAP", "View stays the map in a group")
    local oldPad, held = _G.C_GamePad, { false, false, false }
    _G.C_GamePad = { ButtonBindingToIndex = function() return 1 end,
        GetDeviceMappedState = function() return { buttons = held } end }
    held[2] = true
    P.Apply()
    check(overrides[mapOwner]["PADBACK"] == "CLICK:CompactRaidFrameManagerToggleButtonForward", "LT + View is the party tools")
    held[2] = false
    P.Apply()
    check(overrides[mapOwner]["PADBACK"] == "TOGGLEWORLDMAP", "the map again with LT let go")
    P.SetShortcut("mapButton", "PADRSTICK")
    check(overrides[mapOwner]["PADRSTICK"] == "TOGGLEWORLDMAP" and overrides[mapOwner]["PADBACK"] == nil,
        "the map follows the player's button")
    P.SetShortcut("mapButton", nil)
    P.SetShortcut("toolsCombo", "off")
    held[2] = true
    P.Apply()
    check(overrides[mapOwner]["PADBACK"] == "TOGGLEWORLDMAP", "tools switched off: no combo")
    held[2] = false
    P.SetShortcut("toolsCombo", nil)
    _G.C_GamePad = oldPad
    raidShown = false
    P.Apply()
    check(overrides[mapOwner]["PADBACK"] == "TOGGLEWORLDMAP", "PADBACK back after leaving the group")
    local frames = 1
    _G.GamepadMode = { FrameControlsManager = { GetShownFrameCount = function() return frames end } }
    P.Apply()
    check(overrides[mapOwner]["PADBACK"] == nil, "PADBACK left to the game while a window is open")
    frames = 0
    P.Apply()
    check(overrides[mapOwner]["PADBACK"] == "TOGGLEWORLDMAP", "PADBACK back with no window open")
    _G.CompactRaidFrameManager, _G.GamepadMode = nil, nil
    _G.GetTime = oldGetTime
end

-- 2. Tap vs Hold SmartTriggers
do
    local S = UI.SmartTriggers
    local events = {}
    S.SetHandler(function(actionId, kind, key)
        events[#events + 1] = actionId .. ":" .. kind .. ":" .. key
    end)
    S.SetEnabled(false)
    S.SetThreshold(0.35)
    S.SetSlot("PADLSTICK", "tap", "wheel")
    S.SetSlot("PADLSTICK", "hold", "keyboard")
    check(S.Down("PADLSTICK", 1.0) == false, "disabled trigger ignores press")

    S.SetEnabled(true)
    check(S.Down("PADLSTICK", 1.0) == true, "enabled trigger accepts press")
    check(S.Up("PADLSTICK", 1.15) == "tap", "short release fires tap")
    check(#events == 1 and events[1] == "wheel:tap:PADLSTICK", "tap handler received wheel")

    check(S.Down("PADLSTICK", 2.0) == true, "second press accepted")
    S.Tick(2.1)
    check(#events == 1, "before threshold does not fire hold")
    S.Tick(2.4)
    check(#events == 2 and events[2] == "keyboard:hold:PADLSTICK", "threshold tick fires hold")
    check(S.Up("PADLSTICK", 2.5) == nil, "release after hold does not fire tap")
    check(#events == 2, "no duplicate fire on release")

    -- Late release without Tick still resolves to hold
    check(S.Down("PADLSTICK", 5.0) == true, "third press accepted")
    check(S.Up("PADLSTICK", 5.6) == "hold", "late release fires hold")
    check(#events == 3 and events[3] == "keyboard:hold:PADLSTICK", "late release called hold handler")

    -- Combat lockdown blocks trigger input
    savedCombat = true
    check(S.Down("PADLSTICK", 6.0) == false, "combat blocks smart trigger")
    savedCombat = false
    -- Stale press (modal swallowed OnGamePadButtonUp) expires after 3s
    check(S.Down("PADLSTICK", 10.0) == true, "press recorded for stale test")
    check(S.Down("PADLSTICK", 10.5) == false, "active press blocks duplicate down")
    check(S.Down("PADLSTICK", 14.0) == true, "stale press expired and accepted new down")
    S.Reset()
    S.SetHandler(nil)
end

-- 3. QuickWheel tabs, marks, and bag scan
do
    local W = UI.QuickWheel
    local marks = W.MarksList()
    check(#marks == 9, "9 mark entries (8 icons + clear)")
    check(marks[1].index == 1 and marks[8].index == 8 and marks[9].index == 0, "mark indices correct")
    check(W.Tab() == "marks", "initial tab is marks")
    check(W.CycleTab(1) and W.Tab() == "party", "cycle forward to party")
    check(W.CycleTab(1) and W.Tab() == "items", "cycle forward to items")
    check(W.CycleTab(1) and W.Tab() == "marks", "cycle wraps back to marks")
    check(W.SetTab("bogus") == false, "reject invalid tab id")
    check(W.Show("marks") == true, "wheel opens out of combat")
    check(W.Selected() == 1, "starts on slot 1")
    check(W.Move("RIGHT") and W.Selected() == 2, "D-pad right moves to slot 2")
    check(W.Move("DOWN") and W.Selected() == 5, "D-pad down moves to slot 5")
    check(W.Move("LEFT") and W.Selected() == 4, "D-pad left moves to slot 4")
    check(W.Move("UP") and W.Selected() == 1, "D-pad up moves back to slot 1")
    -- QuickWheel uses a SecureHandlerBaseTemplate header for SMART_UNIT_SNIPPET
    local wrapCalls = {}
    local origCreate = _G.CreateFrame
    _G.CreateFrame = function(kind, name, parent, template)
        local f = origCreate(kind, name, parent, template)
        f._template = template
        return f
    end
    _G.SecureHandlerWrapScript = function(frame, script, header, body)
        wrapCalls[#wrapCalls + 1] = { frame = frame, script = script, header = header, body = body }
    end
    -- Double Show() when cursorHidden is false must NOT overwrite savedGlowAlpha with 0
    local glowAlpha = 0.8
    local fakeGlow = {
        GetAlpha = function() return glowAlpha end,
        SetAlpha = function(_, a) glowAlpha = a end,
    }
    _G.GamepadMode = {
        FrameControlsManager = {
            GetActiveFrame = function() return { GetFocusFrameGlow = function() return fakeGlow end } end,
        },
    }
    W.Show("marks")
    check(glowAlpha == 0, "FrameGlow dimmed on first QuickWheel.Show")
    W.Show("items")
    check(glowAlpha == 0, "FrameGlow stays dimmed on second QuickWheel.Show")
    W.Hide()
    check(glowAlpha == 0.8, "FrameGlow restored to original alpha (not 0) on QuickWheel.Hide")
    _G.GamepadMode = nil
    _G.SecureHandlerWrapScript = nil
    _G.CreateFrame = origCreate

    -- Honors ActionButtonUseKeyDown on secure wheel buttons (no forced useOnKeyDown=false)
    local item1 = _G.MonraUIWheelItem1
    check(item1 and item1:GetAttribute("useOnKeyDown") == nil, "wheel item honors ActionButtonUseKeyDown")
    local skull = _G.MonraUIWheelMark8
    check(skull and skull:GetAttribute("type") == "macro" and skull:GetAttribute("macrotext") == "/tm 8",
        "raid marks are secure /tm buttons")
    -- If another binding takes PADDUP (game window / keyboard / bags), wheel yields instead of re-asserting
    local over = _G.MonraUIQuickWheel
    _G.GetBindingAction = function() return "CLICK MonraKeyboardPadUP:LeftButton" end
    over.scripts.OnUpdate(over, 0.2)
    check(W.IsOpen() == false, "the wheel closes under the keyboard")
    W.Show("marks")
    _G.GetBindingAction = function() return "SOME_OTHER_PANEL" end
    over.scripts.OnUpdate(over, 0.2)
    check(W.IsOpen() == false, "the wheel yields instead of re-asserting priority over other bindings")
    _G.GetBindingAction = nil
    do -- another addon's button on View stays on top of the map
        local asked = 0
        _G.GetBindingAction = function() asked = asked + 1 return "CLICK WhoWonThatPadPADBACK:LeftButton" end
        UI.Paddles.SetShortcut("viewMap", false)
        UI.Paddles.SetShortcut("viewMap", true)
        check(asked > 0 and not (overrides[mapOwner] or {})["PADBACK"], "View is left to another addon")
        _G.GetBindingAction = nil
        UI.Paddles.SetShortcut("viewMap", false)
        UI.Paddles.SetShortcut("viewMap", true)
    end
    W.Hide()

    _G.NUM_BAG_SLOTS = 1
    _G.C_Container = {
        GetContainerNumSlots = function(b) return b == 0 and 3 or 0 end,
        GetContainerItemID = function(b, s)
            if b == 0 and s == 1 then return 6948 end -- Hearthstone
            if b == 0 and s == 2 then return 118 end  -- Minor Healing Potion (consumable)
            if b == 0 and s == 3 then return 9999 end -- Armor (ignored)
        end,
        GetContainerItemInfo = function(b, s)
            local id = _G.C_Container.GetContainerItemID(b, s)
            return id and { itemID = id, iconFileID = 123 } or nil
        end,
    }
    _G.C_Item = {
        GetItemInfoInstant = function(id)
            if id == 118 then return id, "", "", "", "", 0, 1 end -- Potion
            if id == 9999 then return id, "", "", "", "", 4, 0 end -- Armor (ignored)
            return id, "", "", "", "", 15, 0
        end,
        GetItemIconByID = function() return 123 end,
    }
    local items = W.ScanItems()
    check(#items == 2, "scan finds hearthstone and consumable only")
    check(items[1].itemID == 6948 and items[2].itemID == 118, "scan returns expected item ids")

    -- Empty items tab swallows PAD1 instead of clearing to nil
    local savedGetNum = _G.C_Container.GetContainerNumSlots
    _G.C_Container.GetContainerNumSlots = function() return 0 end
    W.Show("items")
    local wOwner = _G.MonraUIWheelOwner
    check(wOwner and overrides[wOwner]["PAD1"] == "CLICK:MonraUIWheelAccept", "empty items tab keeps PAD1 swallowed")
    _G.C_Container.GetContainerNumSlots = savedGetNum
    W.Hide()

    savedCombat = true
    check(W.Show() == false, "wheel refuses to open in combat")
    savedCombat = false
end

-- 4. SpellRanks detection
do
    local R = UI.SpellRanks
    _G.C_SpellBook = {
        GetNumSpellBookSkillLines = function() return 1 end,
        GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = 3 } end,
        GetSpellBookItemInfo = function(idx)
            if idx == 1 then return { name = "Healing Touch", subName = "Rank 1", spellID = 5185, itemType = 0 } end
            if idx == 2 then return { name = "Healing Touch", subName = "Rank 3", spellID = 5187, itemType = 0 } end
            if idx == 3 then return { name = "Wrath", subName = "Rank 2", spellID = 5177, itemType = 0 } end
        end,
    }
    _G.C_Spell = {
        GetSpellName = function(id)
            if id == 5185 or id == 5187 then return "Healing Touch" end
            if id == 5177 then return "Wrath" end
        end,
        GetSpellSubtext = function(id)
            if id == 5185 then return "Rank 1" end
            if id == 5187 then return "Rank 3" end
            if id == 5177 then return "Rank 2" end
        end,
    }
    _G.HasAction = function(slot) return slot == 1 or slot == 2 or slot == 3 end
    _G.GetActionInfo = function(slot)
        if slot == 1 then return "spell", 5185 end -- downranked (R1 < R3)
        if slot == 2 then return "spell", 5177 end -- max rank (R2 == R2)
        if slot == 3 then return "macro", 1 end   -- ignored
    end
    local down = R.Scan()
    check(#down == 1, "detects exactly one downranked spell")
    check(down[1].slot == 1 and down[1].name == "Healing Touch"
        and down[1].currentRank == 1 and down[1].bestRank == 3, "reports slot, name, current and best rank")
    R.SetAutoEnabled(false)
    check(R.AutoEnabled() == false, "auto spell rank check toggles off")
    R.SetAutoEnabled(true)
    check(R.AutoEnabled() == true, "auto spell rank check toggles on")

    -- Secret subName never throws when scanning spellbook
    local oldGetInfo = _G.C_SpellBook.GetSpellBookItemInfo
    _G.C_SpellBook.GetSpellBookItemInfo = function(idx)
        if idx == 1 then return { name = "Secret Spell", subName = { _secret = true }, spellID = 9999, itemType = 0 } end
        return oldGetInfo(idx)
    end
    local safeBest = R.HighestKnown()
    check(safeBest["Secret Spell"] == nil, "secret subName safely skipped")
    _G.C_SpellBook.GetSpellBookItemInfo = oldGetInfo
end

-- 5. Keyboard/pad switching: the keys are bound to a secure button, and a bound key is a key press for it
do
    local cvars = {
        InputDeviceInterfaceStyle = "1",
        SoftTargetEnemy = "1",
        TargetEnemyAttacker = "1",
        TargetAutoEnemy = "1",
        GamePadEnable = "0",
    }
    local removed = {}
    _G.C_CVar = {
        GetCVar = function(k) return cvars[k] end,
        SetCVar = function(k, v) cvars[k] = tostring(v) end,
        SetTempCVar = function(k, v) cvars[k] = tostring(v) end,
        RemoveTempCVar = function(k) removed[k] = true; cvars[k] = "1" end,
    }
    _G.C_Timer = { After = function() end, NewTimer = function() return {} end }
    _G.time = _G.time or os.time
    _G.GetTime = _G.GetTime or os.clock
    _G.GetBindingKey = function() return nil end
    _G.UnitAffectingCombat = function() return false end
    savedCombat = false
    runFile(root .. "MonraUIController/Controller.lua")
    local switch = _G.MonraUIInputSwitch
    check(cvars.GamePadEnable == "1", "controller support is turned on, or the pad is never heard with the keyboard")
    check(switch and switch:GetAttribute("useOnKeyDown") == false,
        "the input switch runs on the key going up, whatever ActionButtonUseKeyDown says")

    -- Mkb -> Gamepad debounce: the 1st press arms a moment later, so letting go of it cannot reload the UI.
    -- The game never reports the release to the listener, so nothing here may wait for it.
    local oldGetStyle = _G.C_InputInterfaceStyle.GetCurrentStyle
    local listener = _G.MonraUIInputListener
    _G.C_InputInterfaceStyle.GetCurrentStyle = function() return 0 end
    _G.GetTime = function() return 100 end
    listener.scripts.OnEvent(listener, "INPUT_DEVICE_INTERFACE_TRANSITION", 0, 1)
    overrides[switch] = {}
    local timers, oldAfter = {}, _G.C_Timer.After
    _G.C_Timer.After = function(_, fn) timers[#timers + 1] = fn end
    listener.scripts.OnGamePadButtonDown(listener, "PAD1")
    check(overrides[switch]["PAD1"] == nil, "1st pad press down does NOT arm AnyUp switch yet")
    timers[1]()
    check(overrides[switch]["PAD1"] == "CLICK:MonraUIInputSwitch", "switch arms without any release event")
    _G.C_Timer.After = oldAfter
    _G.C_InputInterfaceStyle.GetCurrentStyle = oldGetStyle
    listener.scripts.OnEvent(listener, "INPUT_DEVICE_INTERFACE_TRANSITION", 1, 0)

    -- SoftEnemy auto-targeting toggle: off by default, manages Forever temp CVars in Gamepad style only
    local SE = UI.SoftEnemy
    check(SE and SE.Disabled() == false, "auto-targeting toggle is off by default")
    check(cvars.SoftTargetEnemy == "1", "default keeps SoftTargetEnemy untouched")
    SE.SetDisabled(true)
    check(cvars.SoftTargetEnemy == "0" and cvars.TargetEnemyAttacker == "0" and cvars.TargetAutoEnemy == "0",
        "enabling toggle zeros all three Forever temp CVars in Gamepad UI")
    -- Blizzard resetting a CVar re-applies 0 on CVAR_UPDATE
    cvars.SoftTargetEnemy = "1"
    local watcher = _G.MonraUISoftEnemyWatcher
    watcher.scripts.OnEvent(watcher, "CVAR_UPDATE", "SoftTargetEnemy")
    check(cvars.SoftTargetEnemy == "0", "CVAR_UPDATE re-applies SoftTargetEnemy = 0")
    -- Turning off in Gamepad UI restores 1
    SE.SetDisabled(false)
    check(cvars.SoftTargetEnemy == "1" and cvars.TargetEnemyAttacker == "1" and cvars.TargetAutoEnemy == "1",
        "disabling toggle restores temp CVars to 1 in Gamepad UI")
    -- Turning on then switching to Mkb removes temp CVars
    SE.SetDisabled(true)
    local oldStyle = _G.C_InputInterfaceStyle.GetCurrentStyle
    _G.C_InputInterfaceStyle.GetCurrentStyle = function() return 0 end
    SE.Apply()
    check(removed.SoftTargetEnemy and removed.TargetEnemyAttacker and removed.TargetAutoEnemy,
        "leaving Gamepad UI removes temp CVars")
    _G.C_InputInterfaceStyle.GetCurrentStyle = oldStyle
    SE.SetDisabled(false)
end

print("PASS controller features")
