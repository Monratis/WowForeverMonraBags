-- Our own inspect window (with "New look: character windows"): the other player, their gear. The game's own window
-- is told not to open. Their talents and honor are not shown here.
local UI = MonraUI.UI
local Kit = UI.Kit
local text, tex = Kit.Text, Kit.Tex
local TEXT, MUTED = Kit.TEXT, Kit.MUTED

local window
local unit, guid

local SLOTS = { { 1, "Head" }, { 2, "Neck" }, { 3, "Shoulders" }, { 15, "Back" }, { 5, "Chest" }, { 4, "Shirt" },
    { 19, "Tabard" }, { 9, "Wrists" }, { 10, "Hands" }, { 6, "Waist" }, { 7, "Legs" }, { 8, "Feet" },
    { 11, "Ring" }, { 12, "Ring" }, { 13, "Trinket" }, { 14, "Trinket" }, { 16, "Main hand" }, { 17, "Off hand" },
    { 18, "Ranged" } }

local gear = {
    key = "gear", label = "Gear", events = { "UNIT_INVENTORY_CHANGED", "GET_ITEM_INFO_RECEIVED" },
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
                if not (item.icon and unit) then return end
                GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
                GameTooltip:SetInventoryItem(unit, item.id)
                GameTooltip:Show()
            end })
        page.lists[1] = page.list
    end,
    refresh = function(page)
        if not unit then return end
        local items = {}
        for _, slot in ipairs(SLOTS) do
            local link = GetInventoryItemLink(unit, slot[1])
            local item = { id = slot[1], slot = slot[2], name = "|cff555555empty|r" }
            item.icon = GetInventoryItemTexture(unit, slot[1])
            if link then
                item.name = link:gsub("%[", ""):gsub("%]", "")
                item.level = select(4, C_Item.GetItemInfo(link))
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
    end,
}

local function title()
    if not unit then return "", "" end
    local class = UnitClass(unit)
    local level = UnitLevel(unit) or 0
    return GetUnitName(unit, true) or "", ("Level %s %s %s"):format(level > 0 and level or "??", UnitRace(unit) or "",
        class or "")
end

UI.Module("skinchar", function()
    if window or not InspectUnit then return end
    window = Kit.Window({ name = "MonraInspectFrame", pages = { gear }, title = title, alone = true })
    local asked
    hooksecurefunc("InspectUnit", function(who)
        -- the game's window is loaded by now; its answer from the server has not come yet
        if InspectFrame then InspectFrame:UnregisterEvent("INSPECT_READY") end
        asked = who
    end)
    local events = CreateFrame("Frame")
    events:RegisterEvent("INSPECT_READY")
    events:RegisterEvent("PLAYER_TARGET_CHANGED")
    events:SetScript("OnEvent", function(_, event, answer)
        if event == "PLAYER_TARGET_CHANGED" then
            if unit and UnitGUID(unit) ~= guid then window:Hide() end
            return
        end
        if asked and UnitGUID(asked) == answer then
            unit, guid, asked = asked, answer, nil
            window.pages[1].model:SetUnit(unit)
            window:Show()
            window:Refresh()
        elseif guid == answer then
            window:Refresh()
        end
    end)
end)
