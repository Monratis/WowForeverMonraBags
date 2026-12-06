-- MonraBagSystem: optionally hides Blizzard's extra bag-slot buttons so only the main backpack button stays.
local _, ns = ...

local Data = ns.Data

local BagBar = {}
ns.BagBar = BagBar

-- The backpack button is deliberately not listed: it stays as the single entry point.
local GROUPS = {
    { setting = "hideBagSlots", frames = { "CharacterBag0Slot", "CharacterBag1Slot", "CharacterBag2Slot", "CharacterBag3Slot" } },
    { setting = "hideReagentSlot", frames = { "CharacterReagentBag0Slot" } },
    { setting = "hideBagBarToggle", frames = { "BagBarExpandToggle" } },
}

local hooked = {}
local hiddenByUs = {}
local needsRetry = false

local settingOf = {}
for _, group in ipairs(GROUPS) do
    for _, name in ipairs(group.frames) do
        settingOf[name] = group.setting
    end
end

local function Wanted(frame)
    return Data.GetSetting(settingOf[frame:GetName()]) == true
end

local function IsLockedDown(frame)
    return InCombatLockdown() and frame.IsProtected and frame:IsProtected()
end

local function Conceal(frame)
    if not frame:IsShown() then return end
    if IsLockedDown(frame) then
        needsRetry = true
        return
    end
    hiddenByUs[frame] = true
    frame:Hide()
end

local function Reveal(frame)
    if not hiddenByUs[frame] then return end
    if IsLockedDown(frame) then
        needsRetry = true
        return
    end
    hiddenByUs[frame] = nil
    frame:Show()
end

local function HookShow(frame)
    if hooked[frame] then return end
    hooked[frame] = true
    -- Blizzard's bag bar layout re-shows its buttons; hide them again right away.
    hooksecurefunc(frame, "Show", function(self)
        if Wanted(self) then Conceal(self) end
    end)
end

function BagBar.Apply()
    needsRetry = false
    for _, group in ipairs(GROUPS) do
        for _, name in ipairs(group.frames) do
            local frame = _G[name]
            if frame and frame.Hide then
                HookShow(frame)
                if Wanted(frame) then Conceal(frame) else Reveal(frame) end
            end
        end
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" and not needsRetry then return end
    BagBar.Apply()
end)
