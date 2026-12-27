local _, ns = ...

local IsSecret = ns.IsSecret
local QualityColor = ns.QualityColor
local CreateInsetBorder = ns.CreateInsetBorder
local SetInsetBorderColor = ns.SetInsetBorderColor
local PinItemButtonLevel = ns.PinItemButtonLevel
local Theme = ns.Theme
local Categories = ns.CategoryManager
local Data = ns.Data
local Upgrades = ns.Upgrades

local Slots = {}
ns.Slots = Slots

local ADDON_MEDIA = "Interface\\AddOns\\MonraUIBags\\media\\"
local TEX_SLOT_BG    = ADDON_MEDIA .. "slot-bg"
local TEX_TOTEM_RUNE = ADDON_MEDIA .. "totem-rune-border"
-- A window that wants only some of the bags' items (the auction house's sell page) hands in keep(bag, slot):
-- what it turns down is greyed. Live bags only, never the bank.
local _keep

local function FilteredOut(m)
    if not (_keep and m.bag and m.slot) or m.isReadOnly or m.isBank then return false end
    return _keep(m.bag, m.slot) == false
end

function Slots.SetFilter(keep)
    if _keep == keep then return false end
    _keep = keep
    return true
end

function Slots.Alpha(m)
    if FilteredOut(m) then return 0.3 end
    return m.matchesSearch == false and 0.22 or 1
end

-- How much color junk icons lose.
local JUNK_DESATURATION = 0.70

-------------------------------------------------------------------------------
--  Weak metadata table (never attach addon fields onto Blizzard item buttons)
-------------------------------------------------------------------------------

local _meta = setmetatable({}, { __mode = "k" })

local function Meta(btn)
    local m = _meta[btn]
    if not m then
        m = {}
        _meta[btn] = m
    end
    return m
end

Slots.Meta = Meta

-------------------------------------------------------------------------------
--  Count formatter
-------------------------------------------------------------------------------

function Slots.FormatStackCount(count)
    if IsSecret(count) or not count or count <= 1 then
        return ""
    end
    local txt
    if count >= 10000 then
        txt = math.floor(count / 1000) .. "k"
    elseif count >= 1000 then
        txt = string.format("%.1fk", count / 1000):gsub("%.0k$", "k")
    else
        txt = tostring(count)
    end
    if isRecentGained then
        return "+" .. txt
    end
    return txt
end

-------------------------------------------------------------------------------
--  Safe visual overlay layer attached via weak reference (outside taint path)
-------------------------------------------------------------------------------

-- Round mask, tinted for small round badges.
local TEX_ROUND = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

-- A soft inner shadow along the slot edges, so icons (and empty slots) look sunk into the
-- window instead of pasted on top of it.
local ICON_INSET, ICON_SHADE_PX, ICON_SHADE_ALPHA = 2, 5, 0.42
local ICON_SHADE_SIDES = {
    { "TOPLEFT", "TOPRIGHT", "VERTICAL", 0, 1 },
    { "BOTTOMLEFT", "BOTTOMRIGHT", "VERTICAL", 1, 0 },
    { "TOPLEFT", "BOTTOMLEFT", "HORIZONTAL", 1, 0 },
    { "TOPRIGHT", "BOTTOMRIGHT", "HORIZONTAL", 0, 1 },
}

-- The painted look's slot: a rounded dark plate under a rounded rim in the item's colour.
local function PaintSlot(frame, plate)
    plate:SetTexture(ns.Painted.SHARED .. "box4.tga")
    if plate.SetTextureSliceMargins then plate:SetTextureSliceMargins(6, 6, 6, 6) end
    ns.Painted.RimBorder(frame)
end

local function AddInnerShade(frame, inset, alpha)
    for _, side in ipairs(ICON_SHADE_SIDES) do
        local tex = frame:CreateTexture(nil, "ARTWORK", nil, -1)
        for i = 1, 2 do
            local point = side[i]
            tex:SetPoint(point, frame, point, point:find("LEFT") and inset or -inset,
                point:find("TOP") and -inset or inset)
        end
        if side[3] == "VERTICAL" then tex:SetHeight(ICON_SHADE_PX) else tex:SetWidth(ICON_SHADE_PX) end
        Theme.Shade(tex, side[3], side[4] * alpha, side[5] * alpha)
    end
end

