-- Monra UI's party and raid frames.
local F = MonraUI
local UI = F.UI
local Frames = UI.Frames
local unitButton = Frames.unitButton

---------------------------------------------------------------------------
-- Party (a fixed column) and raid (the game's secure group header, sorted by group)
---------------------------------------------------------------------------
local PARTY = { "player", "party1", "party2", "party3", "party4" }
local PW, PH = 150, 44
-- a raid button is small: forty of them must not cover the fight
local RW, RH, GAP = 64, 24, 1

local function createGroup()
    -- others (the healer module) work on these buttons
    local group = { party = {}, raid = {} }
    local party = CreateFrame("Frame", "MonraUI_Party", UIParent, "SecureHandlerStateTemplate")
    party:SetSize(PW, #PARTY * (PH + 3) - 3)
    for i, unit in ipairs(PARTY) do
        local f = unitButton("MonraUI_Party" .. i, party, unit, PW, PH)
        f:SetPoint("TOP", 0, -(i - 1) * (PH + 3))
        Frames.Dress(f, { power = 6, center = true, fades = true, plate = true, classNames = true, role = true })
        RegisterUnitWatch(f)
        group.party[i] = f
    end
    UI.Movable(party, "party", "Party", -640, 0)
    RegisterStateDriver(party, "visibility", "[group:raid] hide; [group:party] show; hide")

    local raid = CreateFrame("Frame", "MonraUI_Raid", UIParent, "SecureGroupHeaderTemplate")
    for key, value in pairs({
        showRaid = true, template = "SecureUnitButtonTemplate", groupBy = "GROUP",
        groupingOrder = "1,2,3,4,5,6,7,8", maxColumns = 8, unitsPerColumn = 5, columnAnchorPoint = "LEFT",
        point = "TOP", yOffset = -GAP, columnSpacing = GAP,
        initialConfigFunction = ([[
            self:SetWidth(%d)
            self:SetHeight(%d)
            self:SetAttribute("type1", "target")
            self:SetAttribute("*type2", "togglemenu")
        ]]):format(RW, RH),
    }) do
        raid:SetAttribute(key, value)
    end
    -- make all 40 buttons now: one born in a fight could not be dressed
    raid:SetAttribute("startingIndex", -39)
    raid:Show()
    raid:SetAttribute("startingIndex", 1)
    for i = 1, 40 do
        local f = raid:GetAttribute("child" .. i)
        if f then
            f:RegisterForClicks("AnyUp")
            f:SetScript("OnEnter", function(self)
                if not self.unit then return end
                GameTooltip_SetDefaultAnchor(GameTooltip, self)
                GameTooltip:SetUnit(self.unit)
                GameTooltip:Show()
            end)
            f:SetScript("OnLeave", function() GameTooltip:Hide() end)
            Frames.Dress(f, { power = 2, center = true, fades = true, font = 10, classNames = true })
            group.raid[i] = f
        end
    end
    local holder = CreateFrame("Frame", "MonraUI_RaidPlace", UIParent)
    holder:SetSize(8 * (RW + GAP) - GAP, 5 * (RH + GAP) - GAP)
    UI.Movable(holder, "raid", "Raid", -620, 100)
    raid:SetPoint("TOPLEFT", holder, "TOPLEFT")
    local pendingScale = false
    local function syncScale()
        if InCombatLockdown() then
            pendingScale = true
            return
        end
        pendingScale = false
        local scale = holder:GetScale()
        if raid:GetScale() ~= scale then raid:SetScale(scale) end
    end
    syncScale()
    hooksecurefunc(holder, "SetScale", syncScale)
    local scaleEvents = CreateFrame("Frame")
    scaleEvents:RegisterEvent("PLAYER_REGEN_ENABLED")
    scaleEvents:SetScript("OnEvent", function()
        if pendingScale then syncScale() end
    end)
    RegisterStateDriver(raid, "visibility", "[group:raid] show; hide")

    UI.GroupButtons = group
    UI.HideGameFrame("PartyFrame", true)
    UI.HideGameFrame("CompactPartyFrame", true)
    UI.HideGameFrame("CompactRaidFrameContainer", true)
end

UI.Module("group", createGroup)
