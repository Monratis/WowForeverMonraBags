-- MonraBagSystem: the small pictures of the setup guide, drawn in game from the player's own bags in the
-- player's theme and language. A character with almost nothing to show gets sample items instead.
local _, ns = ...

local L = ns.L
local Theme = ns.Theme

local Preview = {}
ns.SetupPreview = Preview

local SIZE, GAP, PAD = 20, 2, 5
local HEADER = 11
local MIN_ITEMS = 8
local TEX_FLAT = "Interface\\Buttons\\WHITE8X8"
local TEX_COIN = "Interface\\AddOns\\MonraBagSystem\\media\\coin.tga"
local ICONS = "Interface\\Icons\\"

-- { icon, quality, category label id, count }
local SAMPLES = {
    { "INV_Sword_39", 3, "cat_weapons_trinkets" }, { "INV_Weapon_Bow_05", 2, "cat_weapons_trinkets" },
    { "INV_Sword_05", 2, "cat_weapons_trinkets" },
    { "INV_Chest_Leather_08", 3, "cat_armor" }, { "INV_Pants_Leather_03", 2, "cat_armor" },
    { "INV_Boots_05", 2, "cat_armor" },
    { "INV_Potion_51", 1, "cat_consumables", 5 }, { "INV_Potion_70", 1, "cat_consumables", 3 },
    { "INV_Misc_Food_11", 1, "cat_consumables", 8 }, { "INV_Drink_07", 1, "cat_consumables", 10 },
    { "INV_Fabric_Linen_01", 1, "cat_trade_goods", 20 }, { "INV_Ore_Copper_01", 1, "cat_trade_goods", 12 },
    { "INV_Misc_Herb_10", 1, "cat_trade_goods", 9 }, { "INV_Misc_Rune_01", 1, "cat_misc" },
    { "INV_Misc_Bone_02", 0, "cat_junk", 2 }, { "INV_Misc_MonsterClaw_03", 0, "cat_junk" },
    { "INV_Misc_Candle_01", 0, "cat_junk", 3 }, { "INV_Misc_Foot_Centaur", 0, "cat_junk" },
}

local function Secret(v)
    return issecretvalue ~= nil and issecretvalue(v)
end

local function SampleItems()
    local items = {}
    for i, s in ipairs(SAMPLES) do
        items[i] = { icon = ICONS .. s[1], quality = s[2], section = L(s[3]), junk = s[3] == "cat_junk",
            count = s[4], order = i, bag = i <= 12 and 0 or 1 }
    end
    return items
end

