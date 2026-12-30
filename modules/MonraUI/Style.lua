-- Monra UI: the shared look and helpers - saved settings, fonts, borders, movable blocks.
local F = MonraUI
local unpack = unpack or table.unpack
local UI = F.UI


local WHITE = "Interface\\Buttons\\WHITE8X8"
UI.WHITE = WHITE

-- The colours come from the theme all Monra addons share (MonraLibraries). An older library has none: the default
-- colours then, fixed.
local Theme = MonraTheme
if not Theme then
    Theme = { STYLE = {
        bg = { 0.055, 0.055, 0.065, 0.97 }, bar = { 0.072, 0.072, 0.085, 1 }, field = { 0.04, 0.04, 0.05, 1 },
        panel = { 0.09, 0.09, 0.105, 1 }, panelHi = { 0.12, 0.12, 0.14, 1 }, border = { 0.24, 0.24, 0.27, 1 },
        accent = { 0.95, 0.77, 0.30, 1 }, strong = { 0.95, 0.77, 0.30, 1 }, bad = { 0.85, 0.25, 0.25, 1 },
        edge = { 0.34, 0.34, 0.39, 1 }, trim = { 0.83, 0.66, 0.33, 1 }, heading = { 1, 0.87, 0.56, 1 },
        text = { 0.92, 0.92, 0.92, 1 }, dim = { 0.62, 0.62, 0.66, 1 }, muted = { 0.62, 0.62, 0.66, 1 },
    } }
    function Theme.Fill(t, c, a) t:SetColorTexture(c[1], c[2], c[3], a or c[4] or 1) end
    function Theme.Text(t, c, a) t:SetTextColor(c[1], c[2], c[3], a or c[4] or 1) end
end
-- Monra UI's own choice of theme
local scope = Theme.Scope and Theme.Scope("MonraUI")
UI.THEME = scope
local STYLE = scope and scope.STYLE or Theme.STYLE
UI.STYLE = STYLE
-- painted again when the theme changes
UI.Paint, UI.Color = Theme.Fill, Theme.Text
UI.Tint = Theme.Vertex or function(t, c, a) t:SetVertexColor(c[1], c[2], c[3], a or c[4] or 1) end

local DEFAULTS = { units = false, group = false, healer = false, buffs = false, bars = false, pad = true, portraits = false,
    skinchar = false, skintrade = false, skinworld = false, skinsocial = false, skinsystem = false, skinhud = false, skinmail = false,
    chat = false, autopad = false, plates = false }

local filled -- the settings table the defaults are already in (asked for many times a second)

function UI.DB()
    local db = F.InitDB()
    db.ui = db.ui or {}
    -- earlier builds had one master switch over the parts
    if db.ui.enabled ~= nil then
        if not db.ui.enabled then db.ui.units, db.ui.group, db.ui.bars = false, false, false
        else
            if db.ui.units == nil then db.ui.units = true end
            -- the cross bar was drawn then without the bars switch: keep it for who played with a controller
            if db.ui.pad ~= false and MonraGamepad and MonraGamepad.IsGamepadStyle() then db.ui.bars = true end
        end
        db.ui.enabled = nil
    end
    if filled ~= db.ui then
        filled = db.ui
        for key, value in pairs(DEFAULTS) do
            if db.ui[key] == nil then db.ui[key] = value end
        end
    end
    db.ui.pos = db.ui.pos or {}
    return db.ui
end

function UI.Say(msg)
    F.say(msg)
end

-- "12" or "24", for every clock of ours. The game's time on chat lines says it while that is on; otherwise it is
-- the choice kept from the chat's settings.
function UI.Clock()
    local stamp = C_CVar.GetCVar("showTimestamps")
    if stamp and stamp ~= "none" then return stamp:find("%I", 1, true) and "12" or "24" end
    return UI.DB().clock or "24"
end

-- A value the game hides from addons in a fight: it can be handed to a widget, never compared or computed with.
function UI.Secret(value)
    return issecretvalue ~= nil and issecretvalue(value) or false
end

-- The colour of a unit's level, as this game's nameplates rank it: grey past what gives anything, green 3 or more
-- levels under the player, yellow within 2, orange 3 or 4 over, red from 5 over and for "??" (level below 1).
-- A unit that cannot be attacked is gold. Returns r, g, b and whether it is a difficulty colour; nothing while the
-- game hides what is needed to tell.
function UI.LevelColor(unit, level)
    if level <= 0 then return 1, 0.1, 0.1, true end
    local attackable = UnitCanAttack("player", unit)
    if UI.Secret(attackable) then return nil end
    if not attackable then return 1, 0.82, 0, false end
    local mine = UnitEffectiveLevel("player")
    if UI.Secret(mine) then return nil end
    local diff, c = level - mine, nil
    if diff < -C_QuestLog.GetTrivialRange() then c = TRIVIAL_DIFFICULTY_COLOR
    elseif diff <= -3 then c = EASY_DIFFICULTY_COLOR
    elseif diff <= 2 then c = FAIR_DIFFICULTY_COLOR
    elseif diff <= 4 then c = DIFFICULT_DIFFICULTY_COLOR
    else c = IMPOSSIBLE_DIFFICULTY_COLOR end
    if c then return c.r, c.g, c.b, true end
