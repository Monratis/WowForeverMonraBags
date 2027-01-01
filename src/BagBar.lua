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

local function OwnsBags()
    local bagWindow = ns.BagWindow
    return not (bagWindow and bagWindow.YieldsWindow and bagWindow.YieldsWindow())
end

local function Wanted(frame)
    local group = groupOf[frame:GetName()]
    if group.ownsBags then
        return OwnsBags()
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

-- Blizzard tutorial pointers and HelpTips anchored to the stock bag bar or container frames
-- (for example the reagent bag tip that gets stuck without a close button when a bag addon
-- replaces ContainerFrame*) are hidden while MonraUIBags owns the bags.
local BAG_TIP_ROOTS = {
    BagsBar = true,
    MainMenuBarBackpackButton = true,
    CharacterBag0Slot = true,
    CharacterBag1Slot = true,
    CharacterBag2Slot = true,
    CharacterBag3Slot = true,
    CharacterReagentBag0Slot = true,
    BagBarExpandToggle = true,
    KeyRingButton = true,
    ContainerFrameCombinedBags = true,
}
for i = 1, 13 do
    BAG_TIP_ROOTS["ContainerFrame" .. i] = true
end

local function IsBagRegion(region)
    local at = region
    for _ = 1, 10 do
        if not at then return false end
        local okName, name = pcall(function() return at.GetName and at:GetName() end)
        if okName and name and BAG_TIP_ROOTS[name] then return true end
        local okParent, parent = pcall(function() return at.GetParent and at:GetParent() end)
        if not okParent then return false end
        at = parent
    end
    return false
end

local function TipTargetsBag(tip)
    if not tip then return false end
    if tip.relativeRegion and IsBagRegion(tip.relativeRegion) then return true end
    local okParent, parent = pcall(function() return tip.GetParent and tip:GetParent() end)
    if okParent and parent and IsBagRegion(parent) then return true end
    local okNum, num = pcall(function() return tip.GetNumPoints and tip:GetNumPoints() or 0 end)
    if okNum and num then
        for i = 1, num do
            local okPt, _, relativeTo = pcall(tip.GetPoint, tip, i)
            if okPt and relativeTo and IsBagRegion(relativeTo) then return true end
        end
    end
    return false
end

local POINTER_FRAME_NAMES = { "TutorialPointerFrame", "NPE_TutorialPointerFrame" }

local function HidePointerTip(pointer, id, tip)
    if pointer.Hide then
        pcall(pointer.Hide, pointer, id)
    end
    if tip.IsShown and tip:IsShown() and tip.Hide then
        pcall(tip.Hide, tip)
    end
end

local function SweepPointerFrame(pointer, anchorHint)
    if not (pointer and pointer.InUseFrames and OwnsBags()) then return end
    local latestId = (pointer.NextID or 0) - 1
    local latestTip = anchorHint and pointer.InUseFrames[latestId]
    local toHide
    for id, tip in pairs(pointer.InUseFrames) do
        if tip and (tip == latestTip or TipTargetsBag(tip)) then
            toHide = toHide or {}
            toHide[#toHide + 1] = { id = id, tip = tip }
        end
    end
    if not toHide then return end
    for _, entry in ipairs(toHide) do
        HidePointerTip(pointer, entry.id, entry.tip)
    end
end

local function SweepHelpTips(help, targetRegion)
    if not (help and help.framePool and OwnsBags()) then return end
    local toHide
    for tip in help.framePool:EnumerateActive() do
        if tip and ((targetRegion and tip.relativeRegion == targetRegion) or TipTargetsBag(tip)) then
            toHide = toHide or {}
            toHide[#toHide + 1] = tip
        end
    end
    if not toHide then return end
    for _, tip in ipairs(toHide) do
        if help.Hide and tip.info and tip.info.text then
            local okParent, parent = pcall(function() return tip.GetParent and tip:GetParent() end)
            if okParent and parent then
                pcall(help.Hide, help, parent, tip.info.text)
            end
        end
        if tip.IsShown and tip:IsShown() and tip.Hide then
            pcall(tip.Hide, tip)
        end
    end
end

local hookedTips = {}

local function HookTips()
    if not hooksecurefunc then return end
    for _, name in ipairs(POINTER_FRAME_NAMES) do
        local pointer = _G[name]
        if pointer and pointer.Show and not hookedTips[name] then
            hookedTips[name] = true
            hooksecurefunc(pointer, "Show", function(self, _, _, anchorFrame)
                if OwnsBags() and IsBagRegion(anchorFrame) then
                    SweepPointerFrame(self, anchorFrame)
                end
            end)
        end
    end
    local help = _G.HelpTip
    if help and help.Show and help.framePool and not hookedTips.HelpTip then
        hookedTips.HelpTip = true
        hooksecurefunc(help, "Show", function(self, parent, _, relativeRegion)
            local region = relativeRegion or parent
            if OwnsBags() and IsBagRegion(region) then
                SweepHelpTips(self, region)
            end
        end)
    end
end

local function SweepAllBagTips()
    for _, name in ipairs(POINTER_FRAME_NAMES) do
        SweepPointerFrame(_G[name])
    end
    SweepHelpTips(_G.HelpTip)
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
    HookTips()
    SweepAllBagTips()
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
events:RegisterEvent("ADDON_LOADED")
-- Edit Mode applies the saved bar layout after login; clients without it reject the event.
pcall(events.RegisterEvent, events, "EDIT_MODE_LAYOUTS_UPDATED")
events:SetScript("OnEvent", function(_, event)
    if event == "ADDON_LOADED" then
        HookTips()
        SweepAllBagTips()
        return
    end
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
