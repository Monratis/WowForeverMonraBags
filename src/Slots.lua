local _, ns = ...

local L = ns.L
local COLORS = ns.COLORS
local IsSecret = ns.IsSecret
local QualityColor = ns.QualityColor
local CreateInsetBorder = ns.CreateInsetBorder
local SetInsetBorderColor = ns.SetInsetBorderColor
local PinItemButtonLevel = ns.PinItemButtonLevel
local Theme = ns.Theme
local Categories = ns.CategoryManager
local Data = ns.Data

local Slots = {}
ns.Slots = Slots

local ADDON_MEDIA = "Interface\\AddOns\\MonraBagSystem\\media\\"
local TEX_SLOT_BG    = ADDON_MEDIA .. "slot-bg"
local TEX_COIN       = ADDON_MEDIA .. "coin"
local TEX_TOTEM_RUNE = ADDON_MEDIA .. "totem-rune-border"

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

function Slots.FormatStackCount(count, isRecentGained)
    if not count or count <= 1 then
        if isRecentGained and count == 1 then return "+1" end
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
    AddInnerShade(ov, ICON_INSET, ICON_SHADE_ALPHA)

    -- Carved Shamanic runic border overlay for Shaman totems (elemental or Shamanic blue).
    local totemBorder = ov:CreateTexture(nil, "ARTWORK", nil, 6)
    totemBorder:SetAllPoints(ov)
    totemBorder:SetTexture(TEX_TOTEM_RUNE)
    totemBorder:SetTexCoord(0, 1, 0, 1)
    totemBorder:Hide()

    local matCorners = CreateMaterialCorners(ov)

    -- Corners: stack count top-right, status badges top-left, item level bottom-right,
    -- bind text and the sort lock bottom-left.
    local ilvl = ov:CreateFontString(nil, "OVERLAY")
    ilvl:SetPoint("BOTTOMRIGHT", -2, 2)
    ilvl:SetJustifyH("RIGHT")
    ilvl:Hide()

    local bind = ov:CreateFontString(nil, "OVERLAY")
    bind:SetPoint("BOTTOMLEFT", 3, 3)
    bind:SetJustifyH("LEFT")
    bind:Hide()

    local count = ov:CreateFontString(nil, "OVERLAY")
    count:SetPoint("TOPRIGHT", -2, -2)
    count:SetJustifyH("RIGHT")
    count:Hide()

    local junkCoin = ov:CreateTexture(nil, "OVERLAY", nil, 4)
    junkCoin:SetSize(13, 13)
    junkCoin:SetPoint("TOPLEFT", 2, -2)
    junkCoin:SetTexture(TEX_COIN)
    junkCoin:Hide()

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

    m.overlay = {
        frame       = ov,
        bg          = bg,
        border      = border,
        totemBorder = totemBorder,
        matCorners  = matCorners,
        ilvl        = ilvl,
        bind        = bind,
        count       = count,
        junkCoin    = junkCoin,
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
    local tiny  = math.max(8, math.floor(slotSize * 0.24 + 0.5))
    Theme.SetFont(ov.ilvl, small, "OUTLINE")
    Theme.SetFont(ov.bind, tiny, "OUTLINE")
    Theme.SetFont(ov.count, small, "OUTLINE")
    Theme.SetFont(ov.obsoleteTag, small, "OUTLINE")
    ov.obsoleteTag:SetText("RP")
end

-------------------------------------------------------------------------------
--  Strip default Blizzard rounded slot textures cleanly
-------------------------------------------------------------------------------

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

    if btn.RegisterForClicks then
        btn:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
    end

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
        if mouseBtn == "LeftButton" and IsAltKeyDown and IsAltKeyDown()
            and Data.GetSetting("flashFind") ~= false
            and not (CursorHasItem and CursorHasItem()) and itemID then
            Slots.BroadcastFlashFind(itemID)
            return
        end
        if mouseBtn == "MiddleButton" and meta.data and meta.data.itemLink then
            local nowPinned = Data.TogglePin(meta.data.itemLink, itemID)
            if ns.BagWindow and ns.BagWindow.RefreshIfShown then ns.BagWindow.RefreshIfShown() end
            if ns.BankWindow and ns.BankWindow.RefreshIfShown then ns.BankWindow.RefreshIfShown() end
            if nowPinned then
                Slots.FlashPinFeedback(self, true)
            end
            return
        end
        if mouseBtn == "RightButton" and meta.isBank == false then
            if ns.BankWindow and ns.BankWindow.HandleBagRightClick then
                ns.BankWindow.HandleBagRightClick(meta.bag, meta.slot)
            end
        end
    end)

    btn:HookScript("OnEnter", function(self)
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

local function CreateSecureItemButton(parent)
    _uniqueSeq = _uniqueSeq + 1
    local name = "MonraBagItemBtn" .. _uniqueSeq
    local btn = CreateFrame("ItemButton", name, parent, "ContainerFrameItemButtonTemplate")
    btn:Hide()
    SkinBlizzardItemButton(btn)
    return btn
end

function Slots.PreWarmItemButtons(targetCount, defaultParent)
    if InCombatLockdown and InCombatLockdown() then
        _pendingPreWarm = math.max(_pendingPreWarm, targetCount)
        return
    end
    local parent = defaultParent or UIParent
    local bucket = PoolBucket(parent)
    while _pooledCount < targetCount do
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

local function ApplySlotSizeAndLevels(btn, m, parent, size)
    if m._size ~= size then
        m._size = size
        btn:SetSize(size, size)
        local badge = math.max(12, math.floor(size * 0.4 + 0.5))
        m.overlay.questTag:SetSize(badge, badge)
    end
    local targetLevel = (parent and parent.GetFrameLevel and parent:GetFrameLevel() or 1) + 2
    if btn:GetFrameLevel() ~= targetLevel then
        PinItemButtonLevel(btn, targetLevel)
    end
    m.overlay.frame:SetFrameLevel(targetLevel + 2)
    if m.overlay.useGlow then m.overlay.useGlow:SetFrameLevel(targetLevel + 3) end
    if m.overlay.tradeGlow then m.overlay.tradeGlow:SetFrameLevel(targetLevel + 4) end
    Slots.ApplyOverlayFonts(m.overlay, size)
end

-- Clears every badge and glow of a slot; shared by pooled buttons and combat-safe fixed buttons.
local function HideOverlayBadges(m)
    if m.overlay then
        m.overlay.selectHl:Hide()
        m.overlay.ilvl:Hide()
        m.overlay.bind:Hide()
        m.overlay.count:Hide()
        m.overlay.junkCoin:Hide()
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
    end
end

local function ResetReleasedButton(m, btn)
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
    HideOverlayBadges(m)
    btn:SetAlpha(1)
    btn:Hide()
    btn:ClearAllPoints()
end

function Slots.AcquireItemButton(bagParent, bagID, slotID, size)
    -- Prefer a pooled button already under bagParent so refreshes skip SetParent churn.
    local bucket = _itemPoolByParent[bagParent]
    local btn = bucket and table.remove(bucket)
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
        if InCombatLockdown and InCombatLockdown() then
            return nil
        end
        btn = CreateSecureItemButton(bagParent)
    end
    if InCombatLockdown and InCombatLockdown() and btn.IsProtected and btn:IsProtected() then
        local curBucket = PoolBucket((btn.GetParent and btn:GetParent()) or bagParent)
        curBucket[#curBucket + 1] = btn
        _pooledCount = _pooledCount + 1
        return nil
    end
    if btn:GetParent() ~= bagParent then
        btn:SetParent(bagParent)
    end
    if btn:GetID() ~= slotID then
        btn:SetID(slotID)
    end
    local m = Meta(btn)
    m.bag = bagID
    m.slot = slotID
    m.inPool = false
    ApplySlotSizeAndLevels(btn, m, bagParent, size)
    btn:Show()
    return btn
end

-- Combat cannot create, move or hide secure buttons, so the combat deck owns one button per
-- bag slot for good. It sits under a carrier whose ID is the bag, like Blizzard's own bag frames.
function Slots.AcquireFixedItemButton(carrier, slotID, size)
    local btn = CreateSecureItemButton(carrier)
    btn:SetID(slotID)
    local m = Meta(btn)
    m.bag = carrier:GetID()
    m.slot = slotID
    m.inPool = false
    ApplySlotSizeAndLevels(btn, m, carrier, size)
    btn:Show()
    return btn
end

function Slots.ResizeFixedItemButton(btn, size)
    ApplySlotSizeAndLevels(btn, Meta(btn), btn:GetParent(), size)
end

-- Safe in combat: only changes what the button shows. An empty slot is dimmed because a
-- protected button cannot be hidden.
function Slots.UpdateFixedItemButton(btn, data, matchesSearch)
    local m = Meta(btn)
    if data then
        Slots.UpdateItemSlot(btn, data, { isBank = false, matchesSearch = matchesSearch })
        -- Items with a "Use:" effect (potions, food, trinkets) stay bright so they stand out in a fight.
        local usable = Slots.HasUseEffect(data.info and data.info.itemID, m.link)
        local alpha = usable and 1 or 0.5
        btn:SetAlpha(matchesSearch == false and 0.22 or alpha)
        return
    end
    m.data = nil
    m.link = nil
    m.isJunk = nil
    if btn.SetItemButtonTexture then
        btn:SetItemButtonTexture(nil)
        if btn.SetItemButtonCount then btn:SetItemButtonCount(0) end
    end
    HideOverlayBadges(m)
    btn:SetAlpha(0.18)
end

function Slots.ReleaseItemButton(btn, stashParent)
    if not btn then return true end
    local m = Meta(btn)
    if m.inPool then return true end
    -- A protected button cannot be hidden or re-parented in combat: the caller keeps it.
    if InCombatLockdown and InCombatLockdown() and btn.IsProtected and btn:IsProtected() then
        return false
    end
    ResetReleasedButton(m, btn)
    if stashParent and btn:GetParent() ~= stashParent and not (InCombatLockdown and InCombatLockdown()) then
        btn:SetParent(stashParent)
    end
    local bucket = PoolBucket((btn.GetParent and btn:GetParent()) or stashParent or UIParent)
    bucket[#bucket + 1] = btn
    _pooledCount = _pooledCount + 1
    return true
end

-- Releases every button of `list`; buttons that must stay (combat) are kept, in order.
function Slots.ReleaseItemButtons(list, stashParent)
    local kept = 0
    for i = 1, #list do
        local btn = list[i]
        list[i] = nil
        if not Slots.ReleaseItemButton(btn, stashParent) then
            kept = kept + 1
            list[kept] = btn
        end
    end
end

-- Free slots are translucent plates with a faint light outline: the window shows through them
-- and they still read as a grid.
-- The base plate in the theme's button color keeps them visible on near-black themes (Dark, Midnight),
-- where the translucent texture and outline alone sank into the window and read as a hole.
local EMPTY_FILL_ALPHA, EMPTY_BORDER_ALPHA, EMPTY_SHADE_ALPHA = 0.45, 0.60, 0.25
local EMPTY_BASE_ALPHA = 0.55

local function ResetEmptyLook(m)
    if m.emptyBg then m.emptyBg:SetVertexColor(1, 1, 1, EMPTY_FILL_ALPHA) end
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
    if Data.GetSetting("colorEmptySlots") ~= false and family then
        r, g, b = Data.GetSlotFamilyColor(family)
    end
    if r and m.emptyBg and m.emptyBorder then
        m.emptyBg:SetVertexColor(0.55 + r * 0.45, 0.55 + g * 0.45, 0.55 + b * 0.45, EMPTY_FILL_ALPHA)
        SetInsetBorderColor(m.emptyBorder, r * 0.70, g * 0.70, b * 0.70, 0.60)
    else
        ResetEmptyLook(m)
    end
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

function Slots.AcquireDisplayButton(parent, size)
    local btn = table.remove(_displayPool)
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
            if mouseBtn == "LeftButton" and IsAltKeyDown and IsAltKeyDown()
                and Data.GetSetting("flashFind") ~= false
                and not (CursorHasItem and CursorHasItem()) and itemID then
                Slots.BroadcastFlashFind(itemID)
                return
            end
            if m.customOnClick and m.customOnClick(self, m, mouseBtn) then
                return
            end
            if mouseBtn == "MiddleButton" and m.data and m.data.itemLink then
                local nowPinned = Data.TogglePin(m.data.itemLink, itemID)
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
    ApplySlotSizeAndLevels(btn, m, parent, size)
    btn:Show()
    return btn
end

function Slots.ReleaseDisplayButton(btn)
    if not btn then return end
    local m = Meta(btn)
    if m.inPool then return end
    ResetReleasedButton(m, btn)
    _displayPool[#_displayPool + 1] = btn
end

-------------------------------------------------------------------------------
--  Populate item slot visuals (live Container button OR display button)
-------------------------------------------------------------------------------

-- True when the item has an on-use spell (the "Use:" line in its tooltip).
function Slots.HasUseEffect(itemID, link)
    local getSpell = C_Item.GetItemSpell
    if not getSpell then return false end
    local spellName = getSpell(link or itemID)
    return spellName ~= nil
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
    if not companions or Data.GetSetting("qtpQuestBadges") == false then return nil end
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

function Slots.UpdateItemSlot(btn, data, opts)
    opts = opts or {}
    local m = Meta(btn)
    local ov = EnsureOverlay(btn)
    local info = data.info or {}
    local link = data.itemLink or info.hyperlink
    local itemID = info.itemID
    local quality = info.quality or data._sortQuality or 1
    local count = data._mergedCount or info.stackCount or 1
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
    local isJunk = Categories:IsJunk(itemID, quality, liveBag, slot)
    m.isJunk = isJunk
    local isObsolete = isJunk and Categories:IsObsoleteQuestItem(itemID, liveBag, slot)
    local showJunkIcon = isJunk and not isObsolete and Data.GetSetting("showJunkCoin") ~= false
    local desatJunk = isJunk and Data.GetSetting("desaturateJunk") ~= false

    -- Desaturate / locked state
    if iconTex then
        local locked = (not isReadOnly) and info.isLocked
        local amount = 0
        if locked then
            amount = 1
        elseif desatJunk then
            amount = tonumber(Data.GetSetting("junkDesaturation")) or 0.70
        end
        if iconTex.SetDesaturation then
            iconTex:SetDesaturation(amount)
        else
            iconTex:SetDesaturated(amount > 0)
        end
    end

    -- Unusable red tint
    local unusable = false
    if Data.GetSetting("unusableTint") ~= false and link then
        if isReadOnly then
            unusable = Data.IsItemUnusable(nil, nil, link)
        else
            unusable = Data.IsItemUnusable(bag, slot, link)
        end
    end
    -- Tint the icon itself (not an overlay) so ilvl/bind/count text stays untouched.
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
        isQuest = qInfo and (qInfo.isQuestItem or (qInfo.questID ~= nil and not qInfo.isActive))
    end
    local questKind = CompanionQuestKind(itemID)
    if questKind then isQuest = true end
    if isObsolete then isQuest = false end

    -- Border color: every item gets a frame tinted by its quality, and the slot
    -- background picks up a faint wash of the same color.
    local minQuality = tonumber(Data.GetSetting("qualityBorderMin")) or 2
    local hasQualityBorder = Data.GetSetting("qualityBorder") ~= false and quality >= minQuality
    local qr, qg, qb
    if quality >= 2 then
        qr, qg, qb = QualityColor(quality)
    elseif quality == 0 then
        qr, qg, qb = 0.50, 0.50, 0.52
    else
        qr, qg, qb = 0.72, 0.74, 0.78
    end
    local totemR, totemG, totemB
    if not isJunk and Data.GetSetting("totemRuneBorder") ~= false and Categories and Categories.GetTotemBorderColor then
        totemR, totemG, totemB = Categories:GetTotemBorderColor(data)
    end
    local setID = (not isJunk and Data.GetSetting("setBorder") ~= false and Categories and Categories.GetSlotSetID)
        and Categories:GetSlotSetID(bag, slot, itemID, isReadOnly) or nil
    local isMaterial = not isJunk and Data.GetSetting("materialBorder") ~= false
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
    if unusable and not isJunk and Data.GetSetting("unusableBorder") ~= false then
        SetInsetBorderColor(ov.border, 0.70, 0.30, 0.30, 0.65)
    elseif isJunk then
        SetInsetBorderColor(ov.border, 0.36, 0.36, 0.38, 0.85)
    elseif isQuest and Data.GetSetting("questBorder") ~= false then
        SetInsetBorderColor(ov.border, 0.85, 0.70, 0.15, 0.75)
    elseif totemR then
        SetInsetBorderColor(ov.border, totemR * 0.55, totemG * 0.55, totemB * 0.55, 0.95)
    elseif setID then
        SetInsetBorderColor(ov.border, 0.20, 0.90, 0.78, 0.85)
    elseif hasQualityBorder and quality >= 2 then
        SetInsetBorderColor(ov.border, qr, qg, qb, 1)
    elseif isMaterial then
        SetInsetBorderColor(ov.border, 0.68, 0.52, 0.34, 0.92)
        showMaterialBorder = true
    elseif hasQualityBorder then
        SetInsetBorderColor(ov.border, qr, qg, qb, 1)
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
    local countStr = Slots.FormatStackCount(count, data._recentGained)
    if countStr ~= "" then
        ov.count:SetText(countStr)
        if data._recentGained then
            ov.count:SetTextColor(0.45, 0.95, 0.55, 1)
        elseif data._mergedCount then
            ov.count:SetTextColor(1, 0.90, 0.45, 1)
        else
            ov.count:SetTextColor(1, 1, 1, 1)
        end
        ov.count:Show()
    else
        ov.count:Hide()
    end

    -- Item level (equipment only)
    local showILvl = Data.GetSetting("showItemLevel") ~= false
    if showILvl and data._isGear and (data._sortILvl or 0) > 1 then
        ov.ilvl:SetText(tostring(data._sortILvl))
        local r, g, b = QualityColor(quality)
        ov.ilvl:SetTextColor(r, g, b, 1)
        ov.ilvl:Show()
    else
        ov.ilvl:Hide()
    end

    -- Bind text (only if not junk and not covered by coin)
    local showBind = Data.GetSetting("showBindType") ~= false
    local bindTxt = (showBind and not isJunk and link) and
        Data.GetBindTypeText(not isReadOnly and bag or nil, not isReadOnly and slot or nil, link, info.isBound)
    if bindTxt and bindTxt ~= "" then
        ov.bind:SetText(bindTxt)
        if bindTxt == L("bind_boa") then
            ov.bind:SetTextColor(0.35, 0.82, 1, 1)
        elseif bindTxt == L("bind_boe") then
            ov.bind:SetTextColor(0.45, 0.95, 0.55, 1)
        else
            ov.bind:SetTextColor(0.85, 0.85, 0.88, 1)
        end
        ov.bind:Show()
    else
        ov.bind:Hide()
    end

    -- Junk coin, Quest indicator, Uncollected transmog, Set dot, Lock & New item glow
    local isNew = (not isReadOnly) and not opts.isBank and itemID ~= nil
        and Data.GetSetting("showNewItemGlow") ~= false and Data.IsNewItem(itemID)
    -- Top-left badge priority: junk / quest, then the new-item star, then transmog, then the pin dot.
    local showNewStar = isNew and not showJunkIcon and not isQuest and not isObsolete
    ov.junkCoin:SetShown(showJunkIcon)
    ov.pinDot:SetShown(data.pinned == true and not showJunkIcon and not isQuest and not isObsolete and not showNewStar)
    if ov.setDot then
        ov.setDot:SetShown(setID ~= nil and not ov.ilvl:IsShown())
    end

    -- Quest indicator
    SetQuestLook(ov.questTag, questKind)
    ov.questTag:SetShown(isQuest == true)
    ov.obsoleteTag:SetShown(isObsolete)

    if ov.tmogTag then
        local showTmog = Data.GetSetting("showUncollected") ~= false and not isJunk and not isQuest and not isObsolete
            and not showJunkIcon and not showNewStar and link and itemID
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
    local showUseGlow = isQuest == true and Data.GetSetting("usableQuestGlow") ~= false
        and Slots.HasUseEffect(itemID, link)
    if not showUseGlow and opts.isBank and Data.GetSetting("qtpBankGlow") ~= false and ns.Companions then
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
    if not isReadOnly and btn.Cooldown and C_Container and C_Container.GetContainerItemCooldown then
        local start, duration, enable = C_Container.GetContainerItemCooldown(bag, slot)
        if IsSecret(start) or IsSecret(duration) or IsSecret(enable) then
            if btn.Cooldown.SetCooldown then
                btn.Cooldown:SetCooldown(start, duration)
            end
        elseif CooldownFrame_Set then
            CooldownFrame_Set(btn.Cooldown, start, duration, enable)
        elseif btn.Cooldown.SetCooldown then
            if start and duration and duration > 0 then
                btn.Cooldown:SetCooldown(start, duration)
                btn.Cooldown:Show()
            else
                btn.Cooldown:Hide()
            end
        end
    elseif btn.Cooldown then
        btn.Cooldown:Hide()
    end

    -- Search dim, select highlight, suggested junk & dungeon/raid trade glow
    btn:SetAlpha(opts.matchesSearch == false and 0.22 or 1)
    ov.selectHl:SetShown(opts.highlight == true)
    ov.suggest:SetShown(IsSuggestedJunk(data, link, isJunk, isQuest, opts))
    ApplyTradeGlow(ov, data, opts.isBank == true, isReadOnly)
end

local function ApplyLockDesaturation(btn, m)
    local iconTex = btn.icon or btn.Icon or btn._icon
    if not (iconTex and C_Container and C_Container.GetContainerItemInfo) then return end
    local info = C_Container.GetContainerItemInfo(m.bag, m.slot)
    if not info then return end
    local isJunk = m.isJunk
    if isJunk == nil then
        local quality = info.quality or (m.data and m.data._sortQuality) or 1
        isJunk = Categories:IsJunk(info.itemID, quality, m.bag, m.slot)
        m.isJunk = isJunk
    end
    local amount = 0
    if info.isLocked then
        amount = 1
    elseif isJunk and Data.GetSetting("desaturateJunk") ~= false then
        amount = tonumber(Data.GetSetting("junkDesaturation")) or 0.70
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

function Slots.UpdateButtonCooldownAndLock(btn)
    if not btn or not btn:IsShown() then return end
    local m = _meta[btn]
    if not m or m.inPool or not m.bag or not m.slot then return end

    if btn.Cooldown and C_Container and C_Container.GetContainerItemCooldown then
        local start, duration, enable = C_Container.GetContainerItemCooldown(m.bag, m.slot)
        if IsSecret(start) or IsSecret(duration) or IsSecret(enable) then
            if btn.Cooldown.SetCooldown then
                btn.Cooldown:SetCooldown(start, duration)
            end
        elseif CooldownFrame_Set then
            CooldownFrame_Set(btn.Cooldown, start, duration, enable)
        end
    end

    ApplyLockDesaturation(btn, m)
    if m.data and m.overlay then
        ApplyTradeGlow(m.overlay, m.data, m.isBank == true, m.isReadOnly == true)
    end
end

local _flashToken = 0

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
        btn:SetAlpha(m.matchesSearch == false and 0.22 or 1)
        if m.overlay then
            local countStr = Slots.FormatStackCount(info.stackCount or 1, m.data._recentGained)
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
