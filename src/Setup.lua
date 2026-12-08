-- MonraBagSystem: first-time setup guide. Shown once to new players a few seconds after their first login;
-- each step pairs a picture of what it changes with switches that apply at once to the real bag window.
-- Reopen any time with /mbs setup or the button in /mbs.
local _, ns = ...

local L = ns.L
local Theme = ns.Theme
local Data = ns.Data
local Dialog = ns.Dialog

local Setup = {}
ns.Setup = Setup

local FRAME_NAME = "MonraBagSetup"
local W = 580
local PAD = 22
local INNER_W = W - 2 * PAD
local TOP = 104
local FOOT = 56
local ROW = 24
local LOGIN_DELAY = 4
local LOGO = "Interface\\AddOns\\MonraBagSystem\\icon.tga"
local TEX_YES = "Interface\\RaidFrame\\ReadyCheck-Ready"
local TEX_NO = "Interface\\RaidFrame\\ReadyCheck-NotReady"
local ATLAS_STAR = "Bonus-Objective-Star"
local TEX_GLOW = "Interface\\Buttons\\UI-ActionButton-Border"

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

local function Heading(p, text)
    local fs = Para(p, text, 12, "muted", 6)
    local r, g, b = Theme.Accent()
    fs:SetTextColor(r, g, b, 1)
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
-- defs: { key, labelId, tipId }
local function Checks(p, defs, cols)
    cols = cols or 2
    local gap = 14
    local cw = math.floor((INNER_W - (cols - 1) * gap) / cols)
    local startY = p.y
    for i, d in ipairs(defs) do
        local key = d[1]
        local c = Dialog.Check(p, L(d[2]), d[3] and L(d[3]) or nil,
            function() return Data.GetSetting(key) == true end,
            function(on)
                Set(key, on)
                Repaint(p)
            end)
        c:SetWidth(cw)
        local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
        c:SetPoint("TOPLEFT", p, "TOPLEFT", PAD + col * (cw + gap), startY - row * ROW)
        p.paints[#p.paints + 1] = function() c:Sync() end
    end
    p.y = startY - math.ceil(#defs / cols) * ROW - 6
end

-- A tiny drawing of slots: rows of little squares, optionally under a caption line.
local function MiniSlots(parent, x, y, count, cols, size, alpha)
    for i = 1, count do
        local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
        local t = parent:CreateTexture(nil, "ARTWORK")
        t:SetSize(size, size)
        t:SetPoint("TOPLEFT", parent, "TOPLEFT", x + col * (size + 2), y - row * (size + 2))
        Theme.Paint(t, "edge2", alpha or 0.9)
    end
    return y - math.ceil(count / cols) * (size + 2)
end

local function MiniCaption(parent, x, y, w)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetSize(w, 2)
    t:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 2)
    Theme.Paint(t, "muted", 0.7)
    return y - 7
end

local VIEW_DRAWINGS = {
    all = function(t)
        local y = MiniCaption(t, 10, -10, 30)
        y = MiniSlots(t, 10, y, 5, 8, 9)
        y = MiniCaption(t, 10, y - 4, 24)
        y = MiniSlots(t, 10, y, 11, 8, 9)
        MiniSlots(t, 10, y - 3, 8, 8, 9, 0.35)
    end,
    onebag = function(t)
        local y = MiniSlots(t, 10, -10, 24, 8, 9)
        y = MiniCaption(t, 10, y - 4, 26)
        MiniSlots(t, 10, y, 6, 8, 9, 0.55)
    end,
    plain = function(t)
        MiniSlots(t, 10, -10, 40, 8, 9)
    end,
    multibag = function(t)
        local y = MiniCaption(t, 10, -10, 20)
        y = MiniSlots(t, 10, y, 8, 8, 9)
        y = MiniCaption(t, 10, y - 4, 26)
        y = MiniSlots(t, 10, y, 8, 8, 9)
        y = MiniCaption(t, 10, y - 4, 22)
        MiniSlots(t, 10, y, 6, 8, 9)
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
    local hero = Dialog.Card(p, INNER_W, 62)
    hero:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, p.y)
    local logo = Icon(hero, LOGO, 42)
    logo:SetPoint("LEFT", hero, "LEFT", 12, 0)
    local title = hero:CreateFontString(nil, "OVERLAY")
    Theme.SetTitleFont(title, 20)
    Theme.PaintText(title, "text", 1)
    title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 12, -2)
    title:SetText(L("addon_name"))
    local note = Dialog.Text(hero, 11, "muted")
    note:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    note:SetPoint("RIGHT", hero, "RIGHT", -12, 0)
    note:SetText(L("su_welcome_note"))
    p.y = p.y - 74

    local cards = {
        { icon = "Interface\\Icons\\INV_Misc_Bag_08", title = "su_card_all", sub = "su_card_all_sub" },
        { icon = "Interface\\Icons\\INV_Misc_Coin_01", title = "su_card_junk", sub = "su_card_junk_sub" },
        { icon = "Interface\\Icons\\INV_Box_02", title = "su_card_bank", sub = "su_card_bank_sub" },
    }
    local gap = 10
    local cw = math.floor((INNER_W - 2 * gap) / 3)
    local ch = 128
    for i, c in ipairs(cards) do
        local card = Dialog.Card(p, cw, ch)
        card:SetPoint("TOPLEFT", p, "TOPLEFT", PAD + (i - 1) * (cw + gap), p.y)
        local ico = Icon(card, c.icon, 32)
        ico:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -12)
        local head = Dialog.Text(card, 13, "text")
        head:SetPoint("LEFT", ico, "RIGHT", 10, 0)
        head:SetPoint("RIGHT", card, "RIGHT", -8, 0)
        head:SetText(L(c.title))
        local sub = Dialog.Text(card, 11, "muted")
        sub:SetPoint("TOPLEFT", ico, "BOTTOMLEFT", 0, -10)
        sub:SetWidth(cw - 24)
        sub:SetWordWrap(true)
        sub:SetText(L(c.sub))
    end
    p.y = p.y - ch - 8
