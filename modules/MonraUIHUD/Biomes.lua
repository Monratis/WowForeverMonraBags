-- Day or night and the biomes of the place the player is in, as small painted medallions under the zone name on the
-- minimap. A ring turns bright gold and gets a green gem when a worn item gets its bonus from it; pointing at a
-- medallion names it.
-- Minimap.lua calls Refresh with its own slow clock. The tables are in BiomeData.lua.
local UI = MonraUI.UI
local MEDIA = "Interface\\AddOns\\MonraUIHUD\\media\\"

local SIZE, PICTURE, GEM, GAP, TIME_GAP = 15, 11.2, 6, 2, 6
local BRIGHT, DIM = { 0.89, 0.75, 0.47 }, { 0.59, 0.49, 0.31 }
local GREEN = { 0.35, 0.92, 0.35 }
local GREY = { 0.62, 0.58, 0.50 }

local BIOMES = {
    forest = { 1, "Forest", { 0.44, 0.75, 0.29 } },
    marsh = { 2, "Marsh", { 0.25, 0.66, 0.60 } },
    wasteland = { 3, "Wasteland", { 0.69, 0.54, 0.35 } },
    desert = { 4, "Desert", { 0.90, 0.76, 0.42 } },
    snow = { 5, "Snow", { 0.66, 0.85, 0.94 } },
    mountain = { 6, "Mountain", { 0.55, 0.59, 0.65 } },
    haunted = { 7, "Haunted", { 0.61, 0.50, 0.83 } },
    underground = { 8, "Underground", { 0.59, 0.55, 0.50 } },
    city = { 9, "City", { 0.88, 0.64, 0.23 } },
    volcanic = { 10, "Volcanic", { 0.88, 0.34, 0.23 } },
}
local TIMES = {
    day = { 0, "Day", { 1, 0.86, 0.40 } },
    night = { 0, "Night", { 0.62, 0.74, 1 } },
}

---------------------------------------------------------------------------
-- Where we are
---------------------------------------------------------------------------
local byMap, byInstance, byName -- built on first use: localized area names need the game running

local function index()
    if byMap then return end
    byMap, byInstance, byName = {}, {}, {}
    local function named(name, row)
        local key = name:lower()
        byName[key] = byName[key] or {}
        table.insert(byName[key], row)
    end
    for _, row in ipairs(UI.BiomeData.rows) do
        if row.map then byMap[row.map] = row end
        if row.instance then byInstance[row.instance] = row end
        named(row.name, row)
        local localName = row.area and C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(row.area)
        if type(localName) == "string" and not UI.Secret(localName) and localName ~= ""
            and localName:lower() ~= row.name:lower() then
            named(localName, row)
        end
    end
end

local function text(value)
    if UI.Secret(value) or type(value) ~= "string" then return nil end
    value = value:match("^%s*(.-)%s*$")
    return value ~= "" and value or nil
end

local function number(value)
    if UI.Secret(value) or type(value) ~= "number" then return nil end
    return value
end

-- a row of that name and of one of the kinds; a subzone only counts inside its own zone
local function namedRow(name, kind, mapID, parentID)
    for _, row in ipairs(name and byName[name:lower()] or {}) do
        if (row.kind == kind or row.kind == "area")
            and (not row.parentMap or row.parentMap == mapID or row.parentMap == parentID) then
            return row
        end
    end
end

-- the row of a map, or of a zone above it (caves and floors have maps of their own)
local function mapRow(mapID)
    for _ = 1, 6 do
        if not mapID or mapID == 0 then return nil end
        if byMap[mapID] then return byMap[mapID] end
        local info = C_Map.GetMapInfo(mapID)
        if not info or (info.mapType and info.mapType < Enum.UIMapType.Zone) then return nil end
        mapID = number(info.parentMapID)
    end
end