local MAT_CORNER_POINTS = { "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }

-- Reinforced brass corner brackets over the bronze material border; stays inside the 2px rim.
local function CreateMaterialCorners(ov)
    local f = CreateFrame("Frame", nil, ov)
    f:SetAllPoints(ov)
    f:EnableMouse(false)
    f:SetFrameLevel((ov:GetFrameLevel() or 1) + 1)
    for _, pt in ipairs(MAT_CORNER_POINTS) do
        local h = f:CreateTexture(nil, "OVERLAY", nil, 7)
        h:SetSize(6, 1)
        h:SetPoint(pt, f, pt, 0, 0)
        h:SetColorTexture(0.94, 0.78, 0.48, 0.95)

        local v = f:CreateTexture(nil, "OVERLAY", nil, 7)
        v:SetSize(1, 6)
        v:SetPoint(pt, f, pt, 0, 0)
        v:SetColorTexture(0.94, 0.78, 0.48, 0.95)

        local r = f:CreateTexture(nil, "OVERLAY", nil, 7)
        r:SetSize(2, 2)
        r:SetPoint(pt, f, pt, 0, 0)
        r:SetColorTexture(0.96, 0.84, 0.56, 0.95)
    end
    f:Hide()
    return f
end

local function EnsureOverlay(btn)
    local m = Meta(btn)
    if m.overlay then return m.overlay end

    local ov = CreateFrame("Frame", nil, btn)
    ov:SetAllPoints(btn)
    ov:EnableMouse(false)
    ov:SetFrameLevel((btn:GetFrameLevel() or 1) + 2)

    local bg = btn:CreateTexture(nil, "BACKGROUND", nil, -6)
    bg:SetAllPoints(btn)
    bg:SetTexture(TEX_SLOT_BG)
    bg:SetVertexColor(1, 1, 1, 1)

    local border = Theme.PaintBorder(CreateInsetBorder(ov, 1), "edge", 0.85)
    if ns.Painted.On() then PaintSlot(ov, bg) end
    AddInnerShade(ov, ICON_INSET, ICON_SHADE_ALPHA)

    -- Carved Shamanic runic border overlay for Shaman totems (elemental or Shamanic blue).
    local totemBorder = ov:CreateTexture(nil, "ARTWORK", nil, 6)
    totemBorder:SetAllPoints(ov)
    totemBorder:SetTexture(TEX_TOTEM_RUNE)
    totemBorder:SetTexCoord(0, 1, 0, 1)
    totemBorder:Hide()

    local matCorners = CreateMaterialCorners(ov)

    -- Corners: stack count top-right, status badges top-left, item level bottom-right,
    -- and the sort lock bottom-left.
    local ilvl = ov:CreateFontString(nil, "OVERLAY")
    ilvl:SetPoint("BOTTOMRIGHT", -2, 2)
    ilvl:SetJustifyH("RIGHT")
    ilvl:Hide()

    local count = ov:CreateFontString(nil, "OVERLAY")
    count:SetPoint("TOPRIGHT", -2, -2)
    count:SetJustifyH("RIGHT")
    count:Hide()

    local pinDot = ov:CreateTexture(nil, "OVERLAY", nil, 5)
    pinDot:SetSize(7, 7)
    pinDot:SetPoint("TOPLEFT", 3, -3)
    pinDot:SetColorTexture(0.95, 0.78, 0.18, 0.95)
    pinDot:Hide()

    -- Small quest badge in the top-left corner, clear of the stack count.
    local questTag = ov:CreateTexture(nil, "OVERLAY", nil, 5)
    questTag:SetPoint("TOPLEFT", 1, -1)
    questTag:SetSize(14, 14)
    if questTag.SetAtlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("QuestNormal") then
        questTag:SetAtlas("QuestNormal")
    else
        questTag:SetTexture("Interface\\GossipFrame\\AvailableQuestIcon")
    end
    questTag:Hide()

    -- "RP" badge on quest items no quest needs any more: they count as junk and can be deleted.
    local obsoleteTag = ov:CreateFontString(nil, "OVERLAY")
    obsoleteTag:SetPoint("TOPLEFT", 2, -3)
    obsoleteTag:SetJustifyH("LEFT")
    obsoleteTag:SetTextColor(1, 0.35, 0.30)
    obsoleteTag:Hide()

    -- Thin gold frame that pulses on quest items with an on-use effect; it stays
    -- inside the slot so it never covers neighbours or the corner badges.
    local useGlow = CreateFrame("Frame", nil, ov)
    useGlow:SetAllPoints(ov)
    useGlow:EnableMouse(false)
    CreateInsetBorder(useGlow, 1, 1, 0.82, 0.12, 0.80)
    useGlow:Hide()
    if useGlow.CreateAnimationGroup then
        local pulse = useGlow:CreateAnimationGroup()
        pulse:SetLooping("BOUNCE")
        local fade = pulse:CreateAnimation("Alpha")
        fade:SetFromAlpha(1)
        fade:SetToAlpha(0.3)
        fade:SetDuration(0.9)
        fade:SetSmoothing("IN_OUT")
        useGlow._pulse = pulse
    end

    local hoverHl = ov:CreateTexture(nil, "HIGHLIGHT")
    hoverHl:SetPoint("TOPLEFT", 1, -1)
    hoverHl:SetPoint("BOTTOMRIGHT", -1, 1)
    hoverHl:SetColorTexture(1, 1, 1, 0.12)

    local selectHl = ov:CreateTexture(nil, "OVERLAY", nil, 6)
    selectHl:SetAllPoints(ov)
    selectHl:SetColorTexture(0.05, 0.82, 0.62, 0.26)
    selectHl:Hide()

    -- Junk Mark Mode with Who Won That: an orange frame on cheap items that are not junk yet.
    local suggest = CreateFrame("Frame", nil, ov)
    suggest:SetAllPoints(ov)
    suggest:EnableMouse(false)
    CreateInsetBorder(suggest, 2, 1, 0.52, 0.12, 0.95)
    local suggestFill = suggest:CreateTexture(nil, "OVERLAY")
    suggestFill:SetPoint("TOPLEFT", 2, -2)
    suggestFill:SetPoint("BOTTOMRIGHT", -2, 2)
    suggestFill:SetColorTexture(1, 0.52, 0.12, 0.18)
    suggest:Hide()

    -- Pulsing border for class-specific items offered during a dungeon/raid trade
    -- (Mage conjured water/food, Warlock healthstones).
    local tradeGlow = CreateFrame("Frame", nil, ov)
    tradeGlow:SetAllPoints(ov)
    tradeGlow:EnableMouse(false)
    tradeGlow:SetFrameLevel((ov:GetFrameLevel() or 1) + 2)
    CreateInsetBorder(tradeGlow, 2, 0.25, 0.78, 1.00, 0.95)
    local tradeFill = tradeGlow:CreateTexture(nil, "OVERLAY")
    tradeFill:SetPoint("TOPLEFT", 2, -2)
    tradeFill:SetPoint("BOTTOMRIGHT", -2, 2)
    tradeFill:SetColorTexture(0.25, 0.78, 1.00, 0.15)
    tradeGlow._fill = tradeFill
    tradeGlow:Hide()
    if tradeGlow.CreateAnimationGroup then
        local pulse = tradeGlow:CreateAnimationGroup()
        pulse:SetLooping("BOUNCE")
        local fade = pulse:CreateAnimation("Alpha")
        fade:SetFromAlpha(1)
        fade:SetToAlpha(0.32)
        fade:SetDuration(0.8)
        fade:SetSmoothing("IN_OUT")
        tradeGlow._pulse = pulse
    end

    -- Equipment set dot (bottom-right when no item level sits there; gear outside Set Gear too)
    local setDot = ov:CreateTexture(nil, "OVERLAY", nil, 5)
    setDot:SetSize(6, 6)
    setDot:SetPoint("BOTTOMRIGHT", -3, 3)
    setDot:SetColorTexture(0.20, 0.92, 0.80, 0.95)
    setDot:Hide()

    -- Uncollected transmog badge (top-left): a small violet gem on a dark rim. Blizzard's
    -- CosmeticIconFrame atlas is a whole slot frame and shrunk to a badge it left stray pink corners.
    local tmogTag = CreateFrame("Frame", nil, ov)
    tmogTag:SetSize(9, 9)
    tmogTag:SetPoint("TOPLEFT", 2, -2)
    tmogTag:SetFrameLevel(ov:GetFrameLevel() + 1)
    tmogTag:EnableMouse(false)
    local tmogRim = tmogTag:CreateTexture(nil, "OVERLAY", nil, 4)
    tmogRim:SetAllPoints(tmogTag)
    tmogRim:SetTexture(TEX_ROUND)
    tmogRim:SetVertexColor(0.05, 0.02, 0.08, 0.95)
    local tmogGem = tmogTag:CreateTexture(nil, "OVERLAY", nil, 5)
    tmogGem:SetPoint("TOPLEFT", 1.5, -1.5)
    tmogGem:SetPoint("BOTTOMRIGHT", -1.5, 1.5)
    tmogGem:SetTexture(TEX_ROUND)
    tmogGem:SetVertexColor(0.86, 0.50, 1.00, 1)
    tmogTag:Hide()

    -- Sort-lock padlock indicator (bottom-left)
    local lockTag = ov:CreateTexture(nil, "OVERLAY", nil, 6)
    lockTag:SetSize(11, 11)
    lockTag:SetPoint("BOTTOMLEFT", 2, 2)
    lockTag:SetTexture(255353)
    lockTag:Hide()

    -- New since the bags were last closed: a warm inner glow with a small star badge (top-left),
    -- pulsing twice when the window opens and staying lit until hovered or the bags close.
    local newGlow = CreateFrame("Frame", nil, ov)
    newGlow:SetAllPoints(ov)
    newGlow:EnableMouse(false)
    local glowTex = newGlow:CreateTexture(nil, "OVERLAY", nil, 2)
    glowTex:SetPoint("TOPLEFT", 1, -1)
    glowTex:SetPoint("BOTTOMRIGHT", -1, 1)
    if glowTex.SetAtlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("bags-glow-white") then
        glowTex:SetAtlas("bags-glow-white")
        glowTex:SetBlendMode("ADD")
        glowTex:SetVertexColor(1.00, 0.78, 0.30, 0.6)
    else
        glowTex:SetColorTexture(1.00, 0.78, 0.30, 0.18)
    end
    CreateInsetBorder(newGlow, 1, 1.00, 0.82, 0.35, 0.95)
    local newStar = newGlow:CreateTexture(nil, "OVERLAY", nil, 7)
    newStar:SetSize(13, 13)
    newStar:SetPoint("TOPLEFT", 1, -1)
    if newStar.SetAtlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("Bonus-Objective-Star") then
        newStar:SetAtlas("Bonus-Objective-Star")
    else
        newStar:SetSize(6, 6)
        newStar:SetPoint("TOPLEFT", 3, -3)
        newStar:SetColorTexture(1.00, 0.82, 0.35, 0.95)
    end
    newGlow._star = newStar
    newGlow:Hide()
    if newGlow.CreateAnimationGroup then
        local pulse = newGlow:CreateAnimationGroup()
        for i, step in ipairs({ { 1, 0.35 }, { 0.35, 1 }, { 1, 0.35 }, { 0.35, 1 } }) do
            local fade = pulse:CreateAnimation("Alpha")
            fade:SetFromAlpha(step[1])
            fade:SetToAlpha(step[2])
            fade:SetDuration(0.45)
            fade:SetOrder(i)
            fade:SetSmoothing("IN_OUT")
        end
        newGlow._pulse = pulse
    end

    -- Flash Find (Alt+LeftClick) pulse frame
    local flashGlow = CreateFrame("Frame", nil, ov)
    flashGlow:SetAllPoints(ov)
    flashGlow:EnableMouse(false)
    flashGlow:SetFrameLevel((ov:GetFrameLevel() or 1) + 5)
    CreateInsetBorder(flashGlow, 2, 1.00, 0.85, 0.25, 1.00)
    local flashFill = flashGlow:CreateTexture(nil, "OVERLAY")
    flashFill:SetPoint("TOPLEFT", 2, -2)
    flashFill:SetPoint("BOTTOMRIGHT", -2, 2)
    flashFill:SetColorTexture(1.00, 0.85, 0.25, 0.28)
    flashGlow:Hide()
    if flashGlow.CreateAnimationGroup then
        local pulse = flashGlow:CreateAnimationGroup()
        pulse:SetLooping("BOUNCE")
        local fade = pulse:CreateAnimation("Alpha")
        fade:SetFromAlpha(1)
        fade:SetToAlpha(0.15)
        fade:SetDuration(0.32)
        fade:SetSmoothing("IN_OUT")
        flashGlow._pulse = pulse
    end

    -- Bag-hover focus highlight (hovering a bag button in Bags Bar highlights its slots)
    local bagFocusHl = CreateFrame("Frame", nil, ov)
    bagFocusHl:SetAllPoints(ov)
    bagFocusHl:EnableMouse(false)
    bagFocusHl:SetFrameLevel((ov:GetFrameLevel() or 1) + 4)
    bagFocusHl._border = CreateInsetBorder(bagFocusHl, 2, 0.35, 0.85, 1.00, 0.95)
    local bfFill = bagFocusHl:CreateTexture(nil, "OVERLAY")
    bfFill:SetPoint("TOPLEFT", 2, -2)
    bfFill:SetPoint("BOTTOMRIGHT", -2, 2)
    bfFill:SetColorTexture(0.35, 0.85, 1.00, 0.16)
    bagFocusHl:Hide()

    -- Upgrade arrows (top-right, where gear never shows a stack count): Pawn's green bag arrow,
    -- and GearQuest's own arrow beside it.
    local pawnArrow = ov:CreateTexture(nil, "OVERLAY", nil, 7)
    pawnArrow:SetPoint("TOPRIGHT", 0, 0)
    if pawnArrow.SetAtlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("bags-greenarrow") then
        pawnArrow:SetAtlas("bags-greenarrow")
    else
        pawnArrow:SetTexture("Interface\\Buttons\\UI-MicroStream-Green")
    end
    pawnArrow:Hide()

    local gqArrow = ov:CreateTexture(nil, "OVERLAY", nil, 7)
    gqArrow:SetTexture("Interface\\BUTTONS\\Arrow-Up-Up")
    gqArrow:SetTexCoord(0.08, 0.92, 0.02, 0.72)
    gqArrow:SetVertexColor(0.12, 1, 0.12)
    gqArrow:Hide()

    m.overlay = {
        frame       = ov,
        bg          = bg,
        border      = border,
        totemBorder = totemBorder,
        matCorners  = matCorners,
        ilvl        = ilvl,
        count       = count,
        pinDot      = pinDot,
        questTag    = questTag,
        obsoleteTag = obsoleteTag,
        useGlow     = useGlow,
        selectHl    = selectHl,
        suggest     = suggest,
        tradeGlow   = tradeGlow,
        setDot      = setDot,
        tmogTag     = tmogTag,
        lockTag     = lockTag,
        newGlow     = newGlow,
        flashGlow   = flashGlow,
        bagFocusHl  = bagFocusHl,
        pawnArrow   = pawnArrow,
        gqArrow     = gqArrow,
    }
    Slots.ApplyOverlayFonts(m.overlay, 36)
    return m.overlay
end

local _fontEpoch = 1
Theme.OnRestyle(function()
    _fontEpoch = _fontEpoch + 1
end)

function Slots.ApplyOverlayFonts(ov, slotSize)
    if not ov then return end
    slotSize = slotSize or 36
    if ov._fontSize == slotSize and ov._fontEpoch == _fontEpoch then return end
    ov._fontSize = slotSize
    ov._fontEpoch = _fontEpoch
    local small = math.max(9, math.floor(slotSize * 0.27 + 0.5))
    Theme.SetFont(ov.ilvl, small, "OUTLINE")
    Theme.SetFont(ov.count, small, "OUTLINE")
    Theme.SetFont(ov.obsoleteTag, small, "OUTLINE")
    ov.obsoleteTag:SetText("RP")
    local arrow = math.max(12, math.floor(slotSize * 0.40 + 0.5))
    ov.pawnArrow:SetSize(arrow, arrow)
    ov.gqArrow:SetSize(math.floor(arrow * 0.76 + 0.5), arrow)
end

-------------------------------------------------------------------------------
--  Strip default Blizzard rounded slot textures cleanly
-------------------------------------------------------------------------------

-- One "x" for all slots: it sits on the corner of the pinned item under the mouse.
local _unpin

local function HideUnpin(btn)
    if _unpin and (not btn or _unpin.owner == btn) then
        _unpin.owner = nil
        _unpin:Hide()
    end
end

local function UnpinCross()
    if _unpin then return _unpin end
    local b = CreateFrame("Button", nil, UIParent)
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(b)
    bg:SetColorTexture(0.55, 0.10, 0.08, 0.95)
    local label = b:CreateFontString(nil, "OVERLAY")
    label:SetPoint("CENTER", 0, 0)
    b.label = label
    b:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(ns.L("unpin_tip"))
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self)
        if GameTooltip then GameTooltip:Hide() end
        if not (self.owner and self.owner:IsMouseOver()) then HideUnpin() end
    end)
    b:SetScript("OnClick", function(self)
        local owner = self.owner
        HideUnpin()
        if GameTooltip then GameTooltip:Hide() end
        -- (only ever unpins: the slot may have been repainted with another item)
        local meta = owner and _meta[owner]
        if meta and meta.data and meta.data.pinned then Slots.TogglePinOf(owner) end
    end)
    b:Hide()
    _unpin = b
    return b
