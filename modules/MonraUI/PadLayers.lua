-- LB and RB as layers of their own: while one is held the D-pad and X/Y/B/A do what the player put there, in a
-- fight too. LB + RB is a third layer. Off until asked for: the game uses a held LB / RB to target, and a side
-- turned on here no longer does that.
local F = MonraUI
local UI = F.UI
local Layers = {}
UI.PadLayers = Layers

-- the places in a layer, as the pad's bar counts them
local KEYS = { "PADDLEFT", "PADDUP", "PADDRIGHT", "PADDDOWN", "PAD3", "PAD4", "PAD2", "PAD1" }
local SHOULDER = { L = "PADLSHOULDER", R = "PADRSHOULDER" }
local IDS = { "L", "R", "B" }
local CONTROLLER = "MonraUIPadLayer"

-- the game's own commands a layer can hold; they are the game's bindings, so they work as a key would
Layers.COMMANDS = {
    { "TARGETNEARESTENEMY", "Target next enemy", 132212 },
    { "TARGETNEARESTFRIEND", "Target next friend", 132144 },
    { "TARGETLASTTARGET", "Target last target", 132149 },
    { "ASSISTTARGET", "Assist target", 132179 },
    { "TARGETSELF", "Target yourself", 134414 },
    { "TARGETPARTYMEMBER1", "Target party member 1", 134153 },
    { "TARGETPARTYMEMBER2", "Target party member 2", 134154 },
    { "TARGETPARTYMEMBER3", "Target party member 3", 134155 },
    { "TARGETPARTYMEMBER4", "Target party member 4", 134156 },
    { "INTERACTTARGET", "Interact with target", 134400 },
    { "JUMP", "Jump", 132307 },
    { "TOGGLEAUTORUN", "Auto run", 132224 },
    { "SITORSTAND", "Sit or stand", 134062 },
    { "TOGGLESHEATH", "Draw or sheathe weapon", 132349 },
    { "TOGGLEWORLDMAP", "World map", 134269 },
    { "OPENALLBAGS", "Bags", 133633 },
    { "TOGGLECHARACTER0", "Character", 132089 },
    { "TOGGLESPELLBOOK", "Spellbook", 133741 },
}

-- A held side is remembered, the bindings are made again from what is held. Restricted code: it runs in a fight.
local SNIPPET = [=[
    self:SetAttribute("held" .. button, down and 1 or nil)
    self:ClearBindings()
    local left, right = self:GetAttribute("heldL"), self:GetAttribute("heldR")
    local layer = (left and right and "B") or (left and "L") or (right and "R") or nil
    self:SetAttribute("layer", layer)
    if not layer then return end
    for i = 1, 8 do
        local key = self:GetAttribute("key" .. i)
        local command = self:GetAttribute("command-" .. layer .. i)
        if command then
            self:SetBinding(true, key, command)
        elseif self:GetAttribute("has-" .. layer .. i) then
            self:SetBindingClick(true, key, "MonraUIPadLayer" .. layer .. i, "LeftButton")
        end
    end
]=]

-- A change of form puts that form's set on the buttons. Restricted code: it runs in a fight.
local FORM_SNIPPET = [=[
    local form = tonumber(newstate) or 0
    if not self:GetAttribute("own" .. form) then form = 0 end
    for n = 1, 3 do
        local layer = (n == 1 and "L") or (n == 2 and "R") or "B"
        for i = 1, 8 do
            local id = layer .. i
            local b = self:GetFrameRef(id)
            local at = form .. "-" .. id
            local kind, value = self:GetAttribute("t" .. at), self:GetAttribute("v" .. at)
            b:SetAttribute("type", kind)
            b:SetAttribute("spell", kind == "spell" and value or nil)
            b:SetAttribute("item", kind == "item" and value or nil)
            b:SetAttribute("macro", kind == "macro" and value or nil)
            b:SetAttribute("macrotext", self:GetAttribute("x" .. at))
            b:SetAttribute("monra-mo", self:GetAttribute("m" .. at))
            self:SetAttribute("command-" .. id, self:GetAttribute("c" .. at))
            self:SetAttribute("has-" .. id, kind and true or nil)
        end
    end
]=]

