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
        accent = { 0.95, 0.77, 0.30, 1 },
        edge = { 0.34, 0.34, 0.39, 1 }, trim = { 0.83, 0.66, 0.33, 1 }, heading = { 1, 0.87, 0.56, 1 }, text = { 0.92, 0.92, 0.92, 1 }, dim = { 0.62, 0.62, 0.66, 1 },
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
    chat = false, autopad = false }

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

-- A value the game hides from addons in a fight: it can be handed to a widget, never compared or computed with.
function UI.Secret(value)
    return issecretvalue ~= nil and issecretvalue(value) or false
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
    local k = fit()
    if saved then x, y = saved[1] / k, saved[2] / k end
    mover.frame:SetScale(k)
    mover.frame:ClearAllPoints()
    mover.frame:SetPoint("CENTER", UIParent, "CENTER", x, y)
end

-- a bar the player switched off has nothing to drag
local function shown(mover)
    local bars = UI.Bars
    local n = tonumber(mover.key:match("^MonraUI_Bar(%d)$"))
    return not (n and bars and not bars.Settings(n).shown)
end

-- sizes: optional { width = { get, set }, height = { get, set } } in the screen's units, for the edit mode
function UI.Movable(frame, key, label, x, y, sizes)
    local mover = { frame = frame, key = key, label = label, x = x, y = y }
    movers[#movers + 1] = mover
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
        settings = function() UI.Options.Show() end,
        width = sizes and sizes.width, height = sizes and sizes.height,
    })
end

function UI.SetUnlocked(on)
    if not MonraEditMode then return UI.Say("Update Monra Libraries to move the frames.") end
    if not on then return MonraEditMode.Close() end
    if MonraEditMode.IsOpen() then MonraEditMode.Refresh() else MonraEditMode.Open() end
end

function UI.IsUnlocked()
    return MonraEditMode ~= nil and MonraEditMode.IsOpen()
end

local screen = CreateFrame("Frame")
screen:RegisterEvent("UI_SCALE_CHANGED")
screen:RegisterEvent("DISPLAY_SIZE_CHANGED")
screen:SetScript("OnEvent", function()
    if InCombatLockdown() then return end
    for _, mover in ipairs(movers) do place(mover) end
end)

function UI.ResetPlaces()
    if InCombatLockdown() then return UI.Say("Not in combat.") end
    wipe(UI.DB().pos)
    for _, mover in ipairs(movers) do place(mover) end
    if MonraEditMode then MonraEditMode.Refresh() end
end

---------------------------------------------------------------------------
-- One button for our windows and the game's: our art in three slices (cut corners, gold rim), over all of `b`
---------------------------------------------------------------------------
local ART = "Interface\\AddOns\\MonraUI\\media\\"
local CAP = 12

function UI.ButtonArt(b)
    local art = { slices = {} }
    for i = 1, 3 do art.slices[i] = b:CreateTexture(nil, "BACKGROUND", nil, -6) end
    local left, mid, right = art.slices[1], art.slices[2], art.slices[3]
    left:SetPoint("TOPLEFT")
    left:SetPoint("BOTTOMLEFT")
    left:SetWidth(CAP)
    left:SetTexCoord(0, CAP / 128, 0, 1)
    right:SetPoint("TOPRIGHT")
    right:SetPoint("BOTTOMRIGHT")
    right:SetWidth(CAP)
    right:SetTexCoord(1 - CAP / 128, 1, 0, 1)
    mid:SetPoint("TOPLEFT", left, "TOPRIGHT")
    mid:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
    mid:SetTexCoord(CAP / 128, 1 - CAP / 128, 0, 1)
    -- "button", "buttonmain" (the window's main action, a picked tab) or "buttonoff"
    function art.Set(kind)
        for _, t in ipairs(art.slices) do t:SetTexture(ART .. kind .. ".tga") end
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
    if deaf then frame:UnregisterAllEvents() end
    RegisterStateDriver(frame, "visibility", "hide")
end
