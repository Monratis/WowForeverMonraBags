-- Monra UI's dressing of the game's windows (modules/MonraUI/Skin.lua) does no more work than it must: a burst is
-- spaced out after its first frames, an idle clock leaves the windows alone, and a texture's art is judged once but
-- still followed when the game changes it. The file is loaded into a small fake game that counts the calls.

local calls = {}
local function count(name) calls[name] = (calls[name] or 0) + 1 end

local methods = {}
local function widget(kind, parent)
    local w = setmetatable({ _kind = kind, _parent = parent, _shown = true, _alpha = 1, _children = {}, _regions = {} },
        { __index = methods })
    if parent then
        local list = (kind == "Texture" or kind == "FontString") and parent._regions or parent._children
        list[#list + 1] = w
    end
    return w
end
for _, name in ipairs({ "SetAllPoints", "SetHeight", "SetWidth", "SetSize", "SetTexCoord", "SetDesaturated",
    "SetGradient", "SetVertexColor", "SetColorTexture", "SetShadowColor", "SetShadowOffset", "SetJustifyH",
    "SetWordWrap", "SetFont", "SetTextColor" }) do
    methods[name] = function() end
end
function methods:GetObjectType() return self._kind end
function methods:GetName() return self._name end
function methods:GetParent() return self._parent end
function methods:CreateTexture() return widget("Texture", self) end
function methods:CreateFontString() return widget("FontString", self) end
function methods:GetRegions() if self._root then count("pass") end return table.unpack(self._regions) end
function methods:GetChildren() return table.unpack(self._children) end
function methods:SetAlpha(a) self._alpha = a end
function methods:SetShown(on) self._shown = on and true or false end
function methods:IsShown() return self._shown end
function methods:IsVisible() count("visible") return self._shown end
function methods:IsMouseOver() return true end
function methods:IsEnabled() return true end
function methods:GetWidth() return self._w or 500 end
function methods:GetHeight() return self._h or 400 end
function methods:GetSize() return self:GetWidth(), self:GetHeight() end
function methods:SetPoint() count("point") end
function methods:ClearAllPoints() end
function methods:GetAtlas() count("art") return self._atlas end
function methods:GetTexture() return self._texture end
function methods:SetTexture(t) self._texture = t end
function methods:SetAtlas(a) self._atlas = a end
function methods:GetText() return self._text or "" end
function methods:SetText(t) self._text = t end
function methods:GetStringWidth() return 60 end
function methods:GetJustifyH() return "CENTER" end
function methods:GetChecked() return self._checked end

local scripts
local env = setmetatable({}, { __index = _G })
env._G = env
local color = { 1, 1, 1, 1 }
env.MonraUI = { UI = {
    WHITE = "white",
    STYLE = setmetatable({}, { __index = function() return color end }),
    Secret = function() return false end,
    Try = function(fn, ...) fn(...) return true end,
    Paint = function() count("paint") end,
    Color = function() end,
    Tint = function() end,
    Font = function(parent) return widget("FontString", parent) end,
} }
env.CreateFrame = function()
    local f = { RegisterEvent = function() end, UnregisterEvent = function() end }
    function f:SetScript(name, fn) scripts[name] = scripts[name] or fn end
    return f
end
env.CreateColor = function() return {} end
env.UnitFactionGroup = function() end
env.InCombatLockdown = function() return false end
env.GetLocale = function() return "enUS" end
env.hooksecurefunc = function() end
env.geterrorhandler = function() return error end

scripts = {}
assert(loadfile("modules/MonraUI/Skin.lua", "t", env))()
local Skin = env.MonraUI.UI.Skin

-- a window with rows of nested frames, each with art, and a check box
local root = widget("Frame")
root._root, root._shown = true, false
local track = root:CreateTexture()
track._atlas = "Minimal-ScrollBar-Track"
local plain = root:CreateTexture()
plain._atlas = "Some-Painting"
for _ = 1, 20 do
    local row = widget("Frame", root)
    for _ = 1, 5 do
        local cell = widget("Frame", row)
        cell:CreateTexture()._atlas = "UI-Frame-Inner-Tile"
        cell:CreateTexture()._texture = 130766
    end
end
local check = widget("CheckButton", root)
check._w, check._h = 24, 24
local gameArt = widget("Texture")
function check:GetNormalTexture() return gameArt end
env.FakeFrame = root
Skin.Window("FakeFrame", {})

local onUpdate, onEvent = scripts.OnUpdate, scripts.OnEvent
assert(onUpdate and onEvent, "the clock runs once a window is known")

local STEP = 1 / 60
local function frames(n)
    local seen = {}
    for i = 1, n do
        local before = calls.pass or 0
        onUpdate(nil, STEP)
        seen[i] = (calls.pass or 0) > before
    end
    return seen
end
local function reset() calls = {} end

frames(60)

-- opening
reset()
root._shown = true
local waited = 0
repeat waited = waited + 1 until frames(1)[1] or waited > 30 -- an opening is seen on the next tick
assert(waited <= 13, "a new window is seen within a fifth of a second")
local opened = frames(29) -- half a second with that frame: the whole burst
local openPasses, openArt, openPaint = calls.pass or 0, calls.art or 0, calls.paint or 0
frames(120)

-- idle, open and closed
reset()
frames(600)
local idlePasses, idleLooks = calls.pass or 0, calls.visible or 0

reset()
onEvent(nil, "GLOBAL_MOUSE_UP")
local clicked = frames(30)
local clickPasses = calls.pass or 0
frames(60)

print(string.format("  open: %d passes, %d art reads, %d paints in 0.5 s; click: %d passes; 10 s idle: %d passes, %d looks",
    openPasses, openArt, openPaint, clickPasses, idlePasses, idleLooks))

assert(opened[1] and opened[2], "a new window is dressed at once and on the next two frames")
assert(clicked[1] and clicked[2], "the frames right after a click are dressed")
assert(openPasses >= 7 and openPasses <= 14, "the rest of a burst is spaced out")
assert(clickPasses >= 7 and clickPasses <= 14, "a click's burst is spaced out too")
assert(idlePasses >= 46 and idlePasses <= 51, "idle: five passes a second")
assert(idleLooks <= 61, "idle: the windows are looked at only when a pass is due")

-- the last pass of a burst is at its end
onEvent(nil, "MERCHANT_SHOW")
local late = frames(30)
local last = 0
for i = 1, 26 do if late[i] then last = i end end
assert(late[1] and late[2] and last >= 23, "an event's burst runs to its end")
frames(60)

-- art that changes later is judged again, by the same order of rules
assert(track._alpha == 0.25 and plain._alpha == 1, "the scroll track is faint")
track._atlas = "Minimal-ScrollBar-Arrow-Top"
plain._atlas = "Minimal-ScrollBar-Track"
frames(13)
assert(track._alpha == 0 and plain._alpha == 0.25, "new art, new treatment")

-- options added later are not lost behind what was put together before
plain._atlas, plain._alpha = "Some-Painting", 1
Skin.Window("FakeFrame", { hide = { "some-painting" } })
frames(13)
assert(plain._alpha == 0, "a second module's options are read")

-- a check box is painted when its state changes, the game's art is taken off every time
frames(60)
reset()
gameArt._alpha = 1
frames(13)
local quiet = calls.paint or 0
assert(gameArt._alpha == 0, "art the game puts back goes again")
check._checked = true
reset()
frames(13)
assert((calls.paint or 0) > quiet, "ticking it repaints it")
reset()
frames(13)
assert((calls.paint or 0) == quiet, "and then leaves it alone")

-- a heading is placed again only when its words change
local words = root:CreateFontString()
Skin.Heading(root, words)
reset()
Skin.Heading(root, words)
assert(not calls.point, "an unchanged heading stays where it is")
