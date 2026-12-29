-- Our own flight master and book windows (with "New look: world windows"): a list of places to fly to, and a page to
-- read. The flights come with their map.
local UI = MonraUI.UI
local Kit, P, Shell = UI.Kit, UI.Painted, UI.Shell
local tex = Kit.Tex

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
local WIDTH, HEIGHT = 920, 600
local VIEW_W, VIEW_H = 888, 510
local LIST_W = 274 -- the list lies over the map's left edge
local READ_W, READ_H = 460, 640

---------------------------------------------------------------------------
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

-- the look of a pin and its words, by what can be done there
local PINS = {
    here = { size = 22, color = { 0.55, 1, 0.55 } },
    open = { size = 19, color = { 1, 1, 1 } },
    cut = { size = 18, color = { 1, 0.42, 0.34 } },
    locked = { size = 15, color = { 0.8, 0.82, 0.9 }, grey = true, alpha = 0.9 },
}

-- what is said about a place in its card: name, words
local function about(place)
    if place.status == "here" then return place.name, "You are here." end
    if place.status ~= "open" then return place.name, place.why end
    local time = place.time and (UI.Flight.Clock(place.time) .. "    ") or ""
    local words = time .. Kit.Coins(place.price)
    if place.short then words = words .. "\n|cffff6055Not enough money|r" end
    return place.name, words
end