-- The biomes here as a list of ids in a fixed order; empty when the tables do not know the place.
local function here()
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetMapInfo) then return {} end
    index()
    local found = {}
    local function add(row)
        for _, id in ipairs(row and row.biomes or {}) do found[id] = true end
    end

    local instanceName, instanceType, instanceID
    if GetInstanceInfo then
        local _
        instanceName, instanceType, _, _, _, _, _, instanceID = GetInstanceInfo()
    end
    instanceType = text(instanceType)
    if instanceType and instanceType ~= "none" then
        -- a dungeon has its own biomes, never those of the zone around it
        add(byInstance[number(instanceID) or 0] or namedRow(text(instanceName), "instance"))
    else
        local mapID = number(C_Map.GetBestMapForUnit("player"))
        local info = mapID and C_Map.GetMapInfo(mapID)
        local zone = mapRow(mapID)
            or namedRow(text(GetRealZoneText and GetRealZoneText()), "zone")
            or (info and namedRow(text(info.name), "zone"))
        add(zone)
        -- a town with biomes of its own has them on top of its zone's
        add(namedRow(text(GetSubZoneText and GetSubZoneText()), "subzone", mapID,
            info and number(info.parentMapID)))
    end

    local list = {}
    for id in pairs(found) do
        if BIOMES[id] then list[#list + 1] = id end
    end
    table.sort(list, function(a, b) return BIOMES[a][1] < BIOMES[b][1] end)
    return list
end

---------------------------------------------------------------------------
-- What the player wears that cares about biomes
---------------------------------------------------------------------------
-- words of an item's "... in Snowy areas" (English clients; other items come from the table)
local WORDS = {
    forest = "forest", grassland = "forest", marsh = "marsh", swamp = "marsh", wasteland = "wasteland",
    desert = "desert", snow = "snow", snowy = "snow", mountain = "mountain", mountainous = "mountain",
    haunted = "haunted", cavernous = "underground", underground = "underground", stronghold = "city",
    city = "city", strongholds = "city", cities = "city", volcanic = "volcanic",
}
local SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }

-- what an item's tooltip says about places and hours: a list of biomes (or nil), "day" or "night" (or nil)
local function readTooltip(slot)
    local data = C_TooltipInfo and C_TooltipInfo.GetInventoryItem and C_TooltipInfo.GetInventoryItem("player", slot)
    local list, seen, time = {}, {}, nil
    for _, line in ipairs(data and data.lines or {}) do
        local words = text(line.leftText)
        words = words and words:lower()
        -- "(4) Set: ..." is a bonus that is not on yet
        if words and not words:find("^%(%d+%) set:") then
            local phrase = words:match(" in ([%a%s,']-) areas") or words:match(" in (strongholds and cities)")
            for word in (phrase or ""):gmatch("%a+") do
                local id = WORDS[word]
                if id and not seen[id] then
                    seen[id] = true
                    list[#list + 1] = id
                end
            end
            if words:find("%f[%a]at night%f[%A]") then time = "night" end
            if words:find("during the day%f[%A]") or words:find("during daytime") then time = "day" end
        end
    end
    return #list > 0 and list or nil, time
end

local worn, wornKey = {}, nil
local function gear()
    if not GetInventoryItemLink then return worn end
    local links, key = {}, {}
    for _, slot in ipairs(SLOTS) do
        local link = text(GetInventoryItemLink("player", slot))
        links[slot] = link
        key[#key + 1] = link or ""
    end
    key = table.concat(key, "|")
    if key == wornKey then return worn end
    wornKey, worn = key, {}
    -- (just after login an item's words may not be there yet: asked again next time)
    for _, slot in ipairs(SLOTS) do
        if links[slot] and GetItemInfo and not GetItemInfo(links[slot]) then wornKey = nil end
    end
    for _, slot in ipairs(SLOTS) do
        local link = links[slot]
        if link then
            local id = tonumber(link:match("item:(%d+)"))
            local found, time = readTooltip(slot)
            local biomes = id and UI.BiomeData.items[id] or found
            if biomes or time then
                worn[#worn + 1] = { name = link:match("%[(.-)%]") or "?", biomes = biomes or {}, time = time }
            end
        end
    end
    return worn
end

-- whether an item gets something from a medallion: a biome, or "day" / "night"
local function uses(item, kind)
    if item.time == kind then return true end
    for _, id in ipairs(item.biomes) do
        if id == kind then return true end
    end
    return false
end

-- "day" or "night" as the game counts it, nil when it does not say
local function hour()
    if not (C_DateAndTime and C_DateAndTime.IsDayTime) then return nil end
    local isDay = C_DateAndTime.IsDayTime()
    if UI.Secret(isDay) or isDay == nil then return nil end
    return isDay and "day" or "night"
end

---------------------------------------------------------------------------
-- Medallions
---------------------------------------------------------------------------
local medals, shownHere, shownGear, shownTime = {}, {}, {}, nil

local function tooltip(medal)
    local kind = medal.kind
    local entry = BIOMES[kind] or TIMES[kind]
    local color = entry[3]
    GameTooltip:SetOwner(medal, "ANCHOR_LEFT")
    GameTooltip:SetText(entry[2], color[1], color[2], color[3])
    local used = false
    for _, item in ipairs(shownGear) do
        if uses(item, kind) then
            used = true
            GameTooltip:AddLine(item.name .. ": active", GREEN[1], GREEN[2], GREEN[3])
        end
    end
    if not used then GameTooltip:AddLine("Nothing you wear uses it", GREY[1], GREY[2], GREY[3]) end
    -- worn items that get nothing right now, and what they would need
    for _, item in ipairs(shownGear) do
        local names = {}
        if TIMES[kind] then
            if item.time and item.time ~= shownTime then names[1] = TIMES[item.time][2] end
        elseif #item.biomes > 0 then
            local active = false
            for _, id in ipairs(item.biomes) do
                for _, present in ipairs(shownHere) do active = active or present == id end
                names[#names + 1] = BIOMES[id] and BIOMES[id][2] or id
            end
            if active then names = {} end
        end
        if #names > 0 then
            GameTooltip:AddLine(item.name .. " needs: " .. table.concat(names, " or "), GREY[1], GREY[2], GREY[3])
        end
    end
    GameTooltip:Show()
end

local function medallion(parent, i)
    local medal = medals[i]
    if medal then return medal end
    medal = CreateFrame("Frame", nil, parent)
    medal:SetSize(SIZE, SIZE)
    -- hovered only: a click goes on to the map and pings it
    medal:EnableMouse(true)
    if medal.SetMouseClickEnabled then medal:SetMouseClickEnabled(false) end
    local function texture(layer, size, point, sub)
        local t = medal:CreateTexture(nil, layer, nil, sub)
        t:SetSize(size, size)
        t:SetPoint("CENTER", medal, point, 0, 0)
        UI.Skin.Ours[t] = true
        return t
    end
    medal.picture = texture("ARTWORK", PICTURE, "CENTER", 0)
    medal.ring = texture("ARTWORK", SIZE, "CENTER", 1)
    medal.ring:SetTexture(MEDIA .. "biome-ring.tga")
    medal.gem = texture("OVERLAY", GEM, "BOTTOM", 0)
    medal.gem:SetTexture(MEDIA .. "biome-gem.tga")
    medal:SetScript("OnEnter", tooltip)
    medal:SetScript("OnLeave", function() GameTooltip:Hide() end)
    medals[i] = medal
    return medal
end

local lastDrawn
local function draw(parent, bar, under)
    local kinds = {}
    if shownTime then kinds[1] = shownTime end
    for _, id in ipairs(shownHere) do kinds[#kinds + 1] = id end

    local key = { under and "under" or "over", table.concat(kinds, ",") }
    for _, item in ipairs(shownGear) do
        key[#key + 1] = item.name .. ":" .. table.concat(item.biomes, ",") .. ":" .. (item.time or "")
    end
    key = table.concat(key, "|")
    if key == lastDrawn then return end
    lastDrawn = key

    -- the hour stands first, a little apart from the biomes
    local apart = shownTime and #shownHere > 0 and TIME_GAP - GAP or 0
    local x = -(#kinds * SIZE + (#kinds - 1) * GAP + apart) / 2 + SIZE / 2
    for i, kind in ipairs(kinds) do
        local medal = medallion(parent, i)
        local lit = false
        for _, item in ipairs(shownGear) do lit = lit or uses(item, kind) end
        medal.kind = kind
        medal.picture:SetTexture(MEDIA .. "biome-" .. kind .. ".tga")
        local ring = lit and BRIGHT or DIM
        medal.ring:SetVertexColor(ring[1], ring[2], ring[3])
        medal.gem:SetShown(lit)
        medal:ClearAllPoints()
        -- under the zone name; above it when Edit Mode puts the header under the map
        medal:SetPoint("CENTER", bar, under and "TOP" or "BOTTOM", x, under and SIZE / 2 or -SIZE / 2)
        medal:Show()
        x = x + SIZE + GAP + (i == 1 and apart or 0)
    end
    for i = #kinds + 1, #medals do medals[i]:Hide() end
end

UI.Biomes = {}

function UI.Biomes.Refresh(parent, bar, under)
    shownHere, shownGear, shownTime = here(), gear(), hour()
    draw(parent, bar, under)
end
