-- Our own inspect window (with "New look: character windows"): the other player, their gear. The game's own window
-- is told not to open. It says their guild and honor as the game's two other tabs do.
local UI = MonraUI.UI
local Kit, P, Shell = UI.Kit, UI.Painted, UI.Shell

local WIDTH = 640
local window
local unit, guid
local suppressedInspect

-- the paper doll, as in the game: two columns beside the figure, the weapons under it
local LEFT = { { 1, "Head" }, { 2, "Neck" }, { 3, "Shoulders" }, { 15, "Back" }, { 5, "Chest" }, { 4, "Shirt" },
    { 19, "Tabard" }, { 9, "Wrists" } }
local RIGHT = { { 10, "Hands" }, { 6, "Waist" }, { 7, "Legs" }, { 8, "Feet" }, { 11, "Ring" }, { 12, "Ring" },
    { 13, "Trinket" }, { 14, "Trinket" } }
local BOTTOM = { { 16, "Main hand" }, { 17, "Off hand" }, { 18, "Ranged" } }
local UNCOUNTED = { [4] = true, [19] = true } -- shirt and tabard do not count towards the item level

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

-- an item's name, level and quality; nil while the game still loads it
local function about(link)
    local name, _, quality, level = C_Item.GetItemInfo(link)
    if UI.Secret(name) or not name then name = link:match("%[(.-)%]") end
    if UI.Secret(quality) or type(quality) ~= "number" then quality = nil end
    if UI.Secret(level) or type(level) ~= "number" then level = nil end
    return name, level, quality
end

local function averageLevel()
    local sum, count = 0, 0
    for _, group in ipairs({ LEFT, RIGHT, BOTTOM }) do
        for _, slot in ipairs(group) do
            local link = not UNCOUNTED[slot[1]] and GetInventoryItemLink(unit, slot[1])
            if not UI.Secret(link) and link then
                local _, level = about(link)
                if level and level > 0 then sum, count = sum + level, count + 1 end
            end
        end
    end
    return count > 0 and math.floor(sum / count + 0.5) or nil
end

-- the game's quality colours are too deep for small words on dark paint: lifted towards white
local function qualityColor(quality)
    local c = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if not c then return P.TEXT[1], P.TEXT[2], P.TEXT[3] end
    return c.r * 0.75 + 0.25, c.g * 0.75 + 0.25, c.b * 0.75 + 0.25
end

local function tip(self)
    if not (self.full and unit and matchesGUID(unit, guid)) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if pcall(GameTooltip.SetInventoryItem, GameTooltip, unit, self.id) then
        GameTooltip:Show()
    else
        GameTooltip:Hide()
    end
end

-- the figure turns by dragging and comes closer with the wheel, as the game's does
local function handle(model)
    model:EnableMouse(true)
    model:EnableMouseWheel(true)
    local from
    local function stop(self)
        from = nil
        self:SetScript("OnUpdate", nil)
    end
    model:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then return end
        from = GetCursorPosition()
        self:SetScript("OnUpdate", function()
            local x = GetCursorPosition()
            self.facing = (self.facing or 0) + (x - from) * 0.012
            from = x
            self:SetFacing(self.facing)
        end)
    end)
    model:SetScript("OnMouseUp", stop)
    model:SetScript("OnHide", stop)
    model:SetScript("OnMouseWheel", function(self, delta)
        self.zoom = math.max(0, math.min(0.8, (self.zoom or 0) + delta * 0.1))
        self:SetPortraitZoom(self.zoom)
    end)
end

-- everything they wear, on a figure of its own in the dressing room
local function dressUp()
    local list = C_TransmogCollection and C_TransmogCollection.GetInspectItemTransmogInfoList
        and C_TransmogCollection.GetInspectItemTransmogInfoList()
    if list and DressUpItemTransmogInfoList then DressUpItemTransmogInfoList(list) end
end

local function guildLine()
    if not (C_PaperDollInfo and C_PaperDollInfo.GetInspectGuildInfo) then return "" end
    local _, members, name = C_PaperDollInfo.GetInspectGuildInfo(unit)
    if UI.Secret(name) or not name or name == "" then return "" end
    if UI.Secret(members) or type(members) ~= "number" then return "<" .. name .. ">" end
    return ("<%s> · %d members"):format(name, members)
end

local function honorLine()
    if not GetInspectHonorData then return "" end
    local today, _, _, _, lifetime, _, rank = GetInspectHonorData()
    if UI.Secret(lifetime) or type(lifetime) ~= "number" then return "" end
    if UI.Secret(today) or type(today) ~= "number" then today = 0 end
    local words = ("Honorable kills: %d today, %d in all"):format(today, lifetime)
    if not UI.Secret(rank) and type(rank) == "number" and rank > 0 then
        local side = UnitFactionGroup(unit) == "Alliance" and "_1" or "_0"
        local key = Enum and Enum.PvPRanks and "PVP_RANK_" .. (Enum.PvPRanks.Rank_1 + rank - 1) .. side
        local title = key and GetText and GetText(key, UnitSex(unit))
        words = ("Rank %d%s · %s"):format(rank, title and " " .. title or "", words)
    end
    return words
end

