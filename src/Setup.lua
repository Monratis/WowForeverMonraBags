-- MonraBagSystem: first-time setup guide. Shown once to new players a few seconds after their first login;
-- each step pairs a picture of what it changes with choices that are written to the saved settings and applied
-- at once to the real bag window, which opens beside the guide. Nothing is held back until "Finish": Back, Next,
-- Skip and the close button all keep what was chosen. Reopen any time with /mbs setup or the button in /mbs.
local _, ns = ...

local L = ns.L
local Theme = ns.Theme
local Data = ns.Data
local Dialog = ns.Dialog

local Setup = {}
ns.Setup = Setup

local FRAME_NAME = "MonraBagSetup"
local W = 640
local PAD = 28
local INNER_W = W - 2 * PAD
local TOP = 104
local FOOT = 62
local MIN_HEIGHT = TOP + 300 + FOOT
local ROW = 24
local LOGIN_DELAY = 4
local FADE_SECONDS = 0.16
local LOGO = "Interface\\AddOns\\MonraBagSystem\\icon.tga"
local TEX_YES = "Interface\\RaidFrame\\ReadyCheck-Ready"
local TEX_NO = "Interface\\RaidFrame\\ReadyCheck-NotReady"
local TEX_RING = "Interface\\Common\\GoldRing"
local TEX_ROUND = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local TEX_FLAT = "Interface\\Buttons\\WHITE8X8"
local CRESTS = {
    Horde = { file = "Interface\\FriendsFrame\\PlusManz-Horde", l = 17 / 128, r = 115 / 128, t = 1 / 128, b = 126 / 128 },
    Alliance = { file = "Interface\\FriendsFrame\\PlusManz-Alliance", l = 13 / 128, r = 113 / 128, t = 1 / 128, b = 126 / 128 },
}

local _win, _step
local _leaving = false

local function Set(key, value)
    if not ns.db then return end
    ns.db[key] = value
    if ns.Panel and ns.Panel.RefreshAllUI then ns.Panel.RefreshAllUI() end
end

local function Repaint(p)
    for _, paint in ipairs(p.paints) do paint() end
end

local function Para(p, text, size, role, gap)
    local fs = Dialog.Text(p, size, role)
    fs:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, p.y)
    fs:SetWidth(INNER_W)
    fs:SetWordWrap(true)
    fs:SetText(text)
    p.y = p.y - math.ceil(fs:GetStringHeight() or 12) - (gap or 10)
    return fs
end

local function Icon(parent, path, size)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetSize(size, size)
    t:SetTexture(path)
    if type(path) == "string" and path:find("^Interface\\Icons\\") then
        t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    return t
end

