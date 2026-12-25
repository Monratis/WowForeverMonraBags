-- Our own flight master and book windows (with "New look: world windows"): a list of places to fly to, and a page to
-- read. The flights come with their map.
local UI = MonraUI.UI
local Kit = UI.Kit
local text, tex = Kit.Text, Kit.Tex
local TEXT, MUTED = Kit.TEXT, Kit.MUTED

local taxi, book
local ending

local function plain(words)
    words = (words or ""):gsub("</[pPhH]%d?>", "\n\n"):gsub("<[bB][rR]%s*/?>", "\n"):gsub("<[^>]->", "")
    return (words:gsub("\n\n\n+", "\n\n"):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function leave(window)
    ending = true
    window:Hide()
    ending = nil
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

local function lit(page, slot)
    page.lit = slot
    local from = page.from
    for _, pin in ipairs(page.pins) do
        if pin:IsShown() and pin.place then
            local on = pin.place.slot == slot
            pin.dot:SetSize(on and 18 or 11, on and 18 or 11)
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
    TakeTaxiNode(place.slot)
end

local function pin(page, i)
    local p = page.pins[i]
    if p then return p end
    p = CreateFrame("Button", nil, page.canvas)
    p:SetSize(20, 20)
    p.padSkip = true -- the pad chooses in the list beside the map
    p.ring = tex(p, "ARTWORK", 0, 0, 0, 0, 0.85)
    p.dot = tex(p, "ARTWORK", 1)
    p.dot:SetPoint("CENTER")
    p.ring:SetPoint("TOPLEFT", p.dot, -2, 2)
    p.ring:SetPoint("BOTTOMRIGHT", p.dot, 2, -2)
    for _, piece in ipairs({ p.dot, p.ring }) do
        local round = p:CreateMaskTexture()
        round:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE",
            "CLAMPTOBLACKADDITIVE")
        round:SetAllPoints(piece)
        piece:AddMaskTexture(round)
    end
    p.label = page.tag.text
    p:SetScript("OnEnter", function(self) lit(page, self.place.slot) end)
    p:SetScript("OnClick", function(self) fly(self.place) end)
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

    -- the part of the map that holds every known place, with room round it
    local left, right, top, bottom = 1, 0, 1, 0
    for _, place in ipairs(places) do
        if place.x and (place.open or place.here) then
            left, right = math.min(left, place.x), math.max(right, place.x)
            top, bottom = math.min(top, place.y), math.max(bottom, place.y)
        end
    end
    if right < left then left, right, top, bottom = 0, 1, 0, 1 end
    local wide = math.max((right - left) * W * 1.35, (bottom - top) * H * 1.35 * VIEW_W / VIEW_H, W * 0.3)
    wide = math.min(wide, W, H * VIEW_W / VIEW_H)
    local tall = wide * VIEW_H / VIEW_W
    local x0 = math.max(0, math.min(W - wide, (left + right) / 2 * W - wide / 2))
    local y0 = math.max(0, math.min(H - tall, (top + bottom) / 2 * H - tall / 2))
    local scale = VIEW_W / wide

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
    for _, place in ipairs(places) do
        if place.x then
            used = used + 1
            local p = pin(page, used)
            p.place = place
            p.x, p.y = (place.x * W - x0) * scale, -(place.y * H - y0) * scale
            p:ClearAllPoints()
            p:SetPoint("CENTER", page.canvas, "TOPLEFT", p.x, p.y)
            if place.here then
                p.dot:SetColorTexture(0.45, 0.9, 0.45, 1)
                page.from = { p.x, p.y }
            elseif place.open then
                p.dot:SetColorTexture(1, 0.82, 0.25, 1)
            else
                p.dot:SetColorTexture(0.5, 0.5, 0.5, 1)
            end
            p.dot:SetSize(11, 11)
            p:Show()
        end
    end
end

local places = {
    key = "fly", label = "Flights", events = { "PLAYER_MONEY" },
    prompts = { { key = "A", label = "Fly" }, { key = "B", label = "Close" } },
    build = function(page)
        Kit.Panel(page, 14, -92, 300, 494)
        page.list = Kit.List(page, { x = 22, y = -100, width = 280, rows = 17, height = 28,
            build = function(row)
                row.name = text(row, 12, TEXT)
                row.name:SetPoint("LEFT", 8, 0)
                row.name:SetWidth(196)
                row.cost = text(row, 11, TEXT, "RIGHT")
                row.cost:SetPoint("RIGHT", -8, 0)
            end,
            draw = function(row, place)
                local short = place.name:match("^([^,]+)") or place.name
                row.name:SetText(place.open and short or ("|cff888888" .. short .. "|r"))
                row.cost:SetText(place.cost)
            end,
            click = fly,
            enter = function(_, place) lit(page, place.slot) end })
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
            local place = { name = node.name, slot = node.slotIndex, x = x, y = y, here = here(node.state),
                open = reachable(node.state) }
            place.cost = place.open and Kit.Coins(TaxiNodeCost(node.slotIndex) or 0) or "no path"
            all[#all + 1] = place
            if not place.here then items[#items + 1] = place end
        end
        table.sort(items, function(a, b)
            if a.open ~= b.open then return a.open end
            return a.name < b.name
        end)
        page.list:Set(items)
        page.empty:SetText(#items == 0 and "No flight paths known from here." or "")
        drawMap(page, mapID, all)
        if page.lit then lit(page, page.lit) end
    end,
    hidden = function(page)
        page.lit = nil
        CloseTaxiMap()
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
        local by = ItemTextGetCreator and ItemTextGetCreator()
        if by and by ~= "" then body = body .. "\n\n- " .. by end
        page.sheet:Write({ { "body", body } })
        local at, more = ItemTextGetPage() or 1, ItemTextHasNextPage()
        page.back:SetShown(at > 1)
        page.on:SetShown(more and true or false)
        page.number:SetText((at > 1 or more) and ("Page " .. at) or "")
    end,
    onPage = function(page, dir) page.sheet:Move(dir * 200) end,
    hidden = function()
        if not ending then CloseItemText() end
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
        title = function() return ItemTextGetItem() or "", "" end })

    local events = CreateFrame("Frame")
    events:RegisterEvent("TAXIMAP_CLOSED")
    if ShowTaxiMapFrame and ShowFlightMapFrame and C_TaxiMap then
        -- the game's event handler calls these by name: ours takes their place
        ShowTaxiMapFrame = function() open(taxi, "fly") end
        ShowFlightMapFrame = ShowTaxiMapFrame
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
        else leave(taxi) end
    end)
end)