end

local function ShowUnpin(btn)
    local meta = _meta[btn]
    if not (meta and meta.data and meta.data.pinned) or meta.isReadOnly then return end
    local b = UnpinCross()
    local size = math.max(14, math.floor((meta._size or 36) * 0.42 + 0.5))
    b.owner = btn
    b:SetParent(meta.wrapper or btn)
    b:SetFrameLevel(btn:GetFrameLevel() + 10)
    b:SetSize(size, size)
    b:ClearAllPoints()
    b:SetPoint("TOPRIGHT", btn, "TOPRIGHT", 3, 3)
    Theme.SetFont(b.label, size - 2, "OUTLINE")
    b.label:SetText("×")
    b:Show()
end

local function SkinBlizzardItemButton(btn)
    local m = Meta(btn)
    if m.skinned then return end
    m.skinned = true

    local normal = btn.NormalTexture or (btn.GetNormalTexture and btn:GetNormalTexture())
    if normal then normal:SetAlpha(0) end
    local pushed = btn.GetPushedTexture and btn:GetPushedTexture()
    if pushed then pushed:SetAlpha(0) end
    local hl = btn.GetHighlightTexture and btn:GetHighlightTexture()
    if hl then hl:SetAlpha(0) end
    if btn.SlotBackground then btn.SlotBackground:SetAlpha(0) end
    if btn.IconBorder then btn.IconBorder:SetAlpha(0) end
    if btn.IconOverlay then btn.IconOverlay:SetAlpha(0) end
    if btn.IconOverlay2 then btn.IconOverlay2:SetAlpha(0) end
    if btn.NewItemTexture then btn.NewItemTexture:SetAlpha(0) end
    if btn.BattlepayItemTexture then btn.BattlepayItemTexture:SetAlpha(0) end
    if btn.Count then btn.Count:SetAlpha(0) end

    local icon = btn.icon or btn.Icon
    if icon then
        icon:ClearAllPoints()
        icon:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -2)
        icon:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
        icon:SetTexCoord(0, 1, 0, 1)
    end

    if btn.Cooldown then
        btn.Cooldown:ClearAllPoints()
        btn.Cooldown:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -2)
        btn.Cooldown:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
    end

    -- The game's click handler treats every button but the left one as "use", so the middle button
    -- must never be a click of this button: it pins from the mouse-up instead.
    if btn.RegisterForClicks then
        btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end
    btn:HookScript("OnMouseUp", function(self, mouseBtn)
        if mouseBtn == "MiddleButton" and self:IsMouseOver() then Slots.TogglePinOf(self) end
    end)

    btn:HookScript("PreClick", function(self, mouseBtn)
        local meta = _meta[self]
        if meta and meta.isBank == false and ns.BagSwap then ns.BagSwap.PreClick(meta.bag, meta.slot, mouseBtn) end
    end)
    btn:HookScript("PostClick", function()
        if ns.BagSwap then ns.BagSwap.PostClick() end
    end)

    btn:HookScript("OnClick", function(self, mouseBtn)
        if ns.Header and ns.Header.ClearActiveSearchFocus then
            ns.Header.ClearActiveSearchFocus(false)
        end
        local meta = _meta[self]
        if not meta then return end
        if meta.onSelectClick and meta.onSelectClick(self, meta, mouseBtn) then
            return
        end
        local itemID = meta.data and meta.data.info and meta.data.info.itemID
        -- Alt-click with the Send tab of the mail open attaches the item (Monra UI: Mail, when switched on)
        if mouseBtn == "LeftButton" and IsAltKeyDown and IsAltKeyDown() and MonraUIMail and SendMailFrame
            and SendMailFrame:IsShown() and MonraUI and MonraUI.UI and MonraUI.UI.ModuleOn
            and MonraUI.UI.ModuleOn("skinmail") and meta.data and meta.data.bag then
            MonraUIMail.AttachBagItem(meta.data.bag, meta.data.slot)
            return
        end
        if mouseBtn == "LeftButton" and IsAltKeyDown and IsAltKeyDown()
            and not (CursorHasItem and CursorHasItem()) and itemID then
            Slots.BroadcastFlashFind(itemID)
            return
        end
    end)

    btn:HookScript("OnLeave", function(self)
        if _unpin and _unpin.owner == self and not _unpin:IsMouseOver() then HideUnpin() end
    end)
    btn:HookScript("OnEnter", function(self)
        ShowUnpin(self)
        local meta = _meta[self]
        if not meta or meta.isReadOnly or meta.bag == nil or meta.slot == nil then return end
        if C_NewItems and C_NewItems.IsNewItem and C_NewItems.RemoveNewItem and C_NewItems.IsNewItem(meta.bag, meta.slot) then
            C_NewItems.RemoveNewItem(meta.bag, meta.slot)
        end
        local itemID = meta.data and meta.data.info and meta.data.info.itemID
        if itemID and Data.IsNewItem(itemID) then Data.MarkItemSeen(itemID) end
        if meta.overlay and meta.overlay.newGlow and meta.overlay.newGlow:IsShown() then
            if meta.overlay.newGlow._pulse then meta.overlay.newGlow._pulse:Stop() end
            meta.overlay.newGlow:Hide()
        end
    end)

    EnsureOverlay(btn)
