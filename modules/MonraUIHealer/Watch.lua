-- What a healer reads off the group frames: their own heals over time and shields with the time left, how much
-- health is missing, and who is dead, away or already being raised.
local F = MonraUI
local UI = F.UI
local Healer = UI.Healer

local LONGEST = 120 -- seconds: longer is a buff, not a heal to keep up
local ICONS = 4

local watched = {}

-- classes whose own spells lock an ally out of a second one: Weakened Soul after a shield, Forbearance
local LOCKS = { PRIEST = true, PALADIN = true }

function Healer.Shows(what) return Healer.DB()[what] ~= false end

---------------------------------------------------------------------------
-- The player's own effects. An addon may not read auras in a fight, so the game's container shows them.
---------------------------------------------------------------------------
local function dress(button, size, locked)
    -- a click and the mouse itself go through to the frame underneath: hovering an icon must not take the
    -- frame's hover keys and wheel away
    pcall(button.SetMouseClickEnabled, button, false)
    pcall(button.SetMouseMotionEnabled, button, false)
    button:SetSize(size, size)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    button:SetIcon(icon)
    if locked then
        -- greyed with a red rim: not something that helps, something to wait for
        icon:SetDesaturated(true)
        local rim = button:CreateTexture(nil, "BACKGROUND")
        rim:SetColorTexture(0.9, 0.2, 0.15, 1)
        rim:SetPoint("TOPLEFT", -1, 1)
        rim:SetPoint("BOTTOMRIGHT", 1, -1)
    end
    local cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    cooldown:SetAllPoints()
    cooldown:SetReverse(true)
    cooldown:SetHideCountdownNumbers(true)
    button:SetDurationCooldown(cooldown)
    local top = CreateFrame("Frame", nil, button)
    top:SetAllPoints()
    top:SetFrameLevel(cooldown:GetFrameLevel() + 2)
    local time = UI.Font(top, math.max(9, math.floor(size * 0.65)), "CENTER")
    time:SetPoint("CENTER")
    pcall(button.SetDurationText, button, time, UI.Auras.DurationText())
end

local function heals(f, size)
    local c = CreateFrame("AuraContainer", nil, f, "CustomAuraContainerTemplate")
    c:SetPoint("BOTTOMLEFT", f.health, "BOTTOMLEFT", 1, 1)
    c:SetSize(1, 1)
    c:SetFrameLevel(f:GetFrameLevel() + 5)
    c:SetFlowLayoutAnchorPoint("BOTTOMLEFT")
    c:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection.Right, AnchorUtil.FlowDirection.Up)
    c:AddAuraGroup("heals", "HELPFUL|PLAYER", {
        maxFrameCount = ICONS,
        candidateFilters = { maxDuration = LONGEST },
        layout = { elementSpacing = 1 },
        initializeFrame = function(button) dress(button, size) end,
    })
    if LOCKS[select(2, UnitClass("player")) or ""] then
        -- an addon may not pick a debuff on an ally by its spell, but it may ask for those the player caused
        c:AddAuraGroup("locks", "HARMFUL|PLAYER", {
            maxFrameCount = 1,
            candidateFilters = { maxDuration = LONGEST },
            layout = { elementSpacing = 1, groupSpacing = 4 },
            initializeFrame = function(button) dress(button, size, true) end,
        })
    end
    return c
end

local function showHeals(w)
    local c = w.heals
    if not c then return end
    local unit = w.f.unit
    if not (unit and Healer.Shows("hots")) then return c:SetEnabled(false) end
    c:SetUnit(unit)
    c:SetEnabled(true)
    -- the same token may stand for another unit now
    c:UpdateAllAuras()
end

---------------------------------------------------------------------------
-- Status and missing health
---------------------------------------------------------------------------
local function yes(value) return not UI.Secret(value) and value and true or false end

local function status(unit)
    local connected = UnitIsConnected(unit)
    if not UI.Secret(connected) and not connected then return "Offline", 0.6, 0.6, 0.6 end
    if UnitHasIncomingResurrection and yes(UnitHasIncomingResurrection(unit)) then return "Rez coming", 0.4, 1, 0.6 end
    if yes(UnitIsDeadOrGhost(unit)) then return "Dead", 1, 0.3, 0.3 end
end

local function showStatus(w)
    local unit = w.f.unit
    if not (unit and UnitExists(unit)) then return w.text:SetText("") end
    local word, r, g, b = status(unit)
    if word then
        w.text:SetTextColor(r, g, b)
        return w.text:SetText(word)
    end
    -- a raid button is too small for a number beside its name
    if w.small or not (UnitHealthMissing and C_StringUtil and C_StringUtil.TruncateWhenZero)
        or not Healer.Shows("deficit") then
        return w.text:SetText("")
    end
    -- the amount may be secret: the game writes it, and nothing for a full bar
    w.text:SetTextColor(1, 0.55, 0.45)
    w.text:SetText(C_StringUtil.TruncateWhenZero(UnitHealthMissing(unit)))
end

local EVENTS = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_CONNECTION", "UNIT_FLAGS", "INCOMING_RESURRECT_CHANGED" }

local function listen(w)
    w.events:UnregisterAllEvents()
    local unit = w.f.unit
    if not unit then return end
    for _, event in ipairs(EVENTS) do pcall(w.events.RegisterUnitEvent, w.events, event, unit) end
end

local function refresh(w)
    showStatus(w)
    showHeals(w)
end

local function watch(f, small)
    local top = CreateFrame("Frame", nil, f)
    top:SetAllPoints(f.health)
    top:SetFrameLevel(f:GetFrameLevel() + 5)
    local w = { f = f, small = small, events = CreateFrame("Frame") }
    w.text = UI.Font(top, small and 9 or 13, "RIGHT")
    w.text:SetPoint(small and "BOTTOMRIGHT" or "RIGHT", small and -1 or -5, 0)
    -- the game's container may be missing or refuse: the words above stand without it
    local made, c = pcall(heals, f, small and 10 or 18)
    w.heals = made and c or nil
    w.events:SetScript("OnEvent", function() showStatus(w) end)
    f:HookScript("OnAttributeChanged", function(_, name)
        if name ~= "unit" then return end
        listen(w)
        refresh(w)
    end)
    f:HookScript("OnShow", function() refresh(w) end)
    listen(w)
    refresh(w)
    watched[#watched + 1] = w
end

-- after a switch on the settings page
function Healer.ShowFrames()
    for _, w in ipairs(watched) do refresh(w) end
end

UI.Module("healer", function()
    local group = UI.GroupButtons
    if not group then return end
    for _, f in pairs(group.party) do watch(f) end
    for _, f in pairs(group.raid) do watch(f, true) end
    for _, f in ipairs(Healer.tankButtons) do watch(f) end

    local events = CreateFrame("Frame")
    events:RegisterEvent("GROUP_ROSTER_UPDATE")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:SetScript("OnEvent", Healer.ShowFrames)
end)
