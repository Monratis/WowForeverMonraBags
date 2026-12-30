local _, ns = ...

local L = ns.L
local IsSecret = ns.IsSecret
local CreateInsetBorder = ns.CreateInsetBorder
local SetInsetBorderColor = ns.SetInsetBorderColor
local ShowWidgetTooltip = ns.ShowWidgetTooltip
local HideWidgetTooltip = ns.HideWidgetTooltip
local Theme = ns.Theme
local Painted = ns.Painted
local Categories = ns.CategoryManager
local Data = ns.Data
local Select = ns.Select

local Header = {}
ns.Header = Header

local ADDON_MEDIA = "Interface\\AddOns\\MonraUIBags\\media\\"
local TEX_CLOSE       = ADDON_MEDIA .. "close"
-- The game's own full-color art: thin glyphs were hard to tell apart at this size.
local TEX_KEY         = "Interface\\Icons\\INV_Misc_Key_03"
local TEX_SORT        = "Interface\\Icons\\INV_Pet_Broom"
local TEX_BAG         = 133633 -- the backpack
local TEX_COIN        = "Interface\\Icons\\INV_Misc_Coin_01"

-- Title row, then one row with the search box on the left and the action buttons on the right.
-- Set again when a header is built: the Canvas look's is taller (Data.Metrics).
local TITLE_ROW_H = Data.TITLE_ROW_H
local BUTTON_ROW_Y = -(TITLE_ROW_H + 15)
local SEARCH_GAP = 8

-------------------------------------------------------------------------------
--  Search Focus Guard (never steal gameplay/skill keystrokes after clicking away)
-------------------------------------------------------------------------------

local _activeBox
local _activeWrap
local _guardFrame
local _worldHooked = false

local function IsWidgetHovered(w)
    if not w or not w.IsVisible or not w:IsVisible() then return false end
    if w.IsMouseOver then
        local ok, over = pcall(w.IsMouseOver, w)
        if ok and not IsSecret(over) and over == true then return true end
    end
    if MouseIsOver then
        local ok, over = pcall(MouseIsOver, w)
        if ok and not IsSecret(over) and over == true then return true end
    end
    if GetCursorPosition and w.GetLeft and w.GetRight and w.GetBottom and w.GetTop then
        local l, r, b, t = w:GetLeft(), w:GetRight(), w:GetBottom(), w:GetTop()
        local cx, cy = GetCursorPosition()
        if l and r and b and t and cx and cy then
            local es = (w.GetEffectiveScale and w:GetEffectiveScale()) or 1
            local ux, uy = cx / es, cy / es
            if ux >= l and ux <= r and uy >= b and uy <= t then
                return true
            end
        end
    end
    return false
end

function Header.ClearActiveSearchFocus(onlyIfOutside)
    local box = _activeBox
    if not box then return end
    if box.HasFocus and not box:HasFocus() then
        _activeBox = nil
        _activeWrap = nil
        return
    end
    if onlyIfOutside and (IsWidgetHovered(_activeWrap) or IsWidgetHovered(box)) then
        return
    end
    if box.ClearFocus then
        box:ClearFocus()
    end
    _activeBox = nil
    _activeWrap = nil
end

local function EnsureSearchGuard()
    if not _guardFrame and CreateFrame then
        local gf = CreateFrame("Frame")
        pcall(gf.RegisterEvent, gf, "GLOBAL_MOUSE_DOWN")
        gf:RegisterEvent("PLAYER_REGEN_DISABLED")
        gf:SetScript("OnEvent", function(_, ev)
            if ev == "PLAYER_REGEN_DISABLED" then
                Header.ClearActiveSearchFocus(false)
            else
                Header.ClearActiveSearchFocus(true)
            end
        end)
        _guardFrame = gf
    end
    if not _worldHooked and WorldFrame and WorldFrame.HookScript then
        _worldHooked = true
        WorldFrame:HookScript("OnMouseDown", function()
            Header.ClearActiveSearchFocus(false)
        end)
    end
end

function Header.RegisterSearchFocusGuard(searchBox, searchWrap, ownerFrame)
    if not searchBox then return end
    EnsureSearchGuard()
    searchBox:SetAutoFocus(false)

    searchBox:HookScript("OnEditFocusGained", function(self)
        _activeBox = self
        _activeWrap = searchWrap or self
    end)
    searchBox:HookScript("OnEditFocusLost", function(self)
        if _activeBox == self then
            _activeBox = nil
            _activeWrap = nil
        end
    end)
    searchBox:HookScript("OnHide", function(self)
        if self.ClearFocus then self:ClearFocus() end
        if _activeBox == self then
            _activeBox = nil
            _activeWrap = nil
        end
    end)
    searchBox:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)
    searchBox:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)

    if ownerFrame and ownerFrame.HookScript then
        ownerFrame:HookScript("OnMouseDown", function()
            if _activeBox == searchBox then
                Header.ClearActiveSearchFocus(true)
            end
        end)
        ownerFrame:HookScript("OnHide", function()
            if searchBox.ClearFocus then searchBox:ClearFocus() end
        end)
    end