-- Switches bound to settings, laid out in columns; labels and tooltips are the /mbs ones.
-- defs: { key, labelId, tipId [, on, off] }; a def with `on`/`off` drives a multi-choice setting as a switch
-- (on counts as long as the setting is not `off`).
local function Checks(p, defs, cols, width)
    cols = cols or 2
    local gap = 14
    local cw = math.floor(((width or INNER_W) - (cols - 1) * gap) / cols)
    local startY = p.y
    for i, d in ipairs(defs) do
        local key, onValue, offValue = d[1], d[4], d[5]
        local c = Dialog.Check(p, L(d[2]), d[3] and L(d[3]) or nil,
            function()
                if onValue == nil then return Data.GetSetting(key) == true end
                return Data.GetSetting(key) ~= offValue
            end,
            function(on)
                if onValue == nil then Set(key, on) else Set(key, on and onValue or offValue) end
                Repaint(p)
            end)
        c:SetWidth(cw)
        local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
        c:SetPoint("TOPLEFT", p, "TOPLEFT", PAD + col * (cw + gap), startY - row * ROW)
        p.paints[#p.paints + 1] = function() c:Sync() end
    end
    p.y = startY - math.ceil(#defs / cols) * ROW - 6
end

-- A chosen mark in the corner of a tile: the game's own green check, popping in with the choice.
local function ChosenBadge(tile)
    local badge = tile:CreateTexture(nil, "OVERLAY", nil, 5)
    badge:SetSize(20, 20)
    badge:SetPoint("TOPRIGHT", tile, "TOPRIGHT", -6, -6)
    badge:SetTexture(TEX_YES)
    badge:Hide()
    return badge
end

---------------------------------------------------------------------------
-- Miniature windows: the theme and layout previews draw the real look from the theme tables
---------------------------------------------------------------------------

-- The theme's window texture over its background, the same recipe as the real windows (Theme.lua):
-- grey textures take the background's hue unless the theme keeps the texture's own warm colors.
local function PaintBackdrop(tex, themeDef)
    local def = ns.BACKDROPS[themeDef.backdrop]
    local strength = ns.TEXTURE_STRENGTH
    tex:SetTexture(def.file, "REPEAT", "REPEAT")
    tex:SetHorizTile(true)
    tex:SetVertTile(true)
    local r, g, b = 1, 1, 1
    if themeDef.warmBackdrop then
        tex:SetDesaturated(false)
        if def.warm then r, g, b = ns.BACKDROP_WARM[1], ns.BACKDROP_WARM[2], ns.BACKDROP_WARM[3] end
    else
        tex:SetDesaturated(true)
        local top = math.max(themeDef.bg[1], themeDef.bg[2], themeDef.bg[3], 0.001)
        r = 0.4 + 0.6 * themeDef.bg[1] / top
        g = 0.4 + 0.6 * themeDef.bg[2] / top
        b = 0.4 + 0.6 * themeDef.bg[3] / top
    end
    tex:SetVertexColor(r, g, b, strength * (def.gain or 1) * (themeDef.textureGain or 1) * 0.92)
end

-- A flat colored rectangle; `color` is an { r, g, b } table.
local function Rect(parent, layer, sub, color, alpha)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(TEX_FLAT)
    t:SetVertexColor(color[1], color[2], color[3], alpha or 1)
    return t
end

-- One sample slot: a 1px rim round a dark plate, optionally holding an item icon.
local function MockSlot(parent, x, y, size, themeDef, icon, quality)
    local rim = Rect(parent, "ARTWORK", 1, themeDef.edge, 0.55)
    rim:SetSize(size, size)
    rim:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    local plate = Rect(parent, "ARTWORK", 2, themeDef.field, 1)
    plate:SetPoint("TOPLEFT", rim, "TOPLEFT", 1, -1)
    plate:SetPoint("BOTTOMRIGHT", rim, "BOTTOMRIGHT", -1, 1)
    if icon then
        local ico = parent:CreateTexture(nil, "ARTWORK", nil, 3)
        ico:SetPoint("TOPLEFT", rim, "TOPLEFT", 2, -2)
        ico:SetPoint("BOTTOMRIGHT", rim, "BOTTOMRIGHT", -2, 2)
        ico:SetTexture(icon)
        ico:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local r, g, b = ns.QualityColor(quality or 1)
        rim:SetVertexColor(r, g, b, 1)
    end
    return rim
end

local MOCK_ICONS = {
    { "Interface\\Icons\\INV_Sword_39", 4 }, { "Interface\\Icons\\INV_Chest_Plate06", 3 },
    { "Interface\\Icons\\INV_Potion_51", 2 }, { "Interface\\Icons\\INV_Jewelry_Ring_03", 3 },
    { "Interface\\Icons\\INV_Misc_Gem_Ruby_02", 4 }, { "Interface\\Icons\\INV_Fabric_Linen_01", 1 },
}

-- The faction crest in its ring on the window's top-left corner, as the real windows wear it.
local function MockCrest(parent, themeDef)
    local d = 30
    local crest = CreateFrame("Frame", nil, parent)
    crest:SetSize(d, d)
    crest:SetPoint("CENTER", parent, "TOPLEFT", 14, 1)
    crest:SetFrameLevel(parent:GetFrameLevel() + 6)
    local halo = crest:CreateTexture(nil, "BACKGROUND")
    halo:SetPoint("TOPLEFT", crest, "TOPLEFT", -2, 2)
    halo:SetPoint("BOTTOMRIGHT", crest, "BOTTOMRIGHT", 2, -2)
    halo:SetTexture(TEX_ROUND)
    halo:SetVertexColor(0, 0, 0, 0.6)
    local plate = crest:CreateTexture(nil, "BORDER")
    plate:SetPoint("TOPLEFT", crest, "TOPLEFT", 3, -3)
    plate:SetPoint("BOTTOMRIGHT", crest, "BOTTOMRIGHT", -3, 3)
    plate:SetTexture(TEX_ROUND)
    plate:SetVertexColor(0.02, 0.02, 0.02, 1)
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    local art = CRESTS[faction] or CRESTS.Alliance
    local icon = crest:CreateTexture(nil, "ARTWORK")
    icon:SetSize(d * 0.62, d * 0.62)
    icon:SetPoint("CENTER")
    icon:SetTexture(art.file)
    icon:SetTexCoord(art.l, art.r, art.t, art.b)
    local ring = crest:CreateTexture(nil, "OVERLAY")
    ring:SetAllPoints()
    ring:SetTexture(TEX_RING)
    if themeDef.metal then
        ring:SetDesaturated(true)
        ring:SetVertexColor(themeDef.metal[1], themeDef.metal[2], themeDef.metal[3], 1)
    end
    return crest
end

-- A small bag window in theme `id`: background and texture, header bar with crest and title, icon
-- sidebar, a grid of slots holding sample items, and a footer bar.
local function MockWindow(parent, id, w, h)
    local def = ns.THEMES[id]
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(w, h)
    local bg = Rect(f, "BACKGROUND", -8, def.bg, 0.96)
    bg:SetAllPoints(f)
    local back = f:CreateTexture(nil, "BACKGROUND", nil, -7)
    back:SetAllPoints(f)
    PaintBackdrop(back, def)
    local rim = Rect(f, "OVERLAY", 6, def.border, 0.9)
    rim:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    rim:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    rim:SetHeight(1)
    local rimB = Rect(f, "OVERLAY", 6, def.border, 0.9)
    rimB:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
    rimB:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    rimB:SetHeight(1)

    local barA = def.barAlpha or 1
    local bar = Rect(f, "ARTWORK", 0, def.bar, 0.96 * barA)
    bar:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    bar:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    bar:SetHeight(24)
    local underline = Rect(f, "ARTWORK", 1, def.accent, 0.9)
    underline:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, 0)
    underline:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", 0, 0)
    underline:SetHeight(1)
    local title = f:CreateFontString(nil, "OVERLAY")
    Theme.SetTitleFont(title, 12)
    title:SetPoint("CENTER", bar, "CENTER", 6, 0)
    title:SetText(L("inventory"))
    title:SetTextColor(def.text[1], def.text[2], def.text[3], 1)

    local sidebar = Rect(f, "ARTWORK", 0, def.bar, 0.9 * barA)
    sidebar:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -1)
    sidebar:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 18)
    sidebar:SetWidth(24)
    for i = 1, 4 do
        local pip = Rect(f, "ARTWORK", 2, i == 1 and def.accent or def.edge2, i == 1 and 1 or 0.7)
        pip:SetSize(10, 10)
        pip:SetPoint("TOP", sidebar, "TOP", 0, -8 - (i - 1) * 18)
    end

    local footer = Rect(f, "ARTWORK", 0, def.bar, 0.96 * barA)
    footer:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
    footer:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    footer:SetHeight(18)
    local coin = Rect(f, "OVERLAY", 1, { 1, 0.82, 0.30 }, 1)
    coin:SetSize(7, 7)
    coin:SetPoint("LEFT", footer, "LEFT", 32, 0)
    local money = Rect(f, "OVERLAY", 1, def.muted, 0.8)
    money:SetSize(34, 3)
    money:SetPoint("LEFT", coin, "RIGHT", 4, 0)
    local count = Rect(f, "OVERLAY", 1, def.dim, 0.9)
    count:SetSize(24, 3)
    count:SetPoint("RIGHT", footer, "RIGHT", -10, 0)

    local size, gap = 22, 3
    local cols = math.floor((w - 24 - 20) / (size + gap))
    local rows = math.floor((h - 24 - 18 - 14) / (size + gap))
    local x0 = 24 + 10
    for i = 0, cols * rows - 1 do
        local col, row = i % cols, math.floor(i / cols)
        -- A sparse scatter of items over empty slots reads as a real bag.
        local item = (i * 7 + 3) % 5 <= 1 and MOCK_ICONS[(i * 5) % #MOCK_ICONS + 1] or nil
        MockSlot(f, x0 + col * (size + gap), -(24 + 9 + row * (size + gap)), size, def, item and item[1], item and item[2])
    end
    MockCrest(f, def)
    return f
end

-- Theme tiles built from ns.THEME_ORDER, so a theme added there appears here without any change.
local function BuildThemeTiles(p)
    local order = ns.THEME_ORDER
    local gap = 14
    local tw = math.floor((INNER_W - (#order - 1) * gap) / #order)
    local mh, th = 168, 168 + 70
    local tiles = {}
    for i, id in ipairs(order) do
        local t = Dialog.Tile(p, tw, th, function()
            Theme.SetTheme(id)
            if ns.Panel and ns.Panel.RefreshAllUI then ns.Panel.RefreshAllUI() end
            Repaint(p)
        end)
        t:SetPoint("TOPLEFT", p, "TOPLEFT", PAD + (i - 1) * (tw + gap), p.y)
        local mock = MockWindow(t, id, tw - 16, mh)
        mock:SetPoint("TOP", t, "TOP", 0, -14)
        mock:SetFrameLevel(t:GetFrameLevel() + 1)
        local name = Dialog.Text(t, 14, "text")
        name:SetPoint("BOTTOMLEFT", t, "BOTTOMLEFT", 14, 28)
        name:SetText(L("theme_" .. id))
        local swatchX = 14
        for _, role in ipairs({ "bg", "bar", "edge2", "accent" }) do
            local sw = Rect(t, "ARTWORK", 1, ns.THEMES[id][role], 1)
            sw:SetSize(14, 6)
            sw:SetPoint("BOTTOMLEFT", t, "BOTTOMLEFT", swatchX, 14)
            swatchX = swatchX + 16
        end
        t.badge = ChosenBadge(t)
        t.badge:ClearAllPoints()
        t.badge:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", -10, 10)
        t.badge:SetSize(22, 22)
        tiles[id] = t
    end
    p.paints[#p.paints + 1] = function()
        local theme = Data.GetSetting("theme")
        for id, t in pairs(tiles) do
            t:SetChosen(id == theme)
            t.badge:SetShown(id == theme)
        end
    end
    p.y = p.y - th - 16
end

---------------------------------------------------------------------------
-- Layout drawings: tiny bag windows laid out the way each view lays out the bag
---------------------------------------------------------------------------
local DRAW_W, DRAW_H = 100, 96

local function ViewFrame(tile)
    local d = tile:CreateTexture(nil, "ARTWORK", nil, 0)
    d:SetPoint("TOPLEFT", tile, "TOPLEFT", 8, -8)
    d:SetSize(tile:GetWidth() - 16, DRAW_H)
    Theme.Paint(d, "bg", 0.9)
    local bar = tile:CreateTexture(nil, "ARTWORK", nil, 1)
    bar:SetPoint("TOPLEFT", d, "TOPLEFT", 0, 0)
    bar:SetPoint("TOPRIGHT", d, "TOPRIGHT", 0, 0)
    bar:SetHeight(8)
    Theme.Paint(bar, "bar", 1)
    return d
end

local function MiniSlots(parent, anchor, x, y, count, cols, size, alpha)
    for i = 1, count do
        local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
        local t = parent:CreateTexture(nil, "ARTWORK", nil, 2)
        t:SetSize(size, size)
        t:SetPoint("TOPLEFT", anchor, "TOPLEFT", x + col * (size + 2), y - row * (size + 2))
        Theme.Paint(t, "edge2", alpha or 0.9)
    end
    return y - math.ceil(count / cols) * (size + 2)
end

local function MiniCaption(parent, anchor, x, y, w)
    local t = parent:CreateTexture(nil, "ARTWORK", nil, 2)
    t:SetSize(w, 2)
    t:SetPoint("TOPLEFT", anchor, "TOPLEFT", x, y - 2)
    t:SetTexture(TEX_FLAT)
    parent.caps = parent.caps or {}
    parent.caps[#parent.caps + 1] = t
    return y - 7
end

local VIEW_DRAWINGS = {
    all = function(t, a)
        local y = MiniCaption(t, a, 7, -14, 30)
        y = MiniSlots(t, a, 7, y, 5, 8, 8)
        y = MiniCaption(t, a, 7, y - 3, 24)
        y = MiniSlots(t, a, 7, y, 11, 8, 8)
        MiniSlots(t, a, 7, y - 3, 8, 8, 8, 0.35)
    end,
    onebag = function(t, a)
        local y = MiniSlots(t, a, 7, -14, 24, 8, 8)
        y = MiniCaption(t, a, 7, y - 3, 26)
        MiniSlots(t, a, 7, y, 6, 8, 8, 0.55)
    end,
    plain = function(t, a)
        MiniSlots(t, a, 7, -14, 40, 8, 8)
    end,
    multibag = function(t, a)
        local y = MiniCaption(t, a, 7, -14, 20)
        y = MiniSlots(t, a, 7, y, 8, 8, 8)
        y = MiniCaption(t, a, 7, y - 3, 26)
        y = MiniSlots(t, a, 7, y, 8, 8, 8)
        y = MiniCaption(t, a, 7, y - 3, 22)
        MiniSlots(t, a, 7, y, 6, 8, 8)
    end,
}

local VIEWS = {
    { id = "all", view = Data.VIEW_ALL, plain = false, label = "all_items", sub = "su_view_all_sub" },
    { id = "onebag", view = Data.VIEW_ONEBAG, plain = false, label = "onebag", sub = "su_view_onebag_sub" },
    { id = "plain", view = Data.VIEW_ONEBAG, plain = true, label = "view_plain", sub = "su_view_plain_sub" },
    { id = "multibag", view = Data.VIEW_MULTIBAG, plain = false, label = "multibag", sub = "su_view_multi_sub" },
}

local function ChosenView()
    local view = Data.GetSetting("defaultBagView") or Data.VIEW_ALL
    if view == Data.VIEW_ONEBAG and Data.GetSetting("oneBagPlain") == true then return "plain" end
    return view
end

---------------------------------------------------------------------------
-- The pages
---------------------------------------------------------------------------
local Pages = {}

function Pages.welcome(p)
    local hero = Dialog.Card(p, INNER_W, 74)
    hero:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, p.y)
    local logo = Icon(hero, LOGO, 52)
    logo:SetPoint("LEFT", hero, "LEFT", 14, 0)
    local title = hero:CreateFontString(nil, "OVERLAY")
    Theme.SetTitleFont(title, 22)
    Theme.PaintText(title, "text", 1)
    title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 14, -4)
    title:SetText(L("addon_name"))
    local note = Dialog.Text(hero, 11, "muted")
    note:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -5)
    note:SetPoint("RIGHT", hero, "RIGHT", -14, 0)
    note:SetText(L("su_welcome_note"))
    p.y = p.y - 88

    local cards = {
        { icon = "Interface\\Icons\\INV_Misc_Bag_08", title = "su_card_all", sub = "su_card_all_sub" },
        { icon = "Interface\\Icons\\INV_Misc_Coin_01", title = "su_card_junk", sub = "su_card_junk_sub" },
        { icon = "Interface\\Icons\\INV_Box_02", title = "su_card_bank", sub = "su_card_bank_sub" },
    }
    local gap = 12
    local cw = math.floor((INNER_W - 2 * gap) / 3)
    local ch = 140
    for i, c in ipairs(cards) do
        local card = Dialog.Card(p, cw, ch)
        card:SetPoint("TOPLEFT", p, "TOPLEFT", PAD + (i - 1) * (cw + gap), p.y)
        local plate = Dialog.ItemIcon(card, 38)
        plate:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -12)
        plate:SetItem(c.icon, 3, nil)
        local head = Dialog.Text(card, 13, "text")
        head:SetPoint("LEFT", plate, "RIGHT", 10, 0)
        head:SetPoint("RIGHT", card, "RIGHT", -8, 0)
        head:SetText(L(c.title))
        local sub = Dialog.Text(card, 11, "muted")
        sub:SetPoint("TOPLEFT", plate, "BOTTOMLEFT", 0, -12)
        sub:SetWidth(cw - 24)
        sub:SetWordWrap(true)
        sub:SetText(L(c.sub))
    end
    p.y = p.y - ch - 12

    local live = Dialog.Text(p, 11, "muted")
    live:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, p.y)
    live:SetWidth(INNER_W)
    live:SetJustifyH("CENTER")
    live:SetText(L("su_live_note"))
    p.y = p.y - 16
end

function Pages.theme(p)
    BuildThemeTiles(p)
end

function Pages.layout(p)
    local gap = 12
    local tw = math.floor((INNER_W - 3 * gap) / 4)
    local th = 184
    local tiles = {}
    for i, v in ipairs(VIEWS) do
        local t = Dialog.Tile(p, tw, th, function()
            if ns.db then ns.db.oneBagPlain = v.plain end
            Set("defaultBagView", v.view)
            if ns.BagWindow and ns.BagWindow.SetView then ns.BagWindow.SetView(v.view) end
            Repaint(p)
        end)
        t:SetPoint("TOPLEFT", p, "TOPLEFT", PAD + (i - 1) * (tw + gap), p.y)
        local frame = ViewFrame(t)
        VIEW_DRAWINGS[v.id](t, frame)
        local label = Dialog.Text(t, 13, "text")
        label:SetPoint("TOPLEFT", t, "TOPLEFT", 10, -112)
        label:SetText(L(v.label))
        local sub = Dialog.Text(t, 10, "muted")
        sub:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -4)
        sub:SetWidth(tw - 18)
        sub:SetWordWrap(true)
        sub:SetText(L(v.sub))
        t.badge = ChosenBadge(t)
        tiles[v.id] = t
    end
    p.paints[#p.paints + 1] = function()
        local chosen = ChosenView()
        local ar, ag, ab = Theme.Accent()
        for id, t in pairs(tiles) do
            t:SetChosen(id == chosen)
            t.badge:SetShown(id == chosen)
            for _, cap in ipairs(t.caps or {}) do cap:SetVertexColor(ar, ag, ab, 0.9) end
        end
    end
    p.y = p.y - th - 16
end

-- Merchant chores, opening the bags on their own, and a small picture of the full-bag prompt.
function Pages.vendor(p)
    local card = Dialog.Card(p, INNER_W, 72)
    card:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, p.y)
    local s = Dialog.ItemIcon(card, 42)
    s:SetPoint("LEFT", card, "LEFT", 14, 0)
    s:SetItem("Interface\\Icons\\INV_Misc_Bone_02", 0, 1)
    local head = Dialog.Text(card, 13, "text")
    head:SetPoint("TOPLEFT", s, "TOPRIGHT", 12, -2)
    head:SetText(L("fb_title"))
    local sub = Dialog.Text(card, 11, "muted")
    sub:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -4)
    sub:SetWidth(INNER_W - 190)
    sub:SetWordWrap(true)
    sub:SetText(L("su_full_note"))
    local no = Icon(card, TEX_NO, 28)
    no:SetPoint("RIGHT", card, "RIGHT", -16, 0)
    local yes = Icon(card, TEX_YES, 28)
    yes:SetPoint("RIGHT", no, "LEFT", -10, 0)
    p.y = p.y - 72 - 16
    Checks(p, {
        { "autoSellJunk", "auto_sell_junk", "auto_sell_junk_tip" },
        { "autoRepair", "auto_repair", "auto_repair_tip" },
        { "autoOpen", "auto_open", "auto_open_tip", "common", "off" },
    })
