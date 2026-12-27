-- The pieces of the crafting window's right side: section headings, the materials as tiles and the two profit cards
-- (a vendor, the auction house).
local UI = MonraUI.UI
local Kit = UI.Kit
local tex, text = Kit.Tex, Kit.Text
local GOLD, GOLD_TEXT, TEXT, MUTED, DIM = Kit.GOLD, Kit.GOLD_TEXT, Kit.TEXT, Kit.MUTED, Kit.DIM
local Cards = {}
UI.CraftCards = Cards

local HAVE, SHORT = { 0.45, 0.85, 0.45 }, { 0.85, 0.42, 0.35 }
local TILES = 8 -- the most materials a recipe takes

-- gold words and a thin rule that runs out, lighter than the captions of a whole page
function Cards.Heading(parent, x, y, width, title)
    local head = text(parent, 13, GOLD_TEXT)
    head:SetPoint("TOPLEFT", x, y)
    head:SetText(title)
    local line = tex(parent, "ARTWORK", 0)
    Kit.Fade(line, "HORIZONTAL", GOLD[1], GOLD[2], GOLD[3], 0.55, 0.05)
    line:SetPoint("TOPLEFT", x, y - 18)
    line:SetSize(width, 1)
end

local function makeTile(parent, opts)
    local tile = CreateFrame("Button", nil, parent)
    tile:RegisterForClicks("LeftButtonUp")
    local slot = CreateFrame("Frame", nil, tile)
    slot:SetSize(40, 40)
    slot:SetPoint("TOP")
    local back = tex(slot, "BACKGROUND", 0, 0, 0, 0, 0.55)
    back:SetAllPoints()
    tile.icon = tex(slot, "ARTWORK", 0)
    tile.icon:SetPoint("TOPLEFT", 2, -2)
    tile.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    tile.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    tile.edges = Kit.Lines(slot, 1, 1, 1, 0.2, 2)
    tile.count = text(tile, 13, TEXT, "CENTER")
    tile.count:SetPoint("TOP", 0, -43)
    tile.name = text(tile, 10, MUTED, "CENTER")
    tile.name:SetPoint("TOP", 0, -59)
    tile.name:SetWordWrap(true) -- a long material name takes a second line
    tile.name:SetMaxLines(2)
    local hi = tex(slot, "HIGHLIGHT", 0, GOLD[1], GOLD[2], GOLD[3], 0.2)
    hi:SetAllPoints()
    tile:SetScript("OnClick", function(self) opts.click(self.item) end)
    tile:SetScript("OnEnter", function(self) opts.enter(self, self.item) end)
    tile:SetScript("OnLeave", GameTooltip_Hide)
    return tile
end

local function drawTile(tile, item)
    local enough = item.have >= item.need
    local c = enough and HAVE or SHORT
    tile.icon:SetTexture(item.icon or 134400)
    for _, edge in ipairs(tile.edges) do edge:SetColorTexture(c[1], c[2], c[3], 0.85) end
    tile.count:SetText(item.have .. " / " .. item.need)
    Kit.Color(tile.count, c)
    tile.name:SetText(item.name)
end

-- the materials side by side; :Set(items) with { icon, name, have, need }; opts: click(item), enter(tile, item)
function Cards.Tiles(parent, x, y, width, opts)
    local row = { tiles = {} }
    for i = 1, TILES do row.tiles[i] = makeTile(parent, opts) end
    function row:Set(items)
        local cell = math.floor(width / math.max(5, #items))
        for i, tile in ipairs(self.tiles) do
            local item = items[i]
            tile:SetShown(item ~= nil)
            if item then
                tile.item = item
                tile:SetSize(cell - 4, 84)
                tile:ClearAllPoints()
                tile:SetPoint("TOPLEFT", x + (i - 1) * cell, y)
                tile.name:SetWidth(cell - 4)
                drawTile(tile, item)
            end
        end
    end
    return row
end

-- One way to sell: :Set(title, gain, note, best). gain is a number of copper or nil when it cannot be told.
function Cards.Profit(parent, x, y, width, height)
    local card = CreateFrame("Frame", nil, parent)
    card:SetPoint("TOPLEFT", x, y)
    card:SetSize(width, height)
    local back = tex(card, "BACKGROUND", 3, 0, 0, 0, 0.45)
    back:SetAllPoints()
    local strip = tex(card, "BACKGROUND", 4)
    strip:SetPoint("TOPLEFT", 1, -1)
    strip:SetPoint("TOPRIGHT", -1, -1)
    strip:SetHeight(21)
    local edges = Kit.Lines(card, 1, 1, 1, 1)
    local title = text(card, 11, GOLD_TEXT, "CENTER")
    title:SetPoint("TOP", 0, -6)
    title:SetWidth(width - 8)
    local figure = text(card, 18, TEXT, "CENTER")
    figure:SetPoint("TOP", 0, -31)
    figure:SetWidth(width - 8)
    local note = text(card, 10, MUTED, "CENTER")
    note:SetPoint("BOTTOM", 0, 7)
    note:SetWidth(width - 8)

    function card:Set(words, gain, small, best)
        title:SetText(words)
        note:SetText(small)
        local c, edge, fill = GOLD, 0.28, 0.08
        if best then c, edge, fill = HAVE, 0.85, 0.2 end
        for _, line in ipairs(edges) do line:SetColorTexture(c[1], c[2], c[3], edge) end
        strip:SetColorTexture(c[1], c[2], c[3], fill)
        if not gain then
            figure:SetText("-")
            return Kit.Color(figure, DIM)
        end
        figure:SetText((gain < 0 and "-" or "+") .. Kit.Coins(math.abs(gain)))
        Kit.Color(figure, gain < 0 and SHORT or HAVE)
    end
    return card
end
