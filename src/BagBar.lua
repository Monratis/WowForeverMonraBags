-- MonraUIBags: hides Blizzard's keyring button and optionally the extra bag-slot buttons,
-- so only the main backpack button stays.
local _, ns = ...

local Data = ns.Data

local BagBar = {}
ns.BagBar = BagBar

-- The backpack button is deliberately not listed: it stays as the single entry point.
local GROUPS = {
    { setting = "hideBagSlots", frames = { "CharacterBag0Slot", "CharacterBag1Slot", "CharacterBag2Slot", "CharacterBag3Slot",
        "CharacterReagentBag0Slot", "BagBarExpandToggle" } },
    -- Our header has its own keyring button; the stock one comes back when another bag addon owns the bags.
    { ownsBags = true, frames = { "KeyRingButton" } },
}

local hooked = {}
local hiddenByUs = {}
local needsRetry = false

local groupOf = {}
for _, group in ipairs(GROUPS) do
    for _, name in ipairs(group.frames) do
        groupOf[name] = group
    end
end

local function Wanted(frame)
    local group = groupOf[frame:GetName()]
    if group.ownsBags then
        local bagWindow = ns.BagWindow
        return not (bagWindow and bagWindow.YieldsWindow and bagWindow.YieldsWindow())
    end
    return Data.GetSetting(group.setting) == true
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
    local function Recheck(self)
        if Wanted(self) then Conceal(self) end
    end
    hooksecurefunc(frame, "Show", Recheck)
    -- The layout also shows buttons through SetShown or a parent re-show (mounting
    -- swaps the action bar page), which never goes through Show.
    hooksecurefunc(frame, "SetShown", function(self, shown)
        if shown then Recheck(self) end
    end)
    frame:HookScript("OnShow", Recheck)
end

-- The stock bar keeps its border and dividers at full width when its buttons are hidden, which leaves a row of
-- empty sockets. While they are hidden, the border goes around the backpack alone and the dividers are not drawn.
local trimmed = false

local function SetDividersAlpha(bar, alpha)
    for _, pool in ipairs({ bar.HorizontalDividersPool, bar.VerticalDividersPool }) do
        for divider in pool:EnumerateActive() do divider:SetAlpha(alpha) end
    end
end

local function TrimArt()
    local bar, backpack = _G.BagsBar, _G.MainMenuBarBackpackButton
    if not (bar and bar.BorderArt and backpack) then return end
    local trim = Data.GetSetting("hideBagSlots") == true
    if not (trim or trimmed) then return end
    trimmed = trim
    local around = trim and backpack or bar
    bar.BorderArt:ClearAllPoints()
    bar.BorderArt:SetPoint("TOPLEFT", around, "TOPLEFT", -6, 6)
    bar.BorderArt:SetPoint("BOTTOMRIGHT", around, "BOTTOMRIGHT", 5, -5)
    SetDividersAlpha(bar, trim and 0 or 1)
end

local artHooked = false

local function HookArt()
    local bar = _G.BagsBar
    if artHooked or not (bar and bar.UpdateDividers) then return end
    artHooked = true
    hooksecurefunc(bar, "UpdateDividers", TrimArt)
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
    HookArt()
    TrimArt()
end

-- The game UI keeps laying its bars out for a few seconds after a login or zone change, and not every
-- layout step shows a button through a method the hooks see, so look again until it has settled.
local SETTLE_DELAYS = { 0, 1, 3, 8 }

local function ApplyWhileSettling()
    BagBar.Apply()
    for _, delay in ipairs(SETTLE_DELAYS) do
        C_Timer.After(delay, BagBar.Apply)
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
events:RegisterEvent("UPDATE_BONUS_ACTIONBAR")
events:RegisterEvent("UPDATE_OVERRIDE_ACTIONBAR")
-- Edit Mode applies the saved bar layout after login; clients without it reject the event.
pcall(events.RegisterEvent, events, "EDIT_MODE_LAYOUTS_UPDATED")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" and not needsRetry then return end
    if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
        ApplyWhileSettling()
        return
    end
    if event == "PLAYER_REGEN_ENABLED" then
        BagBar.Apply()
        return
    end
    -- Blizzard re-lays the bars out after these events, so look again once it is done.
    C_Timer.After(0, BagBar.Apply)
end)