end

-- Companion addons: whether each is detected, what it adds here, and a link to its page.
local CURSE = "https://www.curseforge.com/wow/addons/"
local COMPANIONS = {
    { name = "Quest Tracker Pro", folder = "QuestTrackerPro", url = CURSE .. "qtp", sub = "su_comp_qtp",
        icon = "Interface\\GossipFrame\\AvailableQuestIcon", has = function(c) return c.HasQTP() end },
    { name = "Who Won That", folder = "WhoWonThat", url = CURSE .. "who-won-that", sub = "su_comp_wwt",
        icon = "Interface\\Icons\\INV_Misc_Dice_02", has = function(c) return c.HasWWT() end },
}
local COMP_H = 74

-- The game cannot open a browser, so a link opens a box with the address selected for Ctrl+C.
local function ShowLink(name, url)
    if not (StaticPopupDialogs and StaticPopup_Show) then return end
    local function EditBoxOf(dialog)
        return dialog.editBox or (dialog.GetEditBox and dialog:GetEditBox())
    end
    local function Fill(dialog)
        local box = EditBoxOf(dialog)
        if not box then return end
        box:SetText(url)
        box:HighlightText()
        box:SetFocus()
    end
    StaticPopupDialogs["MONRABAGSYSTEM_LINK"] = StaticPopupDialogs["MONRABAGSYSTEM_LINK"] or {
        text = "%s\n\n" .. L("su_comp_copy"),
        button1 = _G.CLOSE or _G.OKAY or "Close",
        hasEditBox = 1, editBoxWidth = 340, timeout = 0, whileDead = 1, hideOnEscape = 1,
        OnShow = function(self) self.mbsFill(self) end,
        EditBoxOnTextChanged = function(box)
            local parent = box:GetParent()
            if parent.mbsUrl and box:GetText() ~= parent.mbsUrl then parent.mbsFill(parent) end
        end,
        EditBoxOnEnterPressed = function(box) box:GetParent():Hide() end,
        EditBoxOnEscapePressed = function(box) box:GetParent():Hide() end,
    }
    local dialog = StaticPopup_Show("MONRABAGSYSTEM_LINK", name)
    if not dialog then return end
    dialog.mbsUrl, dialog.mbsFill = url, Fill
    Fill(dialog)