end

-- `colored` icons are full-color game art: they rest untinted instead of taking the text color,
-- which a dark or saturated pick would turn into a black blob.
local function MakeIconButton(parent, texPath, size, onClick, tipText, colored)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(size or 22, size or 22)

    -- Bare icons at rest; the plate and frame only appear on hover or while active.
    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(btn)
    Theme.Paint(bg, "btn", 0.80)
    bg:Hide()
    btn._bg = bg

    local border = Theme.PaintBorder(CreateInsetBorder(btn, 1), "edge", 0)
    btn._border = border

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetSize((size or 22) - 8, (size or 22) - 8)
    icon:SetPoint("CENTER")
    icon:SetTexture(texPath)
    local function RestTint()
        if colored then
            icon:SetVertexColor(1, 1, 1, 0.95)
        else
            Theme.PaintVertex(icon, "text", 0.95)
        end
    end
    RestTint()
    btn._icon = icon

    btn:SetScript("OnEnter", function(self)
        local ar, ag, ab = Theme.Accent()
        self._bg:Show()
        SetInsetBorderColor(self._border, ar, ag, ab, 0.95)
        if not colored then self._icon:SetVertexColor(ar, ag, ab, 1) end
        local tip = type(tipText) == "function" and tipText() or tipText
        if tip then ShowWidgetTooltip(self, tip) end
    end)
    btn:SetScript("OnLeave", function(self)
        if self._active then
            local ar, ag, ab = Theme.Accent()
            SetInsetBorderColor(self._border, ar, ag, ab, 0.90)
        else
            self._bg:SetShown(self._restPlate == true)
            Theme.PaintBorder(self._border, "edge", self._restBorder or 0)
        end
        RestTint()
        HideWidgetTooltip()
    end)
    btn:SetScript("OnClick", onClick)
    return btn
end
Header.MakeIconButton = MakeIconButton

-- Bare icons among the header actions went unnoticed: theirs is full-color art that fills the button,
-- on a plate with a frame that stays.
local function KeepPlate(btn)
    btn._restPlate, btn._restBorder = true, 0.9
    btn._bg:Show()
    Theme.PaintBorder(btn._border, "edge", btn._restBorder)
    btn._icon:SetSize(18, 18)
    btn._icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
end

-- An active toggle keeps its plate and a colored frame; an idle one goes back to a bare icon.
local function SetButtonActive(btn, active, r, g, b)
    btn._active = active
    btn._bg:SetShown(active or btn._restPlate == true)
    if active then
        SetInsetBorderColor(btn._border, r, g, b, 1)
    else
        Theme.PaintBorder(btn._border, "edge", btn._restBorder or 0)
    end
end

-------------------------------------------------------------------------------
--  Crests: the player's faction emblem over the top-left corner and the guild
--  tabard emblem over the top-right one. Both are black medallions in the
--  game's gold ring, each over a parchment ribbon, sticking out of the corners.
-------------------------------------------------------------------------------

local TEX_ROUND_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
-- Each crest file with the box its artwork really fills (left, right, top, bottom texcoords,
-- measured from the textures), so the art can be cropped and centred in the medallion.
local FACTION_CRESTS = {
    Horde = { file = "Interface\\FriendsFrame\\PlusManz-Horde", l = 17 / 128, r = 115 / 128, t = 1 / 128, b = 126 / 128 },
    Alliance = { file = "Interface\\FriendsFrame\\PlusManz-Alliance", l = 13 / 128, r = 113 / 128, t = 1 / 128, b = 126 / 128 },
}
local FACTION_CRIES = { Horde = "for_the_horde", Alliance = "for_the_alliance" }
-- A parchment scroll under each crest carries its caption, like the motto on a coat of arms.
local RIBBON_ATLAS = "GarrMission_RewardsBanner"
-- The gold ring fills 4-15% of its square from each side, so its hole is 70% of the crest.
local TEX_GOLD_RING = "Interface\\Common\\GoldRing"
local CREST_D = 48
local PLATE_INSET = math.floor(CREST_D * 0.10 + 0.5)
local HOLE_D = math.floor(CREST_D * 0.70 + 0.5)
-- Faction art height and guild emblem cell inside the ring's hole, so nothing touches the gold.
local FACTION_ART_H = math.floor(HOLE_D * 0.86 + 0.5)
-- An emblem cell carries its own padding, so the cell can be a little larger than the hole.
local EMBLEM_SIZE = math.floor(HOLE_D * 1.08 + 0.5)
-- The crest sticks out over the corner, above the top edge and past the side. Its ribbon runs
-- from under the crest inwards along the top edge, the caption on the part beyond the crest.
local CREST_RISE, CREST_SIDE = 6, 6
local CREST_INNER = CREST_D - CREST_SIDE -- crest's inner edge, from the window side
local RIBBON_DROP = 12 -- ribbon centre below the crest centre
-- The ribbon and its caption get room above and below the glyphs: Morpheus in the game, and the
-- Korean and Chinese faces, are taller than the sim's fallback font. The widest caption part
-- fits a 24-letter guild name, the game's limit, at the smallest caption size.
local RIBBON_H, CAPTION_H = 28, 22
local CAPTION_MIN_W, CAPTION_MAX_W, CAPTION_PAD_W = 84, 156, 28
-- Without crests the title keeps clear of the window edge. The close button sits right beside
-- the title, so the title keeps room for it on both sides to stay centred.
local TITLE_ROOM_PLAIN, CLOSE_SIZE, CLOSE_GAP = 12, 26, 6
local TITLE_SIZES = { 22, 20, 18 }