local LET_GO = [[
    self:ClearBindings()
    self:SetAttribute("heldL", nil)
    self:SetAttribute("heldR", nil)
    self:SetAttribute("layer", nil)
]]

local controller, holder, watcher
local buttons = {}
local bound = {} -- side -> true while the shoulder is ours

local function store()
    local db = UI.DB()
    db.padLayers = db.padLayers or {}
    local layers = db.padLayers
    layers.sets = layers.sets or {}
    for _, id in ipairs(IDS) do layers.sets[id] = layers.sets[id] or {} end
    return layers
end

function Layers.On(side)
    return store()["on" .. side] == true
end

-- The layers of a form (the current one when none is named), else the common ones.
local function setOf(form, create)
    local assign = UI.PadAssign
    if assign and assign.FormSet then
        local set = assign.FormSet(form or assign.Form(), create)
        if set then return set end
    end
    return store().sets
end

function Layers.Get(layer, i, form)
    return setOf(form)[layer][i]
end

function Layers.Command(command)
    for _, entry in ipairs(Layers.COMMANDS) do
        if entry[1] == command then return entry end
    end
end

function Layers.Icon(entry)
    if not entry then return nil end
    if entry.kind == "command" then
        local known = Layers.Command(entry.id)
        return known and known[3] or 134400
    end
    return UI.PadAssign.EntryIcon(entry)
end

-- "L", "R", "B" while a layer is held, else nil
function Layers.Held()
    return controller and controller:GetAttribute("layer") or nil
end

local function write()
    local assign = UI.PadAssign
    local forms = assign and assign.Forms and assign.Forms() or 0
    local current = forms > 0 and assign.Form() or 0
    if current > forms then current = 0 end
    for form = 0, forms do
        if form > 0 then controller:SetAttribute("own" .. form, true) end
        for _, layer in ipairs(IDS) do
            for i = 1, 8 do
                local entry = Layers.Get(layer, i, form)
                local command = entry and entry.kind == "command" and entry.id or nil
                local kind, value, text
                if entry and not command then kind, value, text = assign.Secure(entry) end
                local at = form .. "-" .. layer .. i
                controller:SetAttribute("t" .. at, kind)
                controller:SetAttribute("v" .. at, value)
                controller:SetAttribute("x" .. at, text)
                controller:SetAttribute("c" .. at, command)
                local mo = kind and assign and assign.MouseoverKind and assign.MouseoverKind(kind, entry.id) or nil
                controller:SetAttribute("m" .. at, mo)
                if form == current then
                    local b = buttons[layer .. i]
                    b:SetAttribute("type", kind)
                    b:SetAttribute("spell", kind == "spell" and value or nil)
                    b:SetAttribute("item", kind == "item" and value or nil)
                    b:SetAttribute("macro", kind == "macro" and value or nil)
                    b:SetAttribute("macrotext", text)
                    b:SetAttribute("monra-mo", mo)
                    b:SetAttribute("monra-mo-any", assign and assign.MouseoverAny and assign.MouseoverAny())
                    controller:SetAttribute("command-" .. layer .. i, command)
                    controller:SetAttribute("has-" .. layer .. i, kind and true or nil)
                end
            end
        end
    end
    if forms > 0 then
        controller:SetAttribute("state-form", nil)
        RegisterStateDriver(controller, "form", "[form:1] 1; [form:2] 2; [form:3] 3; [form:4] 4; [form:5] 5; [form:6] 6; 0")
    end
end

-- A window of the game or of ours that reads LB / RB itself has them: the layer must not take its tabs away.
local function free()
    local game = GamepadSharedUtility and GamepadSharedUtility.InputBindingManager
    if game and game.IsOnlyCoreBindingSetActive and not game:IsOnlyCoreBindingSetActive() then return false end
    if UI.QuickWheel and UI.QuickWheel.IsOpen() then return false end
    if MonraKeyboard and MonraKeyboard.IsOpen and MonraKeyboard.IsOpen() then return false end
    local bags = _G.MonraBagFrame
    return not (bags and bags:IsShown())
end

