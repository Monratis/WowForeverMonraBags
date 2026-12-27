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
    -- Legacy string migration
    UI.DB().paddles = { PADPADDLE1 = "jump" }
    check(P.Get("L4") == "jump", "legacy PADPADDLE1 string migrates to L4")
    check(P.KeyOf("L4") == "PADPADDLE1", "default L4 key is PADPADDLE1")
    check(P.Set("PADPADDLE2", "wheel") == true, "assign wheel to paddle 2 (R4)")
    check(P.Set("PADPADDLE9", "jump") == false, "reject invalid paddle key")
    check(P.Set("PADPADDLE1", "bogus") == false, "reject invalid preset id")
    check(P.Get("PADPADDLE1") == "jump", "paddle 1 returns jump")
    check(P.Get("PADPADDLE2") == "wheel", "paddle 2 returns wheel")
    local owner = _G.MonraUIPaddleOwner
    check(owner and overrides[owner]["PADPADDLE1"] == "JUMP", "binding set for jump")
    check(overrides[owner]["PADPADDLE2"] == "CLICK:MonraUIPaddleUIBtn_R4", "click binding set for wheel")

    -- Steam Input learned key + ignored modifier + automatic swap
    check(P.SetKey("L4", "LSHIFT") == false, "modifier key cannot be learned as paddle")
    check(P.SetKey("L4", "f13") == true, "learn Steam Input key F13 on L4")
    check(P.KeyOf("L4") == "F13", "learned key normalized to uppercase F13")
    check(overrides[owner]["F13"] == "JUMP", "override binding follows learned key F13")
    check(P.SetKey("R4", "F13") == true, "learning F13 on R4 swaps with L4")
    check(P.KeyOf("R4") == "F13" and P.KeyOf("L4") == "PADPADDLE2", "keys swapped cleanly between R4 and L4")

    -- Custom spell / macro / blocked GamepadModeInGameCore command
    check(P.Set("L5", "spell", "Healing Touch") == true, "custom spell accepted on L5")
    check(overrides[owner]["PADPADDLE3"] == "CLICK:MonraUIPaddleSecBtn_L5", "custom spell uses secure click button")
    check(P.Set("L5", "macro", "/targetenemy\\n/startattack") == true, "custom macro accepted on L5")
    check(P.Value("L5") == "/targetenemy\\n/startattack", "custom macro value trimmed and saved")
    check(P.Set("R5", "bind", "OPENRADIAL") == false, "blocked GamepadModeInGameCore command rejected")
    check(P.Set("R5", "bind", " openradial ") == false, "untrimmed blocked command rejected")
    check(P.Set("R5", "bind", "GAMEPADACTIONBUTTON1") == false, "gamepad action buttons rejected")
    check(P.Set("R5", "bind", "TOGGLECHARACTER0") == true, "safe custom bind command accepted")
    check(overrides[owner]["PADPADDLE4"] == "TOGGLECHARACTER0", "safe custom bind applied")

    -- Resetting R4 to default PADPADDLE2 while L4 holds PADPADDLE2 must swap, never duplicate
    check(P.SetKey("R4", nil) == true, "reset R4 key to default")
    check(P.KeyOf("R4") ~= P.KeyOf("L4"), "reset never creates duplicate key with L4")

    -- Capture mode opens out of combat and blocks in combat
    check(P.StartCapture("L4") == true, "capture opens out of combat")
    local capture = _G.MonraUIPaddleCapture
    local pressed = capture.scripts.OnGamePadButtonDown
    pressed(capture, "PAD1")
    check(P.KeyOf("L4") ~= "PAD1", "a face button is not learned")
    pressed(capture, "PAD2")
    check(capture:IsShown() == false, "B cancels learning")
    P.StartCapture("L4")
    P.CancelCapture()
    savedCombat = true
    check(P.StartCapture("L4") == false, "capture refuses to open in combat")
    check(P.Apply() == false, "apply defers in combat")
    savedCombat = false
    check(P.ClearAll() == true, "clear paddles out of combat")
    check(P.Get("PADPADDLE1") == "none", "paddle 1 cleared")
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
    -- ActionButtonUseKeyDown compatibility on secure item buttons
    local item1 = _G.MonraUIWheelItem1
    check(item1 and item1:GetAttribute("useOnKeyDown") == false, "wheel item uses useOnKeyDown=false")
    local skull = _G.MonraUIWheelMark8
    check(skull and skull:GetAttribute("type") == "macro" and skull:GetAttribute("macrotext") == "/tm 8",
        "raid marks are secure /tm buttons")
    -- the chat keyboard opening over the wheel keeps the buttons; the wheel leaves
    local over = _G.MonraUIQuickWheel
    _G.GetBindingAction = function() return "CLICK MonraKeyboardPadUP:LeftButton" end
    over.scripts.OnUpdate(over, 0.2)
    check(W.IsOpen() == false, "the wheel closes under the keyboard")
    _G.GetBindingAction = nil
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
            if id == 118 then return id, "", "", "", "", 0 end
            if id == 9999 then return id, "", "", "", "", 4 end
            return id, "", "", "", "", 15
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
    _G.C_CVar = { GetCVar = function() return "1" end, SetCVar = function() end }
    _G.C_Timer = { After = function() end, NewTimer = function() return {} end }
    _G.time = _G.time or os.time
    _G.GetTime = _G.GetTime or os.clock
    _G.GetBindingKey = function() return nil end
    _G.UnitAffectingCombat = function() return false end
    savedCombat = false
    runFile(root .. "MonraUIController/Controller.lua")
    local switch = _G.MonraUIInputSwitch
    check(switch and switch:GetAttribute("useOnKeyDown") == false,
        "the input switch runs on the key going up, whatever ActionButtonUseKeyDown says")
end

print("PASS controller features")