-- a slot: the icon in a rim of its quality, the name and level beside it (`side` "left"/"right") or under it
local function slotButton(page, slot, x, y, side)
    local b = CreateFrame("Button", nil, page)
    P.place(b, page, x, y, 38, 38)
    b.id, b.empty = slot[1], slot[2]
    local back = P.slice(b, "box4.tga", 6, "BACKGROUND", 0)
    back:SetAllPoints()
    back:SetVertexColor(0.012, 0.015, 0.025, 0.9)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.rim = P.slice(b, "box4line.tga", 6, "OVERLAY", 0)
    b.rim:SetAllPoints()
    b.name = P.words(b, 11, P.TEXT, false, side == "left" and "LEFT" or side == "right" and "RIGHT" or "CENTER")
    b.level = P.words(b, 10, P.MUTED, false, side == "left" and "LEFT" or side == "right" and "RIGHT" or "CENTER")
    if side == "left" then
        b.name:SetPoint("LEFT", b, "RIGHT", 8, 7)
        b.level:SetPoint("LEFT", b, "RIGHT", 8, -9)
    elseif side == "right" then
        b.name:SetPoint("RIGHT", b, "LEFT", -8, 7)
        b.level:SetPoint("RIGHT", b, "LEFT", -8, -9)
    else
        b.name:SetPoint("TOP", b, "BOTTOM", 0, -6)
        b.level:SetPoint("TOP", b.name, "BOTTOM", 0, -3)
    end
    b.name:SetWidth(side and 160 or 120)
    b:SetScript("OnEnter", tip)
    b:SetScript("OnLeave", GameTooltip_Hide)
    b:SetScript("OnClick", function(self)
        if self.link and HandleModifiedItemClick then HandleModifiedItemClick(self.link) end
    end)
    return b
end

local function paintSlot(b)
    local link = GetInventoryItemLink(unit, b.id)
    local icon = GetInventoryItemTexture(unit, b.id)
    b.full = icon ~= nil
    b.link = not UI.Secret(link) and link or nil
    b.icon:SetShown(icon ~= nil)
    if icon then b.icon:SetTexture(icon) end
    b.padSkip = not b.full
    local name, level, quality
    if b.link then name, level, quality = about(b.link) end
    b.name:SetText(name or (icon and "..." or b.empty))
    b.level:SetText(level and level > 0 and ("item level %d"):format(level) or "")
    local r, g, blue = qualityColor(quality)
    if not icon then r, g, blue = Shell.DIM[1], Shell.DIM[2], Shell.DIM[3] end
    b.name:SetTextColor(r, g, blue)
    if quality and quality > 1 then
        b.rim:SetVertexColor(r, g, blue, 1)
    else
        b.rim:SetVertexColor(P.GOLD[1], P.GOLD[2], P.GOLD[3], icon and 0.7 or 0.25)
    end
end

local gear = {
    key = "gear", label = "Gear", events = { "GET_ITEM_INFO_RECEIVED" },
    prompts = { { key = "B", label = "Close" } },
    build = function(page)
        Shell.ground(page, 14, 74, WIDTH - 28, 532)
        Shell.img(page, "glow.tga", 170, 80, 300, 440, { 0.6, 0.47, 0.31 }, 0.35, "BACKGROUND", 2)
        local model = CreateFrame("PlayerModel", nil, page)
        P.place(model, page, 190, 90, 260, 420)
        page.model = model
        handle(model)
        page.guild = P.words(page, 12, P.CREAM, true, "CENTER")
        page.guild:SetPoint("TOP", page, "TOPLEFT", WIDTH / 2, -84)
        page.honor = P.words(page, 11, P.MUTED, false, "CENTER")
        page.honor:SetPoint("TOP", page, "TOPLEFT", WIDTH / 2, -102)
        page.honor:SetWidth(280)
        P.button(page, WIDTH / 2 - 75, 478, 150, 28, "Dressing room", { size = 12, click = dressUp })
        page.slots = {}
        local function add(slot, x, y, side) page.slots[#page.slots + 1] = slotButton(page, slot, x, y, side) end
        for i, slot in ipairs(LEFT) do add(slot, 24, 86 + (i - 1) * 52, "left") end
        for i, slot in ipairs(RIGHT) do add(slot, WIDTH - 62, 86 + (i - 1) * 52, "right") end
        for i, slot in ipairs(BOTTOM) do add(slot, 175 + (i - 1) * 126, 524) end
    end,
    refresh = function(page)
        if not (unit and matchesGUID(unit, guid)) then return end
        for _, b in ipairs(page.slots) do paintSlot(b) end
        page.guild:SetText(guildLine())
        page.honor:SetText(honorLine())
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
    local line = ("Level %s %s %s"):format(level > 0 and level or "??", race or "", class or "")
    local average = averageLevel()
    if average then line = line .. " · item level " .. average end
    return name or "", line
end

UI.Module("skinchar", function()
    if window or not InspectUnit then return end
    window = Kit.Window({ name = "MonraInspectFrame", pages = { gear }, title = title, alone = true, width = WIDTH,
        height = 620, dress = Shell.dress("glass") })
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
    pcall(events.RegisterEvent, events, "INSPECT_HONOR_UPDATE")
    events:SetScript("OnEvent", function(_, event, arg1)
        if event == "INSPECT_HONOR_UPDATE" then
            if window:IsShown() then window:Refresh() end
            return
        elseif event == "PLAYER_TARGET_CHANGED" then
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
            local model = window.pages[1].model
            model.facing, model.zoom = 0, 0
            pcall(model.SetUnit, model, unit)
            if RequestInspectHonorData then RequestInspectHonorData() end
            -- an already shown window skips OnShow, so refresh it here; a normal open refreshes in OnShow
            if window:IsShown() then window:Refresh() else window:Show() end
        elseif guid and answer == guid and window:IsShown() then
            window:Refresh()
        end
    end)
end)
