-- Aiming with the pad. The game already does the targeting (tap a trigger for the next enemy or friend, soft target
-- in front of you, an attack takes it). Three things it leaves out are added here: how far it looks follows the class,
-- so a melee attack does not pick something across the field; a marker over that enemy; a crosshair that can be seen;
-- and spells going to what is under it (the game's own Mouseover Cast, on while the pad is used: with the pad the
-- mouse sits at the crosshair). Controller Forever does the last three its own way: while it runs they are left to it.
local UI = MonraUI.UI

local Aim = {}
UI.Aim = Aim

local getCVar = (C_CVar and C_CVar.GetCVar) or GetCVar

-- Yards. Warrior and druid forms keep their charge, which starts at 25. Other classes keep the game's distance.
local MELEE_RANGE = { WARRIOR = 25, PALADIN = 10, ROGUE = 10 }
local FORM_RANGE = { [1] = 25, [5] = 25, [8] = 25 } -- cat, bear, dire bear
local RANGE, MOUSEOVER = "SoftTargetEnemyRange", "enableMouseoverCast"

local applied = {} -- cvar -> the value we put there
local cleared = {} -- cvar -> already taken off the temporary layer this session
local cross, marker, dotHidden

local RED, GREEN, GOLD = { 1, 0.32, 0.25 }, { 0.38, 0.88, 0.44 }, { 1, 0.83, 0.42 }
local ART = "Interface\\AddOns\\MonraUI\\media\\"
-- the looks of the crosshair: media/aim<n>.tga, white with a dark edge so that the tint leaves the edge dark
local STYLES = { "Golden compass", "Runic circle", "Corner fittings", "Ground crescent" }
local DEFAULT_STYLE = 4

function Aim.Style()
    local style = UI.DB().aimStyle
    return STYLES[style] and style or DEFAULT_STYLE
end

function Aim.StyleChoices()
    local list = {}
    for i, label in ipairs(STYLES) do list[i] = { i, label } end
    return list
end

local function padStyle()
    return C_InputInterfaceStyle ~= nil and Enum ~= nil and Enum.InputDeviceInterfaceType ~= nil
        and C_InputInterfaceStyle.GetCurrentStyle() == Enum.InputDeviceInterfaceType.Gamepad
end

function Aim.MeleeRangeOn()
    return UI.DB().aimMelee ~= false
end

function Aim.MarkerOn()
    return UI.DB().aimMarker ~= false
end

function Aim.CrosshairOn()
    return UI.DB().aimCross ~= false
end

function Aim.CastOn()
    return UI.DB().aimCast ~= false
end

local function yields()
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    return loaded ~= nil and loaded("ControllerForever") and true or false
end

function Aim.Range()
    local _, class = UnitClass("player")
    if class == "DRUID" then return FORM_RANGE[GetShapeshiftFormID and GetShapeshiftFormID() or 0] end
    return MELEE_RANGE[class]
end

-- The temporary values outlive a reload, our memory of them does not: the first "off" of a session removes them too.
-- Nothing else puts these two on the temporary layer.
local function put(name, value)
    if getCVar(name) == nil then return end
    if value == nil then
        if not cleared[name] then pcall(C_CVar.RemoveTempCVar, name) end
        cleared[name] = true
    elseif getCVar(name) ~= tostring(value) then
        pcall(C_CVar.SetTempCVar, name, value)
        cleared[name] = nil
    else
        cleared[name] = nil
    end
end

-- A held trigger is Shift or Ctrl to the game, so a key for Mouseover Cast would never fit: none while the pad casts.
-- The game saves bindings when Options close, so the player's key is kept in saved variables until it is given back.
local function castWithoutKey(on)
    if not (GetModifiedClick and SetModifiedClick) then return end
    local db, key = UI.DB(), GetModifiedClick("MOUSEOVERCAST")
    if on then
        if key and key ~= "NONE" then
            db.aimCastKey = key
            SetModifiedClick("MOUSEOVERCAST", "NONE")
        end
    elseif db.aimCastKey then
        -- a key picked in the meantime stays
        if key == nil or key == "NONE" then SetModifiedClick("MOUSEOVERCAST", db.aimCastKey) end
        db.aimCastKey = nil
    end
end

-- The bare face buttons and the paddles read the setting when they are built.
local castSeen
local function rebuild()
    local now = getCVar(MOUSEOVER) .. tostring(GetModifiedClick and GetModifiedClick("MOUSEOVERCAST"))
    if now == castSeen or InCombatLockdown() then return end
    castSeen = now
    if UI.PadAssign and UI.PadAssign.ApplyBare then UI.PadAssign.ApplyBare() end
    if UI.PadLayers and UI.PadLayers.Refresh then UI.PadLayers.Refresh() end
    if UI.Paddles and UI.Paddles.Apply then UI.Paddles.Apply() end
end

function Aim.Apply()
    if not (C_CVar and C_CVar.SetTempCVar and C_CVar.RemoveTempCVar) then return end
    local pad = padStyle()
    -- "Disable gamepad auto-targeting" is about who gets picked, not about where a spell is aimed
    local near = pad and Aim.MeleeRangeOn() and not (UI.SoftEnemy and UI.SoftEnemy.Disabled())
    -- the game refuses a change of the range in a fight: PLAYER_REGEN_ENABLED brings us back
    if not InCombatLockdown() then put(RANGE, near and Aim.Range() or nil) end
    local cast = pad and Aim.CastOn() and not yields()
    put(MOUSEOVER, cast and 1 or nil)
    if not InCombatLockdown() then castWithoutKey(cast) end
    if getCVar(MOUSEOVER) then rebuild() end