local _crestHeaders = {}

local function RoundTexture(parent, layer, inset, sublevel)
    local tex = parent:CreateTexture(nil, layer, nil, sublevel)
    tex:SetPoint("TOPLEFT", parent, "TOPLEFT", inset, -inset)
    tex:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -inset, inset)
    tex:SetTexture(TEX_ROUND_MASK)
    return tex
end

-- corner is "LEFT" or "RIGHT": the crest sits over that top corner of the window, and its
-- ribbon runs from the crest's centre inwards, the caption on the part beyond the crest.
local function CreateCrest(hdr, window, corner)
    local crest = CreateFrame("Frame", nil, hdr)
    crest:SetSize(CREST_D, CREST_D)
    local dir = corner == "LEFT" and 1 or -1
    local inward = corner == "LEFT" and "RIGHT" or "LEFT"
    crest:SetPoint("CENTER", window, "TOP" .. corner, dir * (CREST_D / 2 - CREST_SIDE), CREST_RISE)
    crest:EnableMouse(false)
    crest:SetFrameLevel(hdr:GetFrameLevel() + 20)
    -- A soft dark halo lifts the medallion off the window and the world behind it.
    local halo = RoundTexture(crest, "BACKGROUND", -2, -1)
    halo:SetVertexColor(0, 0, 0, 0.6)
    -- A black plate makes both the faction art and the guild emblem stand out on any theme.
    crest._plate = RoundTexture(crest, "BORDER", PLATE_INSET)
    crest._plate:SetVertexColor(0.02, 0.02, 0.02, 1)
    -- Ring, plate and artwork all share the medallion's centre.
    local icon = crest:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("CENTER", crest, "CENTER", 0, 0)
    crest._icon = icon
    local ring = crest:CreateTexture(nil, "OVERLAY")
    ring:SetAllPoints()
    ring:SetTexture(TEX_GOLD_RING)
    Theme.PaintOrnament(ring, "metal", 1)
    crest._ring = ring

    -- Behind the medallion (and its halo), so the crest sits on the ribbon's outer end.
    local ribbon = crest:CreateTexture(nil, "BACKGROUND", nil, -3)
    ribbon:SetAtlas(RIBBON_ATLAS)
    Theme.PaintOrnament(ribbon, "ribbon", 1)
    ribbon:SetHeight(RIBBON_H)
    ribbon:SetPoint(corner, crest, "CENTER", 0, -RIBBON_DROP)
    crest._ribbon = ribbon
    -- A fixed, roomy height centred on the ribbon band, so no glyph is cut at the bottom.
    local caption = crest:CreateFontString(nil, "OVERLAY", nil, 2)
    Theme.SetTitleFont(caption, 11)
    caption:SetWordWrap(false)
    caption:SetJustifyH("CENTER")
    caption:SetJustifyV("MIDDLE")
    caption:SetHeight(CAPTION_H)
    caption:SetPoint(corner, crest, inward, 0, 1 - RIBBON_DROP)
    crest._caption = caption
    crest:Hide()
    return crest
end

-- Long captions first get a smaller font, then are cut to the widest ribbon. Returns the ribbon
-- width the caption needs; both ribbons then take the wider of the two (SetRibbonWidth).
local CAPTION_SIZES = { 12, 11, 10, 9 }
-- Dark ink on the light parchment, whatever the theme.
local function SetCaption(crest, text)
    local caption = crest._caption
    caption:SetWidth(0)
    caption:SetText(text or "")
    local textW = 0
    for _, size in ipairs(CAPTION_SIZES) do
        Theme.SetTitleFont(caption, size)
        textW = caption:GetStringWidth() or 0
        if textW + CAPTION_PAD_W <= CAPTION_MAX_W then break end
    end
    -- A new font object brings its own color: put the ink back. Dark ink on the bare parchment;
    -- light ink with a shadow on a tinted, darker ribbon.
    Theme.PaintText(caption, "ink", 1)
    if Theme.RibbonTinted() and Theme.Luminance(Theme.Role("ink")) > 0.5 then
        caption:SetShadowColor(0, 0, 0, 0.9)
        caption:SetShadowOffset(1, -1)
    else
        caption:SetShadowOffset(0, 0)
    end
    caption:SetHeight(CAPTION_H)
    local shown = text ~= nil and text ~= ""
    crest._ribbon:SetShown(shown)
    caption:SetShown(shown)
    return math.max(CAPTION_MIN_W, math.min(CAPTION_MAX_W, textW + CAPTION_PAD_W))
end