end

Setup.ShowLink = ShowLink

local function CompanionIcon(c)
    local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    if getMeta then
        local ok, icon = pcall(getMeta, c.folder, "IconTexture")
        if ok and type(icon) == "string" and icon ~= "" then return icon end
    end
    return c.icon
end

local function CompanionCards(p)
    local head = Dialog.Text(p, 13, "text")
    head:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, p.y)
    head:SetText(L("su_comp_title"))
    p.y = p.y - 24
    for _, c in ipairs(COMPANIONS) do
        local card = Dialog.Card(p, INNER_W, COMP_H)
        card:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, p.y)
        local icon = Icon(card, CompanionIcon(c), 34)
        icon:SetPoint("LEFT", card, "LEFT", 14, 0)
        local button = Dialog.Button(card, "CurseForge", 104, function() ShowLink(c.name, c.url) end)
        button:SetPoint("RIGHT", card, "RIGHT", -12, 0)
        local name = Dialog.Text(card, 13, "text")
        name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 12, 2)
        name:SetText(c.name)
        local status = Dialog.Text(card, 11, "muted")
        status:SetPoint("LEFT", name, "RIGHT", 10, 0)
        local sub = Dialog.Text(card, 11, "muted")
        sub:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -4)
        sub:SetWidth(INNER_W - 34 - 14 - 12 - 104 - 28)
        sub:SetWordWrap(true)
        sub:SetText(L(c.sub))
        p.paints[#p.paints + 1] = function()
            local companions = ns.Companions
            local found = companions ~= nil and c.has(companions) == true
            status:SetText(L(found and "su_comp_on" or "su_comp_off"))
            if found then
                status:SetTextColor(0.35, 0.85, 0.45, 1)
            else
                Theme.PaintText(status, "muted", 1)
            end
        end
        p.y = p.y - COMP_H - 8
    end
end

function Pages.done(p)
    local shortcuts = {
        { icon = "Interface\\Icons\\INV_Misc_Bag_08", title = "/mbs", sub = "su_done_bags" },
        { icon = "Interface\\Icons\\INV_Misc_Gear_01", title = "/mbs options", sub = "su_done_options" },
        { icon = "Interface\\Icons\\INV_Box_02", title = "/mbs bank", sub = "su_done_bank" },
        { icon = "Interface\\Icons\\INV_Misc_Coin_01", title = "su_done_junk_title", sub = "su_done_junk" },
        { icon = "Interface\\Icons\\INV_Misc_Note_01", title = "su_done_pin_title", sub = "su_done_pin" },
        { icon = "Interface\\Icons\\INV_Misc_Book_09", title = "/mbs setup", sub = "su_done_setup" },
    }
    local gap = 12
    local cw = math.floor((INNER_W - gap) / 2)
    local ch = 78
    local startY = p.y
    for i, s in ipairs(shortcuts) do
        local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
        local c = Dialog.Card(p, cw, ch)
        c:SetPoint("TOPLEFT", p, "TOPLEFT", PAD + col * (cw + gap), startY - row * (ch + gap))
        local plate = Dialog.ItemIcon(c, 36)
        plate:SetPoint("LEFT", c, "LEFT", 12, 0)
        plate:SetItem(s.icon, 3, nil)
        local title = Dialog.Text(c, 13, "text")
        title:SetPoint("TOPLEFT", c, "TOPLEFT", 60, -14)
        title:SetText(s.title:sub(1, 1) == "/" and s.title or L(s.title))
        local r, g, b = Theme.Accent()
        title:SetTextColor(r, g, b, 1)
        p.paints[#p.paints + 1] = function()
            local ar, ag, ab = Theme.Accent()
            title:SetTextColor(ar, ag, ab, 1)
        end
        local sub = Dialog.Text(c, 11, "muted")
        sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
        sub:SetWidth(cw - 68)
        sub:SetWordWrap(true)
        sub:SetText(L(s.sub))
    end
    p.y = startY - 3 * (ch + gap) - 4
    CompanionCards(p)
end

-- page, title, one-line intro
local STEPS = {
    { "welcome", "su_welcome_title", "su_welcome_intro" },
    { "theme", "theme", "su_theme_intro" },
    { "layout", "su_layout_title", "su_layout_intro" },
    { "vendor", "su_vendor_title", "su_vendor_intro" },
    { "done", "su_done_title", "su_done_intro" },
}

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local NODE, NODE_NOW = 12, 18
local RAIL_Y = -56
local RAIL_SPAN = 400

-- A progress rail: one node per step joined by a line that fills with the accent up to the step shown.
local function MakeRail(f)
    local first = -RAIL_SPAN / 2
    local spacing = RAIL_SPAN / (#STEPS - 1)
    local line = f:CreateTexture(nil, "ARTWORK")
    line:SetHeight(2)
    line:SetPoint("LEFT", f, "TOP", first, RAIL_Y)
    line:SetPoint("RIGHT", f, "TOP", first + RAIL_SPAN, RAIL_Y)
    Theme.Paint(line, "sep", 1)
    f.railFill = f:CreateTexture(nil, "ARTWORK", nil, 1)
    f.railFill:SetHeight(2)
    f.railFill:SetPoint("LEFT", line, "LEFT", 0, 0)
    f.railFill:SetTexture(TEX_FLAT)
    f.nodes = {}
    for i, s in ipairs(STEPS) do
        local n = CreateFrame("Button", nil, f)
        n:SetSize(NODE_NOW + 8, NODE_NOW + 8)
        n:SetFrameLevel(f:GetFrameLevel() + 5)
        n:SetPoint("CENTER", f, "TOP", first + (i - 1) * spacing, RAIL_Y)
        n.under = n:CreateTexture(nil, "BACKGROUND")
        n.under:SetPoint("CENTER")
        Theme.Paint(n.under, "bg", 1)
        n.box = n:CreateTexture(nil, "ARTWORK")
        n.box:SetPoint("CENTER")
        n.box:SetTexture(TEX_FLAT)
        n.core = n:CreateTexture(nil, "OVERLAY")
        n.core:SetPoint("CENTER")
        n.core:SetTexture(TEX_FLAT)
        n:SetScript("OnClick", function() f:Go(i) end)
        n:SetScript("OnEnter", function(self) ns.ShowWidgetTooltip(self, L(s[2])) end)
        n:SetScript("OnLeave", ns.HideWidgetTooltip)
        f.nodes[i] = n
    end
    f.railSpacing, f.railFirst = spacing, first
end

local function PaintRail(f)
    local ar, ag, ab = Theme.Accent()
    f.railFill:SetVertexColor(ar, ag, ab, 1)
    f.railFill:SetWidth(math.max(0.01, (_step - 1) * f.railSpacing))
    local er, eg, eb = Theme.Role("edge2")
    local br, bg, bb = Theme.Role("bg")
    for i, n in ipairs(f.nodes) do
        local now = i == _step
        local size = now and NODE_NOW or NODE
        n.under:SetSize(NODE_NOW + 4, NODE_NOW + 4)
        n.under:SetVertexColor(br, bg, bb, 1)
        n.box:SetSize(size, size)
        if i <= _step then
            n.box:SetVertexColor(ar, ag, ab, 1)
        else
            n.box:SetVertexColor(er, eg, eb, 0.9)
        end
        -- Done and future nodes are solid; the current one is a ring round a dark core.
        n.core:SetSize(size - 4, size - 4)
        n.core:SetVertexColor(br, bg, bb, now and 1 or (i < _step and 0 or 1))
        n.core:SetShown(now or i > _step)
    end
end

-- A new page eases in; the one short fade is the only motion in the guide.
local function FadeIn(f, page)
    local t = 0
    page:SetAlpha(0)
    f:SetScript("OnUpdate", function(self, elapsed)
        t = t + (elapsed or 0)
        local k = math.min(1, t / FADE_SECONDS)
        page:SetAlpha(1 - (1 - k) * (1 - k))
        if k >= 1 then self:SetScript("OnUpdate", nil) end
    end)
end

local function MakePage(f, s)
    local p = CreateFrame("Frame", nil, f)
    p:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -TOP)
    p:SetSize(W, 10)
    p.paints, p.y = {}, 0
    local title = Para(p, L(s[2]), 20, "text", 4)
    Theme.SetTitleFont(title, 20)
    title:SetJustifyH("CENTER")
    Para(p, L(s[3]), 11, "muted", 16):SetJustifyH("CENTER")
    Pages[s[1]](p)
    p:SetHeight(-p.y)
    p:Hide()
    return p
end

local function Build()
    local f = Dialog.NewWindow(FRAME_NAME, W, 400, L("addon_name") .. " - " .. L("setup_title"))
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)

    f.count = Dialog.Text(f, 11, "muted")
    f.count:SetPoint("TOP", f, "TOP", 0, -72)
    f.count:SetJustifyH("CENTER")
    MakeRail(f)

    local sep = Theme.CreateFadeLine(f, "sep", 0.8)
    sep:SetHeight(1)
    sep:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -90)
    sep:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, -90)

    f.pages = {}
    for i, s in ipairs(STEPS) do
        f.pages[i] = MakePage(f, s)
    end

    f.back = Dialog.Button(f, L("setup_back"), 110, function() f:Go(_step - 1) end)
    f.back:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", PAD, 20)
    f.next = Dialog.Button(f, L("setup_next"), 130, function()
        if _step < #STEPS then f:Go(_step + 1) else f:Hide() end
    end)
    f.next:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -PAD, 20)
    f.skip = Dialog.Button(f, L("setup_skip"), 110, function() f:Hide() end)
    f.skip:SetPoint("RIGHT", f.next, "LEFT", -8, 0)

    -- Each page gets the height it needs (never below a calm minimum); the top edge stays where it is.
    function f:FitToPage()
        local height = math.max(MIN_HEIGHT, TOP + self.pages[_step]:GetHeight() + FOOT)
        local left, top = self:GetLeft(), self:GetTop()
        self:SetHeight(height)
        if left and top then
            self:ClearAllPoints()
            self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
        end
    end

    function f:Go(n, animate)
        local previous = _step
        self:SetScript("OnUpdate", nil)
        _step = math.max(1, math.min(#STEPS, n))
        for i, p in ipairs(self.pages) do
            p:SetShown(i == _step)
            if i == _step then
                Repaint(p)
                if animate ~= false and previous ~= _step then
                    FadeIn(self, p)
                else
                    p:SetAlpha(1)
                end
            end
        end
        self:FitToPage()
        PaintRail(self)
        self.count:SetText(L("setup_step", _step, #STEPS))
        self.back:SetEnabled(_step > 1)
        self.skip:SetShown(_step < #STEPS)
        self.next:SetLabel(_step < #STEPS and L("setup_next") or L("setup_finish"))
    end

    -- Closing the guide any way (finish, skip, X, Escape) counts as seen; a logout while it is open does not.
    f:SetScript("OnHide", function()
        if _leaving or not ns.accountDB then return end
        ns.accountDB.setupDone = true
    end)
    -- Any restyle (a theme pick here or in /mbs) repaints the shown page and the rail at once.
    Theme.OnRestyle("setup", function()
        if f:IsShown() then f:Go(_step, false) end
    end)
    return f
end

-- The guide sits left of the bag window when the screen has room, so every choice is visible as it is made.
local function PlaceBesideBag(win)
    local bag = ns.BagWindow and ns.BagWindow.GetFrame and ns.BagWindow.GetFrame()
    if not (bag and bag:IsShown() and bag:GetLeft()) then return end
    local scale = bag:GetEffectiveScale() / win:GetEffectiveScale()
    if bag:GetLeft() * scale < win:GetWidth() + 24 then return end
    win:ClearAllPoints()
    win:SetPoint("RIGHT", bag, "LEFT", -14 / scale, 0)
end

function Setup.Show()
    if not ns.db then return end
    local panel = _G.SettingsPanel
    if panel and panel:IsShown() and HideUIPanel and not InCombatLockdown() then
        pcall(HideUIPanel, panel)
    end
    if ns.BagWindow and ns.BagWindow.Show then ns.BagWindow.Show() end
    _win = _win or Build()
    _win:Go(1, false)
    _win:Show()
    PlaceBesideBag(_win)
    _win:Raise()
end

-- New players see the guide once, shortly after the login burst of chat and windows; never in combat.
function Setup.ShowSoon()
    C_Timer.After(LOGIN_DELAY, function()
        if not ns.accountDB or ns.accountDB.setupDone or (_win and _win:IsShown()) then return end
        if InCombatLockdown() then
            Setup.ShowSoon()
            return
        end
        Setup.Show()
    end)
end

local watcher = CreateFrame("Frame")
watcher:RegisterEvent("PLAYER_LOGOUT")
watcher:SetScript("OnEvent", function() _leaving = true end)
