-- Our own flight master and book windows (with "New look: world windows"): a list of places to fly to, and a page to
-- read. The flights come with their map.
local UI = MonraUI.UI
local Kit = UI.Kit
local text, tex = Kit.Text, Kit.Tex
local TEXT, MUTED = Kit.TEXT, Kit.MUTED

local taxi, book

local function plain(words)
    if UI.Secret(words) or type(words) ~= "string" then return "" end
    words = words:gsub("</[pPhH]%d?>", "\n\n"):gsub("<[bB][rR]%s*/?>", "\n"):gsub("<[^>]->", "")
    return (words:gsub("\n\n\n+", "\n\n"):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function leave(window)
    window.ending = true
    window:Hide()
    window.ending = nil
end

local function safeText(value)
    if UI.Secret(value) or type(value) ~= "string" then return "" end
    return value
end

---------------------------------------------------------------------------
-- Flight paths
---------------------------------------------------------------------------
-- the map of the flight master's land, cut down to the places you know, with a pin for each
local VIEW_X, VIEW_W, VIEW_H = 322, 582, 474

local function reachable(state) return state == (Enum.FlightPathState and Enum.FlightPathState.Reachable or 1) end
local function here(state) return state == (Enum.FlightPathState and Enum.FlightPathState.Current or 0) end

local function spot(node)
    local at = node.position
    if not at then return nil end
    if at.GetXY then return at:GetXY() end
    return at.x, at.y
end

---------------------------------------------------------------------------------------------------------------------------------------------
-- Zeppelins, ships and the tram. The stops are world positions { continent, x, y } from the client's own transport
-- paths, as Quest Buddy has them (Levelling/Walk.lua there); who may ride: "" = anyone.
---------------------------------------------------------------------------
local RIDES = {
    { "zeppelin", "Horde", 1, 1361, -4631, "Zeppelin to Grom'gol" },
    { "zeppelin", "Horde", 1, 1318, -4658, "Zeppelin to Undercity" },
    { "zeppelin", "Horde", 0, 2063, 235, "Zeppelin to Grom'gol" },
    { "zeppelin", "Horde", 0, 2062, 293, "Zeppelin to Orgrimmar" },
    { "zeppelin", "Horde", 0, -12464, 232, "Zeppelin to Orgrimmar" },
    { "zeppelin", "Horde", 0, -12407, 212, "Zeppelin to Undercity" },
    { "ship", "", 1, -1006, -3842, "Ship to Booty Bay" },
    { "ship", "", 0, -14278, 583, "Ship to Ratchet" },
    { "ship", "Alliance", 0, -3905, -586, "Ship to Theramore" },
    { "ship", "Alliance", 1, -4016, -4741, "Ship to Menethil Harbor" },
    { "ship", "Alliance", 0, -3709, -575, "Ship to Auberdine and Southshore" },
    { "ship", "Alliance", 0, -1103, -555, "Ship to Auberdine" },
    { "ship", "Alliance", 1, 6406, 823, "Ship to Menethil Harbor" },
    { "ship", "Alliance", 1, 6594, 760, "Ship to Rut'theran Village" },
    { "ship", "Alliance", 1, 8532, 1024, "Ship to Auberdine" },
    { "ship", "Alliance", 1, 6548, 942, "Ship to Stormwind" },
    { "ship", "Alliance", 0, -8654, 1344, "Ship to Auberdine" },
    { "ship", "Alliance", 1, -4348, 2444, "Ferry to Feathermoon" },
    { "ship", "Alliance", 1, -4197, 3287, "Ferry to Feralas" },
    { "ship", "", 1, -6933, -4951, "Ship to the eastern shore" },
    { "ship", "", 0, -8232, -5801, "Ship to Tanaris" },
    { "zeppelin", "", 0, 545, 424, "Skycutter to Zephras Isle" },
    { "zeppelin", "", 1, -802, 367, "Zeppelin to Zephras Isle" },
    { "tram", "Alliance", 0, -8380, 580, "Deeprun Tram to Ironforge" },
    { "tram", "Alliance", 0, -5079, -796, "Deeprun Tram to Stormwind" },
}

-- the stops of this continent, on its map
local stopsCache = {}
local function stops(mapID)
    if not (C_Map.GetMapPosFromWorldPos and CreateVector2D) then return {} end
    local side = UnitFactionGroup("player") or ""
    local cacheKey = tostring(mapID) .. ":" .. side
    if stopsCache[cacheKey] then return stopsCache[cacheKey] end
    local out = {}
    for _, ride in ipairs(RIDES) do
        local kind, faction, continent, x, y, words = ride[1], ride[2], ride[3], ride[4], ride[5], ride[6]
        if faction == "" or faction == side then
            local ok, map, at = pcall(C_Map.GetMapPosFromWorldPos, continent, CreateVector2D(x, y), mapID)
            if ok and map == mapID and at then
                local mx, my = at:GetXY()
                if mx and my and mx >= 0 and mx <= 1 and my >= 0 and my <= 1 then
                    out[#out + 1] = { kind = kind, name = words, x = mx, y = my }
                end
            end
        end
    end
    stopsCache[cacheKey] = out
    return out
end

local function lit(page, slot)
    if page.lit ~= slot then
        page.lit = slot
        page.list:Draw() -- its row is lit with the pin
    end
    local from = page.from
    for _, pin in ipairs(page.pins) do
        if pin:IsShown() and pin.place then
            local on = pin.place.slot == slot and not pin.place.kind
            local size = on and 26 or (pin.place.open or pin.place.here) and 19 or 14
            pin.icon:SetSize(size, size)
            if on then
                pin.label:SetText(pin.place.name)
                page.tag:ClearAllPoints()
                page.tag:SetPoint("BOTTOM", pin, "TOP", 0, 2)
                page.tag:SetWidth(pin.label:GetStringWidth() + 16)
                page.tag:Show()
                if from then
                    page.line:SetStartPoint("TOPLEFT", page.canvas, from[1], from[2])
                    page.line:SetEndPoint("TOPLEFT", page.canvas, pin.x, pin.y)
                    page.line:Show()
                end
            end
        end
    end
end

local function fly(place)
    if not place.open then return Kit.Say("You cannot fly there from here.") end
    UI.Flight.Expect(place.from, place.stop, place.slot, place.mapID)
    TakeTaxiNode(place.slot)
end

local function pin(page, i)
    local p = page.pins[i]
    if p then return p end
    p = CreateFrame("Button", nil, page.canvas)
    p:SetSize(20, 20)
    p.padSkip = true -- the pad chooses in the list beside the map
    p.icon = tex(p, "ARTWORK", 1)
    p.icon:SetPoint("CENTER")
    p.label = page.tag.text
    p:SetScript("OnEnter", function(self)
        if not self.place.kind then return lit(page, self.place.slot) end
        -- a zeppelin, a ship, the tram: only said where it goes
        page.tag.text:SetText(self.place.name)
        page.tag:ClearAllPoints()
        page.tag:SetPoint("BOTTOM", self, "TOP", 0, 2)
        page.tag:SetWidth(page.tag.text:GetStringWidth() + 16)
        page.tag:Show()
    end)
    p:SetScript("OnLeave", function(self) if self.place.kind then page.tag:Hide() end end)
    p:SetScript("OnClick", function(self) if not self.place.kind then fly(self.place) end end)
    page.pins[i] = p
    return p
end

local function drawMap(page, mapID, places)
    local layers = C_Map.GetMapArtLayers(mapID)
    local layer = layers and layers[1]
    local files = layer and C_Map.GetMapArtLayerTextures(mapID, 1)
    for _, t in ipairs(page.tiles) do t:Hide() end
    for _, p in ipairs(page.pins) do p:Hide() end
    page.line:Hide()
    page.tag:Hide()
    page.from = nil
    if not files then return end
    local W, H = layer.layerWidth, layer.layerHeight
    if not (W and H and W > 0 and H > 0 and layer.tileWidth and layer.tileWidth > 0) then return end

    -- the whole continent, as large as the view takes it, in its middle
    local scale = math.min(VIEW_W / W, VIEW_H / H)
    local x0, y0 = (W - VIEW_W / scale) / 2, (H - VIEW_H / scale) / 2

    local columns = math.ceil(W / layer.tileWidth)
    for i, file in ipairs(files) do
        local t = page.tiles[i] or tex(page.canvas, "BACKGROUND", 0)
        page.tiles[i] = t
        local column, row = (i - 1) % columns, math.floor((i - 1) / columns)
        t:SetTexture(file)
        t:SetSize(layer.tileWidth * scale, layer.tileHeight * scale)
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", (column * layer.tileWidth - x0) * scale, -(row * layer.tileHeight - y0) * scale)
        t:Show()
    end

    local used = 0
    local function put(place)
        used = used + 1
        local p = pin(page, used)
        p.place = place
        p.x, p.y = (place.x * W - x0) * scale, -(place.y * H - y0) * scale
        p:ClearAllPoints()
        p:SetPoint("CENTER", page.canvas, "TOPLEFT", p.x, p.y)
        p.icon:SetTexture(Kit.MEDIA .. "map-" .. (place.kind or "flight") .. ".tga")
        -- the one you stand at in green, the ones with no path grey and small
        local far = not (place.kind or place.open or place.here)
        p.icon:SetDesaturated(far)
        p.icon:SetAlpha(far and 0.6 or 1)
        if place.here then p.icon:SetVertexColor(0.55, 1, 0.55) else p.icon:SetVertexColor(1, 1, 1) end
        local size = far and 14 or 19
        p.icon:SetSize(size, size)
        p:SetFrameLevel(page.canvas:GetFrameLevel() + (far and 1 or place.kind and 2 or 3))
        if place.here then page.from = { p.x, p.y } end
        p:Show()
    end
    for _, place in ipairs(places) do
        if place.x then put(place) end
    end
    local shown = {}
    for _, stop in ipairs(stops(mapID)) do
        put(stop)
        shown[stop.kind] = true
    end
    local words = {}
    for _, entry in ipairs({ { "flight", "Flight path" }, { "zeppelin", "Zeppelin" }, { "ship", "Ship" },
        { "tram", "Tram" } }) do
        if entry[1] == "flight" or shown[entry[1]] then
            words[#words + 1] = ("|T%smap-%s.tga:16|t %s"):format(Kit.MEDIA, entry[1], entry[2])
        end
    end
    page.legend:SetText(table.concat(words, "     "))
end

local places = {
    key = "fly", label = "Flights",
    prompts = { { key = "A", label = "Fly" }, { key = "B", label = "Close" } },
    build = function(page)
        Kit.Panel(page, 14, -92, 300, 494)
        page.list = Kit.List(page, { x = 22, y = -100, width = 280, rows = 17, height = 28,
            build = function(row)
                row.pick = Kit.Picked(row)
                -- the heads of the two groups
                row.group = text(row, 12, Kit.GOLD)
                row.group:SetPoint("LEFT", 8, -2)
                row.rule = tex(row, "ARTWORK", 0, Kit.GOLD[1], Kit.GOLD[2], Kit.GOLD[3], 0.30)
                row.rule:SetPoint("LEFT", row.group, "RIGHT", 8, 0)
                row.rule:SetPoint("RIGHT", -8, 0)
                row.rule:SetHeight(1)
                row.name = text(row, 13, TEXT)
                row.name:SetPoint("LEFT", 10, 0)
                row.name:SetWidth(144)
                row.time = text(row, 11, MUTED, "RIGHT")
                row.time:SetPoint("RIGHT", -82, 0)
                row.cost = text(row, 11, TEXT, "RIGHT")
                row.cost:SetPoint("RIGHT", -8, 0)
            end,
            draw = function(row, place)
                local head = place.header
                row.group:SetText(head or "")
                row.rule:SetShown(head ~= nil)
                row.band:SetShown(head == nil)
                row:EnableMouse(head == nil)
                row.padSkip = head ~= nil
                row.pick:SetShown(head == nil and page.lit == place.slot)
                if head then
                    row.name:SetText("")
                    row.cost:SetText("")
                    row.time:SetText("")
                    return
                end
                local short = place.name:match("^([^,]+)") or place.name
                row.name:SetText(place.open and short or ("|cff888888" .. short .. "|r"))
                row.cost:SetText(place.cost)
                row.time:SetText(place.time and ((place.measured and "" or "~") .. UI.Flight.Clock(place.time)) or "")
            end,
            click = function(place) if not place.header then fly(place) end end,
            enter = function(_, place) if not place.header then lit(page, place.slot) end end })
        page.lists[1] = page.list

        local canvas = CreateFrame("Frame", nil, page)
        canvas:SetPoint("TOPLEFT", VIEW_X, -100)
        canvas:SetSize(VIEW_W, VIEW_H)
        canvas:SetClipsChildren(true)
        tex(canvas, "BACKGROUND", -8, 0, 0, 0, 0.6):SetAllPoints()
        page.canvas, page.tiles, page.pins = canvas, {}, {}
        page.line = canvas:CreateLine(nil, "ARTWORK")
        page.line:SetColorTexture(1, 0.9, 0.5, 0.9)
        page.line:SetThickness(2)
        local tag = CreateFrame("Frame", nil, canvas)
        tag:SetHeight(20)
        tag:SetFrameLevel(canvas:GetFrameLevel() + 10)
        tex(tag, "BACKGROUND", 0, 0, 0, 0, 0.85):SetAllPoints()
        tag.text = text(tag, 12, TEXT, "CENTER")
        tag.text:SetPoint("CENTER")
        page.tag = tag
        local legend = CreateFrame("Frame", nil, canvas)
        legend:SetPoint("BOTTOMLEFT", 8, 6)
        legend:SetSize(VIEW_W - 16, 18)
        legend:SetFrameLevel(canvas:GetFrameLevel() + 8)
        page.legend = text(legend, 11, TEXT)
        page.legend:SetPoint("LEFT")
        Kit.Lines(canvas, Kit.GOLD[1], Kit.GOLD[2], Kit.GOLD[3], 0.35)

        page.empty = text(page, 13, MUTED, "CENTER")
        page.empty:SetPoint("CENTER", page, "TOPLEFT", 162, -300)
    end,
    refresh = function(page)
        local items, all = {}, {}
        local mapID = GetTaxiMapID()
        if not mapID then return end -- the window is drawn once at login: no flight master then
        for _, node in ipairs(C_TaxiMap.GetAllTaxiNodes(mapID) or {}) do
            local x, y = spot(node)
            local place = { name = safeText(node.name), slot = node.slotIndex, x = x, y = y, here = here(node.state),
                open = reachable(node.state) }
            -- the game prices a path with hops only once it has worked the hops out
            if place.open and GetNumRoutes then GetNumRoutes(node.slotIndex) end
            local cost = place.open and TaxiNodeCost(node.slotIndex) or 0
            -- no price, no way there from here, though the place itself is known
            place.open = cost > 0
            place.cost = cost > 0 and Kit.Coins(cost) or ""
            all[#all + 1] = place
            if not place.here then items[#items + 1] = place end
        end
        -- each end of a flight as the timer wants it: the stop's short name and its spot on the flight map
        local from
        for _, place in ipairs(all) do
            place.stop = { name = place.name:match("^([^,]+)") or place.name, x = place.x, y = place.y }
            if place.here then from = place.stop end
        end
        for _, place in ipairs(items) do
            place.from, place.mapID = from, mapID
            if place.open then
                place.time, place.measured = UI.Flight.Time(from, place.stop, place.slot, mapID)
            end
        end
        table.sort(items, function(a, b)
            if a.open ~= b.open then return a.open end
            return a.name < b.name
        end)
        local open = 0
        for _, place in ipairs(items) do
            if place.open then open = open + 1 end
        end
        local rows = {}
        for i, place in ipairs(items) do
            if i == 1 and open > 0 then rows[#rows + 1] = { header = "Flights  " .. open } end
            if i == open + 1 then rows[#rows + 1] = { header = "Not from here  " .. (#items - open) } end
            rows[#rows + 1] = place
        end
        page.list:Set(rows)
        page.empty:SetText(#items == 0 and "No flight paths known from here." or "")
        drawMap(page, mapID, all)
        if page.lit then lit(page, page.lit) end
    end,
    hidden = function(page)
        page.lit = nil
        if not taxi.ending then CloseTaxiMap() end
    end,
}

---------------------------------------------------------------------------
-- Books, letters and plaques
---------------------------------------------------------------------------
local function turn(dir)
    if dir < 0 and (ItemTextGetPage() or 1) > 1 then ItemTextPrevPage()
    elseif dir > 0 and ItemTextHasNextPage() then ItemTextNextPage() end
end

local reading = {
    key = "read", label = "Read",
    prompts = { { key = "A", label = "Select" }, { key = "B", label = "Close" } },
    build = function(page)
        Kit.Panel(page, 130, -92, 660, 448)
        page.sheet = Kit.Sheet(page, 150, -104, 624, 424)
        page.back = Kit.Button(page, "Previous page", 190, function() turn(-1) end)
        page.back:SetPoint("TOPLEFT", 130, -550)
        page.on = Kit.Button(page, "Next page", 190, function() turn(1) end)
        page.on:SetPoint("TOPLEFT", 600, -550)
        page.number = text(page, 12, MUTED, "CENTER")
        page.number:SetPoint("CENTER", page, "TOPLEFT", 460, -562)
    end,
    refresh = function(page)
        local body = plain(ItemTextGetText())
        local by = ItemTextGetCreator and safeText(ItemTextGetCreator()) or ""
        if by ~= "" then body = body .. "\n\n- " .. by end
        page.sheet:Write({ { "body", body } })
        local at, more = ItemTextGetPage() or 1, ItemTextHasNextPage()
        page.back:SetShown(at > 1)
        page.on:SetShown(more and true or false)
        page.number:SetText((at > 1 or more) and ("Page " .. at) or "")
    end,
    onPage = function(page, dir) page.sheet:Move(dir * 200) end,
    hidden = function()
        if not book.ending then CloseItemText() end
    end,
}

local function open(window, key)
    window:Go(key)
    window:Show()
    window:Refresh()
    if window.nav then window.nav.SetIndex(1) end
end

UI.Module("skinworld", function()
    if taxi then return end
    taxi = Kit.Window({ name = "MonraTaxiFrame", pages = { places }, alone = true,
        title = function() return "Flight master", "You have " .. Kit.Coins(GetMoney() or 0) end })
    book = Kit.Window({ name = "MonraBookFrame", pages = { reading }, alone = true,
        title = function() return safeText(ItemTextGetItem()), "" end })

    local events = CreateFrame("Frame")
    events:RegisterEvent("PLAYER_MONEY")
    events:RegisterEvent("TAXIMAP_OPENED")
    events:RegisterEvent("TAXIMAP_CLOSED")
    -- WoW Forever routes flight masters through ShowTaxiMapFrame / ShowFlightMapFrame (FlightMapFrame)
    ShowTaxiMapFrame = function() open(taxi, "fly") end
    ShowFlightMapFrame = ShowTaxiMapFrame
    if _G.TaxiFrame and not InCombatLockdown() then
        pcall(_G.TaxiFrame.UnregisterEvent, _G.TaxiFrame, "TAXIMAP_OPENED")
    end
    if _G.FlightMapFrame and not InCombatLockdown() then
        pcall(_G.FlightMapFrame.UnregisterEvent, _G.FlightMapFrame, "TAXIMAP_OPENED")
    end
    if ItemTextFrame then
        for _, event in ipairs({ "ITEM_TEXT_BEGIN", "ITEM_TEXT_TRANSLATION", "ITEM_TEXT_READY", "ITEM_TEXT_CLOSED" }) do
            ItemTextFrame:UnregisterEvent(event)
        end
        events:RegisterEvent("ITEM_TEXT_READY")
        events:RegisterEvent("ITEM_TEXT_CLOSED")
    end
    events:SetScript("OnEvent", function(_, event)
        if event == "ITEM_TEXT_READY" then open(book, "read")
        elseif event == "ITEM_TEXT_CLOSED" then leave(book)
        elseif event == "TAXIMAP_OPENED" then open(taxi, "fly")
        elseif event == "TAXIMAP_CLOSED" then leave(taxi)
        elseif event == "PLAYER_MONEY" and taxi:IsShown() and taxi.sub then
            taxi.sub:SetText("You have " .. Kit.Coins(GetMoney() or 0))
        end
    end)
end)