end

-- Pins or unpins the item of a live slot, without clicking the slot.
function Slots.TogglePinOf(btn)
    local meta = _meta[btn]
    local itemID = meta and meta.data and meta.data.info and meta.data.info.itemID
    if not itemID then return end
    local nowPinned = Data.TogglePin(meta.data.itemLink, itemID)
    if ns.BagWindow and ns.BagWindow.RefreshIfShown then ns.BagWindow.RefreshIfShown() end
    if ns.BankWindow and ns.BankWindow.RefreshIfShown then ns.BankWindow.RefreshIfShown() end
    if ns.GuildBankWindow and ns.GuildBankWindow.RefreshIfShown then ns.GuildBankWindow.RefreshIfShown() end
    if nowPinned then Slots.FlashPinFeedback(btn, true) end
end

function Slots.FlashPinFeedback(btn, pinned)
    local ov = EnsureOverlay(btn)
    ov.selectHl:SetColorTexture(pinned and 0.95 or 0.55, pinned and 0.78 or 0.55, pinned and 0.18 or 0.55, 0.45)
    ov.selectHl:Show()
    if C_Timer and C_Timer.After then
        C_Timer.After(0.18, function()
            if ov.selectHl then ov.selectHl:Hide() end
        end)
    end
end

-------------------------------------------------------------------------------
--  Pools for secure ContainerFrameItemButtonTemplate & non-secure visual slots
-------------------------------------------------------------------------------

local _itemPoolByParent = setmetatable({}, { __mode = "k" })
local _pooledCount = 0
local _createdCount = 0
local _emptyPool = {}
local _displayPool = {}
local _pendingPreWarm = 0
local _uniqueSeq = 0

local function PoolBucket(parent)
    local bucket = _itemPoolByParent[parent]
    if not bucket then
        bucket = {}
        _itemPoolByParent[parent] = bucket
    end
    return bucket
end

