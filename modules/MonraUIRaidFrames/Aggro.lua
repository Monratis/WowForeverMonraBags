-- A light in a party or raid frame whose unit has aggro and should not: everybody but the tanks. Full with a rim
-- once the enemy is on them, faint while they are about to pull it. It stays inside the frame, clear of the
-- neighbours and under the mark of an effect to help with.
local F = MonraUI
local UI = F.UI

local GLOW = "Interface\\AddOns\\MonraUI\\media\\glow.tga"
local CLOSE = 0.45 -- about to pull

local function on() return UI.DB().groupAggro ~= false end

local buttons = {}

local function lightOf(f)
    if f.aggroLight then return f.aggroLight end
    local light = CreateFrame("Frame", nil, f)
    light:SetAllPoints(f.box)
    light:SetClipsChildren(true)
    light:SetFrameLevel(f:GetFrameLevel() + 6)
    local height = f:GetHeight()
    light.glows = {}
    for i, side in ipairs({ "TOP", "BOTTOM" }) do
        local glow = light:CreateTexture(nil, "ARTWORK")
        glow:SetTexture(GLOW)
        glow:SetBlendMode("ADD")
        glow:SetPoint("CENTER", light, side)
        glow:SetSize(f:GetWidth() * 1.5, height)
        light.glows[i] = glow
    end
    light.edges = UI.Border(light)
    for i, edge in ipairs(light.edges) do
        if i <= 2 then edge:SetHeight(2) else edge:SetWidth(2) end
    end
    light:Hide()
    f.aggroLight = light
    return light
end

local function strengthOf(unit)
    if not (on() and unit and UnitExists(unit) and UnitThreatSituation and IsInGroup()) then return 0 end
    local status = UnitThreatSituation(unit)
    if UI.Secret(status) or not status or status == 0 or UI.Aggro.IsTank(unit) then return 0 end
    return status >= 2 and 1 or CLOSE
end

local function update(f)
    local strength = f:IsVisible() and strengthOf(f.unit) or 0
    if strength == 0 then
        if f.aggroLight then f.aggroLight:Hide() end
        return
    end
    local light, c = lightOf(f), UI.Aggro.Colour()
    for _, glow in ipairs(light.glows) do glow:SetVertexColor(c[1], c[2], c[3], strength) end
    for _, edge in ipairs(light.edges) do
        edge:SetColorTexture(c[1], c[2], c[3], 1)
        edge:SetShown(strength >= 1)
    end
    light:Show()
end

local function updateAll()
    for _, f in ipairs(buttons) do update(f) end
end

-- its switch sits on the Party and raid page, which Afflictions.lua draws
UI.GroupAggro = { On = on, Set = function(value)
    UI.DB().groupAggro = value
    updateAll()
end }

local function build()
    local group = UI.GroupButtons
    if not group then return end
    for _, list in ipairs({ group.party, group.raid }) do
        for _, f in pairs(list) do
            buttons[#buttons + 1] = f
            f:HookScript("OnShow", update)
            if not InCombatLockdown() then lightOf(f) end
        end
    end
    local events = CreateFrame("Frame")
    for _, event in ipairs({ "UNIT_THREAT_SITUATION_UPDATE", "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED",
        "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED" }) do
        events:RegisterEvent(event)
    end
    -- a big pull fires many of these at once: one pass, on the next frame
    local function pass(self)
        self:SetScript("OnUpdate", nil)
        updateAll()
    end
    events:SetScript("OnEvent", function(self) self:SetScript("OnUpdate", pass) end)
    updateAll()
end

UI.Module("group", build)
