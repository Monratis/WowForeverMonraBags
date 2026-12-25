-- Our own inspect window (with "New look: character windows"): the other player, their gear. The game's own window
-- is told not to open. Their talents and honor are not shown here.
local UI = MonraUI.UI
local Kit = UI.Kit
local text, tex = Kit.Text, Kit.Tex
local TEXT, MUTED = Kit.TEXT, Kit.MUTED

local window
local unit, guid
local suppressedInspect

local SLOTS = { { 1, "Head" }, { 2, "Neck" }, { 3, "Shoulders" }, { 15, "Back" }, { 5, "Chest" }, { 4, "Shirt" },
    { 19, "Tabard" }, { 9, "Wrists" }, { 10, "Hands" }, { 6, "Waist" }, { 7, "Legs" }, { 8, "Feet" },
    { 11, "Ring" }, { 12, "Ring" }, { 13, "Trinket" }, { 14, "Trinket" }, { 16, "Main hand" }, { 17, "Off hand" },
    { 18, "Ranged" } }

local function safeGUID(u)
    if not (u and UnitExists and UnitExists(u) and UnitGUID) then return nil end
    local g = UnitGUID(u)
    if UI.Secret(g) or not g then return nil end
    return g
end

local function matchesGUID(u, expected)
    if UI.Secret(expected) or not expected then return false end
    local g = safeGUID(u)
    return g ~= nil and g == expected
end

local function restoreInspectFrame()
    if suppressedInspect and InspectFrame and not (InspectFrame.IsForbidden and InspectFrame:IsForbidden()) then
        pcall(InspectFrame.RegisterEvent, InspectFrame, "INSPECT_READY")
    end
    suppressedInspect = nil
end

local gear = {
    key = "gear", label = "Gear", events = { "GET_ITEM_INFO_RECEIVED" },
    prompts = { { key = "B", label = "Close" } },
    build = function(page)
        Kit.Panel(page, 322, -92, 582, 494)
        local model = CreateFrame("PlayerModel", nil, page)
        model:SetPoint("TOPLEFT", 16, -96)
        model:SetSize(296, 480)
        page.model = model
        page.list = Kit.List(page, { x = 330, y = -96, width = 566, rows = 19, height = 25,
            build = function(row)
                row.slot = text(row, 11, MUTED)
                row.slot:SetPoint("LEFT", 8, 0)
                row.icon = tex(row, "ARTWORK", 0)
                row.icon:SetSize(20, 20)
                row.icon:SetPoint("LEFT", 96, 0)
                row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
                row.name = text(row, 12, TEXT)
                row.name:SetPoint("LEFT", 124, 0)
                row.name:SetWidth(360)
                row.level = text(row, 11, MUTED, "RIGHT")
                row.level:SetPoint("RIGHT", -10, 0)
            end,
            draw = function(row, item)
                row.slot:SetText(item.slot)
                row.icon:SetShown(item.icon ~= nil)
                if item.icon then row.icon:SetTexture(item.icon) end
                row.name:SetText(item.name)
                row.level:SetText(item.level and item.level > 0 and tostring(item.level) or "")
            end,
            enter = function(row, item)
                if not (item.icon and unit and matchesGUID(unit, guid)) then return end
                GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
                if pcall(GameTooltip.SetInventoryItem, GameTooltip, unit, item.id) then
                    GameTooltip:Show()
                else
                    GameTooltip:Hide()
                end
            end })
        page.lists[1] = page.list
    end,
    refresh = function(page)
        if not (unit and matchesGUID(unit, guid)) then return end
        local items = {}
        for _, slot in ipairs(SLOTS) do
            local link = GetInventoryItemLink(unit, slot[1])
            local item = { id = slot[1], slot = slot[2], name = "|cff555555empty|r" }
            item.icon = GetInventoryItemTexture(unit, slot[1])
            if not UI.Secret(link) and link then
                item.name = link:gsub("%[", ""):gsub("%]", "")
                local level = select(4, C_Item.GetItemInfo(link))
                if not UI.Secret(level) and level and type(level) == "number" then
                    item.level = level
                end
            elseif item.icon then
                item.name = "..."
            end
            items[#items + 1] = item
        end
        page.list:Set(items)
    end,
    hidden = function()
        if unit and ClearInspectPlayer then ClearInspectPlayer() end
        unit, guid = nil, nil
        restoreInspectFrame()
    end,
}

local function title()
    if not (unit and matchesGUID(unit, guid)) then return "", "" end
    local class = UnitClass(unit)
    local level = UnitLevel(unit)
    local race = UnitRace(unit)
    local name = GetUnitName(unit, true)
    if UI.Secret(class) then class = "" end
    if UI.Secret(race) then race = "" end
    if UI.Secret(name) then name = "" end
    if UI.Secret(level) or type(level) ~= "number" then level = 0 end
    return name or "", ("Level %s %s %s"):format(level > 0 and level or "??", race or "", class or "")
end

UI.Module("skinchar", function()
    if window or not InspectUnit then return end
    window = Kit.Window({ name = "MonraInspectFrame", pages = { gear }, title = title, alone = true })
    local askedGUID, askedUnit
    hooksecurefunc("InspectUnit", function(who)
        -- temporarily hold off the game's window until our inspect closes
        if InspectFrame and not (InspectFrame.IsForbidden and InspectFrame:IsForbidden()) then
            if not InspectFrame.IsEventRegistered or InspectFrame:IsEventRegistered("INSPECT_READY") then
                InspectFrame:UnregisterEvent("INSPECT_READY")
                suppressedInspect = true
            end
        end
        askedUnit = who
        askedGUID = safeGUID(who)
    end)
    local events = CreateFrame("Frame")
    events:RegisterEvent("INSPECT_READY")
    events:RegisterEvent("PLAYER_TARGET_CHANGED")
    events:RegisterEvent("UNIT_INVENTORY_CHANGED")
    events:SetScript("OnEvent", function(_, event, arg1)
        if event == "PLAYER_TARGET_CHANGED" then
            if unit and not matchesGUID(unit, guid) then window:Hide() end
            return
        elseif event == "UNIT_INVENTORY_CHANGED" then
            if window:IsShown() and unit and arg1 == unit and matchesGUID(unit, guid) then
                window:Refresh()
            end
            return
        end
        local answer = arg1
        if UI.Secret(answer) or not answer then return end
        if askedGUID and answer == askedGUID then
            local resolved = (askedUnit and matchesGUID(askedUnit, askedGUID)) and askedUnit or nil
            if not resolved then
                if matchesGUID("target", askedGUID) then resolved = "target"
                elseif matchesGUID("mouseover", askedGUID) then resolved = "mouseover" end
            end
            if not resolved then
                askedGUID, askedUnit = nil, nil
                restoreInspectFrame()
                return
            end
            unit, guid, askedGUID, askedUnit = resolved, answer, nil, nil
            pcall(window.pages[1].model.SetUnit, window.pages[1].model, unit)
            window:Show()
        elseif guid and answer == guid and window:IsShown() then
            window:Refresh()
        end
    end)
end)
