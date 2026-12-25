-- How long a flight takes, and a bar that counts it down while you are on it. The game tells neither, so every flight
-- is timed and remembered; a route not flown yet is guessed from its length in yards, at the speed of a flight path or
-- of the flights already timed.
local UI = MonraUI.UI
local Kit = UI.Kit
local text, tex, color = Kit.Text, Kit.Tex, Kit.Color

local Flight = {}
UI.Flight = Flight

local WIDTH = 320
local SPEED = 32 -- yards a second on a flight path, until a flight of one's own says otherwise
local BENDS = 1.15 -- how much longer than the straight line a path runs, when the game does not give its hops
local TAKEOFF_WAIT = 10 -- seconds: a flight that has not begun by then was refused
local bar, ride, clock

local function routeKey(mapID, fromName, toName)
    return tostring(mapID or "") .. ":" .. fromName .. ">" .. toName
end

local function store()
    local db = UI.DB()
    db.flights = db.flights or {}
    db.flights.times = db.flights.times or {}
    return db.flights
end

-- how much longer the hops of a path are than the straight line between its ends
local function bends(slot)
    if not (GetNumRoutes and TaxiGetSrcX and TaxiGetDestX) then return BENDS end
    local hops = GetNumRoutes(slot) or 0
    local sum, x0, y0, x, y = 0, nil, nil, nil, nil
    for hop = 1, hops do
        local x1, y1 = TaxiGetSrcX(slot, hop), TaxiGetSrcY(slot, hop)
        local x2, y2 = TaxiGetDestX(slot, hop), TaxiGetDestY(slot, hop)
        if not (x1 and y1 and x2 and y2) then return BENDS end
        if hop == 1 then x0, y0 = x1, y1 end
        x, y = x2, y2
        sum = sum + math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
    end
    local straight = x0 and math.sqrt((x - x0) ^ 2 + (y - y0) ^ 2) or 0
    return straight > 0 and math.max(1, sum / straight) or BENDS
end

local function world(mapID, at)
    if not (C_Map.GetWorldPosFromMapPos and CreateVector2D and at and at.x) then return nil end
    local ok, _, point = pcall(C_Map.GetWorldPosFromMapPos, mapID, CreateVector2D(at.x, at.y))
    if ok and point then return point:GetXY() end
end

-- the yards of a flight: between two places on the flight map { x, y }, along the path's bends
local function yards(mapID, from, to, slot)
    local x1, y1 = world(mapID, from)
    local x2, y2 = world(mapID, to)
    if not (x1 and x2) then return nil end
    return math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2) * bends(slot)
end

-- seconds, and whether they were measured. from, to: { name, x, y } on the flight map mapID
function Flight.Time(from, to, slot, mapID, far)
    if not (from and from.name and to and to.name) then return nil end
    local saved = store()
    local known = saved.times[routeKey(mapID, from.name, to.name)]
    if known then return known, true end
    far = far or yards(mapID, from, to, slot)
    if far then return far * (saved.pace or 1 / SPEED), false end
    return nil
end

function Flight.Clock(seconds)
    seconds = math.max(0, math.floor(seconds + 0.5))
    return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60)
end

-- The flight about to be taken, told by the window before the game is asked.
function Flight.Expect(from, to, slot, mapID)
    if not (from and from.name and to and to.name) then return end
    local far = yards(mapID, from, to, slot)
    ride = { from = from.name, to = to.name, mapID = mapID, far = far, asked = GetTime() }
    ride.time, ride.measured = Flight.Time(from, to, slot, mapID, far)
    if clock then clock:Show() end
end

local function build()
    local f = CreateFrame("Frame", "MonraFlightBar", UIParent)
    f:SetSize(WIDTH, 46)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        UI.DB().flightBarAt = { point, x, y }
    end)
    local at = UI.DB().flightBarAt
    f:SetPoint(at and at[1] or "TOP", UIParent, at and at[1] or "TOP", at and at[2] or 0, at and at[3] or -110)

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
    f.spark = tex(f, "OVERLAY", 0, 1, 0.93, 0.73, 1)
    f.spark:SetSize(2, 10)
    f.spark:SetPoint("CENTER", f.fill, "RIGHT")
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
        bar.left:SetText(left <= 0 and "landing" or (ride.measured and "" or "~") .. Flight.Clock(left))
        color(bar.left, ride.measured and Kit.TEXT or Kit.MUTED)
    else
        bar.left:SetText(Flight.Clock(elapsed))
        color(bar.left, Kit.MUTED)
    end
    -- no length known yet: nothing to fill, the clock counts up
    bar.fill:SetShown(part ~= nil)
    bar.spark:SetShown(part ~= nil)
    if part then bar.fill:SetWidth(math.max(1, (WIDTH - 20) * part)) end
    bar:Show()
end

local function landed()
    local took = GetTime() - ride.began
    if not ride.cut and took > 5 then
        local saved = store()
        saved.times[routeKey(ride.mapID, ride.from, ride.to)] = took
        if ride.far and ride.far > 0 then
            local pace = took / ride.far
            saved.pace = saved.pace and (saved.pace * 0.7 + pace * 0.3) or pace
        end
    end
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