end

-- nil for anything the game keeps secret
local function ask(fn, ...)
    local v = fn(...)
    if UI.Secret(v) then return nil end
    return v
end

-- "enemy", "friend" or nil: what is under the crosshair (a spell goes there), your target, then what the game has picked.
local function kind()
    for _, unit in ipairs({ Aim.CastOn() and "mouseover" or "target", "target", "softenemy", "softfriend" }) do
        if ask(UnitExists, unit) and ask(UnitIsDead, unit) == false then
            if ask(UnitCanAttack, "player", unit) then return "enemy" end
            if unit ~= "softenemy" then return "friend" end
        end
    end
end

-- On the game's own aiming point, in place of its dot: gold with nothing, red on an enemy, green on a friend, fainter
-- out of a fight.
local function paintCrosshair()
    if not cross then return end
    local dot = GamepadReticle and GamepadReticle.Icons
    local show = Aim.CrosshairOn() and padStyle() and not yields()
        and dot ~= nil and dot:IsShown() and GamepadReticle:IsVisible()
    cross:SetShown(show and true or false)
    -- given back once, not every tick: another addon may hide the dot itself
    if dot and dot.StandardIcon and (show or dotHidden) then
        dot.StandardIcon:SetAlpha(show and 0 or 1)
        dotHidden = show and true or false
    end
    if not show then return end
    local what = kind()
    local c = what == "enemy" and RED or what == "friend" and GREEN or GOLD
    local style = Aim.Style()
    if cross.style ~= style then
        cross.style = style
        cross.art:SetTexture(ART .. "aim" .. style .. ".tga")
    end
    cross.art:SetVertexColor(c[1], c[2], c[3], UnitAffectingCombat("player") and 1 or 0.7)
end

-- A red mark over the enemy an attack would take while nothing is targeted. No nameplate, no mark.
local function paintMarker()
    if not marker then return end
    local plate
    if Aim.MarkerOn() and padStyle() and not yields() and not ask(UnitExists, "target")
        and ask(UnitExists, "softenemy") and ask(UnitCanAttack, "player", "softenemy")
        and C_NamePlate and C_NamePlate.GetNamePlateForUnit then
        local ok, found = pcall(C_NamePlate.GetNamePlateForUnit, "softenemy")
        if ok and not UI.Secret(found) and found and not (found.IsForbidden and found:IsForbidden()) then
            plate = found
        end
    end
    if not plate then
        marker:Hide()
        return
    end
    marker:ClearAllPoints()
    marker:SetPoint("BOTTOM", plate, "TOP", 0, 2)
    marker:Show()
end

local function paint()
    paintCrosshair()
    paintMarker()
end

local function createCrosshair()
    local f = CreateFrame("Frame", "MonraUI_Crosshair", UIParent)
    f:SetSize(56, 56)
    f:SetFrameStrata("LOW")
    if GamepadReticle then f:SetPoint("CENTER", GamepadReticle, "CENTER") end
    f.art = f:CreateTexture(nil, "OVERLAY")
    f.art:SetAllPoints()
    f:Hide()
    return f
end

-- a small arrow pointing down
local function createMarker()
    local f = CreateFrame("Frame", "MonraUI_SoftMarker", UIParent)
    f:SetSize(18, 14)
    f:SetFrameStrata("LOW")
    for i = 0, 6 do
        local row = f:CreateTexture(nil, "OVERLAY")
        row:SetSize(2 + i * 2, 2)
        row:SetPoint("BOTTOM", 0, i * 2)
        row:SetColorTexture(RED[1], RED[2], RED[3], 1)
    end
    f:Hide()
    return f
end

function Aim.SetStyle(style)
    UI.DB().aimStyle = STYLES[style] and style or nil
    paint()
end

function Aim.Set(key, on)
    UI.DB()[key] = on and true or false
    Aim.Apply()
    paint()
end

local TARGETS = { PLAYER_TARGET_CHANGED = true, PLAYER_SOFT_ENEMY_CHANGED = true }

local function start()
    cross, marker = createCrosshair(), createMarker()
    local f = CreateFrame("Frame", "MonraUIAimWatcher", UIParent)
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "VARIABLES_LOADED", "INPUT_DEVICE_INTERFACE_TRANSITION",
        "PLAYER_REGEN_ENABLED", "UPDATE_SHAPESHIFT_FORM", "PLAYER_TARGET_CHANGED", "PLAYER_SOFT_ENEMY_CHANGED" }) do
        pcall(f.RegisterEvent, f, event)
    end
    f:SetScript("OnEvent", function(_, event)
        if not TARGETS[event] then
            Aim.Apply()
            -- after the game has set up its own pad settings
            C_Timer.After(1, Aim.Apply)
        end
        paint()
    end)
    local since = 0
    f:SetScript("OnUpdate", function(_, elapsed)
        since = since + elapsed
        if since < 0.1 then return end
        since = 0
        paint() -- a death, a plate appearing or the cursor coming up fire no event of ours
    end)
    Aim.Apply()
    paint()
end

UI.Module("autopad", start)