end

function Pages.layout(p)
    local gap = 10
    local tw = math.floor((INNER_W - 3 * gap) / 4)
    local th = 156
    local tiles = {}
    for i, v in ipairs(VIEWS) do
        local t = Dialog.Tile(p, tw, th, function()
            if ns.db then ns.db.oneBagPlain = v.plain end
            Set("defaultBagView", v.view)
            if ns.BagWindow and ns.BagWindow.SetView then ns.BagWindow.SetView(v.view) end
            Repaint(p)
        end)
        t:SetPoint("TOPLEFT", p, "TOPLEFT", PAD + (i - 1) * (tw + gap), p.y)
        VIEW_DRAWINGS[v.id](t)
        local label = Dialog.Text(t, 13, "text")
        label:SetPoint("TOPLEFT", t, "TOPLEFT", 10, -80)
        label:SetText(L(v.label))
        local sub = Dialog.Text(t, 10, "muted")
        sub:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -4)
        sub:SetWidth(tw - 18)
        sub:SetWordWrap(true)
        sub:SetText(L(v.sub))
        tiles[v.id] = t
    end
    p.paints[#p.paints + 1] = function()
        local chosen = ChosenView()
        for id, t in pairs(tiles) do t:SetChosen(id == chosen) end
    end
    p.y = p.y - th - 14
    Checks(p, {
        { "showPinnedItems", "show_pinned", "show_pinned_tip" },
        { "hideEmptyCategories", "hide_empty_cats", "hide_empty_cats_tip" },
        { "mergeDuplicates", "merge_duplicates", "merge_duplicates_tip" },
        { "showRecentItems", "show_recent", "show_recent_tip" },
    })
end

-- Theme and window texture tiles; picking one restyles every window, this guide included.
function Pages.look(p)
    Heading(p, L("theme"))
    local gap = 8
    local order = ns.THEME_ORDER
    local tw = math.floor((INNER_W - (#order - 1) * gap) / #order)
    local themeTiles = {}
    for i, id in ipairs(order) do
        local def = ns.THEMES[id]
        local t = Dialog.Tile(p, tw, 52, function()
            Theme.SetTheme(id)
            if ns.Panel and ns.Panel.RefreshAllUI then ns.Panel.RefreshAllUI() end
            Repaint(p)
        end)
        t:SetPoint("TOPLEFT", p, "TOPLEFT", PAD + (i - 1) * (tw + gap), p.y)
        local swatch = t:CreateTexture(nil, "ARTWORK")
        swatch:SetPoint("TOPLEFT", t, "TOPLEFT", 5, -5)
        swatch:SetPoint("TOPRIGHT", t, "TOPRIGHT", -5, -5)
        swatch:SetHeight(20)
        swatch:SetColorTexture(def.bg[1] * 1.6, def.bg[2] * 1.6, def.bg[3] * 1.6, 1)
        local stripe = t:CreateTexture(nil, "OVERLAY")
        stripe:SetPoint("BOTTOMLEFT", swatch, "BOTTOMLEFT", 0, 0)
        stripe:SetPoint("BOTTOMRIGHT", swatch, "BOTTOMRIGHT", 0, 0)
        stripe:SetHeight(4)
        stripe:SetColorTexture(def.accent[1], def.accent[2], def.accent[3], 1)
        local label = Dialog.Text(t, 10, "text")
        label:SetPoint("BOTTOM", t, "BOTTOM", 0, 7)
        label:SetJustifyH("CENTER")
        label:SetText(L("theme_" .. id))
        themeTiles[id] = t
    end
    p.y = p.y - 52 - 14

    Heading(p, L("window_texture"))
    local backs = ns.BACKDROP_ORDER
    local bw = math.floor((INNER_W - (#backs - 1) * gap) / #backs)
    local backTiles = {}
    for i, id in ipairs(backs) do
        local def = ns.BACKDROPS[id]
        local t = Dialog.Tile(p, bw, 52, function()
            Set("windowTexture", id)
            Repaint(p)
        end)
        t:SetPoint("TOPLEFT", p, "TOPLEFT", PAD + (i - 1) * (bw + gap), p.y)
        local sample = t:CreateTexture(nil, "ARTWORK")
        sample:SetPoint("TOPLEFT", t, "TOPLEFT", 4, -4)
        sample:SetPoint("TOPRIGHT", t, "TOPRIGHT", -4, -4)
        sample:SetHeight(24)
        if def then
            sample:SetTexture(def.file, "REPEAT", "REPEAT")
            sample:SetHorizTile(true)
            sample:SetVertTile(true)
        else
            Theme.Paint(sample, "bg", 1)
        end
        local label = Dialog.Text(t, 9, "text")
        label:SetPoint("TOP", sample, "BOTTOM", 0, -3)
        label:SetWidth(bw - 6)
        label:SetJustifyH("CENTER")
        label:SetWordWrap(true)
        label:SetText(L("backdrop_" .. id))
        backTiles[id] = t
    end
    p.y = p.y - 52 - 14

    p.paints[#p.paints + 1] = function()
        local theme = Data.GetSetting("theme")
        for id, t in pairs(themeTiles) do t:SetChosen(id == theme) end
        local back = Data.GetSetting("windowTexture")
        for id, t in pairs(backTiles) do t:SetChosen(id == back) end
    end
    Checks(p, {
        { "showEmblems", "show_emblems", "show_emblems_tip" },
        { "ornateTitles", "ornate_titles", "ornate_titles_tip" },
        { "windowVignette", "window_vignette", "window_vignette_tip" },
    })
end

-- A row of sample slots that follows the switches below it.
local SAMPLE_ITEMS = {
    { icon = "Interface\\Icons\\INV_Sword_39", quality = 4, ilvl = 70 },
    { icon = "Interface\\Icons\\INV_Chest_Plate06", quality = 3, ilvl = 64, new = true },
    { icon = "Interface\\Icons\\INV_Jewelry_Ring_03", quality = 2, ilvl = 58 },
    { icon = "Interface\\Icons\\INV_Potion_51", quality = 1, count = 20 },
    { icon = "Interface\\Icons\\INV_Fabric_Linen_01", quality = 1, count = 12, material = true },
    { icon = "Interface\\Icons\\INV_Misc_Bone_02", quality = 0, junk = true },
}

function Pages.items(p)
    local size, gap = 46, 10
    local rowW = #SAMPLE_ITEMS * size + (#SAMPLE_ITEMS - 1) * gap
    local card = Dialog.Card(p, INNER_W, size + 28)
    card:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, p.y)
    local x0 = math.floor((INNER_W - rowW) / 2)
    for i, it in ipairs(SAMPLE_ITEMS) do
        local s = Dialog.ItemIcon(card, size)
        s:SetPoint("TOPLEFT", card, "TOPLEFT", x0 + (i - 1) * (size + gap), -14)
        s:SetItem(it.icon, it.quality, it.count)
        local ilvl = s:CreateFontString(nil, "OVERLAY")
        Theme.SetFont(ilvl, 11, "OUTLINE")
        ilvl:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -3, 3)
        ilvl:SetText(it.ilvl and tostring(it.ilvl) or "")
        local glow
        if it.new then
            glow = s:CreateTexture(nil, "OVERLAY")
            glow:SetTexture(TEX_GLOW)
            glow:SetBlendMode("ADD")
            glow:SetSize(size * 1.8, size * 1.8)
            glow:SetPoint("CENTER")
            glow:SetVertexColor(1, 0.82, 0.30, 0.9)
        end
        local star
        if it.new then
            star = s:CreateTexture(nil, "OVERLAY", nil, 2)
            star:SetSize(14, 14)
            star:SetPoint("TOPLEFT", s, "TOPLEFT", 2, -2)
            if star.SetAtlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(ATLAS_STAR) then
                star:SetAtlas(ATLAS_STAR)
            else
                star:SetColorTexture(1.00, 0.82, 0.35, 0.95)
                star:SetSize(6, 6)
            end
        end
        p.paints[#p.paints + 1] = function()
            local q = Data.GetSetting("qualityBorder") ~= false and it.quality >= 1
            if it.material and Data.GetSetting("materialBorder") ~= false then
                ns.SetInsetBorderColor(s._border, 0.80, 0.55, 0.28, 1)
            elseif q then
                local r, g, b = ns.QualityColor(it.quality)
                ns.SetInsetBorderColor(s._border, r, g, b, 1)
            else
                ns.SetInsetBorderColor(s._border, 0.25, 0.25, 0.28, 1)
            end
            ilvl:SetShown(Data.GetSetting("showItemLevel") ~= false)
            if glow then
                local on = Data.GetSetting("showNewItemGlow") ~= false
                glow:SetShown(on)
                if star then star:SetShown(on) end
            end
            if it.junk then
                s.icon:SetDesaturated(Data.GetSetting("desaturateJunk") ~= false)
            end
        end
    end
    p.y = p.y - size - 28 - 14
    Checks(p, {
        { "qualityBorder", "quality_border", "quality_border_tip" },
        { "showItemLevel", "show_ilvl", "show_ilvl_tip" },
        { "showNewItemGlow", "show_new_glow", "show_new_glow_tip" },
        { "materialBorder", "material_border", "material_border_tip" },
        { "showUncollected", "show_uncollected", "show_uncollected_tip" },
        { "desaturateJunk", "desaturate_junk", "desaturate_junk_tip" },
        { "showJunkIcon", "show_junk_icon", "show_junk_icon_tip" },
        { "colorEmptySlots", "color_empty_slots", "color_empty_slots_tip" },
    })
end

-- Merchant chores and bag space, with a small picture of the full-bag prompt.
function Pages.vendor(p)
    local card = Dialog.Card(p, INNER_W, 64)
    card:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, p.y)
    local s = Dialog.ItemIcon(card, 40)
    s:SetPoint("LEFT", card, "LEFT", 12, 0)
    s:SetItem("Interface\\Icons\\INV_Misc_Bone_02", 0, 1)
    local head = Dialog.Text(card, 13, "text")
    head:SetPoint("TOPLEFT", s, "TOPRIGHT", 12, -2)
    head:SetText(L("fb_title"))
    local sub = Dialog.Text(card, 11, "muted")
    sub:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -4)
    sub:SetWidth(INNER_W - 170)
    sub:SetWordWrap(true)
    sub:SetText(L("su_full_note"))
    local no = Icon(card, TEX_NO, 26)
    no:SetPoint("RIGHT", card, "RIGHT", -14, 0)
    local yes = Icon(card, TEX_YES, 26)
    yes:SetPoint("RIGHT", no, "LEFT", -10, 0)
    p.paints[#p.paints + 1] = function()
        card:SetAlpha(Data.GetSetting("fullBagPrompt") ~= false and 1 or 0.4)
    end
    p.y = p.y - 64 - 14
    Checks(p, {
        { "fullBagPrompt", "full_prompt", "full_prompt_tip" },
        { "autoSellJunk", "auto_sell_junk", "auto_sell_junk_tip" },
        { "autoRepair", "auto_repair", "auto_repair_tip" },
        { "autoRepairGuild", "auto_repair_guild", "auto_repair_guild_tip" },
        { "autoSortFirstOpen", "auto_sort_first_open", "auto_sort_first_open_tip" },
        { "routeToSpecialBags", "route_special_bags", "route_special_bags_tip" },
    })
end

function Pages.auto(p)
    Heading(p, L("su_auto_open"))
    Checks(p, {
        { "autoOpenMerchant", "auto_open_merchant", "auto_open_merchant_tip" },
        { "autoOpenMail", "auto_open_mail", "auto_open_mail_tip" },
        { "autoOpenAH", "auto_open_ah", "auto_open_ah_tip" },
        { "autoOpenGuildBank", "auto_open_guild", "auto_open_guild_tip" },
        { "autoOpenCrafting", "auto_open_crafting", "auto_open_crafting_tip" },
        { "autoOpenSocketing", "auto_open_socketing", "auto_open_socketing_tip" },
        { "autoOpenCharacter", "auto_open_character", "auto_open_character_tip" },
    })
    Heading(p, L("su_auto_close"))
    Checks(p, {
        { "autoCloseCombat", "auto_close_combat", "auto_close_combat_tip" },
        { "autoCloseVehicle", "auto_close_vehicle", "auto_close_vehicle_tip" },
        { "autoCloseMap", "auto_close_map", "auto_close_map_tip" },
    })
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
    local gap = 10
    local cw = math.floor((INNER_W - gap) / 2)
    local ch = 62
    local startY = p.y
    for i, s in ipairs(shortcuts) do
        local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
        local c = Dialog.Card(p, cw, ch)
        c:SetPoint("TOPLEFT", p, "TOPLEFT", PAD + col * (cw + gap), startY - row * (ch + gap))
        local ico = Icon(c, s.icon, 30)
        ico:SetPoint("LEFT", c, "LEFT", 12, 0)
        local title = Dialog.Text(c, 13, "text")
        title:SetPoint("TOPLEFT", ico, "TOPRIGHT", 12, 0)
        title:SetText(s.title:sub(1, 1) == "/" and s.title or L(s.title))
        local r, g, b = Theme.Accent()
        title:SetTextColor(r, g, b, 1)
        local sub = Dialog.Text(c, 11, "muted")
        sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
        sub:SetWidth(cw - 64)
        sub:SetWordWrap(true)
        sub:SetText(L(s.sub))
    end
    p.y = startY - 3 * (ch + gap) - 4
end

-- page, title, one-line intro
local STEPS = {
    { "welcome", "su_welcome_title", "su_welcome_intro" },
    { "layout", "su_layout_title", "su_layout_intro" },
    { "look", "su_look_title", "su_look_intro" },
    { "items", "su_items_title", "su_items_intro" },
    { "vendor", "su_vendor_title", "su_vendor_intro" },
    { "auto", "su_auto_title", "su_auto_intro" },
    { "done", "su_done_title", "su_done_intro" },
}

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local function MakeDots(f)
    local size, span = 20, 300
    local first = -span / 2
    local spacing = span / (#STEPS - 1)
    local line = f:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    line:SetPoint("LEFT", f, "TOP", first, -62)
    line:SetPoint("RIGHT", f, "TOP", first + span, -62)
    Theme.Paint(line, "sep", 1)
    f.dots = {}
    for i, s in ipairs(STEPS) do
        local d = Dialog.Tile(f, size, size, function() f:Go(i) end)
        d:SetFrameLevel(f:GetFrameLevel() + 5)
        d:SetPoint("CENTER", f, "TOP", first + (i - 1) * spacing, -62)
        local under = d:CreateTexture(nil, "BACKGROUND", nil, -1)
        under:SetAllPoints(d)
        Theme.Paint(under, "bg", 1)
        d.num = Dialog.Text(d, 10, "text")
        d.num:SetPoint("CENTER")
        d.num:SetText(tostring(i))
        d:SetScript("OnEnter", function(self)
            ns.ShowWidgetTooltip(self, L(s[2]))
        end)
        d:SetScript("OnLeave", ns.HideWidgetTooltip)
        f.dots[i] = d
    end
end

local function MakePage(f, s)
    local p = CreateFrame("Frame", nil, f)
    p:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -TOP)
    p:SetSize(W, 10)
    p.paints, p.y = {}, 0
    local title = Para(p, L(s[2]), 16, "text", 4)
    Theme.SetTitleFont(title, 16)
    title:SetJustifyH("CENTER")
    Para(p, L(s[3]), 11, "muted", 14):SetJustifyH("CENTER")
    Pages[s[1]](p)
    p:SetHeight(-p.y)
    p:Hide()
    return p
end

local function Build()
    local f = Dialog.NewWindow(FRAME_NAME, W, 400, L("addon_name") .. " - " .. L("setup_title"))
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)

    f.count = Dialog.Text(f, 11, "muted")
    f.count:SetPoint("TOP", f, "TOP", 0, -36)
    f.count:SetJustifyH("CENTER")
    MakeDots(f)

    local sep = Theme.CreateFadeLine(f, "sep", 0.8)
    sep:SetHeight(1)
    sep:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -84)
    sep:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, -84)

    f.pages = {}
    local tallest = 0
    for i, s in ipairs(STEPS) do
        f.pages[i] = MakePage(f, s)
        tallest = math.max(tallest, f.pages[i]:GetHeight())
    end
    f:SetHeight(TOP + tallest + FOOT)

    f.back = Dialog.Button(f, L("setup_back"), 100, function() f:Go(_step - 1) end)
    f.back:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", PAD, 18)
    f.next = Dialog.Button(f, L("setup_next"), 120, function()
        if _step < #STEPS then f:Go(_step + 1) else f:Hide() end
    end)
    f.next:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -PAD, 18)
    f.skip = Dialog.Button(f, L("setup_skip"), 100, function() f:Hide() end)
    f.skip:SetPoint("RIGHT", f.next, "LEFT", -8, 0)

    function f:Go(n)
        _step = math.max(1, math.min(#STEPS, n))
        for i, p in ipairs(self.pages) do
            p:SetShown(i == _step)
            if i == _step then Repaint(p) end
        end
        for i, d in ipairs(self.dots) do d:SetChosen(i <= _step) end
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
    -- Theme picks restyle the guide too; tile frames keep their chosen look.
    Theme.OnRestyle(function()
        if f:IsShown() then f:Go(_step) end
    end)
    return f
end

function Setup.Show()
    if not ns.db then return end
    local panel = _G.SettingsPanel
    if panel and panel:IsShown() and HideUIPanel and not InCombatLockdown() then
        pcall(HideUIPanel, panel)
    end
    _win = _win or Build()
    _win:Go(1)
    _win:Show()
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
