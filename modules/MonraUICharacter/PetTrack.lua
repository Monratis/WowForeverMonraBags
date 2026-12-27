-- The beast a hunter follows: its steps as a section of our quest tracker, or as a block under the game's own
-- tracker where ours is not shown. One at a time.
local UI = MonraUI.UI
local Pet = UI.PetTraining

local KEY, HEADER = "monrapet", "Beast to tame"
local WIDTH, EVERY = 230, 1

local block, sent, ticker

local function store()
    local db = UI.DB()
    db.petTracked = db.petTracked or {}
    return db.petTracked, tostring(UnitName("player")) .. "-" .. tostring(GetRealmName and GetRealmName())
end

local function current()
    local all, who = store()
    return all[who]
end

local publish

local function untrack()
    local all, who = store()
    all[who] = nil
    publish()
end

local function showOnMap()
    local info = current()
    if info and info.map ~= 0 then Pet.ShowOnMap(info) end
end

---------------------------------------------------------------------------
-- Under the game's tracker
---------------------------------------------------------------------------
local function buildBlock()
    local f = CreateFrame("Button", nil, UIParent)
    f:SetWidth(WIDTH)
    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    f:SetScript("OnClick", function(_, mouse)
        if mouse == "RightButton" then untrack() else showOnMap() end
    end)
    f.header = f:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    f.header:SetPoint("TOPLEFT")
    f.title = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    f.title:SetPoint("TOPLEFT", f.header, "BOTTOMLEFT", 0, -6)
    f.text = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.text:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 6, -4)
    f.text:SetWidth(WIDTH - 6)
    f.text:SetJustifyH("LEFT")
    f.text:SetSpacing(2)
    return f
end

-- below the lowest part of the game's tracker that shows, or at its place while it shows nothing
local function placeBlock()
    local tracker = ObjectiveTrackerFrame or QuestWatchFrame
    block:ClearAllPoints()
    if not tracker then
        block:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -60, -260)
        return
    end
    local lowest
    for _, part in ipairs(tracker.modules or {}) do
        local bottom = part:IsShown() and (part:GetHeight() or 0) > 1 and part:GetBottom()
        if bottom and (not lowest or bottom < lowest) then lowest = bottom end
    end
    if not lowest and tracker == QuestWatchFrame and tracker:IsShown() then lowest = tracker:GetBottom() end
    if lowest and tracker:GetLeft() then
        block:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", tracker:GetLeft(), lowest - 10)
    else
        block:SetPoint("TOPLEFT", tracker, "TOPLEFT", 0, 0)
    end
end

local function showBlock(info)
    if not info then
        if block then block:Hide() end
        return
    end
    block = block or buildBlock()
    block.header:SetText(HEADER)
    block.title:SetText(info.name)
    block.text:SetText("- " .. table.concat(info.lines, "\n- "))
    block:SetHeight(48 + (block.text:GetStringHeight() or 0))
    placeBlock()
    block:Show()
end

---------------------------------------------------------------------------
-- Which of the two has it
---------------------------------------------------------------------------
local function ourTracker(info)
    local api = QuestTrackerProAPI
    if type(api) ~= "table" or type(api.SetExternalSection) ~= "function" then return false end
    local ok, shows = pcall(api.ShowsExternalSections)
    shows = ok and shows and true or false
    local want = shows and info or nil
    if sent ~= want then
        sent = want
        pcall(api.SetExternalSection, KEY, want and {
            header = HEADER, title = want.name, lines = want.lines,
            click = want.map ~= 0 and showOnMap or nil, stop = untrack,
        } or nil)
    end
    return shows
end

function publish()
    local info = current()
    if ourTracker(info) then showBlock(nil) else showBlock(info) end
    -- the game's tracker grows and shrinks, and ours may be switched off mid-session
    if info and not ticker then
        ticker = C_Timer.NewTicker(EVERY, publish)
    elseif not info and ticker then
        ticker:Cancel()
        ticker = nil
    end
end

function Pet.IsTracked(name)
    local info = current()
    return info ~= nil and info.name == name
end

-- follow { name, lines, map, x, y }; the one already followed is let go instead
function Pet.Track(info)
    local all, who = store()
    all[who] = not Pet.IsTracked(info.name) and info or nil
    publish()
end

UI.Module("skinchar", function()
    local events = CreateFrame("Frame")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:SetScript("OnEvent", publish)
    publish()
end)
