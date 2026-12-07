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
local TEX_SLOT_BG = ADDON_MEDIA .. "slot-bg"
local TEX_COIN    = ADDON_MEDIA .. "coin"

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

local function EnsureOverlay(btn)
    local m = Meta(btn)
    if m.overlay then return m.overlay end

    local ov = CreateFrame("Frame", nil, btn)
    ov:SetAllPoints(btn)
    ov:EnableMouse(false)

    local bg = btn:CreateTexture(nil, "BACKGROUND", nil, -6)
    bg:SetAllPoints(btn)
    bg:SetTexture(TEX_SLOT_BG)
    bg:SetVertexColor(1, 1, 1, 1)

    local border = Theme.PaintBorder(CreateInsetBorder(ov, 1), "edge", 0.85)

    local ilvl = ov:CreateFontString(nil, "OVERLAY")
    ilvl:SetPoint("TOPLEFT", 3, -3)
    ilvl:SetJustifyH("LEFT")
    ilvl:Hide()

    local bind = ov:CreateFontString(nil, "OVERLAY")
    bind:SetPoint("BOTTOMLEFT", 3, 3)
    bind:SetJustifyH("LEFT")
    bind:Hide()

    local count = ov:CreateFontString(nil, "OVERLAY")
    count:SetPoint("BOTTOMRIGHT", -2, 2)
    count:SetJustifyH("RIGHT")
    count:Hide()

    local junkCoin = ov:CreateTexture(nil, "OVERLAY", nil, 4)
    junkCoin:SetSize(13, 13)
    junkCoin:SetPoint("TOPRIGHT", -2, -2)
    junkCoin:SetTexture(TEX_COIN)
    junkCoin:Hide()

    local pinDot = ov:CreateTexture(nil, "OVERLAY", nil, 5)
    pinDot:SetSize(7, 7)
    pinDot:SetPoint("TOPLEFT", 3, -3)
    pinDot:SetColorTexture(0.95, 0.78, 0.18, 0.95)
    pinDot:Hide()

    -- Small quest badge in the top-right corner, clear of the item level text.
    local questTag = ov:CreateTexture(nil, "OVERLAY", nil, 5)
    questTag:SetPoint("TOPRIGHT", -1, -1)
    questTag:SetSize(14, 14)
    if questTag.SetAtlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("QuestNormal") then
        questTag:SetAtlas("QuestNormal")
    else
        questTag:SetTexture("Interface\\GossipFrame\\AvailableQuestIcon")
    end
    questTag:Hide()

    -- "RP" badge on quest items no quest needs any more: they count as junk and can be deleted.
    local obsoleteTag = ov:CreateFontString(nil, "OVERLAY")
    obsoleteTag:SetPoint("TOPRIGHT", -2, -3)
    obsoleteTag:SetJustifyH("RIGHT")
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

    m.overlay = {
        frame       = ov,
        bg          = bg,
        border      = border,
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
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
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
        local meta = _meta[self]
        if not meta then return end
        if meta.onSelectClick and meta.onSelectClick(self, meta, mouseBtn) then
            return
        end
        if mouseBtn == "MiddleButton" and meta.data and meta.data.itemLink then
            local nowPinned = Data.TogglePin(meta.data.itemLink, meta.data.info and meta.data.info.itemID)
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
    if m._size ~= size then
        m._size = size
        btn:SetSize(size, size)
        local badge = math.max(12, math.floor(size * 0.4 + 0.5))
        m.overlay.questTag:SetSize(badge, badge)
    end
    m.bag = bagID
    m.slot = slotID
    m.inPool = false
    local targetLevel = bagParent:GetFrameLevel() + 2
    if btn:GetFrameLevel() ~= targetLevel then
        PinItemButtonLevel(btn, targetLevel)
    end
    Slots.ApplyOverlayFonts(m.overlay, size)
    btn:Show()
    return btn
end

function Slots.ReleaseItemButton(btn, stashParent)
    if not btn then return true end
    local m = Meta(btn)
    if m.inPool then return true end
    -- A protected button cannot be hidden or re-parented in combat: the caller keeps it.
    if InCombatLockdown and InCombatLockdown() and btn.IsProtected and btn:IsProtected() then
        return false
    end
    m.inPool = true
    m.data = nil
    m.bag = nil
    m.slot = nil
    m.isBank = nil
    m.isJunk = nil
    m.onSelectClick = nil
    if m.overlay then
        m.overlay.selectHl:Hide()
        m.overlay.ilvl:Hide()
        m.overlay.bind:Hide()
        m.overlay.count:Hide()
        m.overlay.junkCoin:Hide()
        m.overlay.pinDot:Hide()
        m.overlay.questTag:Hide()
        m.overlay.obsoleteTag:Hide()
        m.overlay.useGlow:Hide()
        m.overlay.suggest:Hide()
    end
    btn:Hide()
    btn:ClearAllPoints()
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

function Slots.AcquireEmptySlot(parent, size)
    local f = table.remove(_emptyPool)
    if not f then
        f = CreateFrame("Button", nil, parent)
        local m = Meta(f)
        local bg = f:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(f)
        bg:SetTexture(TEX_SLOT_BG)
        bg:SetVertexColor(1, 1, 1, 0.55)
        local border = Theme.PaintBorder(CreateInsetBorder(f, 1), "sep", 0.55)
        local hl = f:CreateTexture(nil, "HIGHLIGHT")
        hl:SetPoint("TOPLEFT", 1, -1)
        hl:SetPoint("BOTTOMRIGHT", -1, 1)
        hl:SetColorTexture(1, 1, 1, 0.08)
        m.emptyBg = bg
        m.emptyBorder = border
        f:SetScript("OnReceiveDrag", function(self)
            local meta = _meta[self]
            if meta and meta.onDrop then meta.onDrop(self, meta) end
        end)
        f:SetScript("OnClick", function(self)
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

function Slots.ReleaseEmptySlot(f)
    if not f then return end
    local m = Meta(f)
    if m.inPool then return end
    m.inPool = true
    m.onDrop = nil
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
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        btn._icon = icon
        EnsureOverlay(btn)
        btn:RegisterForClicks("LeftButtonUp")
        btn:SetScript("OnEnter", function(self)
            local m = _meta[self]
            if not m or not m.link or not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink(m.link)
            GameTooltip:Show()
        end)
        btn:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
        btn:SetScript("OnClick", function(self)
            local m = _meta[self]
            if not m or not m.link then return end
            if IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then
                ChatEdit_InsertLink(m.link)
            elseif IsModifiedClick and IsModifiedClick("DRESSUP") and DressUpItemLink then
                DressUpItemLink(m.link)
            end
        end)
    end
    if btn:GetParent() ~= parent then btn:SetParent(parent) end
    btn:SetSize(size, size)
    local m = Meta(btn)
    m.inPool = false
    Slots.ApplyOverlayFonts(m.overlay, size)
    btn:Show()
    return btn
end

function Slots.ReleaseDisplayButton(btn)
    if not btn then return end
    local m = Meta(btn)
    if m.inPool then return end
    m.inPool = true
    m.link = nil
    btn:Hide()
    btn:ClearAllPoints()
    _displayPool[#_displayPool + 1] = btn
end

-------------------------------------------------------------------------------
--  Populate item slot visuals (live Container button OR display button)
-------------------------------------------------------------------------------

-- True when the item has an on-use spell (the "Use:" line in its tooltip).
function Slots.HasUseEffect(itemID, link)
    local getSpell = (C_Item and C_Item.GetItemSpell) or GetItemSpell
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
    if unusable and not isJunk and Data.GetSetting("unusableBorder") ~= false then
        SetInsetBorderColor(ov.border, 0.70, 0.30, 0.30, 0.65)
    elseif isJunk then
        SetInsetBorderColor(ov.border, 0.36, 0.36, 0.38, 0.85)
    elseif isQuest and Data.GetSetting("questBorder") ~= false then
        SetInsetBorderColor(ov.border, 0.85, 0.70, 0.15, 0.75)
    elseif hasQualityBorder then
        SetInsetBorderColor(ov.border, qr, qg, qb, 0.70)
    elseif data.pinned then
        local ar, ag, ab = Theme.Accent()
        SetInsetBorderColor(ov.border, ar, ag, ab, 0.85)
    else
        Theme.PaintBorder(ov.border, "edge", 0.85)
    end
    if hasQualityBorder and not isJunk then
        ov.bg:SetVertexColor(0.70 + qr * 0.30, 0.70 + qg * 0.30, 0.70 + qb * 0.30, 1)
    else
        ov.bg:SetVertexColor(1, 1, 1, 1)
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
        if bindTxt == L("bind_wue") or bindTxt == L("bind_boa") then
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

    -- Junk coin & Pin dot
    ov.junkCoin:SetShown(showJunkIcon)
    ov.pinDot:SetShown(data.pinned == true and not showILvl)

    -- Quest indicator
    SetQuestLook(ov.questTag, questKind)
    ov.questTag:SetShown(isQuest == true)
    ov.obsoleteTag:SetShown(isObsolete)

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

    -- Search dim, select highlight & suggested junk
    btn:SetAlpha(opts.matchesSearch == false and 0.22 or 1)
    ov.selectHl:SetShown(opts.highlight == true)
    ov.suggest:SetShown(IsSuggestedJunk(data, link, isJunk, isQuest, opts))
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
end
