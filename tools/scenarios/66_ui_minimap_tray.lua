-- The minimap addon tray skips Blizzard's AddonCompartmentFrame (hiding it instead of showing a bare count) and
-- snaps back any collected button that re-anchors itself to the minimap, including inside OnShow when opening.
local sim = require("modules")
local widget = sim.widgets()

local dress = nil
local framesByName = {}
local UI = sim.blank({
    STYLE = sim.blank(), Painted = sim.blank(), Skin = sim.blank({ Ours = {} }),
    Secret = function() return false end,
    Module = function(_, start) start() end,
    Clock = function() return "24" end,
})
UI.Skin.Frame = function(_, fn) dress = fn end
UI.Painted.words = function() return widget() end
UI.Painted.slice = function() return widget() end

local function makeButton(name)
    local b = widget()
    b.name = name
    b.shown = true
    b.points = {}
    b.dragRegistered = { "LeftButton" }
    b.alpha = 1
    b.mouse = true
    function b:GetObjectType() return "Button" end
    function b:GetName() return self.name end
    function b:IsShown() return self.shown end
    function b:IsForbidden() return false end
    function b:IsProtected() return false end
    function b:GetAlpha() return self.alpha end
    function b:SetAlpha(a) self.alpha = a end
    function b:EnableMouse(on) self.mouse = on end
    function b:GetFrameStrata() return self.strata or "LOW" end
    function b:SetFrameStrata(s) self.strata = s end
    function b:GetFrameLevel() return self.level or 1 end
    function b:SetFrameLevel(l) self.level = l end
    function b:GetParent() return self.parent end
    function b:SetParent(p) self.parent = p end
    function b:RegisterForDrag(...) self.dragRegistered = { ... } end
    function b:ClearAllPoints() self.points = {} end
    function b:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function b:GetNumPoints() return #self.points end
    function b:GetPoint(i)
        local p = self.points[i]
        if p then return p[1], p[2], p[3], p[4], p[5] end
    end
    function b:SetScript(kind, fn)
        self.scripts = self.scripts or {}
        self.scripts[kind] = fn
    end
    return b
end

local map = widget()
local addonComp = makeButton("AddonCompartmentFrame")
local runaway = makeButton("LibDBIcon10_RunawayBag")
runaway.parent = map
local other = makeButton("LibDBIcon10_Other")
other.parent = map

function map:GetRegions() end
function map:GetChildren() return addonComp, runaway, other end

local env = sim.environment({
    MonraUI = { UI = UI },
    CreateFrame = function(_, name)
        local f = makeButton(name)
        f.shown = true
        if name then framesByName[name] = f end
        return f
    end,
    CreateColor = function() return {} end,
    InCombatLockdown = function() return false end,
    GetMinimapZoneText = function() return "Elwynn" end,
    GetMinimapShape = function() return "SQUARE" end,
    date = os.date,
    C_AddOns = { IsAddOnLoaded = function() return false end },
    C_PvP = false, C_Map = false, GameTimeFrame = false, MiniMapTracking = false,
    AddonCompartmentFrame = addonComp, Minimap = map,
    MinimapCluster = {
        GetChildren = function() end,
    },
})
sim.load("modules/MonraUIHUD/Minimap.lua", env)
assert(dress, "the minimap registers its look")

dress(map)

local tray = framesByName.MonraUI_MapTray
local toggle = framesByName.MonraUI_MapTrayOpener
assert(tray and toggle, "tray and opener created")

-- AddonCompartmentFrame is hidden and never placed in the tray.
assert(addonComp.alpha == 0, "AddonCompartmentFrame is faded out")
assert(addonComp.mouse == false, "AddonCompartmentFrame mouse is disabled")
assert(addonComp.parent ~= tray, "AddonCompartmentFrame is not collected into tray")

-- Runaway button starts anchored inside tray at slot 2 (after LibDBIcon10_Other).
local _, rel, _, x0, y0 = runaway:GetPoint(1)
assert(runaway.parent == tray and rel == tray, "runaway placed in tray")
assert(#runaway.dragRegistered == 0, "runaway drag disabled")

-- Case 1: addon re-anchors back to Minimap while keeping parent == tray (cached coords stay stale).
runaway:ClearAllPoints()
runaway:SetPoint("CENTER", map, "CENTER", -70, -40)
runaway:RegisterForDrag("LeftButton")
dress(map)
local p1, r1, rp1, x1, y1 = runaway:GetPoint(1)
assert(p1 == "CENTER" and r1 == tray and rp1 == "TOPLEFT" and x1 == x0 and y1 == y0,
    "re-anchored button snaps back to tray slot")
assert(#runaway.dragRegistered == 0, "drag cleared again after re-anchor")

-- Case 2: addon reparents back to Minimap and moves it away.
runaway:SetParent(map)
runaway:ClearAllPoints()
runaway:SetPoint("CENTER", map, "CENTER", -70, -40)
dress(map)
local _, r2, _, x2, y2 = runaway:GetPoint(1)
assert(runaway.parent == tray and r2 == tray and x2 == x0 and y2 == y0,
    "reparented button returns to tray slot even with unchanged cached coords")

-- Case 3: opening the tray runs OnShow on children before arrange(), so OnShow drift is corrected immediately.
tray.shown = false
local origSetShown = tray.SetShown
function tray:SetShown(show)
    self.shown = show
    if show then
        runaway:ClearAllPoints()
        runaway:SetPoint("CENTER", map, "CENTER", -70, -40)
    end
end
toggle.scripts.OnClick(toggle)
assert(tray.shown == true, "tray opened")
local _, r3, _, x3, y3 = runaway:GetPoint(1)
assert(r3 == tray and x3 == x0 and y3 == y0, "OnShow drift snapped back on open")
tray.SetShown = origSetShown

print("PASS minimap tray")
