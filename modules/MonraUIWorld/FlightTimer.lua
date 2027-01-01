-- How long a flight takes, and a bar that counts it down while you are on it. The game tells neither: the time is the
-- length of every hop the flight really makes (FlightData.lua) at the speed of a flight, and once flown, the time it took.
local UI = MonraUI.UI
local Kit = UI.Kit
local text, tex, color = Kit.Text, Kit.Tex, Kit.Color

local Flight = {}
UI.Flight = Flight

local WIDTH = 320
-- who runs at the end of the filled part: a tauren or a gnome, drawn smaller. (NPC looks: those carry their skin and
-- clothes, a player race's own display comes out white)
local RUNNERS = { Horde = { display = 2084, size = 48 }, Alliance = { display = 1832, size = 38 } }
local RUN = 5 -- the run animation
local SPEED = 30.4 -- yards a second on a flight
local TAKEOFF_WAIT = 10 -- seconds: a flight that has not begun by then was refused
local POINTS = {
    TOPLEFT = true, TOP = true, TOPRIGHT = true, LEFT = true, CENTER = true,
    RIGHT = true, BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true,
}
local bar, ride, clock

local function store()
    local db = UI.DB()
    db.flights = db.flights or {}
    db.flights.times = db.flights.times or {}
    -- (learned from straight lines and keyed by the two ends only: neither holds for the flight's real hops)
    if db.flights.pace or not db.flights.byPath then
        db.flights.pace, db.flights.byPath, db.flights.times = nil, true, {}
    end
    return db.flights
end

-- The flight points the game will fly through to reach `slot`: their numbers, "23>25>80", and the yards of it all
-- (nil where a hop is not in our data). nil, nil when the game does not tell the hops.
local function path(mapID, slot)
    if not (slot and GetNumRoutes and TaxiGetNodeSlot and C_TaxiMap) then return nil end
    local ids = {}
    for _, node in ipairs(C_TaxiMap.GetAllTaxiNodes(mapID) or {}) do ids[node.slotIndex] = node.nodeID end
    local stops, yards = {}, 0
    for hop = 1, GetNumRoutes(slot) or 0 do
        local a, b = ids[TaxiGetNodeSlot(slot, hop, true)], ids[TaxiGetNodeSlot(slot, hop, false)]
        if not (a and b) then return nil end
        if hop == 1 then stops[1] = a end
        stops[#stops + 1] = b
        local leg = UI.FlightLegs[a] and UI.FlightLegs[a][b]
        yards = leg and yards and yards + leg or nil
    end
    if #stops == 0 then return nil end
    return table.concat(stops, ">"), yards
end

-- seconds, whether they were measured, and the path they are for
function Flight.Time(mapID, slot)
    local key, yards = path(mapID, slot)
    if not key then return nil end
    local known = store().times[key]
    if known then return known, true, key end
    if yards then return yards / SPEED, false, key end
    return nil, nil, key
end

function Flight.Clock(seconds)
    seconds = math.max(0, math.floor(seconds + 0.5))
    return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60)
end

-- The flight about to be taken, told by the window before the game is asked. to: its short name.
function Flight.Expect(to, slot, mapID)
    if not to then return end
    ride = { to = to, asked = GetTime() }
    ride.time, ride.measured, ride.path = Flight.Time(mapID, slot)
    if clock then clock:Show() end
end

local function build()
    local f = CreateFrame("Frame", "MonraFlightBar", UIParent)
    f:SetSize(WIDTH, 78)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relativePoint, x, y = self:GetPoint()
        -- Kept in full: restoring with a guessed relativePoint moves the bar on reload.
        UI.DB().flightBarAt = { point, relativePoint, x, y }
    end)
    local at = UI.DB().flightBarAt
    -- Older saves hold only point, x, y: their relativePoint is unknown, so the point pair is not
    -- certain and they fall back to the default (which keeps the bar on screen).
    local saved = at and POINTS[at[1]] and POINTS[at[2]] and type(at[3]) == "number" and type(at[4]) == "number"
    f:SetPoint(saved and at[1] or "TOP", UIParent, saved and at[2] or "TOP", saved and at[3] or 0, saved and at[4] or -110)

    tex(f, "BACKGROUND", -2, 0.045, 0.043, 0.048, 0.94):SetAllPoints()
    local top = tex(f, "BORDER", 0, Kit.GOLD[1], Kit.GOLD[2], Kit.GOLD[3], 0.55)
    top:SetPoint("TOPLEFT")
    top:SetPoint("TOPRIGHT")
    top:SetHeight(1)
    f.name = text(f, 14, Kit.GOLD_TEXT)
    f.name:SetPoint("TOPLEFT", 10, -8)
    f.name:SetWidth(WIDTH - 90)
    f.left = text(f, 15, Kit.TEXT, "RIGHT")
    f.left:SetPoint("TOPRIGHT", -10, -7)
    local track = tex(f, "ARTWORK", 0, 1, 1, 1, 0.08)
    track:SetPoint("BOTTOMLEFT", 10, 9)
    track:SetSize(WIDTH - 20, 6)
    f.fill = tex(f, "ARTWORK", 1)
    Kit.Fade(f.fill, "HORIZONTAL", Kit.GOLD[1], Kit.GOLD[2], Kit.GOLD[3], 0.55, 1)
    f.fill:SetPoint("TOPLEFT", track)
    f.fill:SetPoint("BOTTOMLEFT", track)
    local who = RUNNERS[UnitFactionGroup("player")] or RUNNERS.Alliance
    local runner = CreateFrame("PlayerModel", nil, f)
    runner:SetSize(who.size, who.size)
    runner:SetPoint("BOTTOM", f.fill, "RIGHT", 0, -6)
    local function run()
        runner:SetFacing(math.pi / 2) -- side on, heading the way the bar fills
        runner:SetAnimation(RUN)
    end
    -- (the game loads a model when it pleases and forgets its pose while it is hidden)
    runner:SetScript("OnModelLoaded", run)
    runner:SetScript("OnShow", function()
        runner:SetDisplayInfo(who.display)
        run()
    end)
    runner:Hide()
    f.runner = runner
    f:Hide()
    return f
end

local function draw(elapsed)
    bar = bar or build()
    bar.name:SetText(ride.to)
    local part
    if ride.time and ride.time > 0 then
        local left = ride.time - elapsed
        part = math.min(1, elapsed / ride.time)
        -- a guess says so; one that ran out stays at "landing"
        bar.left:SetText(left <= 0 and "landing" or Flight.Clock(left))
        color(bar.left, ride.measured and Kit.TEXT or Kit.MUTED)
    else
        bar.left:SetText(Flight.Clock(elapsed))
        color(bar.left, Kit.MUTED)
    end
    -- no length known yet: nothing to fill, the clock counts up
    bar.fill:SetShown(part ~= nil)
    bar.runner:SetShown(part ~= nil)
    if part then bar.fill:SetWidth(math.max(1, (WIDTH - 20) * part)) end
    bar:Show()
end

local function landed()
    local took = GetTime() - ride.began
    if ride.path and not ride.cut and took > 5 then store().times[ride.path] = took end
    ride = nil
    if bar then bar:Hide() end
    if clock then clock:Hide() end
end

clock = CreateFrame("Frame")
clock:Hide()
local wait = 0
clock:SetScript("OnUpdate", function(_, elapsed)
    if not ride then
        clock:Hide()
        return
    end
    wait = wait + elapsed
    if wait < 0.1 then return end
    wait = 0
    if UnitOnTaxi("player") then
        ride.began = ride.began or GetTime()
        draw(GetTime() - ride.began)
    elseif ride.began then
        landed()
    elseif GetTime() - ride.asked > TAKEOFF_WAIT then
        ride = nil
        clock:Hide()
    end
end)

-- landing early at the next stop: that time says nothing about the whole route
if TaxiRequestEarlyLanding then
    hooksecurefunc("TaxiRequestEarlyLanding", function()
        if ride then ride.cut = true end
    end)
end
