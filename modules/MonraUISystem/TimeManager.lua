-- New look: TimeManager, what the common dressing (MonraUI/Skin.lua) does not reach.
-- The clock and alarm window and the stopwatch. Art only: the game's frames, buttons and scripts are left alone.
local UI = MonraUI.UI
local STYLE, Skin = UI.STYLE, UI.Skin

local made = setmetatable({}, { __mode = "k" }) -- game region/frame -> what we made for it
local STOPWATCH_DIGITS = { "StopwatchTickerHour", "StopwatchTickerMinute", "StopwatchTickerSecond" }

local function clear(region)
    if region and region.SetAlpha and not MonraUI.UI.Skin.Ours[region] then region:SetAlpha(0) end
end

local function colourOf(name, color)
    local text = _G[name]
    if text and text.GetObjectType and text:GetObjectType() == "FontString" then UI.Color(text, color) end
end

-- the clock's round globe becomes a flat square face, sitting where the globe was: the ticker stays on it
local function face(frame, globe)
    local m = made[frame] or {}
    made[frame] = m
    if not m.face then
        local bg = frame:CreateTexture(nil, "ARTWORK")
        bg:SetPoint("TOPLEFT", globe, "TOPLEFT", 6, -6)
        bg:SetPoint("BOTTOMRIGHT", globe, "BOTTOMRIGHT", -6, 6)
        UI.Paint(bg, STYLE.field)
        local edges = {}
        for i = 1, 4 do
            edges[i] = frame:CreateTexture(nil, "ARTWORK")
            UI.Paint(edges[i], STYLE.trim, 0.8)
        end
        local top, bottom, left, right = edges[1], edges[2], edges[3], edges[4]
        top:SetPoint("TOPLEFT", bg) top:SetPoint("TOPRIGHT", bg) top:SetHeight(1)
        bottom:SetPoint("BOTTOMLEFT", bg) bottom:SetPoint("BOTTOMRIGHT", bg) bottom:SetHeight(1)
        left:SetPoint("TOPLEFT", bg) left:SetPoint("BOTTOMLEFT", bg) left:SetWidth(1)
        right:SetPoint("TOPRIGHT", bg) right:SetPoint("BOTTOMRIGHT", bg) right:SetWidth(1)
        m.face = { bg = bg, edges = edges }
    end
end

-- a check box, drawn like everywhere else
local function box(b)
    if b and b.GetCheckedTexture then UI.Skin.Check(b) end
end

-- a flat button under its picture (reset, play / pause): the picture itself stays
local function pad(b)
    if not b then return end
    Skin.Plate(b, STYLE.panel, nil, nil, STYLE.trim, 0.55)
end

-- every texture of this frame that is not one of ours (the plates in `ours`): the game's metal bars and tab art go
local function sweep(frame, ours)
    if not frame then return end
    for _, region in ipairs({ frame:GetRegions() }) do
        if region.GetObjectType and region:GetObjectType() == "Texture" and not ours[region] and not MonraUI.UI.Skin.Ours[region] then clear(region) end
    end
end

local function dress(frame)
    if not frame or (frame.IsForbidden and frame:IsForbidden()) then return end
    -- the title and the globe of the clock
    local globe = _G.TimeManagerGlobe
    if globe then
        clear(globe)
        face(frame, globe)
    end
    local title = _G.TIMEMANAGER_TITLE
    for _, region in ipairs({ frame:GetRegions() }) do
        if region.GetObjectType and region:GetObjectType() == "FontString" then
            local words = region:GetText()
            if title and words and not UI.Secret(words) and words == title then UI.Color(region, STYLE.heading) end
        end
    end
    local ticker = _G.TimeManagerFrameTicker
    if ticker then UI.Color(ticker, STYLE.text) end

    -- section headings are gold, the lines of the alarm are body text
    colourOf("TimeManagerAlarmTimeLabel", STYLE.heading)
    colourOf("TimeManagerAlarmMessageLabel", STYLE.heading)
    colourOf("TimeManagerAlarmEnabledButtonText", STYLE.text)
    colourOf("TimeManagerMilitaryTimeCheckText", STYLE.text)
    colourOf("TimeManagerLocalTimeCheckText", STYLE.text)
    colourOf("TimeManagerStopwatchFrameText", STYLE.text)

    box(_G.TimeManagerAlarmEnabledButton)
    box(_G.TimeManagerMilitaryTimeCheck)
    box(_G.TimeManagerLocalTimeCheck)
end

local function stopwatch(frame)
    if not frame or (frame.IsForbidden and frame:IsForbidden()) then return end
    local m = made[frame] or {}
    made[frame] = m
    if not m.ours then
        local tab = _G.StopwatchTabFrame
        local keep = {}
        local plate = Skin.Plate(frame, STYLE.bg, 1, nil, STYLE.trim, 0.8)
        keep[plate.bg] = true
        for _, edge in ipairs(plate.edges) do keep[edge] = true end
        if tab then
            local tabPlate = Skin.Plate(tab, STYLE.bar, 1, 0, STYLE.trim, 0.8)
            keep[tabPlate.bg] = true
            for _, edge in ipairs(tabPlate.edges) do keep[edge] = true end
        end
        m.ours = keep
    end
    -- the metal bar behind the digits and the chat tab art of the title are the game's: gone
    sweep(frame, m.ours)
    local tab = _G.StopwatchTabFrame
    if tab then sweep(tab, m.ours) end
    Skin.Close(_G.StopwatchCloseButton)
    colourOf("StopwatchTitle", STYLE.heading)
    for _, name in ipairs(STOPWATCH_DIGITS) do
        colourOf(name, STYLE.text)
    end
    pad(_G.StopwatchResetButton)
    pad(_G.StopwatchPlayPauseButton)
end

UI.Module("skinsystem", function()
    UI.Skin.Frame("TimeManagerFrame", dress)
    UI.Skin.Frame("StopwatchFrame", stopwatch)
end)