-- The bags as the preview needs them: items in category order, plus each bag's size.
local function ReadBags()
    local entries, sizes = {}, {}
    local C = C_Container
    for bag = 0, 4 do
        sizes[bag] = (C and C.GetContainerNumSlots and C.GetContainerNumSlots(bag)) or 0
        for slot = 1, sizes[bag] do
            local info = C.GetContainerItemInfo(bag, slot)
            if info and info.itemID and not Secret(info.itemID) then
                local link = info.hyperlink or C.GetContainerItemLink(bag, slot)
                entries[#entries + 1] = { bag = bag, slot = slot, info = info, itemLink = link,
                    pinned = ns.IsItemPinned(link, info.itemID) }
            end
        end
    end
    if #entries < MIN_ITEMS then return nil end

    ns.CategoryManager:ClassifyAll(entries, false)
    local cats = ns.CategoryManager:GetCategories()
    local items = {}
    for i, e in ipairs(entries) do
        local cat = cats[e.categoryIndex or 0]
        local quality, count = e.info.quality, e.info.stackCount
        items[i] = {
            icon = e.info.iconFileID,
            quality = not Secret(quality) and quality or 1,
            count = not Secret(count) and count or 1,
            section = cat and cat.name or L("cat_misc"),
            junk = cat ~= nil and cat.isJunk == true,
            pinned = e.pinned,
            order = (e.categoryIndex or #cats + 1) * 1000 + i,
            bag = e.bag,
        }
    end
    return items, sizes
end

local function Sorted(items)
    table.sort(items, function(a, b) return a.order < b.order end)
    return items
end

-- Everything one round of repaints draws from: read once, shared by all the pictures.
function Preview.Collect()
    local items, sizes = ReadBags()
    local own = items ~= nil
    items = items or SampleItems()
    if not own then sizes = { [0] = 16, [1] = 16 } end
    return { items = Sorted(items), sizes = sizes, own = own }
end

local function Filter(items, test, fallback)
    local out = {}
    for _, item in ipairs(items) do
        if test(item) then out[#out + 1] = item end
    end
    if #out > 0 then return out end
    return fallback and Filter(fallback, test) or out
end

---------------------------------------------------------------------------
-- Drawing: flat textures and font strings only, so the tile underneath still gets the clicks
---------------------------------------------------------------------------
local function NewSlot(f)
    local s = {
        rim = f:CreateTexture(nil, "ARTWORK", nil, 1),
        plate = f:CreateTexture(nil, "ARTWORK", nil, 2),
        icon = f:CreateTexture(nil, "ARTWORK", nil, 3),
        count = f:CreateFontString(nil, "OVERLAY"),
    }
    s.rim:SetTexture(TEX_FLAT)
    s.rim:SetSize(SIZE, SIZE)
    s.plate:SetTexture(TEX_FLAT)
    s.plate:SetPoint("TOPLEFT", s.rim, "TOPLEFT", 1, -1)
    s.plate:SetPoint("BOTTOMRIGHT", s.rim, "BOTTOMRIGHT", -1, 1)
    s.icon:SetPoint("TOPLEFT", s.rim, "TOPLEFT", 1, -1)
    s.icon:SetPoint("BOTTOMRIGHT", s.rim, "BOTTOMRIGHT", -1, 1)
    s.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    Theme.SetFont(s.count, 9, "OUTLINE")
    s.count:SetPoint("BOTTOMRIGHT", s.rim, "BOTTOMRIGHT", 0, 1)
    return s
end

local function ShowSlot(s, shown)
    s.rim:SetShown(shown)
    s.plate:SetShown(shown)
    s.icon:SetShown(shown)
    s.count:SetShown(shown)
end

-- Places one slot (empty without an item); returns false once the picture is full.
local function Put(f, x, y, item)
    if y + SIZE > f.h - 2 then return false end
    f.usedSlots = f.usedSlots + 1
    local s = f.slots[f.usedSlots] or NewSlot(f)
    f.slots[f.usedSlots] = s
    s.rim:ClearAllPoints()
    s.rim:SetPoint("TOPLEFT", f, "TOPLEFT", x, -y)
    ShowSlot(s, true)
    s.plate:SetVertexColor(Theme.Role("field"))
    if item then
        local r, g, b = ns.QualityColor(item.quality)
        s.rim:SetVertexColor(r, g, b, 1)
        s.icon:SetTexture(item.icon)
        s.count:SetText((item.count and item.count > 1) and tostring(item.count) or "")
    else
        local r, g, b = Theme.Role("edge")
        s.rim:SetVertexColor(r, g, b, 0.55)
        s.icon:Hide()
        s.count:SetText("")
    end
    return true
end

local function Header(f, y, text)
    if y + HEADER + SIZE > f.h - 2 then return false end
    f.usedHeaders = f.usedHeaders + 1
    local fs = f.headers[f.usedHeaders]
    if not fs then
        fs = f:CreateFontString(nil, "OVERLAY")
        Theme.SetFont(fs, 9, "")
        f.headers[f.usedHeaders] = fs
    end
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -y)
    fs:SetWidth(f.w - 2 * PAD)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    fs:SetText(text)
    Theme.PaintText(fs, "muted", 1)
    fs:Show()
    return true
end

-- A grid of `items` followed by `empty` free slots, from `y` down; returns the y under it.
local function Grid(f, y, items, empty)
    local cols = math.floor((f.w - 2 * PAD + GAP) / (SIZE + GAP))
    local total = #items + (empty or 0)
    for i = 1, total do
        local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
        if not Put(f, PAD + col * (SIZE + GAP), y + row * (SIZE + GAP), items[i]) then break end
    end
    return y + math.ceil(total / cols) * (SIZE + GAP)
end

local function Section(f, y, title, items, empty)
    if not Header(f, y, title) then return f.h end
    return Grid(f, y + HEADER, items, empty) + 2
end

local function FreeSlots(data)
    local total = 0
    for _, n in pairs(data.sizes) do total = total + n end
    return math.max(0, total - #data.items)
end

local DRAW = {}

function DRAW.all(f, data)
    local y, i = PAD, 1
    local items = data.items
    while i <= #items do
        local title, group = items[i].section, {}
        while items[i] and items[i].section == title do
            group[#group + 1] = items[i]
            i = i + 1
        end
        y = Section(f, y, title, group)
    end
    Grid(f, y, {}, FreeSlots(data))
end

function DRAW.onebag(f, data)
    Grid(f, PAD, data.items, FreeSlots(data))
end

function DRAW.multibag(f, data)
    local y = PAD
    for bag = 0, 4 do
        local size = data.sizes[bag] or 0
        if size > 0 then
            local group = Filter(data.items, function(item) return item.bag == bag end)
            local title = bag == 0 and L("backpack") or L("bag_n", bag)
            y = Section(f, y, title, group, math.max(0, size - #group))
        end
    end
end

function DRAW.junk(f, data)
    if not f.coin then
        f.coinGlow = f:CreateTexture(nil, "ARTWORK", nil, 1)
        f.coinGlow:SetTexture(TEX_FLAT)
        f.coinGlow:SetSize(20, 20)
        f.coinGlow:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, -PAD)
        f.coin = f:CreateTexture(nil, "OVERLAY")
        f.coin:SetTexture(TEX_COIN)
        f.coin:SetSize(16, 16)
        f.coin:SetPoint("CENTER", f.coinGlow, "CENTER")
    end
    local r, g, b = Theme.Accent()
    f.coinGlow:SetVertexColor(r, g, b, 0.35)
    local junk = Filter(data.items, function(item) return item.junk end, SampleItems())
    local y = Section(f, PAD + 24, L("cat_junk"), junk)
    Grid(f, y, {}, 18)
end

function DRAW.pin(f, data)
    local pins = Filter(data.items, function(item) return item.pinned end)
    if #pins == 0 then
        for i = #data.items, 1, -1 do
            if not data.items[i].junk then pins[#pins + 1] = data.items[i] end
            if #pins == 4 then break end
        end
    end
    local y = Section(f, PAD, L("cat_pinned"), pins, 1)
    local rest = Filter(data.items, function(item) return not item.junk end)
    Section(f, y, rest[1] and rest[1].section or L("cat_misc"), rest)
end

-- The saved bank when there is one; otherwise the bag items stand in for it.
local function BankItems()
    local snap = ns.db and ns.db.bankSnapshot
    local out = {}
    for _, tab in ipairs(snap and snap.tabs or {}) do
        for _, item in pairs(tab.items or {}) do
            if item.iconFileID then
                out[#out + 1] = { icon = item.iconFileID, quality = item.quality or 1, count = item.stackCount }
            end
        end
    end
    return out
end

function DRAW.bank(f, data)
    local items = BankItems()
    if #items == 0 then items = data.items end
    Section(f, PAD, L("bank_snapshot"), items, 9)
end

-- A picture of `w` x `h`; `kind` is a key of DRAW. Call Render with Collect's answer to (re)draw it.
function Preview.New(parent, kind, w, h)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(w, h)
    f.w, f.h = w, h
    f.slots, f.headers = {}, {}
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(f)
    function f:Render(data)
        Theme.Paint(bg, "bg", 1)
        for _, s in ipairs(self.slots) do ShowSlot(s, false) end
        for _, fs in ipairs(self.headers) do fs:Hide() end
        self.usedSlots, self.usedHeaders = 0, 0
        DRAW[kind](self, data)
    end
    return f
end