local function wanted(side, fighting)
    if not Layers.On(side) or UI.PadOff() then return false end
    if not (MonraGamepad and MonraGamepad.IsGamepadStyle()) then return false end
    return fighting or free()
end

-- fighting: the fight is about to lock the bindings, what is on is bound for all of it
local function bind(fighting)
    if not controller or (InCombatLockdown() and not fighting) then return end
    local left, right = wanted("L", fighting), wanted("R", fighting)
    if left == bound.L and right == bound.R then return end
    bound.L, bound.R = left, right
    ClearOverrideBindings(holder)
    SecureHandlerExecute(controller, LET_GO)
    if left then SetOverrideBindingClick(holder, true, SHOULDER.L, CONTROLLER, "L") end
    if right then SetOverrideBindingClick(holder, true, SHOULDER.R, CONTROLLER, "R") end
end

local function create()
    controller = CreateFrame("Button", CONTROLLER, UIParent, "SecureHandlerClickTemplate,SecureHandlerStateTemplate")
    controller:RegisterForClicks("AnyDown", "AnyUp")
    controller:SetAttribute("_onclick", SNIPPET)
    controller:SetAttribute("_onstate-form", FORM_SNIPPET)
    for i, key in ipairs(KEYS) do controller:SetAttribute("key" .. i, key) end
    -- the shoulders' own bindings have another owner: letting go clears everything the controller bound
    holder = CreateFrame("Frame", nil, UIParent)
    for _, layer in ipairs(IDS) do
        for i = 1, 8 do
            local b = CreateFrame("Button", CONTROLLER .. layer .. i, UIParent, "SecureActionButtonTemplate")
            b:RegisterForClicks("AnyDown", "AnyUp")
            buttons[layer .. i] = b
            if SecureHandlerWrapScript and UI.PadAssign and UI.PadAssign.MouseoverSnippet then
                pcall(SecureHandlerWrapScript, b, "OnClick", controller, UI.PadAssign.MouseoverSnippet)
            end
            if SecureHandlerSetFrameRef then SecureHandlerSetFrameRef(controller, layer .. i, b) end
        end
    end
    watcher = CreateFrame("Frame")
    for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD",
        "UPDATE_SHAPESHIFT_FORMS" }) do
        watcher:RegisterEvent(event)
    end
    watcher:SetScript("OnEvent", function(_, event)
        -- the forms have changed (or only now are known): the layers need their sets again (PadAssign hears it too)
        if event == "UPDATE_SHAPESHIFT_FORMS" then
            if not InCombatLockdown() then
                Layers.Refresh()
            end
        else
            bind(event == "PLAYER_REGEN_DISABLED")
        end
    end)
    -- the game says nothing when one of its windows takes the pad, so it is asked
    local since = 0
    watcher:SetScript("OnUpdate", function(_, elapsed)
        since = since + elapsed
        if since < 0.2 then return end
        since = 0
        if not InCombatLockdown() then bind() end
    end)
    if MonraGamepad and MonraGamepad.OnStyleChanged then
        MonraGamepad.OnStyleChanged(function() bind() end)
    end
end

-- Out of combat: after anything a layer holds, or a side's switch, has changed.
function Layers.Refresh()
    if InCombatLockdown() then return false end
    local any = Layers.On("L") or Layers.On("R")
    if not controller then
        if not any then return true end
        create()
    end
    watcher:SetShown(any)
    write()
    bound.L, bound.R = nil, nil
    bind()
    return true
end

function Layers.SetOn(side, on)
    if InCombatLockdown() then return false end
    store()["on" .. side] = on and true or nil
    return Layers.Refresh()
end

function Layers.Set(layer, i, entry, form)
    if InCombatLockdown() then return false end
    -- a form named by the caller gets a set of its own; unnamed, the one on screen is changed
    setOf(form, form ~= nil)[layer][i] = entry or nil
    return Layers.Refresh()
end

local start = CreateFrame("Frame")
if start.RegisterEvent then
    start:RegisterEvent("PLAYER_LOGIN")
    -- logged in or reloaded in a fight: set up when it ends
    start:SetScript("OnEvent", function(self)
        if Layers.Refresh() then
            self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        else
            self:RegisterEvent("PLAYER_REGEN_ENABLED")
        end
    end)
end