-- w is the caption part beyond the crest; the ribbon also runs under the crest's inner half.
local function SetRibbonWidth(crest, w)
    crest._ribbon:SetWidth(CREST_D / 2 + w)
    crest._caption:SetWidth(w - CAPTION_PAD_W / 2)
end

local function ColorRGB(c)
    if type(c) ~= "table" then return nil end
    local r, g, b = c.r, c.g, c.b
    if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then return nil end
    return r, g, b
end

-- The player's guild tabard, or nil outside a guild or before the game sent it.
local function GuildTabard()
    if not (IsInGuild and IsInGuild()) then return nil end
    local get = C_GuildInfo and C_GuildInfo.GetGuildTabardInfo
    if not get then return nil end
    local ok, info = pcall(get, "player")
    if not ok or type(info) ~= "table" then return nil end
    local file = info.emblemFileID
    if IsSecret(file) or type(file) ~= "number" or file <= 0 then return nil end
    return info
end

-- Returns the caption width it needs, or false when the faction is not known (yet): the crest
-- then stays hidden.
local function ShowFactionCrest(crest)
    local tag = UnitFactionGroup and UnitFactionGroup("player")
    local art = not IsSecret(tag) and FACTION_CRESTS[tag]
    if not art then
        crest:Hide()
        return false
    end
    local icon = crest._icon
    icon:SetTexture(art.file)
    icon:SetTexCoord(art.l, art.r, art.t, art.b)
    -- Crop to the artwork and keep its proportions (both crests are taller than wide).
    icon:SetSize(math.floor(FACTION_ART_H * (art.r - art.l) / (art.b - art.t) + 0.5), FACTION_ART_H)
    local w = SetCaption(crest, L(FACTION_CRIES[tag]))
    crest:Show()
    return w
end

local function GuildName()
    local name = GetGuildInfo and GetGuildInfo("player")
    if IsSecret(name) or type(name) ~= "string" then return nil end
    return name
end

-- emblemFileID is the piece of the tabard model texture, with the emblem off centre. Like the
-- game's own guild frame, cut the emblem out of the centred UI emblem sheet instead: 16 x 16
-- emblems of 64px on a 1024px sheet, picked by emblemStyle.
local GUILD_EMBLEM_SHEET = 459023 -- Interface\GuildFrame\GuildEmblemsLG_01
local EMBLEM_CELL, EMBLEM_COLUMNS = 64 / 1024, 16
local function SetGuildEmblem(tex, info)
    local style = info.emblemStyle
    if IsSecret(style) or type(style) ~= "number" or style < 0 then
        tex:SetTexture(info.emblemFileID)
        tex:SetTexCoord(0, 1, 0, 1)
        return
    end
    tex:SetTexture(GUILD_EMBLEM_SHEET)
    local x = (style % EMBLEM_COLUMNS) * EMBLEM_CELL
    local y = math.floor(style / EMBLEM_COLUMNS) * EMBLEM_CELL
    tex:SetTexCoord(x, x + EMBLEM_CELL, y, y + EMBLEM_CELL)
end

-- The emblem takes the tabard's emblem color, on the black plate in the gold ring like the
-- faction crest. Returns the caption width the guild name needs.
local function ShowGuildCrest(crest, info)
    SetGuildEmblem(crest._icon, info)
    crest._icon:SetSize(EMBLEM_SIZE, EMBLEM_SIZE)
    local r, g, b = ColorRGB(info.emblemColor)
    crest._icon:SetVertexColor(r or 1, g or 1, b or 1, 1)
    local w = SetCaption(crest, GuildName())
    crest:Show()
    return w
end

local function RefreshAllCrests()
    for _, hdr in ipairs(_crestHeaders) do
        hdr:UpdateEmblems()
    end
end

local _crestEvents
local function EnsureCrestEvents()
    if _crestEvents or not CreateFrame then return end
    _crestEvents = CreateFrame("Frame")
    for _, ev in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_GUILD_UPDATE", "GUILDTABARD_UPDATE",
        "NEUTRAL_FACTION_SELECT_RESULT" }) do
        pcall(_crestEvents.RegisterEvent, _crestEvents, ev)
    end
    _crestEvents:SetScript("OnEvent", function(_, ev, unit)
        if ev == "PLAYER_GUILD_UPDATE" and unit ~= nil and unit ~= "player" then return end
        RefreshAllCrests()
    end)
    -- A theme or font switch re-applies the caption fonts: measure the ribbons again.
    Theme.OnRestyle("headerCrests", RefreshAllCrests)
end

-- The title sits centred in the title row. A title too long for the room between the two sides
-- first gets a smaller font, then is cut to that room.
local function FitTitle(hdr, title, room)
    local avail = (hdr:GetWidth() or 0) - 2 * room
    title:SetWidth(0)
    for _, size in ipairs(TITLE_SIZES) do
        Theme.SetTitleFont(title, size)
        if avail <= 0 or (title:GetStringWidth() or 0) <= avail then break end
    end
    -- A new font object brings its own color.
    Theme.PaintText(title, "text", 1)
    if avail > 0 and (title:GetStringWidth() or 0) > avail then title:SetWidth(avail) end
    title:ClearAllPoints()
    title:SetPoint("CENTER", hdr, "TOP", 0, -TITLE_ROW_H / 2)
