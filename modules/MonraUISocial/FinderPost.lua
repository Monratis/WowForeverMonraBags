-- The List button in the lower right corner of the large group finder: the places ticked on the left are listed with
-- one click, and while listed the same button takes the listing down. The game takes both only from a click; should it
-- refuse ours, the player is told where the game's own window is. A comment can only be written there.
local UI = MonraUI.UI
local F = UI.Finder
if not F then return end
local T = UI.FinderText

local button, pending

local function listed()
    return C_LFGList.HasActiveEntryInfo and C_LFGList.HasActiveEntryInfo() and true or false
end

local function mayList()
    return not (IsInGroup and IsInGroup()) or UnitIsGroupLeader("player") and true or false
end

local function ticked()
    local ids = {}
    for id in pairs(F.chosen()) do ids[#ids + 1] = id end
    table.sort(ids)
    return ids
end

local function refused()
    pending = nil
    UI.Kit.Say(T("The game did not allow it from here: right-click the Group Finder button on the menu bar."))
end

local function click()
    if not mayList() then return end
    if listed() then
        pending = true
        C_LFGList.RemoveListing()
        return
    end
    local ids = ticked()
    if #ids == 0 then return UI.Kit.Say(T("Tick a place on the left first.")) end
    pending = true
    local ok = pcall(C_LFGList.CreateListing, { activityIDs = ids, newPlayerFriendly = false })
    if not ok then refused() end
end

local function refresh()
    local on = listed()
    button.main = not on
    F.set(button, on and T("Unlist") or T("List"), mayList())
end

local function build(window)
    button = F.push(window, 190, 32, true, click)
    button:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -34, 14)
    button:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(listed() and T("Take your listing down.") or T("List yourself for the places ticked on the left."),
            1, 1, 1, 1, true)
        GameTooltip:AddLine(
            T("Comment and Who are in the game's window: right-click the Group Finder button on the menu bar."),
            0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    button:HookScript("OnLeave", function() GameTooltip:Hide() end)
    F.listButton = button
end

local listener = CreateFrame("Frame")
listener:RegisterEvent("LFG_LIST_ACTIVE_ENTRY_UPDATE")
listener:RegisterEvent("ADDON_ACTION_BLOCKED")
listener:RegisterEvent("ADDON_ACTION_FORBIDDEN")
listener:SetScript("OnEvent", function(_, event, addon, what)
    if event == "LFG_LIST_ACTIVE_ENTRY_UPDATE" then
        pending = nil
    elseif pending and type(what) == "string" and what:find("Listing") and tostring(addon):find("^MonraUI") then
        refused()
    end
end)

table.insert(F.parts, { build = build, refresh = refresh })