-- the flights the way to `place` is made of: the game's own hops, else the way our data knows
local function hops(page, place)
    local out = {}
    if place.status == "open" and GetNumRoutes and TaxiGetNodeSlot then
        for hop = 1, GetNumRoutes(place.slot) or 0 do
            local a, b = page.bySlot[TaxiGetNodeSlot(place.slot, hop, true)],
                page.bySlot[TaxiGetNodeSlot(place.slot, hop, false)]
            if a and b then out[#out + 1] = { a, b } end
        end
    elseif place.way then
        for i = 2, #place.way do out[#out + 1] = { page.byID[place.way[i - 1]], page.byID[place.way[i]] } end
    end
    if #out == 0 and place.status == "open" and page.here then out[1] = { page.here, place } end
    return out
end

local function drawRoute(page, place)
    local used = 0
    for _, hop in ipairs(place and hops(page, place) or {}) do
        local a, b = hop[1], hop[2]
        if a.px and b.px then
            used = used + 1
            local line = page.lines[used]
            if not line then
                line = page.canvas:CreateLine(nil, "ARTWORK")
                page.lines[used] = line
            end
            if place.status == "open" then
                line:SetColorTexture(1, 0.86, 0.45, 0.95)
                line:SetThickness(3)
            else
                line:SetColorTexture(0.85, 0.45, 0.38, 0.55)
                line:SetThickness(2)
            end
            line:SetStartPoint("TOPLEFT", page.canvas, a.px, a.py)
            line:SetEndPoint("TOPLEFT", page.canvas, b.px, b.py)
            line:Show()
        end
    end
    for i = used + 1, #page.lines do page.lines[i]:Hide() end
end

local function lit(page, id)
    if page.lit ~= id then
        page.lit = id
        page.list:Draw() -- its row is lit with the pin
    end
    local found
    for _, pin in ipairs(page.pins) do
        if pin:IsShown() and pin.place and not pin.place.kind then
            local on = pin.place.id == id
            local size = PINS[pin.place.status].size + (on and 7 or 0)
            pin.icon:SetSize(size, size)
            if on then found = pin end
        end
    end
    drawRoute(page, found and found.place)
    if found then page.tag:Say(found, about(found.place)) end
end

local function fly(place)
    if place.status ~= "open" or place.short then return Kit.Say(place.why) end
    UI.Flight.Expect(place.name, place.slot, place.mapID)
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
    p:SetScript("OnEnter", function(self)
        if not self.place.kind then return lit(page, self.place.id) end
        -- a zeppelin, a ship, the tram: only said where it goes
        page.tag:Say(self, self.place.name, "")
    end)
    p:SetScript("OnLeave", function(self) if self.place.kind then page.tag:Hide() end end)
    p:SetScript("OnClick", function(self)
        if not self.place.kind and self.place.status ~= "here" then fly(self.place) end
    end)
    page.pins[i] = p
    return p
end

local function drawMap(page, mapID, places)
    local layers = C_Map.GetMapArtLayers(mapID)
    local layer = layers and layers[1]
    local files = layer and C_Map.GetMapArtLayerTextures(mapID, 1)
    for _, t in ipairs(page.tiles) do t:Hide() end
    for _, p in ipairs(page.pins) do p:Hide() end
    drawRoute(page)
    page.tag:Hide()
    for _, place in ipairs(places) do place.px, place.py = nil, nil end
    if not files then return end
    local W, H = layer.layerWidth, layer.layerHeight
    if not (W and H and W > 0 and H > 0 and layer.tileWidth and layer.tileWidth > 0) then return end
    -- the whole continent, against the right edge: what the map does not fill lies under the list
    local scale = math.min(VIEW_W / W, VIEW_H / H)
    local x0, y0 = W - VIEW_W / scale, (H - VIEW_H / scale) / 2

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
        place.px, place.py = p.x, p.y
        p:ClearAllPoints()
        p:SetPoint("CENTER", page.canvas, "TOPLEFT", p.x, p.y)
        p.icon:SetTexture(Kit.MEDIA .. "map-" .. (place.kind or "flight") .. ".tga")
        local look = PINS[place.kind and "open" or place.status]
        p.icon:SetDesaturated(look.grey or false)
        p.icon:SetAlpha(look.alpha or 1)
        p.icon:SetVertexColor(look.color[1], look.color[2], look.color[3])
        p.icon:SetSize(look.size, look.size)
        local level = place.kind and 2 or place.status == "locked" and 1 or place.status == "cut" and 3 or 4
        p:SetFrameLevel(page.canvas:GetFrameLevel() + level)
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
    for _, entry in ipairs({ { "zeppelin", "Zeppelin" }, { "ship", "Ship" }, { "tram", "Tram" } }) do
        if shown[entry[1]] then
            words[#words + 1] = ("|T%smap-%s.tga:14|t %s"):format(Kit.MEDIA, entry[1], entry[2])
        end
    end
    page.rides:SetText(table.concat(words, "   "))
end

local GROUPS = { open = "Flights", cut = "No connection", locked = "Not unlocked" }

local places = {
    key = "fly", label = "Flights", events = { "TAXI_NODE_STATUS_CHANGED" },
    prompts = { { key = "A", label = "Fly" }, { key = "B", label = "Close" } },
    build = function(page)
        local canvas = CreateFrame("Frame", nil, page)
        P.place(canvas, page, 16, 74, VIEW_W, VIEW_H)
        canvas:SetClipsChildren(true)
        -- under the map's own tiles
        Shell.ground(canvas, 0, 0, VIEW_W, VIEW_H, 0.75, -8)
        page.canvas, page.tiles, page.pins, page.lines = canvas, {}, {}, {}

        -- a dark card on the map: a name and what there is to say
        local function card(level)
            local f = CreateFrame("Frame", nil, canvas)
            f:SetFrameLevel(canvas:GetFrameLevel() + level)
            local back = P.slice(f, "box6.tga", 9, "BACKGROUND", 0)
            back:SetAllPoints()
            back:SetVertexColor(0.024, 0.027, 0.043, 0.95)
            f.name = P.words(f, 14, P.CREAM, true)
            f.name:SetPoint("TOPLEFT", 12, -8)
            f.note = P.words(f, 11, P.TEXT)
            f.note:SetPoint("TOPLEFT", 12, -30)
            f.note:SetWordWrap(true)
            f:Hide()
            function f:Fill(name, note, most)
                self.name:SetText(name)
                self.note:SetWidth(0)
                self.note:SetText(note)
                local width = math.min(most, self.note:GetStringWidth())
                self.note:SetWidth(width + 2)
                width = math.max(width, self.name:GetStringWidth()) + 26
                self:SetSize(width, note ~= "" and 40 + self.note:GetStringHeight() or 30)
                self:Show()
                return width
            end
            return f
        end
        page.tag = card(10)
        function page.tag:Say(pinned, name, note)
            local width = self:Fill(name, note, 230)
            self:ClearAllPoints()
            if (pinned.x or 0) + width + 20 > VIEW_W then
                self:SetPoint("RIGHT", pinned, "LEFT", -4, 0)
            else
                self:SetPoint("LEFT", pinned, "RIGHT", 4, 0)
            end
        end
        -- said over the map when there is nowhere to fly from here
        page.alone = card(12)
        page.alone:SetPoint("BOTTOMRIGHT", -12, 12) -- over the sea, clear of the flight points

        local side = CreateFrame("Frame", nil, page)
        side:SetAllPoints(page)
        side:SetFrameLevel(canvas:GetFrameLevel() + 20)
        side.padSkip = true
        Shell.ground(side, 24, 82, 266, 494, 0.9)
        page.list = Kit.List(side, { x = 30, y = -88, width = 252, rows = 12, height = 38,
            start = function() return true end,
            build = function(row)
                row.pick = Shell.picked(row)
                -- the heads of the groups
                row.group = P.words(row, 13, P.CREAM, true)
                row.group:SetPoint("LEFT", 8, -2)
                row.stroke = Shell.img(row, "brush.tga", nil, nil, nil, nil, Shell.BRUSH, 0.65, "BORDER")
                row.stroke:SetPoint("LEFT", 0, -3)
                row.stroke:SetSize(130, 15)
                row.rule = Shell.rule(row, 0.6)
                row.rule:SetPoint("LEFT", row.group, "RIGHT", 8, 0)
                row.rule:SetPoint("RIGHT", -8, 0)
                row.name = P.words(row, 13, P.TEXT)
                row.name:SetPoint("TOPLEFT", 10, -5)
                row.name:SetWidth(156)
                row.under = P.words(row, 11, P.MUTED)
                row.under:SetPoint("TOPLEFT", 10, -22)
                row.under:SetWidth(232)
                row.cost = P.words(row, 11, P.TEXT, false, "RIGHT")
                row.cost:SetPoint("TOPRIGHT", -8, -6)
            end,
            draw = function(row, place)
                local head = place.header
                row.group:SetText(head or "")
                row.stroke:SetShown(head ~= nil)
                row.rule:SetShown(head ~= nil)
                row.band:SetShown(head == nil)
                row:EnableMouse(head == nil)
                row.padSkip = head ~= nil
                row.pick:SetShown(head == nil and page.lit == place.id)
                if head then
                    row.name:SetText("")
                    row.cost:SetText("")
                    row.under:SetText("")
                    return
                end
                local open = place.status == "open"
                row.name:SetText(place.name)
                P.color(row.name, open and P.TEXT or Shell.DIM)
                row.cost:SetText(open and Kit.Coins(place.price) or "")
                local under = place.note
                if open then
                    under = place.short and "|cffff6055Not enough money|r"
                        or place.time and (UI.Flight.Clock(place.time)) or ""
                end
                row.under:SetText(under)
            end,
            click = function(place) if not place.header then fly(place) end end,
            enter = function(_, place) if not place.header then lit(page, place.id) end end })
        page.lists[1] = page.list

        page.legend = P.words(side, 10, P.MUTED)
        page.legend:SetPoint("TOPLEFT", page, "TOPLEFT", 34, -548)
        page.legend:SetText("|cff8cff8cHere|r   |cffe8c262Flight|r   |cffff806bNo connection|r   "
            .. "|cff8a90a0Not unlocked|r")
        page.rides = P.words(side, 10, P.MUTED)
        page.rides:SetPoint("TOPLEFT", page, "TOPLEFT", 34, -561)
    end,
    refresh = function(page)
        local mapID = GetTaxiMapID()
        if not mapID then return end -- the window is drawn once at login: no flight master then
        local found, here, byID = UI.FlightPaths.Read(mapID)
        page.here, page.byID, page.bySlot = here, byID, {}
        local count = {}
        for _, place in ipairs(found) do
            count[place.status] = (count[place.status] or 0) + 1
            place.mapID = mapID
            if place.status == "open" then place.time, place.measured = UI.Flight.Time(mapID, place.slot) end
        end
        local rows, last = {}, nil
        for _, place in ipairs(found) do
            if place.status ~= last then
                last = place.status
                rows[#rows + 1] = { header = GROUPS[last] .. "  " .. count[last] }
            end
            rows[#rows + 1] = place
        end
        page.list:Set(rows)
        local all = { here }
        for _, place in ipairs(found) do all[#all + 1] = place end
        for _, place in pairs(byID) do
            if place.slot then page.bySlot[place.slot] = place end
        end
        page.window.sub:SetText((here and here.name .. " · " or "") .. "you have " .. Kit.Coins(GetMoney() or 0))
        drawMap(page, mapID, all)
        if count.open then
            page.alone:Hide()
        else
            page.alone:Fill("No flights from here yet", UI.FlightPaths.Alone(here, byID), 190)
        end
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
-- a plaque or a letter written as a web page keeps its pictures and centred lines only in the game's own widget
local function htmlSheet(page, x, y, width, height)
    local scroll = CreateFrame("ScrollFrame", nil, page)
    scroll:SetPoint("TOPLEFT", x, y)
    scroll:SetSize(width, height)
    scroll:EnableMouseWheel(true)
    scroll.padSkip = true
    local html = CreateFrame("SimpleHTML", nil, scroll)
    html:SetSize(width - 16, 10)
    scroll:SetScrollChild(html)
    for tag, size in pairs({ p = 14, h1 = 20, h2 = 17, h3 = 15 }) do
        local font, _, flags = GameFontHighlight:GetFont()
        html:SetFont(tag, font, size, flags or "")
        local color = tag == "p" and P.TEXT or P.CREAM
        html:SetTextColor(tag, color[1], color[2], color[3])
    end
    scroll.at = 0
    function scroll:Move(by)
        local range = math.max(0, (html:GetContentHeight() or 0) - height)
        self.at = math.max(0, math.min(range, self.at + by))
        self:SetVerticalScroll(self.at)
    end
    function scroll:Write(words)
        html:SetText(words)
        html:SetHeight(math.max(10, html:GetContentHeight() or 0))
        self.at = 0
        self:Move(0)
    end
    scroll:SetScript("OnMouseWheel", function(self, delta) self:Move(-delta * 40) end)
    scroll:Hide()
    return scroll
end

local function turn(dir)
    if dir < 0 and (ItemTextGetPage() or 1) > 1 then ItemTextPrevPage()
    elseif dir > 0 and ItemTextHasNextPage() then ItemTextNextPage() end
end

local reading = {
    key = "read", label = "Read",
    prompts = { { key = "LB/RB", label = "Page" }, { key = "LT/RT", label = "Scroll" },
        { key = "B", label = "Close" } },
    build = function(page)
        Shell.img(page, "popup.tga", 8, 70, READ_W - 16, 510, { 1, 0.925, 0.78 }, 1, "BACKGROUND", 1)
        page.sheet = Kit.Sheet(page, 44, -108, READ_W - 82, 436, 14)
        page.html = htmlSheet(page, 44, -108, READ_W - 82, 436)
        local y = READ_H - 46
        page.back = P.button(page, 14, y, 150, 30, "Previous", { size = 12, click = function() turn(-1) end })
        page.on = P.button(page, READ_W - 164, y, 150, 30, "Next",
            { size = 12, main = true, click = function() turn(1) end })
        page.number = P.words(page, 12, P.CREAM, true, "CENTER")
        page.number:SetPoint("CENTER", page, "TOPLEFT", READ_W / 2, -y - 15)
    end,
    refresh = function(page)
        local raw = safeText(ItemTextGetText())
        local rich = raw:upper():find("<HTML", 1, true) ~= nil
        local body = plain(ItemTextGetText())
        local by = ItemTextGetCreator and safeText(ItemTextGetCreator()) or ""
        page.window.sub:SetText(by ~= "" and "from " .. by or "")
        if by ~= "" then body = body .. "\n\n- " .. by end
        page.sheet:SetShown(not rich)
        page.html:SetShown(rich)
        if rich then
            page.html:Write(raw)
        else
            page.sheet:Write({ { "body", body } })
        end
        local at, more = ItemTextGetPage() or 1, ItemTextHasNextPage()
        page.back:SetShown(at > 1)
        page.on:SetShown(more and true or false)
        page.number:SetText((at > 1 or more) and ("Page " .. at) or "")
    end,
    onPage = function(page, dir) (page.html:IsShown() and page.html or page.sheet):Move(dir * 200) end,
    onTab = function(_, dir) turn(dir) end,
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
    taxi = Kit.Window({ name = "MonraTaxiFrame", pages = { places }, alone = true, width = WIDTH, height = HEIGHT,
        dress = Shell.dress("flight", "canvas_wide.tga"), title = function() return "Flight master", "" end })
    book = Kit.Window({ name = "MonraBookFrame", pages = { reading }, alone = true, width = READ_W, height = READ_H,
        dress = Shell.dress("book"),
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
        elseif event == "PLAYER_MONEY" then taxi:Refresh()
        end
    end)
end)