end

-- Whether the title fits the room at its smallest size. Measured on a hidden copy that is never
-- given a width, so the title's own width (set by the last layout) cannot skew the answer.
local function TitleFits(hdr, title, room)
    local probe = hdr._titleProbe
    if not probe then
        probe = hdr:CreateFontString(nil, "OVERLAY")
        probe:Hide()
        hdr._titleProbe = probe
    end
    Theme.SetTitleFont(probe, TITLE_SIZES[#TITLE_SIZES])
    probe:SetText(title:GetText() or "")
    return (probe:GetStringWidth() or 0) <= (hdr:GetWidth() or 0) - 2 * room
end

local function HideCaption(crest)
    crest._ribbon:Hide()
    crest._caption:Hide()
end

-- The painted title row: the bag in a ring, the title on a stroke of gold, a thin gold rule below.
local function PaintTitle(hdr, title, closeBtn)
    local shared = Painted.SHARED
    local gold = Painted.TINT
    hdr._bg:Hide()
    hdr._band:Hide()
    local stroke = Painted.Stroke(hdr, shared .. "stroke.tga", "BACKGROUND", 2, gold[1], gold[2], gold[3], 0.55)
    stroke:SetPoint("TOPLEFT", hdr, "TOPLEFT", 55, -9)
    stroke:SetSize(300, 52)
    local disc = hdr:CreateTexture(nil, "ARTWORK", nil, 1)
    disc:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
    disc:SetVertexColor(0.047, 0.039, 0.035, 1)
    disc:SetSize(58, 58)
    disc:SetPoint("CENTER", hdr, "TOPLEFT", 46, -36)
    local bag = hdr:CreateTexture(nil, "ARTWORK", nil, 2)
    bag:SetTexture("Interface\\Buttons\\Button-Backpack-Up")
    bag:SetSize(40, 40)
    bag:SetPoint("CENTER", disc, "CENTER", 0, 0)
    if hdr.CreateMaskTexture and bag.AddMaskTexture then
        local mask = hdr:CreateMaskTexture()
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE",
            "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(bag)
        bag:AddMaskTexture(mask)
    end
    local ring = hdr:CreateTexture(nil, "ARTWORK", nil, 3)
    ring:SetTexture(shared .. "ring.tga")
    ring:SetSize(74, 74)
    ring:SetPoint("CENTER", disc, "CENTER", 0, 0)
    hdr._ring = ring
    local rule = Painted.Rule(hdr, 0.66)
    rule:SetPoint("TOPLEFT", hdr, "TOPLEFT", 24, -72)
    rule:SetPoint("TOPRIGHT", hdr, "TOPRIGHT", -24, -72)

    title:SetWidth(0)
    Theme.SetTitleFont(title, 25)
    title:ClearAllPoints()
    title:SetPoint("LEFT", hdr, "TOPLEFT", 91, -35)
    closeBtn:ClearAllPoints()
    closeBtn:SetPoint("CENTER", hdr, "TOPRIGHT", -30, -35)
    -- a bare gold cross of its own: the button's icon is repainted with the theme
    closeBtn._icon:SetAlpha(0)
    local cross = closeBtn:CreateTexture(nil, "OVERLAY")
    cross:SetTexture(Painted.OWN .. "close.tga")
    cross:SetSize(14, 14)
    cross:SetPoint("CENTER")
    cross:SetVertexColor(Painted.GOLD[1], Painted.GOLD[2], Painted.GOLD[3], 1)
end

-- Places the faction crest, the guild crest, the title and the close button for the current state.
local function LayoutCrests(hdr, title, closeBtn)
    local faction, guild = hdr._factionCrest, hdr._guildCrest
    -- the painted (Canvas) look: no crests, a medallion with the title, the cross at the right
    local canvas = Painted.On()
    if canvas then
        faction:Hide()
        guild:Hide()
        if not hdr._ring then PaintTitle(hdr, title, closeBtn) end
        title:SetTextColor(Painted.CREAM[1], Painted.CREAM[2], Painted.CREAM[3])
        local parent = hdr:GetParent()
        -- (the side tabs stand out of the window's left edge: they stay on screen with it)
        if parent and parent.SetClampRectInsets then parent:SetClampRectInsets(hdr._tabsReach or 0, 0, 0, 0) end
        return
    end
    -- The player can turn off either crest; its side of the title row is then plain.
    local factionW = Data.GetSetting("showFactionCrest") and ShowFactionCrest(faction)
    if not factionW then faction:Hide() end
    local info = Data.GetSetting("showGuildCrest") and GuildTabard()
    local guildW = info and ShowGuildCrest(guild, info)
    if not info then guild:Hide() end
    -- Both ribbons share one width, so the two sides of the title stay mirror images.
    local ribbonW = math.max(CAPTION_MIN_W, factionW or 0, guildW or 0)
    SetRibbonWidth(faction, ribbonW)
    SetRibbonWidth(guild, ribbonW)
    -- Each side's reach into the title row, from the window edge to the ribbon's (or crest's) inner end.
    local function TitleRoom(reach)
        local leftRoom = factionW and reach or TITLE_ROOM_PLAIN
        local rightRoom = info and reach or TITLE_ROOM_PLAIN
        return math.max(leftRoom, rightRoom) + CLOSE_SIZE + CLOSE_GAP
    end
    local room = TitleRoom(CREST_INNER + ribbonW + 4)
    -- A narrow window cannot hold the title between two ribbons: the ribbons go, the crests stay.
    if (factionW or info) and not TitleFits(hdr, title, room) then
        HideCaption(faction)
        HideCaption(guild)
        room = TitleRoom(CREST_INNER + 4)
    end
    closeBtn:ClearAllPoints()
    FitTitle(hdr, title, room)
    closeBtn:SetPoint("LEFT", title, "RIGHT", CLOSE_GAP, 0)
    -- Keep the crests on screen when the window is pushed against the top edge.
    local parent = hdr:GetParent()
    if parent and parent.SetClampRectInsets then
        local up = (factionW or info) and (CREST_D / 2 + CREST_RISE + 2) or 0
        parent:SetClampRectInsets(0, 0, up, 0)
    end
end

local function CreateCrests(hdr, parent, title, closeBtn)
    hdr._factionCrest = CreateCrest(hdr, parent, "LEFT")
    hdr._guildCrest = CreateCrest(hdr, parent, "RIGHT")
    function hdr:UpdateEmblems()
        self._emblemW = self:GetWidth()
        LayoutCrests(self, title, closeBtn)
    end
    -- Laying out the crests measures several fonts, so a window refresh only does it when the
    -- width changed. Faction, guild and theme changes call UpdateEmblems themselves.
    function hdr:UpdateEmblemsIfChanged()
        if self._emblemW ~= self:GetWidth() then
            self:UpdateEmblems()
        end
    end
    _crestHeaders[#_crestHeaders + 1] = hdr
    EnsureCrestEvents()
    hdr:UpdateEmblems()
end

function Header.Create(parent, opts)
    opts = opts or {}
    local isBank = opts.isBank == true

    local hdr = CreateFrame("Frame", nil, parent)
    TITLE_ROW_H = Data.TITLE_ROW_H
    BUTTON_ROW_Y = -(TITLE_ROW_H + 15)
    hdr:SetHeight(Data.HEADER_H)
    hdr:SetPoint("TOPLEFT", parent, "TOPLEFT", 1, -1)
    hdr:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -1, -1)

    local bg = hdr:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(hdr)
    Theme.Paint(bg, "bar", 0.94)
    hdr._bg = bg

    -- A dark band behind the title that thins out to the right, like a painted title strip.
    local band = hdr:CreateTexture(nil, "BACKGROUND", nil, 1)
    band:SetPoint("TOPLEFT", hdr, "TOPLEFT", 0, 0)
    band:SetPoint("BOTTOMRIGHT", hdr, "TOPRIGHT", 0, -TITLE_ROW_H)
    Theme.Shade(band, "HORIZONTAL", 0.45, 0)
    hdr._band = band

    -- Rows: a large title across the window, then the search box with the action buttons.
    local title = hdr:CreateFontString(nil, "OVERLAY")
    Theme.SetTitleFont(title, 22)
    title:SetPoint("LEFT", hdr, "TOPLEFT", 12, -TITLE_ROW_H / 2)
    title:SetText(opts.title or (isBank and L("bank") or L("inventory")))
    Theme.PaintText(title, "text", 1)
    hdr._title = title

    -- Search box: its left end is set here (or by AttachSidebar), its right end by UpdateButtons,
    -- so it fills the row up to the leftmost button.
    local searchWrap = CreateFrame("Frame", nil, hdr)
    searchWrap:SetHeight(22)
    searchWrap:SetPoint("LEFT", hdr, "TOPLEFT", 10, BUTTON_ROW_Y)
    local sBg = searchWrap:CreateTexture(nil, "BACKGROUND")
    sBg:SetAllPoints(searchWrap)
    Theme.Paint(sBg, "field", 0.92)
    local sBorder = Theme.PaintBorder(CreateInsetBorder(searchWrap, 1), "edge", 0.85)

    if Painted.On() then
        searchWrap:SetHeight(28)
        sBg:Hide()
        Painted.Rounded(searchWrap)
        Painted.RimBorder(sBorder) -- (the accent rim while the box is typed in)
    end

    local searchBox = CreateFrame("EditBox", nil, searchWrap)
    searchBox.monraField = true -- the pad keyboard may fill it
    searchBox:SetPoint("TOPLEFT", 7, -1)
    searchBox:SetPoint("BOTTOMRIGHT", -20, 1)
    searchBox:SetAutoFocus(false)
    Theme.SetFont(searchBox, 11, "")
    Theme.PaintText(searchBox, "text", 1)

    local placeholder = searchWrap:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(placeholder, 11, "")
    placeholder:SetPoint("LEFT", 7, 0)
    placeholder:SetText(L("search_placeholder"))
    Theme.PaintText(placeholder, "dim", 1)

    local clearBtn = CreateFrame("Button", nil, searchWrap)
    clearBtn:SetSize(16, 16)
    clearBtn:SetPoint("RIGHT", -3, 0)
    clearBtn:Hide()
    local clearIcon = clearBtn:CreateTexture(nil, "OVERLAY")
    clearIcon:SetSize(10, 10)
    clearIcon:SetPoint("CENTER")
    clearIcon:SetTexture(TEX_CLOSE)
    Theme.PaintVertex(clearIcon, "muted", 1)
    clearBtn:SetScript("OnEnter", function() clearIcon:SetVertexColor(Theme.Accent()) end)
    clearBtn:SetScript("OnLeave", function() Theme.PaintVertex(clearIcon, "muted", 1) end)

    searchBox:SetScript("OnTextChanged", function(self)
        local txt = self:GetText() or ""
        placeholder:SetShown(txt == "" and not self:HasFocus())
        clearBtn:SetShown(txt ~= "")
        if opts.onSearchChanged then opts.onSearchChanged(txt) end
    end)
    searchBox:SetScript("OnEditFocusGained", function()
        placeholder:Hide()
        local ar, ag, ab = Theme.Accent()
        SetInsetBorderColor(sBorder, ar, ag, ab, 0.95)
    end)
    searchBox:SetScript("OnEditFocusLost", function(self)
        placeholder:SetShown((self:GetText() or "") == "")
        Theme.PaintBorder(sBorder, "edge", 0.85)
    end)
    searchBox:SetScript("OnEnter", function(self)
        ShowWidgetTooltip(self, _G.SEARCH or "Search", L("search_tip"))
    end)
    searchBox:SetScript("OnLeave", HideWidgetTooltip)
    Header.RegisterSearchFocusGuard(searchBox, searchWrap, parent)
    clearBtn:SetScript("OnClick", function()
        searchBox:SetText("")
        searchBox:ClearFocus()
    end)

    hdr._searchWrap = searchWrap
    hdr._searchBox = searchBox
    function hdr:FocusSearch() searchBox:SetFocus() end

    -- Right-aligned action buttons
    local closeBtn = MakeIconButton(hdr, TEX_CLOSE, CLOSE_SIZE, function()
        if opts.onClose then opts.onClose() else parent:Hide() end
    end, CLOSE or "Close")
    CreateCrests(hdr, parent, title, closeBtn)

    local sortBtn
    if opts.hideSort ~= true then
        sortBtn = MakeIconButton(hdr, TEX_SORT, 22, function(self, mouseBtn)
            if mouseBtn == "RightButton" and opts.onSortRightClick then
                opts.onSortRightClick(self)
            elseif opts.onSort then
                opts.onSort(mouseBtn)
            end
        end, function()
            return opts.onSortRightClick and L("sort_btn_tip") or L("sort_items")
        end, true)
        KeepPlate(sortBtn)
        sortBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end

    local junkBtn
    if opts.hideJunk ~= true then
        junkBtn = MakeIconButton(hdr, TEX_COIN, 22, function(_, mouseBtn)
            if CursorHasItem and CursorHasItem() then
                local infoType, itemID = GetCursorInfo()
                if infoType == "item" and itemID then
                    Categories:ToggleJunk(itemID)
                    if ClearCursor then ClearCursor() end
                    if opts.onRefresh then opts.onRefresh() end
                    return
                end
            end
            if mouseBtn == "RightButton" then
                if ns.Merchant and ns.Merchant.IsMerchantOpen and ns.Merchant.IsMerchantOpen() then
                    ns.Merchant.SellJunk(false, true)
                    return
                end
            end
            Select.EnterJunkMarkMode()
        end, L("junk_coin_tip"), true)
        KeepPlate(junkBtn)
        junkBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end

    local sellBtn
    if not isBank and opts.hideSell ~= true then
        sellBtn = CreateFrame("Button", nil, hdr)
        sellBtn:SetHeight(22)
        sellBtn:SetWidth(68)
        sellBtn._bg = sellBtn:CreateTexture(nil, "BACKGROUND")
        sellBtn._bg:SetAllPoints(sellBtn)
        sellBtn._bg:SetColorTexture(0.18, 0.14, 0.06, 0.90)
        sellBtn._border = CreateInsetBorder(sellBtn, 1, 0.90, 0.72, 0.22, 0.90)
        local sLbl = sellBtn:CreateFontString(nil, "OVERLAY")
        Theme.SetFont(sLbl, 10, "")
        sLbl:SetPoint("CENTER")
        sLbl:SetText(L("sell_junk"))
        sLbl:SetTextColor(0.98, 0.84, 0.32, 1)
        sellBtn:SetScript("OnEnter", function(self)
            ShowWidgetTooltip(self, L("sell_junk_tip"))
        end)
        sellBtn:SetScript("OnLeave", HideWidgetTooltip)
        sellBtn:SetScript("OnClick", function()
            if ns.Merchant and ns.Merchant.SellJunk then
                ns.Merchant.SellJunk(false, true)
            end
        end)
        sellBtn:Hide()
    end

    local bagsBtn
    if opts.hideBagsBtn ~= true then
        bagsBtn = MakeIconButton(hdr, TEX_BAG, 22, function(self)
            if opts.onToggleBagsBar then opts.onToggleBagsBar(self) end
        end, L("show_bags"), true)
        KeepPlate(bagsBtn)
    end

    local keyringBtn
    if not isBank and opts.hideKeyring ~= true then
        keyringBtn = MakeIconButton(hdr, TEX_KEY, 22, function()
            if ns.Keyring and ns.Keyring.Toggle then ns.Keyring.Toggle() end
        end, L("keyring"), true)
        KeepPlate(keyringBtn)
    end

    local extraBtns = {}
    if type(opts.extraButtons) == "table" then
        for _, spec in ipairs(opts.extraButtons) do
            local eb = MakeIconButton(hdr, spec.icon, 22, function(self, mb)
                if spec.onClick then spec.onClick(self, mb) end
            end, spec.tip, type(spec.icon) == "number")
            if type(spec.icon) == "number" then KeepPlate(eb) end
            eb._spec = spec
            extraBtns[#extraBtns + 1] = eb
        end
    end

    hdr._buttons = {
        closeBtn = closeBtn,
        sortBtn = sortBtn,
        junkBtn = junkBtn,
        sellBtn = sellBtn,
        bagsBtn = bagsBtn,
        keyringBtn = keyringBtn,
        extraBtns = extraBtns,
    }

    if Painted.On() then
        local tools = {}
        for _, btn in pairs({ sortBtn, junkBtn, bagsBtn, keyringBtn }) do tools[#tools + 1] = btn end
        for _, btn in ipairs(extraBtns) do tools[#tools + 1] = btn end
        for _, btn in ipairs(tools) do
            btn:SetSize(30, 28)
            Painted.Button(btn)
        end
    end

    function hdr:UpdateButtons()
        self:UpdateEmblemsIfChanged()
        if bagsBtn then
            local bagsOpen = opts.isBagsBarOpen ~= nil and opts.isBagsBarOpen() == true
            SetButtonActive(bagsBtn, bagsOpen, Theme.Accent())
        end

        if junkBtn then
            local junkActive = Select.GetMode() == "junk"
            SetButtonActive(junkBtn, junkActive, 0.95, 0.78, 0.22)
        end

        if sortBtn then
            local lockActive = Select.GetMode() == "sortlock"
            SetButtonActive(sortBtn, lockActive, Theme.Accent())
        end

        -- Right-aligned on the second row; a button docked elsewhere (the footer) only shows or hides.
        local anchor
        local function Place(btn, shown)
            if not btn then return end
            btn:SetShown(shown)
            if shown and not btn._docked then
                btn:ClearAllPoints()
                if anchor then
                    btn:SetPoint("RIGHT", anchor, "LEFT", -4, 0)
                else
                    btn:SetPoint("RIGHT", hdr, "TOPRIGHT", Painted.On() and -31 or -8, BUTTON_ROW_Y)
                end
                anchor = btn
            end
        end

        -- Placed right to left: the Junk Marker sits just right of Sort.
        if junkBtn then Place(junkBtn, true) end
        if sortBtn then Place(sortBtn, true) end
        if sellBtn then Place(sellBtn, (not isBank) and ns.Merchant and ns.Merchant.IsMerchantOpen and ns.Merchant.IsMerchantOpen() == true) end
        if keyringBtn then Place(keyringBtn, true) end
        for _, eb in ipairs(extraBtns) do
            local sp = eb._spec
            local isAct = sp and sp.isActive and sp.isActive() == true
            eb._active = isAct
            if isAct then
                SetInsetBorderColor(eb._border, Theme.Accent())
            else
                Theme.PaintBorder(eb._border, "edge", eb._restBorder or 0.85)
            end
            local showIt = not (sp and sp.isShown) or sp.isShown() == true
            Place(eb, showIt)
        end
        -- Placed last, so it is the first button after the search box.
        if bagsBtn then Place(bagsBtn, true) end

        if anchor then
            searchWrap:SetPoint("RIGHT", anchor, "LEFT", -SEARCH_GAP, 0)
        else
            searchWrap:SetPoint("RIGHT", hdr, "TOPRIGHT", Painted.On() and -31 or -10, BUTTON_ROW_Y)
        end
    end

    -- The search box starts right of the window's sidebar column.
    function hdr:AttachSidebar(sb)
        if sb._tabsReach then
            self._tabsReach = sb._tabsReach
            local window = self:GetParent()
            if window and window.SetClampRectInsets then window:SetClampRectInsets(sb._tabsReach, 0, 0, 0) end
        end
        searchWrap:SetPoint("LEFT", sb, "TOPRIGHT", 10, BUTTON_ROW_Y + TITLE_ROW_H)
    end

    function hdr:ClearSearch()
        searchBox:SetText("")
        searchBox:ClearFocus()
    end

    hdr:UpdateButtons()
    return hdr
end