end

-- Runs one part of a shared pass: its error is told once, and never stops the parts after it.
local told = {}
function UI.Try(fn, ...)
    local ok, err = pcall(fn, ...)
    if ok then return true end
    local key = UI.Secret(err) and "secret" or tostring(err)
    if not told[key] then
        told[key] = true
        geterrorhandler()(err)
    end
    return false
end

-- Escape closes this layer only, not the window under it (which the game's list of windows would close). Which keys
-- go on to the game cannot be changed in a fight, so there the layer lets the keyboard be.
function UI.EscapeCloses(layer, close)
    local ears = CreateFrame("Frame", nil, layer) -- (a child: it hears only while the layer is up)
    local function listen()
        local free = not InCombatLockdown()
        if free then ears:SetPropagateKeyboardInput(true) end
        ears:EnableKeyboard(free)
    end
    ears:SetScript("OnShow", listen)
    ears:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then ears:EnableKeyboard(false) else listen() end
    end)
    ears:RegisterEvent("PLAYER_REGEN_DISABLED")
    ears:RegisterEvent("PLAYER_REGEN_ENABLED")
    ears:SetScript("OnKeyDown", function(_, key)
        if InCombatLockdown() then return end
        ears:SetPropagateKeyboardInput(key ~= "ESCAPE")
        if key == "ESCAPE" then close() end
    end)
    listen()
end

function UI.Font(parent, size, justify)
    local text = parent:CreateFontString(nil, "OVERLAY")
    text:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
    text:SetJustifyH(justify or "LEFT")
    text:SetWordWrap(false)
    text:SetTextColor(1, 1, 1)
    return text
end

-- r, g, b, a, or a colour of the theme (and its alpha)
function UI.Fill(parent, layer, r, g, b, a)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND")
    if type(r) == "table" then UI.Paint(t, r, g) else t:SetColorTexture(r, g, b, a or 1) end
    return t
end

-- One black pixel around a frame.
function UI.Border(frame)
    local edges = {}
    for i = 1, 4 do edges[i] = UI.Fill(frame, "OVERLAY", 0, 0, 0, 1) end
    local top, bottom, left, right = unpack(edges)
    top:SetPoint("TOPLEFT") top:SetPoint("TOPRIGHT") top:SetHeight(1)
    bottom:SetPoint("BOTTOMLEFT") bottom:SetPoint("BOTTOMRIGHT") bottom:SetHeight(1)
    left:SetPoint("TOPLEFT") left:SetPoint("BOTTOMLEFT") left:SetWidth(1)
    right:SetPoint("TOPRIGHT") right:SetPoint("BOTTOMRIGHT") right:SetWidth(1)
    return edges
end

function UI.StatusBar(parent)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetStatusBarTexture(WHITE)
    bar.bg = UI.Fill(bar, "BACKGROUND", STYLE.field, 0.92)
    bar.bg:SetAllPoints()
    return bar
end

---------------------------------------------------------------------------------------------------------------------------------------------
-- Places: every block has a default point from the middle of the screen; the Monra edit mode (MonraLibraries) moves
-- them.
---------------------------------------------------------------------------
local movers = {}
local DESIGN_HEIGHT = 1100

local function fit()
    local height = UIParent:GetHeight() or 0
    return height > 0 and math.min(1, height / DESIGN_HEIGHT) or 1
end

-- (saved places are in the screen's units, the defaults in the layout's)
local function place(mover)
    local saved = UI.DB().pos[mover.key]
    local x, y = mover.x, mover.y
    -- the player's own size on top (blocks that can be scaled); the default place stays where it was
    local k = fit()
    local own = mover.size and mover.size.get() or 1
    if saved then x, y = saved[1] / (k * own), saved[2] / (k * own) else x, y = x / own, y / own end
    mover.frame:SetScale(k * own)
    mover.frame:ClearAllPoints()
    if not saved and mover.stick then return mover.stick(mover.frame) end
    mover.frame:SetPoint("CENTER", UIParent, "CENTER", x, y)
end

-- a bar the player switched off has nothing to drag
local function shown(mover)
    local bars = UI.Bars
    local n = tonumber(mover.key:match("^MonraUI_Bar(%d)$"))
    return not (n and bars and not bars.Settings(n).shown)
end