-- The secure button lives for good inside a plain wrapper frame and only fills it. Combat
-- forbids moving, hiding and re-parenting the secure button itself, but not its wrapper, so the
-- window moves, shows and hides the wrapper and the full layout keeps working in a fight.
-- The wrapper's ID is the bag (the template reads it from its parent), the button's is the slot.
local function CreateSecureItemButton(parent)
    _uniqueSeq = _uniqueSeq + 1
    local name = "MonraBagItemBtn" .. _uniqueSeq
    local wrapper = CreateFrame("Frame", nil, parent)
    wrapper:Hide()
    local btn = CreateFrame("ItemButton", name, wrapper, "ContainerFrameItemButtonTemplate")
    btn:SetAllPoints(wrapper)
    btn:Show()
    btn.QTPArrowOwned = true -- (this tile draws Monra - Quest Buddy's upgrade arrow itself)
    Meta(btn).wrapper = wrapper
    SkinBlizzardItemButton(btn)
    _createdCount = _createdCount + 1
    return btn
end

-- The frame a window places, shows and hides: the wrapper of a secure button, else the button.
local function Outer(btn)
    return _meta[btn] and _meta[btn].wrapper or btn
end

-- Builds secure buttons until `targetCount` exist. Creating one in combat would taint it, so a
-- request made in combat waits for the end of the fight.
function Slots.PreWarmItemButtons(targetCount, defaultParent)
    if InCombatLockdown and InCombatLockdown() then
        _pendingPreWarm = math.max(_pendingPreWarm, targetCount)
        return
    end
    local parent = defaultParent or UIParent
    local bucket = PoolBucket(parent)
    while _createdCount < targetCount do
        bucket[#bucket + 1] = CreateSecureItemButton(parent)
        _pooledCount = _pooledCount + 1
    end
    _pendingPreWarm = 0
end

function Slots.FlushPendingPreWarm(defaultParent)
    if _pendingPreWarm > 0 then
        Slots.PreWarmItemButtons(_pendingPreWarm, defaultParent)
    end
end

-- Places a slot of any kind at an offset of its host; secure buttons move through the wrapper.
function Slots.PlaceButton(btn, host, x, y)
    local f = Outer(btn)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", host, "TOPLEFT", x, y)
end

local function ApplySlotSizeAndLevels(btn, m, parent, size)
    if m._size ~= size then
        m._size = size
        Outer(btn):SetSize(size, size)
        local badge = math.max(12, math.floor(size * 0.4 + 0.5))
        m.overlay.questTag:SetSize(badge, badge)
    end
    local targetLevel = (parent and parent.GetFrameLevel and parent:GetFrameLevel() or 1) + 2
    local wrapper = m.wrapper
    if wrapper and wrapper:GetFrameLevel() ~= targetLevel - 1 then
        wrapper:SetFrameLevel(targetLevel - 1)
    end
    -- The secure button's own level cannot change in combat; it follows its wrapper at the old value.
    local inCombat = InCombatLockdown and InCombatLockdown()
    if not (wrapper and inCombat) and btn:GetFrameLevel() ~= targetLevel then
        PinItemButtonLevel(btn, targetLevel)
    end
    m.overlay.frame:SetFrameLevel(targetLevel + 2)
    if m.overlay.useGlow then m.overlay.useGlow:SetFrameLevel(targetLevel + 3) end
    if m.overlay.tradeGlow then m.overlay.tradeGlow:SetFrameLevel(targetLevel + 4) end
    Slots.ApplyOverlayFonts(m.overlay, size)
end

-- Clears every badge and glow of a slot.
local function HideOverlayBadges(m)
    if m.overlay then
        m.overlay.selectHl:Hide()
        m.overlay.ilvl:Hide()
        m.overlay.count:Hide()
        m.overlay.pinDot:Hide()
        m.overlay.questTag:Hide()
        m.overlay.obsoleteTag:Hide()
        if m.overlay.totemBorder then m.overlay.totemBorder:Hide() end
        if m.overlay.matCorners then m.overlay.matCorners:Hide() end
        if m.overlay.setDot then m.overlay.setDot:Hide() end
        if m.overlay.tmogTag then m.overlay.tmogTag:Hide() end
        if m.overlay.lockTag then m.overlay.lockTag:Hide() end
        if m.overlay.newGlow then
            if m.overlay.newGlow._pulse then m.overlay.newGlow._pulse:Stop() end
            m.overlay.newGlow:Hide()
        end
        if m.overlay.flashGlow then
            if m.overlay.flashGlow._pulse then m.overlay.flashGlow._pulse:Stop() end
            m.overlay.flashGlow:Hide()
        end
        if m.overlay.bagFocusHl then m.overlay.bagFocusHl:Hide() end
        if m.overlay.useGlow._pulse then m.overlay.useGlow._pulse:Stop() end
        m.overlay.useGlow:Hide()
        if m.overlay.tradeGlow._pulse then m.overlay.tradeGlow._pulse:Stop() end
        m.overlay.tradeGlow:SetAlpha(1)
        m.overlay.tradeGlow:Hide()
        m.overlay.suggest:Hide()
        m.overlay.pawnArrow:Hide()
        m.overlay.gqArrow:Hide()
    end
end

local function ClearSlotState(m)
    m.inPool = true
    m.data = nil
    m.link = nil
    m.bag = nil
    m.slot = nil
    m.isBank = nil
    m.isReadOnly = nil
    m.isJunk = nil
    m.matchesSearch = nil
    m.onSelectClick = nil
    m.customOnEnter = nil
    m.customOnClick = nil
    m.customOnDrag = nil
    m.customOnReceiveDrag = nil
end

local function HideReleasedButton(m, btn)
    HideUnpin(btn)
    HideOverlayBadges(m)
    m.paintedBag, m.paintedSlot = nil, nil
    btn:SetAlpha(1)
    local f = Outer(btn)
    f:Hide()
    f:ClearAllPoints()
end

-- A window re-laying out releases every button and takes most of them straight back. Those stay
-- on screen in the meantime: UpdateItemSlot repaints every badge anyway, so hiding ~20 overlay
-- parts per button only to show them again a moment later is wasted work. HideStaleButtons()
-- hides what the new layout did not take.
local _stale = {}

function Slots.HideStaleButtons()
    for i = #_stale, 1, -1 do
        local btn = _stale[i]
        local m = _meta[btn]
        if m.stale then
            m.stale = nil
            HideReleasedButton(m, btn)
        end
        _stale[i] = nil
    end
end

-- The only parts UpdateItemSlot does not set: a running find flash and the bag-bar hover mark.
local function StopTransientGlows(m)
    local ov = m.overlay
    if not ov then return end
    if ov.flashGlow and ov.flashGlow:IsShown() then
        if ov.flashGlow._pulse then ov.flashGlow._pulse:Stop() end
        ov.flashGlow:Hide()
    end
    if ov.bagFocusHl and ov.bagFocusHl:IsShown() then ov.bagFocusHl:Hide() end
end

function Slots.AcquireItemButton(bagParent, bagID, slotID, size)
    -- Prefer a pooled button already under bagParent so refreshes skip SetParent churn.
    local bucket = _itemPoolByParent[bagParent]
    local btn
    -- The button that already shows this slot comes back to it, so a re-layout moves tiles
    -- instead of swapping their contents around.
    for i = bucket and #bucket or 0, 1, -1 do
        local m = _meta[bucket[i]]
        if m.paintedBag == bagID and m.paintedSlot == slotID then
            btn = table.remove(bucket, i)
            break
        end
    end
    btn = btn or (bucket and table.remove(bucket))
    if not btn then
        for _, other in pairs(_itemPoolByParent) do
            if #other > 0 then
                btn = table.remove(other)
                break
            end
        end
    end
    if btn then
        _pooledCount = math.max(0, _pooledCount - 1)
    else
        -- A button made in combat would be tainted: the slot waits for the end of the fight.
        if InCombatLockdown and InCombatLockdown() then
            _pendingPreWarm = math.max(_pendingPreWarm, _createdCount + 1)
            return nil
        end
        btn = CreateSecureItemButton(bagParent)
    end
    local m = Meta(btn)
    local wrapper = m.wrapper
    if wrapper:GetParent() ~= bagParent then
        wrapper:SetParent(bagParent)
    end
    if wrapper:GetID() ~= bagID then
        wrapper:SetID(bagID)
    end
    if btn:GetID() ~= slotID then
        btn:SetID(slotID)
    end
    if m.stale then
        m.stale = nil
        StopTransientGlows(m)
    end
    m.bag = bagID
    m.slot = slotID
    m.inPool = false
    ApplySlotSizeAndLevels(btn, m, bagParent, size)
    wrapper:Show()
    return btn
end

-- `keepShown`: the caller lays out again right away and calls Slots.HideStaleButtons() after.
function Slots.ReleaseItemButton(btn, stashParent, keepShown)
    if not btn then return true end
    local m = Meta(btn)
    if m.inPool then return true end
    ClearSlotState(m)
    if keepShown and not stashParent then
        m.stale = true
        _stale[#_stale + 1] = btn
    else
        HideReleasedButton(m, btn)
    end
    local wrapper = m.wrapper
    if stashParent and wrapper:GetParent() ~= stashParent then
        wrapper:SetParent(stashParent)
    end
    local bucket = PoolBucket(wrapper:GetParent() or stashParent or UIParent)
    bucket[#bucket + 1] = btn
    _pooledCount = _pooledCount + 1
    return true
end

-- Releases every button of `list`.
function Slots.ReleaseItemButtons(list, stashParent, keepShown)
    for i = #list, 1, -1 do
        Slots.ReleaseItemButton(list[i], stashParent, keepShown)
        list[i] = nil
    end
end

-- Free slots are translucent plates with a faint light outline: the window shows through them
-- and they still read as a grid.
-- The base plate in the theme's button color keeps them visible on near-black themes (Dark),
-- where the translucent texture and outline alone sank into the window and read as a hole.
local EMPTY_FILL_ALPHA, EMPTY_BORDER_ALPHA, EMPTY_SHADE_ALPHA = 0.45, 0.60, 0.25
local EMPTY_BASE_ALPHA = 0.55

local function ResetEmptyLook(m)
    if m.emptyBg then
        -- (the painted slot's plate is plain white art: it takes the dark of the canvas)
        if ns.Painted.On() then
            m.emptyBg:SetVertexColor(0.035, 0.030, 0.027, 0.66)
        else
            m.emptyBg:SetVertexColor(1, 1, 1, EMPTY_FILL_ALPHA)
        end
    end
    if m.emptyBorder then Theme.PaintBorder(m.emptyBorder, "edge2", EMPTY_BORDER_ALPHA) end
end

function Slots.AcquireEmptySlot(parent, size)
    local f = table.remove(_emptyPool)
    if not f then
        f = CreateFrame("Button", nil, parent)
        local m = Meta(f)
        local base = f:CreateTexture(nil, "BACKGROUND", nil, -1)
        base:SetAllPoints(f)
        Theme.Paint(base, "btn", EMPTY_BASE_ALPHA)
        local bg = f:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(f)
        bg:SetTexture(TEX_SLOT_BG)
        local border = CreateInsetBorder(f, 1)
        if ns.Painted.On() then
            PaintSlot(f, bg)
            base:Hide()
        end
        AddInnerShade(f, 1, EMPTY_SHADE_ALPHA)
        local hl = f:CreateTexture(nil, "HIGHLIGHT")
        hl:SetPoint("TOPLEFT", 1, -1)
        hl:SetPoint("BOTTOMRIGHT", -1, 1)
        hl:SetColorTexture(1, 1, 1, 0.08)
        m.emptyBg = bg
        m.emptyBorder = border
        ResetEmptyLook(m)
        f:SetScript("OnReceiveDrag", function(self)
            local meta = _meta[self]
            if meta and meta.onDrop then meta.onDrop(self, meta) end
        end)
        f:SetScript("OnClick", function(self)
            if ns.Header and ns.Header.ClearActiveSearchFocus then
                ns.Header.ClearActiveSearchFocus(false)
            end
            local meta = _meta[self]
            if CursorHasItem and CursorHasItem() and meta and meta.onDrop then
                meta.onDrop(self, meta)
            end
        end)
    end
    if f:GetParent() ~= parent then f:SetParent(parent) end
    f:SetSize(size, size)
    local m = Meta(f)
    m.inPool = false
    f:Show()
    return f
end

function Slots.StyleEmptySlot(f, family)
    if not f then return end
    local m = Meta(f)
    local r, g, b
    if family then
        r, g, b = Data.GetSlotFamilyColor(family)
    end
    if r and m.emptyBg and m.emptyBorder then
        if ns.Painted.On() then
            m.emptyBg:SetVertexColor(r * 0.25, g * 0.25, b * 0.25, 0.75)
        else
            m.emptyBg:SetVertexColor(0.55 + r * 0.45, 0.55 + g * 0.45, 0.55 + b * 0.45, EMPTY_FILL_ALPHA)
        end
        SetInsetBorderColor(m.emptyBorder, r * 0.70, g * 0.70, b * 0.70, 0.60)
    else
        ResetEmptyLook(m)
    end
end

-- Dropping the item on the cursor onto an empty plate puts it in that bag slot. One shared
-- handler reads the slot from the plate, so a refresh makes no new function per plate.
local function DropOnContainerSlot(_, meta)
    if CursorHasItem and CursorHasItem() and C_Container and C_Container.PickupContainerItem then
        C_Container.PickupContainerItem(meta.dropBag, meta.dropSlot)
    end
end

function Slots.SetEmptySlotTarget(f, bag, slot)
    local m = Meta(f)
    m.dropBag, m.dropSlot, m.onDrop = bag, slot, DropOnContainerSlot
end

function Slots.ReleaseEmptySlot(f)
    if not f then return end
    local m = Meta(f)
    if m.inPool then return end
    m.inPool = true
    m.onDrop = nil
    ResetEmptyLook(m)
    f:Hide()
    f:ClearAllPoints()
    _emptyPool[#_emptyPool + 1] = f
end

-------------------------------------------------------------------------------
--  Read-only display button (for Bank Snapshot & combat preview)
-------------------------------------------------------------------------------

-- `bag`, `slot`: the slot the caller is about to show, to get back the tile still painted for it.
function Slots.AcquireDisplayButton(parent, size, bag, slot)
    local btn
    for i = slot and #_displayPool or 0, 1, -1 do
        local m = _meta[_displayPool[i]]
        if m.paintedBag == bag and m.paintedSlot == slot then
            btn = table.remove(_displayPool, i)
            break
        end
    end
    btn = btn or table.remove(_displayPool)
    if not btn then
        btn = CreateFrame("Button", nil, parent)
        local icon = btn:CreateTexture(nil, "ARTWORK")
        icon:SetPoint("TOPLEFT", 2, -2)
        icon:SetPoint("BOTTOMRIGHT", -2, 2)
        icon:SetTexCoord(0, 1, 0, 1)
        btn._icon = icon
        EnsureOverlay(btn)
        btn:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
        btn:RegisterForDrag("LeftButton")
        btn:SetScript("OnEnter", function(self)
            local m = _meta[self]
            if not m or not GameTooltip then return end
            if m.customOnEnter then
                m.customOnEnter(self, m)
                return
            end
            if not m.isReadOnly and m.bag ~= nil and m.slot ~= nil and GameTooltip.SetBagItem then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetBagItem(m.bag, m.slot)
                GameTooltip:Show()
            elseif m.link then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetHyperlink(m.link)
                GameTooltip:Show()
            end
        end)
        btn:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
        btn:SetScript("OnDragStart", function(self)
            local m = _meta[self]
            if m and m.customOnDrag then m.customOnDrag(self, m) end
        end)
        btn:SetScript("OnReceiveDrag", function(self)
            local m = _meta[self]
            if m and m.customOnReceiveDrag then m.customOnReceiveDrag(self, m) end
        end)
        btn:SetScript("OnClick", function(self, mouseBtn)
            if ns.Header and ns.Header.ClearActiveSearchFocus then
                ns.Header.ClearActiveSearchFocus(false)
            end
            local m = _meta[self]
            if not m then return end
            if m.onSelectClick and m.onSelectClick(self, m, mouseBtn) then
                return
            end
            local itemID = m.data and m.data.info and m.data.info.itemID
            -- Alt-click with the Send tab of the mail open attaches the item (Monra UI: Mail, when switched on)
            if mouseBtn == "LeftButton" and IsAltKeyDown and IsAltKeyDown() and MonraUIMail and SendMailFrame
                and SendMailFrame:IsShown() and MonraUI and MonraUI.UI and MonraUI.UI.ModuleOn
                and MonraUI.UI.ModuleOn("skinmail") and m.data and m.data.bag then
                MonraUIMail.AttachBagItem(m.data.bag, m.data.slot)
                return
            end
            if mouseBtn == "LeftButton" and IsAltKeyDown and IsAltKeyDown()
                and not (CursorHasItem and CursorHasItem()) and itemID then
                Slots.BroadcastFlashFind(itemID)
                return
            end
            if m.customOnClick and m.customOnClick(self, m, mouseBtn) then
                return
            end
            if mouseBtn == "MiddleButton" and itemID then
                local nowPinned = Data.TogglePin(m.data and m.data.itemLink, itemID)
                if ns.BagWindow and ns.BagWindow.RefreshIfShown then ns.BagWindow.RefreshIfShown() end
                if ns.BankWindow and ns.BankWindow.RefreshIfShown then ns.BankWindow.RefreshIfShown() end
                if nowPinned then
                    Slots.FlashPinFeedback(self, true)
                end
                return
            end
            if not m.link then return end
            if IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then
                ChatEdit_InsertLink(m.link)
            elseif IsModifiedClick and IsModifiedClick("DRESSUP") and DressUpItemLink then
                DressUpItemLink(m.link)
            end
        end)
    end
    if btn:GetParent() ~= parent then btn:SetParent(parent) end
    local m = Meta(btn)
    m.inPool = false
    StopTransientGlows(m)
    ApplySlotSizeAndLevels(btn, m, parent, size)
    btn:Show()
    return btn
end

-- `keepPainted`: the caller lays the same items out again right away, so the badges stay.
function Slots.ReleaseDisplayButton(btn, keepPainted)
    if not btn then return end
    local m = Meta(btn)
    if m.inPool then return end
    ClearSlotState(m)
    if keepPainted then
        btn:Hide()
        btn:ClearAllPoints()
    else
        HideReleasedButton(m, btn)
    end
    _displayPool[#_displayPool + 1] = btn
end

-- Tiles the last layout did not take back must not be reused as painted: their slot may change.
function Slots.ForgetPooledDisplayPaint()
    for _, btn in ipairs(_displayPool) do
        local m = _meta[btn]
        if m.paintedSlot then HideReleasedButton(m, btn) end
    end
end

-------------------------------------------------------------------------------
--  Populate item slot visuals (live Container button OR display button)
-------------------------------------------------------------------------------

-- True when the item has an on-use spell (the "Use:" line in its tooltip).
function Slots.HasUseEffect(itemID, link)
    local getSpell = C_Item and C_Item.GetItemSpell
    if not getSpell then return false end
    local ok, spellName = pcall(getSpell, link or itemID)
    return ok and not IsSecret(spellName) and spellName ~= nil
end

-- Quest Tracker Pro's two looks: the gold "!" for an item that starts a quest you can take (the native look too),
-- and a blue "!" for an item a quest in your log needs.
local function SetQuestLook(tag, kind)
    local needed = kind == "needed"
    if tag.SetDesaturated then tag:SetDesaturated(needed) end
    if needed then
        tag:SetVertexColor(0.45, 0.82, 1, 1)
    else
        tag:SetVertexColor(1, 1, 1, 1)
    end
end

-- "needed" / "starts" from Quest Tracker Pro (nil without it or when badges are off).
local function CompanionQuestKind(itemID)
    local companions = ns.Companions
    if not companions then return nil end
    return companions.QuestState(itemID)
end

local function IsSuggestedJunk(data, link, isJunk, isQuest, opts)
    if isJunk or isQuest or opts.isReadOnly or data.pinned or not link then return false end
    local selector, companions = ns.Select, ns.Companions
    if not (selector and companions and selector.GetMode() == "junk") then return false end
    local info = data.info
    if info and info.hasNoValue then return false end
    return companions.IsSuggestedJunk(link)
end

local function ApplyTradeGlow(ov, data, isBank, isReadOnly)
    local tradeGlow = ov and ov.tradeGlow
    if not tradeGlow then return end
    local tr, tg, tb = Data.GetTradeHighlightColor(data, isBank, isReadOnly)
    if tr then
        SetInsetBorderColor(tradeGlow, tr, tg, tb, 0.95)
        if tradeGlow._fill then
            tradeGlow._fill:SetColorTexture(tr, tg, tb, 0.15)
        end
        tradeGlow:SetAlpha(1)
        tradeGlow:Show()
        if tradeGlow._pulse and not tradeGlow._pulse:IsPlaying() then
            tradeGlow._pulse:Play()
        end
    else
        if tradeGlow._pulse and tradeGlow._pulse:IsPlaying() then
            tradeGlow._pulse:Stop()
        end
        tradeGlow:SetAlpha(1)
        tradeGlow:Hide()
    end
end

-- Shows the bag slot's cooldown on the button. The game sends BAG_UPDATE_COOLDOWN on nearly every
-- spell cast, and most items have no cooldown: a timer that is already idle is left alone instead
-- of being cleared again for every tile on every cast. m.cooldownShown = nil forces an update.
local function ApplyCooldown(btn, m)
    local cd = btn.Cooldown
    if not (cd and C_Container and C_Container.GetContainerItemCooldown) then return end
    local start, duration, enable = C_Container.GetContainerItemCooldown(m.bag, m.slot)
    if IsSecret(start) or IsSecret(duration) or IsSecret(enable) then
        if cd.SetCooldown then cd:SetCooldown(start, duration) end
        m.cooldownShown = true
        return
    end
    local active = (duration or 0) > 0
    if not active and m.cooldownShown == false then return end
    m.cooldownShown = active
    if CooldownFrame_Set then
        CooldownFrame_Set(cd, start, duration, enable)
    elseif cd.SetCooldown then
        if active then
            cd:SetCooldown(start, duration)
            cd:Show()
        else
            cd:Hide()
        end
    end
end

-------------------------------------------------------------------------------
--  Upgrade arrows (Pawn / GearQuest)
-------------------------------------------------------------------------------

local function ShowUpgradeArrows(ov, pawn, gq)
    ov.pawnArrow:SetShown(pawn)
    ov.gqArrow:ClearAllPoints()
    if pawn then
        ov.gqArrow:SetPoint("TOPRIGHT", ov.pawnArrow, "TOPLEFT", 1, -1)
    else
        ov.gqArrow:SetPoint("TOPRIGHT", -2, -2)
    end
    ov.gqArrow:SetShown(gq)
end

-- Tiles Pawn could not answer for yet, keyed to the link they showed, asked again shortly.
local _upgradeRetry = {}
local _upgradeRetryQueued = false
local ApplyUpgradeArrows

local function RetryUpgradeArrows()
    _upgradeRetryQueued = false
    local list = _upgradeRetry
    _upgradeRetry = {}
    for btn, link in pairs(list) do
        local m = _meta[btn]
        if m and not m.inPool and m.link == link and m.overlay then
            ApplyUpgradeArrows(btn, m)
        end
    end
end

function ApplyUpgradeArrows(btn, m)
    local ov = m.overlay
    local link, data = m.link, m.data
    if not (data and data._isGear and link) then
        m.upgradeLink = nil
        ShowUpgradeArrows(ov, false, false)
        return
    end
    local pawn, gq = Upgrades.Check(link)
    if pawn == nil then
        -- Keep what the tile showed for this item, so a busy Pawn does not make the arrow blink.
        pawn = m.upgradeLink == link and ov.pawnArrow:IsShown()
        _upgradeRetry[btn] = link
        if not _upgradeRetryQueued then
            _upgradeRetryQueued = true
            C_Timer.After(0.25, RetryUpgradeArrows)
        end
    end
    m.upgradeLink = link
    ShowUpgradeArrows(ov, pawn == true, gq == true)
end

function Slots.UpdateItemSlot(btn, data, opts)
    if data and not data.pinned then HideUnpin(btn) end
    opts = opts or {}
    local m = Meta(btn)
    local ov = EnsureOverlay(btn)
    local info = data.info or {}
    local link = data.itemLink or info.hyperlink
    local itemID = info.itemID
    local rawQuality = info.quality
    if IsSecret(rawQuality) then rawQuality = nil end
    local quality = rawQuality or data._sortQuality or 1
    local rawCount = data._mergedCount
    if rawCount == nil then
        rawCount = info.stackCount
        if IsSecret(rawCount) then rawCount = nil end
    end
    local count = rawCount or 1
    local bag, slot = data.bag, data.slot
    local isReadOnly = opts.isReadOnly == true

    m.data = data
    m.link = link
    m.bag = bag
    m.slot = slot
    m.isBank = opts.isBank == true
    m.isReadOnly = isReadOnly
    m.matchesSearch = opts.matchesSearch
    m.onSelectClick = opts.onSelectClick

    -- A grip drag or a new search text only moves or dims the tiles: painting each one again
    -- is what made both stutter.
    if opts.relayout and m.paintedBag == bag and m.paintedSlot == slot then
        m.isJunk = m.paintedJunk
        btn:SetAlpha(Slots.Alpha(m))
        return
    end

    -- Texture
    local tex = info.iconFileID or data.icon
    if not tex and itemID and C_Item and C_Item.GetItemIconByID then
        tex = C_Item.GetItemIconByID(itemID)
    elseif not tex and itemID and GetItemIcon then
        tex = GetItemIcon(itemID)
    end

    if btn.SetItemButtonTexture then
        btn:SetItemButtonTexture(tex or 134400)
        if btn.SetItemButtonCount then btn:SetItemButtonCount(0)
        elseif SetItemButtonCount then SetItemButtonCount(btn, 0) end
        if btn.SetItemButtonQuality then btn:SetItemButtonQuality(nil)
        elseif SetItemButtonQuality then SetItemButtonQuality(btn, nil) end
    elseif SetItemButtonTexture and btn.icon then
        SetItemButtonTexture(btn, tex or 134400)
        if SetItemButtonCount then SetItemButtonCount(btn, 0) end
        if SetItemButtonQuality then SetItemButtonQuality(btn, nil) end
    elseif btn._icon then
        btn._icon:SetTexture(tex or 134400)
    end

    local iconTex = btn.icon or btn.Icon or btn._icon
    -- Every tile (secure, combat preview, snapshot) shows the whole icon, frame included, so
    -- icons never change size when combat swaps secure buttons for preview tiles.
    if iconTex and iconTex.SetTexCoord then iconTex:SetTexCoord(0, 1, 0, 1) end
    local liveBag = (not isReadOnly) and bag or nil
    local isJunk = data._isJunk
    if isJunk == nil then
        isJunk = Categories:IsJunk(itemID, quality, liveBag, slot, link)
    end
    m.isJunk = isJunk
    local isObsolete = isJunk and Categories:IsObsoleteQuestItem(itemID, liveBag, slot)
    local desatJunk = isJunk

    -- Desaturate / locked state
    if iconTex then
        local locked = (not isReadOnly) and not IsSecret(info.isLocked) and info.isLocked
        local amount = 0
        if locked then
            amount = 1
        elseif FilteredOut(m) then
            amount = 1
        elseif desatJunk then
            amount = JUNK_DESATURATION
        end
        if iconTex.SetDesaturation then
            iconTex:SetDesaturation(amount)
        else
            iconTex:SetDesaturated(amount > 0)
        end
    end

    -- Unusable red tint
    local unusable = false
    if link then
        if isReadOnly then
            unusable = Data.IsItemUnusable(nil, nil, link)
        else
            unusable = Data.IsItemUnusable(bag, slot, link)
        end
    end
    -- Tint the icon itself (not an overlay) so ilvl/count text stays untouched.
    if iconTex then
        if unusable and not isJunk then
            iconTex:SetVertexColor(1, 0.62, 0.62)
        else
            iconTex:SetVertexColor(1, 1, 1)
        end
    end

    -- Quest items: the game's own flag, and with Quest Tracker Pro what a quest makes of the item.
    local isQuest = false
    if not isReadOnly and bag and slot and C_Container and C_Container.GetContainerItemQuestInfo then
        local qInfo = C_Container.GetContainerItemQuestInfo(bag, slot)
        if qInfo then
            local isQ = not IsSecret(qInfo.isQuestItem) and qInfo.isQuestItem
            local qID = not IsSecret(qInfo.questID) and qInfo.questID ~= nil
            local isActive = not IsSecret(qInfo.isActive) and qInfo.isActive
            isQuest = isQ or (qID and not isActive)
        end
    end
    local questKind = CompanionQuestKind(itemID)
    if questKind then isQuest = true end
    if isObsolete then isQuest = false end

    -- Border color: every item gets a frame tinted by its quality, and the slot
    -- background picks up a faint wash of the same color.
    -- Quality colors, plus the quest / set / material extras.
    local hasQualityBorder = quality >= 2
    local qr, qg, qb
    if hasQualityBorder then qr, qg, qb = QualityColor(quality) end
    local totemR, totemG, totemB
    if not isJunk and Categories and Categories.GetTotemBorderColor then
        totemR, totemG, totemB = Categories:GetTotemBorderColor(data)
    end
    local setID = (not isJunk and Categories and Categories.GetSlotSetID)
        and Categories:GetSlotSetID(bag, slot, itemID, isReadOnly) or nil
    local isMaterial = not isJunk
        and Categories and Categories.IsMaterial and Categories:IsMaterial(data)
    if ov.totemBorder then
        if totemR then
            ov.totemBorder:SetVertexColor(totemR, totemG, totemB, 0.96)
            ov.totemBorder:Show()
        else
            ov.totemBorder:Hide()
        end
    end

    local showMaterialBorder = false
    if unusable and not isJunk then
        SetInsetBorderColor(ov.border, 0.70, 0.30, 0.30, 0.65)
    elseif isJunk then
        SetInsetBorderColor(ov.border, 0.36, 0.36, 0.38, 0.85)
    elseif isQuest then
        SetInsetBorderColor(ov.border, 0.85, 0.70, 0.15, 0.75)
    elseif totemR then
        SetInsetBorderColor(ov.border, totemR * 0.55, totemG * 0.55, totemB * 0.55, 0.95)
    elseif setID then
        SetInsetBorderColor(ov.border, 0.20, 0.90, 0.78, 0.85)
    elseif hasQualityBorder then
        SetInsetBorderColor(ov.border, qr, qg, qb, 1)
    elseif isMaterial then
        SetInsetBorderColor(ov.border, 0.68, 0.52, 0.34, 0.92)
        showMaterialBorder = true
    elseif data.pinned then
        local ar, ag, ab = Theme.Accent()
        SetInsetBorderColor(ov.border, ar, ag, ab, 0.85)
    else
        Theme.PaintBorder(ov.border, "edge", 0.85)
    end
    if ov.matCorners then ov.matCorners:SetShown(showMaterialBorder) end
    -- The slot plate takes a dark shade of the theme, so the gap between the frame and the icon
    -- reads as a clean dark outline rather than a second grey frame.
    local sr, sg, sb = Theme.Role("bg")
    sr, sg, sb = math.min(1, sr * 4), math.min(1, sg * 4), math.min(1, sb * 4)
    if showMaterialBorder then
        ov.bg:SetVertexColor(sr + 0.14, sg + 0.10, sb + 0.06, 1)
    elseif hasQualityBorder and not isJunk then
        ov.bg:SetVertexColor(sr + qr * 0.25, sg + qg * 0.25, sb + qb * 0.25, 1)
    else
        ov.bg:SetVertexColor(sr, sg, sb, 1)
    end

    -- Stack count
    local countStr = Slots.FormatStackCount(count)
    if countStr ~= "" then
        ov.count:SetText(countStr)
        if data._mergedCount then
            ov.count:SetTextColor(1, 0.90, 0.45, 1)
        else
            ov.count:SetTextColor(1, 1, 1, 1)
        end
        ov.count:Show()
    else
        ov.count:Hide()
    end

    -- Item level (equipment only)
    if data._isGear and (data._sortILvl or 0) > 1 then
        ov.ilvl:SetText(tostring(data._sortILvl))
        local r, g, b = QualityColor(quality)
        ov.ilvl:SetTextColor(r, g, b, 1)
        ov.ilvl:Show()
    else
        ov.ilvl:Hide()
    end

    -- Junk coin, Quest indicator, Uncollected transmog, Set dot, Lock & New item glow
    local isNew = (not isReadOnly) and not opts.isBank and itemID ~= nil
        and Data.IsNewItem(itemID)
    -- Top-left badge priority: junk / quest, then the new-item star, then transmog, then the pin dot.
    local showNewStar = isNew and not isQuest and not isObsolete
    ov.pinDot:SetShown(data.pinned == true and not isQuest and not isObsolete and not showNewStar)
    if ov.setDot then
        ov.setDot:SetShown(setID ~= nil and not ov.ilvl:IsShown())
    end

    -- Quest indicator
    SetQuestLook(ov.questTag, questKind)
    ov.questTag:SetShown(isQuest == true)
    ov.obsoleteTag:SetShown(isObsolete)

    if ov.tmogTag then
        local showTmog = not isJunk and not isQuest and not isObsolete
            and not showNewStar and link and itemID
            and Data.IsItemUncollected(not isReadOnly and bag or nil, not isReadOnly and slot or nil, link, itemID)
        ov.tmogTag:SetShown(showTmog == true)
    end

    if ov.lockTag then
        local isSlotLocked = (not isReadOnly) and bag ~= nil and slot ~= nil and Data.IsSlotLocked(bag, slot)
        ov.lockTag:SetShown(isSlotLocked)
    end

    if ov.newGlow then
        if isNew then
            ov.newGlow._star:SetShown(showNewStar)
            ov.newGlow:Show()
            -- Pulse once per opening of the bag window, not on every refresh.
            if ov.newGlow._pulse and Data.ClaimNewItemPulse(itemID) then
                ov.newGlow._pulse:Stop()
                ov.newGlow._pulse:Play()
            end
        else
            if ov.newGlow._pulse then ov.newGlow._pulse:Stop() end
            ov.newGlow:Hide()
        end
    end

    -- The same pulse marks, in the bank, the items a quest in your log needs.
    local showUseGlow = isQuest == true and Slots.HasUseEffect(itemID, link)
    if not showUseGlow and opts.isBank and ns.Companions then
        showUseGlow = ns.Companions.QuestState(itemID) == "needed"
    end
    ov.useGlow:SetShown(showUseGlow)
    if ov.useGlow._pulse then
        if showUseGlow then
            if not ov.useGlow._pulse:IsPlaying() then ov.useGlow._pulse:Play() end
        else
            ov.useGlow._pulse:Stop()
        end
    end

    -- Cooldown (live containers only; handle secret cooldown values safely)
    if not isReadOnly and bag and slot then
        m.cooldownShown = nil -- the button may have shown another item's cooldown
        ApplyCooldown(btn, m)
    elseif btn.Cooldown then
        btn.Cooldown:Hide()
    end

    -- Search dim, select highlight, suggested junk & dungeon/raid trade glow
    btn:SetAlpha(Slots.Alpha(m))
    if opts.highlight == true then
        local hr, hg, hb = Theme.Accent()
        ov.selectHl:SetColorTexture(hr, hg, hb, 0.26)
        ov.selectHl:Show()
    else
        ov.selectHl:Hide()
    end
    ov.suggest:SetShown(IsSuggestedJunk(data, link, isJunk, isQuest, opts))
    ApplyTradeGlow(ov, data, opts.isBank == true, isReadOnly)
    ApplyUpgradeArrows(btn, m)
    m.paintedBag, m.paintedSlot, m.paintedJunk = bag, slot, isJunk
end

local function ApplyLockDesaturation(btn, m)
    local iconTex = btn.icon or btn.Icon or btn._icon
    if not (iconTex and C_Container and C_Container.GetContainerItemInfo) then return end
    local info = C_Container.GetContainerItemInfo(m.bag, m.slot)
    if not info then return end
    local isJunk = m.isJunk
    if isJunk == nil then
        local quality = info.quality or (m.data and m.data._sortQuality)
        isJunk = Categories:IsJunk(info.itemID, quality, m.bag, m.slot, info.hyperlink)
        m.isJunk = isJunk
    end
    local amount = 0
    if not IsSecret(info.isLocked) and info.isLocked then
        amount = 1
    elseif FilteredOut(m) then
        amount = 1
    elseif isJunk then
        amount = JUNK_DESATURATION
    end
    if iconTex.SetDesaturation then
        iconTex:SetDesaturation(amount)
    else
        iconTex:SetDesaturated(amount > 0)
    end
end

function Slots.UpdateButtonLock(btn)
    if not btn or not btn:IsShown() then return end
    local m = _meta[btn]
    if not m or m.inPool or not m.bag or not m.slot then return end
    ApplyLockDesaturation(btn, m)
    if m.data and m.overlay then
        ApplyTradeGlow(m.overlay, m.data, m.isBank == true, m.isReadOnly == true)
    end
end

function Slots.UpdateButtonLocks(buttons, bag, slot)
    if bag ~= nil and slot ~= nil then
        for _, btn in ipairs(buttons) do
            local m = _meta[btn]
            if m and m.bag == bag and m.slot == slot then
                Slots.UpdateButtonLock(btn)
            end
        end
        return
    end
    for _, btn in ipairs(buttons) do
        Slots.UpdateButtonLock(btn)
    end
end

local function LiveMeta(btn)
    if not btn or not btn:IsShown() then return nil end
    local m = _meta[btn]
    if not m or m.inPool or not m.bag or not m.slot then return nil end
    return m
end

-- BAG_UPDATE_COOLDOWN: only the timer. Locks have ITEM_LOCK_CHANGED, and opening or closing a
-- trade redraws the window, which repaints the trade glow.
function Slots.UpdateButtonCooldown(btn)
    local m = LiveMeta(btn)
    if m then ApplyCooldown(btn, m) end
end

function Slots.UpdateButtonCooldownAndLock(btn)
    local m = LiveMeta(btn)
    if not m then return end
    ApplyCooldown(btn, m)
    ApplyLockDesaturation(btn, m)
    if m.data and m.overlay then
        ApplyTradeGlow(m.overlay, m.data, m.isBank == true, m.isReadOnly == true)
    end
end

local _flashToken = 0

-- True in combat once the list holds secure item buttons: they can be neither released nor moved then.
function Slots.HasLockedButtons(buttons)
    return InCombatLockdown and InCombatLockdown() and #buttons > 0
        and buttons[1].IsProtected and buttons[1]:IsProtected()
end

function Slots.TriggerFlashIfMatch(btn, itemID)
    if not btn or not itemID or not btn:IsShown() then return end
    local m = _meta[btn]
    if not m or m.inPool or not m.data or not m.data.info then return end
    if m.data.info.itemID ~= itemID then return end
    local fg = m.overlay and m.overlay.flashGlow
    if not fg then return end
    local ar, ag, ab = Theme.Accent()
    SetInsetBorderColor(fg, ar, ag, ab, 1)
    fg:SetAlpha(1)
    fg:Show()
    if fg._pulse then
        fg._pulse:Stop()
        fg._pulse:Play()
    end
    -- Only the newest flash on this button may hide it; an older timer must not cut a later one short.
    local tok = _flashToken
    fg._flashToken = tok
    C_Timer.After(2.0, function()
        if fg._flashToken ~= tok then return end
        if fg._pulse then fg._pulse:Stop() end
        fg:Hide()
    end)
end

function Slots.BroadcastFlashFind(itemID)
    if not itemID then return end
    _flashToken = _flashToken + 1
    if ns.BagWindow and ns.BagWindow.FlashItemID then ns.BagWindow.FlashItemID(itemID) end
    if ns.BankWindow and ns.BankWindow.FlashItemID then ns.BankWindow.FlashItemID(itemID) end
    if ns.OfflineView and ns.OfflineView.FlashItemID then ns.OfflineView.FlashItemID(itemID) end
    if ns.GuildBankWindow and ns.GuildBankWindow.FlashItemID then ns.GuildBankWindow.FlashItemID(itemID) end
    if ns.Keyring and ns.Keyring.FlashItemID then ns.Keyring.FlashItemID(itemID) end
end

function Slots.HighlightBag(buttons, bagID)
    if not buttons then return end
    local ar, ag, ab = Theme.Accent()
    for _, btn in ipairs(buttons) do
        local m = _meta[btn]
        local hl = m and m.overlay and m.overlay.bagFocusHl
        if hl then
            local show = bagID ~= nil and m.bag == bagID and btn:IsShown()
            if show and hl._border then
                SetInsetBorderColor(hl._border, ar, ag, ab, 0.95)
            end
            hl:SetShown(show)
        end
    end
end

function Slots.UpdateButtonCombatState(btn)
    if not btn or not btn:IsShown() then return end
    local m = _meta[btn]
    if not m or m.inPool or not m.bag or not m.slot then return end
    local info = not m.isReadOnly and C_Container and C_Container.GetContainerItemInfo
        and C_Container.GetContainerItemInfo(m.bag, m.slot)
    if m.data and not m.data._mergedCount and not m.isReadOnly then
        if not info or not info.itemID then
            -- Protected buttons cannot hide in combat; dim and clear badges until combat ends.
            btn:SetAlpha(0.18)
            if m.overlay then
                m.overlay.count:Hide()
                if m.overlay.matCorners then m.overlay.matCorners:Hide() end
                if m.overlay.useGlow._pulse then m.overlay.useGlow._pulse:Stop() end
                m.overlay.useGlow:Hide()
                if m.overlay.tradeGlow._pulse then m.overlay.tradeGlow._pulse:Stop() end
                m.overlay.tradeGlow:SetAlpha(1)
                m.overlay.tradeGlow:Hide()
            end
            return
        end
        btn:SetAlpha(Slots.Alpha(m))
        if m.overlay then
            local countStr = Slots.FormatStackCount(info.stackCount or 1)
            if countStr ~= "" then
                m.overlay.count:SetText(countStr)
                m.overlay.count:Show()
            else
                m.overlay.count:Hide()
            end
        end
    end
    Slots.UpdateButtonCooldownAndLock(btn)
end