-- sizes: optional { width = { get, set }, height = { get, set } } in the screen's units, for the edit mode, and
-- stick(frame): where it sits until the player places it, for a block that hangs on another; scale = true: the
-- player can make the whole block smaller or bigger; actions: the block's own on / off buttons in the edit mode;
-- grip: it is also resized by dragging its corner there
function UI.Movable(frame, key, label, x, y, sizes)
    local mover = { frame = frame, key = key, label = label, x = x, y = y, stick = sizes and sizes.stick }
    movers[#movers + 1] = mover
    if sizes and sizes.scale then
        mover.size = {
            get = function() return (UI.DB().scale or {})[key] or 1 end,
            set = function(value)
                local db = UI.DB()
                db.scale = db.scale or {}
                db.scale[key] = math.abs(value - 1) > 0.001 and value or nil
                place(mover)
            end,
        }
    end
    place(mover)
    if not MonraEditMode then return end
    MonraEditMode.Register({
        key = "MonraUI:" .. key, group = "Monra UI", label = label, frame = frame,
        load = function()
            local saved = UI.DB().pos[key]
            if saved then return saved[1], saved[2] end
        end,
        save = function(px, py)
            UI.DB().pos[key] = px and { px, py } or nil
            place(mover)
        end,
        shown = function() return shown(mover) end,
        settings = function() UI.OpenSettings() end,
        width = sizes and sizes.width, height = sizes and sizes.height, scale = mover.size,
        actions = sizes and sizes.actions, grip = sizes and sizes.grip,
    })
end

-- a block put somewhere by its owner (the player sized it by a corner of its own); x, y from the screen's middle
function UI.MoveTo(key, x, y)
    for _, mover in ipairs(movers) do
        if mover.key == key then
            UI.DB().pos[key] = { x, y }
            place(mover)
        end
    end
end

function UI.SetUnlocked(on)
    if not MonraEditMode then return UI.Say("Update Monra Libraries to use Edit UI.") end
    if not on then return MonraEditMode.Close() end
    if MonraEditMode.IsOpen() then MonraEditMode.Refresh() else MonraEditMode.Open() end
end

function UI.IsUnlocked()
    return MonraEditMode ~= nil and MonraEditMode.IsOpen()
end

local pendingPlace = false
local pendingHide = {}

local screen = CreateFrame("Frame")
screen:RegisterEvent("UI_SCALE_CHANGED")
screen:RegisterEvent("DISPLAY_SIZE_CHANGED")
screen:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_REGEN_ENABLED" then
        if InCombatLockdown() then return end
        self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        if pendingPlace then
            pendingPlace = false
            for _, mover in ipairs(movers) do UI.Try(place, mover) end
        end
        if next(pendingHide) then
            local todo = pendingHide
            pendingHide = {}
            for name, deaf in pairs(todo) do UI.HideGameFrame(name, deaf) end
        end
        return
    end
    if InCombatLockdown() then
        pendingPlace = true
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    for _, mover in ipairs(movers) do UI.Try(place, mover) end
end)

function UI.ResetPlaces()
    if InCombatLockdown() then return UI.Say("Not in combat.") end
    wipe(UI.DB().pos)
    for _, mover in ipairs(movers) do UI.Try(place, mover) end
    if MonraEditMode then MonraEditMode.Refresh() end
end

---------------------------------------------------------------------------
-- One button for our windows and the game's (docs/ART_DIRECTION.md): a flat plate with a gold top edge, over all of
-- `b`. No painted bronze.
---------------------------------------------------------------------------
-- kind -> ground, top edge (r, g, b, a)
local BUTTONS = {
    button = { { 0.11, 0.105, 0.11, 1 }, { 0.89, 0.75, 0.47, 0.55 } },
    buttonmain = { { 0.22, 0.17, 0.08, 1 }, { 1, 0.93, 0.73, 1 } }, -- the window's main action, a picked tab
    buttonoff = { { 0.08, 0.078, 0.082, 1 }, { 0.89, 0.75, 0.47, 0.15 } },
}

function UI.ButtonArt(b)
    local art = { slices = {} }
    for i = 1, 3 do art.slices[i] = b:CreateTexture(nil, "BACKGROUND", nil, i == 1 and -6 or -5) end
    local ground, top, under = art.slices[1], art.slices[2], art.slices[3]
    ground:SetPoint("TOPLEFT", 1, -1)
    ground:SetPoint("BOTTOMRIGHT", -1, 1)
    top:SetPoint("TOPLEFT", ground)
    top:SetPoint("TOPRIGHT", ground)
    top:SetHeight(1)
    under:SetPoint("BOTTOMLEFT", ground)
    under:SetPoint("BOTTOMRIGHT", ground)
    under:SetHeight(1)
    function art.Set(kind)
        local look = BUTTONS[kind] or BUTTONS.button
        ground:SetColorTexture(unpack(look[1]))
        top:SetColorTexture(unpack(look[2]))
        under:SetColorTexture(1, 1, 1, 0.07)
    end
    art.Set("button")
    return art
end

---------
-- The game's own frames that ours replace
---------------------------------------------------------------------------
function UI.HideGameFrame(name, deaf)
    local frame = _G[name]
    if not frame then return end
    if InCombatLockdown() then
        -- RegisterStateDriver is blocked in combat: defer until combat ends
        pendingHide[name] = (pendingHide[name] or false) or (deaf and true or false)
        screen:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    if deaf then frame:UnregisterAllEvents() end
    RegisterStateDriver(frame, "visibility", "hide")
end
