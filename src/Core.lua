-- MonraUIBags: defaults, client detection, WoW Forever bag helpers, borders, popups and window anchors.
local ADDON, ns = ...
-- our own question boxes (Monra - Libraries), never the game's StaticPopup: it taints the game's dialogs
local Popup = MonraPopup or { Dialogs = {}, Show = function()
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("Monra: please update Monra - Libraries.") end
end }

local L, CODES = ns.L, ns.CODES

local DEFAULTS = {
    language = "auto",
    theme = "rustic",
    bgCustom = nil,             -- hex override of the theme window background
    hideBagSlots = true,        -- Blizzard bag buttons, reagent button and expand arrow (the addon replaces them)

    -- Layout & appearance
    defaultBagView = "all",     -- "all" | "onebag" | "multibag" (Plain bag is "onebag" with oneBagPlain)
    bagScale = 1.0,
    showFactionCrest = true,    -- emblem over the window's top-left corner
    showGuildCrest = true,      -- guild emblem over the top-right corner
    bagColumns = 12,            -- saved when the player resizes the window
    bagHeight = 520,
    bankColumns = 14,
    bankHeight = 500,
    autoSize = false,

    -- Slot visuals & header
    sortToBottom = false,       -- both sort modes are switched from the sort button's menu
    useClientSorter = false,

    -- Categories & pinning
    oneBagPlain = false,        -- OneBag as one grid: no special-bag sections, no pinned strip
    sidebarCollapsed = true,
    bankSidebarCollapsed = true,

    -- Junk & vendor automation
    autoSellJunk = true,
    autoRepair = true,
    -- With a controller: this window over the game's bags (Gamepad.lua); off keeps the game's own
    padWindow = true,
    -- Green / blue gear sold at merchants by Who Won That prices (see GearSell.lua); margins in silver
    sellGreenGear = false,
    greenSellMargin = 30,
    sellBlueGear = false,
    blueSellMargin = 30,
    gearPriceMaxAge = 10,       -- hours since the last auction house scan
    sellBoundGear = false,      -- soulbound pieces have no auction price: sold by the vendor price alone

    -- Auto-open & close bags
    autoOpen = "common",        -- "off" | "common" (vendor, mail, auction house, guild bank, sockets) | "all" (+ crafting, character)

    -- Bank, Guild Bank & snapshot
    bankGroupByCategory = true, -- the snapshot window remembers its last view here
    bankSnapshotEnabled = true,
    guildColumns = 14,
    guildHeight = 520,
    guildGroupByCategory = false,
}

local function IsSecret(val)
    return issecretvalue ~= nil and issecretvalue(val) == true
end

local function Emit(frame, text, chatType)
    if not (frame and frame.AddMessage) then return end
    local info = ChatTypeInfo and (ChatTypeInfo[chatType] or ChatTypeInfo.SYSTEM)
    if info then
        frame:AddMessage(text, info.r, info.g, info.b, info.id)
    else
        frame:AddMessage(text, 1, 1, 1, 0)
    end
end

local function Print(msg)
    Emit(DEFAULT_CHAT_FRAME, CODES.brand .. "Monra UI:|r " .. tostring(msg), "SYSTEM")
end

local function FormatMoney(copper)
    copper = math.floor(tonumber(copper) or 0)
    -- Forever has no global GetCoinTextureString; only the C_CurrencyInfo one exists.
    return C_CurrencyInfo.GetCoinTextureString(copper)
end

local QUALITY_FALLBACK = {
    [0] = { 0.62, 0.62, 0.62 },
    [1] = { 1.00, 1.00, 1.00 },
    [2] = { 0.12, 1.00, 0.00 },
    [3] = { 0.00, 0.44, 0.87 },
    [4] = { 0.64, 0.21, 0.93 },
    [5] = { 1.00, 0.50, 0.00 },
    [6] = { 0.90, 0.80, 0.50 },
    [7] = { 0.00, 0.80, 1.00 },
}

local function QualityColor(quality)
    if type(quality) ~= "number" then return 0.25, 0.25, 0.28 end
    local r, g, b = C_Item.GetItemQualityColor(quality)
    if type(r) == "number" then return r, g, b end
    local fb = QUALITY_FALLBACK[quality]
    if fb then return fb[1], fb[2], fb[3] end
    return 0.25, 0.25, 0.28
end

-- WoW Forever special bags (quivers, ammo pouches, soul/herb/enchanting bags)
local _specialBags = {}
local function SpecialBags()
    wipe(_specialBags)
    local any = false
    for bag = 1, 4 do
        -- An empty bag slot (a new character before the first bag) is never a special bag, whatever family it reports.
        local hasBag = (C_Container.GetContainerNumSlots(bag) or 0) > 0
        local _, family = C_Container.GetContainerNumFreeSlots(bag)
        if hasBag and family and family ~= 0 then
            _specialBags[bag] = true
            any = true
        end
    end
    return any and _specialBags or nil
end

-- Which special bags an item belongs in. For a bag or quiver the game answers with what it
-- holds, not where it fits: a spare quiver would pass for ammo and be refused over and over.
local function ItemBagFamily(item)
    local classID = select(6, C_Item.GetItemInfoInstant(item))
    if classID == 1 or classID == 11 then return 0 end -- Container, Quiver
    return C_Item.GetItemFamily(item)
end

local function FifthSlotFamily()
    if (C_Container.GetContainerNumSlots(5) or 0) <= 0 then return 0 end
    local _, family = C_Container.GetContainerNumFreeSlots(5)
    return family
end

local function SplitTargetBags(bag)
    local sp = SpecialBags()
    if not sp then
        return bag == 5 and { 5, 0, 1, 2, 3, 4 } or { 0, 1, 2, 3, 4 }
    end
    local t = (sp[bag] or bag == 5) and { bag } or {}
    for b = 0, 4 do
        if not sp[b] then t[#t + 1] = b end
    end
    return t
end

-- 1px flat edge border helpers (flat, crisp)
local WHITE8X8 = "Interface\\Buttons\\WHITE8X8"

local function Snap(v)
    return math.floor((tonumber(v) or 0) + 0.5)
end

-- borders stay at one screen pixel or more when the shared Monra size scales the windows down
local bordered = setmetatable({}, { __mode = "k" }) -- frame -> the thickness asked for
local function Thickness(frame, px)
    if MonraScale and MonraScale.Get() < 1 then return math.max(px, MonraScale.Pixel(frame, 1)) end
    return px
end

local function CreateInsetBorder(frame, px, cr, cg, cb, ca)
    px = px or 1
    cr, cg, cb, ca = cr or 0.16, cg or 0.16, cb or 0.19, ca or 1
    local t = frame:CreateTexture(nil, "OVERLAY", nil, 6)
    t:SetTexture(WHITE8X8)
    t:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    t:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    t:SetHeight(px)

    local b = frame:CreateTexture(nil, "OVERLAY", nil, 6)
    b:SetTexture(WHITE8X8)
    b:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    b:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    b:SetHeight(px)

    local l = frame:CreateTexture(nil, "OVERLAY", nil, 6)
    l:SetTexture(WHITE8X8)
    l:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    l:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    l:SetWidth(px)

    local r = frame:CreateTexture(nil, "OVERLAY", nil, 6)
    r:SetTexture(WHITE8X8)
    r:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    r:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    r:SetWidth(px)

    frame._brdT, frame._brdB, frame._brdL, frame._brdR = t, b, l, r
    t:SetVertexColor(cr, cg, cb, ca)
    b:SetVertexColor(cr, cg, cb, ca)
    l:SetVertexColor(cr, cg, cb, ca)
    r:SetVertexColor(cr, cg, cb, ca)
    frame._brdR_, frame._brdG_, frame._brdB_, frame._brdA_, frame._brdPx = cr, cg, cb, ca, px
    bordered[frame] = px
    local thick = Thickness(frame, px)
    t:SetHeight(thick)
    b:SetHeight(thick)
    l:SetWidth(thick)
    r:SetWidth(thick)
    return frame
end

local function SetInsetBorderColor(frame, cr, cg, cb, ca)
    if not frame or not frame._brdT then return end
    ca = ca or 1
    frame._brdT:SetVertexColor(cr, cg, cb, ca)
    frame._brdB:SetVertexColor(cr, cg, cb, ca)
    frame._brdL:SetVertexColor(cr, cg, cb, ca)
    frame._brdR:SetVertexColor(cr, cg, cb, ca)
    frame._brdR_, frame._brdG_, frame._brdB_, frame._brdA_ = cr, cg, cb, ca
    -- (the painted look draws its own rounded rim in place of the four lines)
    if frame._rim then frame._rim:SetVertexColor(cr, cg, cb, ca) end
end

local function SetInsetBorderThickness(frame, px)
    if not frame._brdT then return end
    px = px or 1
    bordered[frame] = px
    local thick = Thickness(frame, px)
    frame._brdT:SetHeight(thick)
    frame._brdB:SetHeight(thick)
    frame._brdL:SetWidth(thick)
    frame._brdR:SetWidth(thick)
    frame._brdPx = px
end

if MonraScale then
    MonraScale.OnChanged(function()
        for frame, px in pairs(bordered) do SetInsetBorderThickness(frame, px) end
    end)
end

local function GetInsetBorderStyle(frame)
    return frame._brdR_, frame._brdG_, frame._brdB_, frame._brdA_, frame._brdPx
end

local function PinItemButtonLevel(btn, level)
    btn:SetFrameLevel(level)
    if btn._textOverlay then btn._textOverlay:SetFrameLevel(level + 3) end
end

-- Window corner anchoring (Ellesmere's AnchorWindowToCorner pattern)
local function AnchorWindowToCorner(frame)
    local left, right = frame:GetLeft(), frame:GetRight()
    local top, bottom = frame:GetTop(), frame:GetBottom()
    if not (left and right and top and bottom) then return nil end
    local ratio = UIParent:GetEffectiveScale() / frame:GetEffectiveScale()
    local screenW, screenH = UIParent:GetWidth() * ratio, UIParent:GetHeight() * ratio
    local isRight = (left + right) > screenW
    local isTop = (top + bottom) > screenH
    local x = Snap(isRight and (right - screenW) or left)
    local y = Snap(isTop and (top - screenH) or bottom)
    local point = (isTop and "TOP" or "BOTTOM") .. (isRight and "RIGHT" or "LEFT")
    frame:ClearAllPoints()
    frame:SetPoint(point, UIParent, point, x, y)
    return { point = point, relativePoint = point, x = x, y = y, corner = true }
end

-- How far the window's scale is from its own one (the shared Monra size, and fitting the screen).
local function ScaleFactor(frame)
    local own = frame._monraOwn
    if not (own and own > 0 and frame.GetScale) then return 1 end
    local scale = frame:GetScale()
    if frame._shrunkTo and math.abs(scale - frame._shrunkTo) < 0.0001 then scale = frame._ownScale end
    return scale / own
end

-- Saved positions are kept in the units of the window's own scale.
local function ScaledPos(pos, k)
    if k ~= 1 then pos.x, pos.y = pos.x * k, pos.y * k end
    return pos
end

local function SaveWindowPos(frame, key)
    if not (ns.db and frame) then return end
    if ns.db.anchorCorner ~= false then
        local pos = AnchorWindowToCorner(frame)
        if pos then ns.db[key] = ScaledPos(pos, ScaleFactor(frame)) end
    else
        local left, top = frame:GetLeft(), frame:GetTop()
        if not (left and top) then return end
        left, top = Snap(left), Snap(top)
        local k = ScaleFactor(frame)
        ns.db[key] = { point = "TOPLEFT", relativePoint = "BOTTOMLEFT", x = left * k, y = top * k }
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    end
end

local function RestoreWindowPos(frame, key)
    if not (ns.db and frame) then return false end
    frame._posKey = key
    local pos = ns.db[key]
    if type(pos) ~= "table" or not pos.point then return false end
    frame:ClearAllPoints()
    local k = ScaleFactor(frame)
    frame:SetPoint(pos.point, UIParent, pos.relativePoint or pos.point, (tonumber(pos.x) or 0) / k,
        (tonumber(pos.y) or 0) / k)
    return true
end

-- The window's own scale times the shared Monra size, never past the screen. Returns the scale it got.
local function SetWindowScale(frame, own)
    if InCombatLockdown and InCombatLockdown() and frame.IsProtected and frame:IsProtected() then
        return frame.GetScale and frame:GetScale() or own
    end
    local scale = own
    if MonraScale then scale = MonraScale.Factor(own, frame:GetWidth(), frame:GetHeight()) end
    local before = frame.GetScale and frame:GetScale() or scale
    if frame._shrunkTo and math.abs(before - frame._shrunkTo) < 0.0001 then before = frame._ownScale end
    frame._monraOwn = own
    frame:SetScale(scale)
    if MonraScale and frame._posKey and math.abs(before - scale) > 0.0001 then
        RestoreWindowPos(frame, frame._posKey)
    end
    -- (borders are measured against the scale the window has now)
    if MonraScale and math.abs(before - scale) > 0.0001 then
        for bordering, px in pairs(bordered) do SetInsetBorderThickness(bordering, px) end
    end
    return scale
end

local function SettleWindowPos(frame, key)
    local pos = ns.db and ns.db[key]
    local wantCorner = not (ns.db and ns.db.anchorCorner == false)
    if not pos or (pos.corner == true) == wantCorner then return end
    if C_Timer and C_Timer.After then
        C_Timer.After(0, function()
            if ns.db and ns.db[key] == pos and frame:IsShown() and not InCombatLockdown() then
                SaveWindowPos(frame, key)
            end
        end)
    end
end

-- Companion windows (bank, guild bank, bank snapshot, keyring) must never cover the bag window.
local COMPANION_GAP = 8
local _companions = {}
-- Set while the bag window stands aside for a companion, so it can go back when that one closes.
local _bagAside = false

local function BagFrame()
    return ns.BagWindow and ns.BagWindow.GetFrame and ns.BagWindow.GetFrame()
end

local function IsShrunk(frame)
    return frame._shrunkTo ~= nil and math.abs(frame:GetScale() - frame._shrunkTo) < 0.0001 and frame._shrunkTo ~= frame._ownScale
end

-- The scale the window gives itself, whatever StandAside made of it since.
local function OwnScale(frame)
    if IsShrunk(frame) then return frame._ownScale end
    return frame:GetScale()
end

local function ShrinkTo(frame, own, factor)
    frame._ownScale, frame._shrunkTo = own, own * factor
    frame:SetScale(own * factor)
end

-- A window with secure item buttons cannot be moved or scaled in combat.
local function Locked(frame)
    return InCombatLockdown() and frame:IsProtected()
end

-- Frame bounds in UIParent units, so windows with different scales compare correctly. What stands out of the
-- window's left edge (the painted look's side tabs, frame._tabsReach, negative) counts as part of it.
local function ScreenRect(frame)
    local l, r, t, b = frame:GetLeft(), frame:GetRight(), frame:GetTop(), frame:GetBottom()
    if not (l and r and t and b) then return nil end
    local k = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    return (l + (frame._tabsReach or 0)) * k, r * k, t * k, b * k
end

local function PlaceTopLeft(frame, x, top)
    local k = UIParent:GetEffectiveScale() / frame:GetEffectiveScale()
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", Snap(x * k - (frame._tabsReach or 0)), Snap(top * k))
end

-- Top-left corner for a w x h window beside the anchor rect (left, right, below, above), or nil when
-- no side has room for it.
local function PickSpotBeside(w, h, al, ar, at, ab, curL)
    local screenW, screenH = UIParent:GetWidth(), UIParent:GetHeight()
    local function clampX(x) return math.max(0, math.min(screenW - w, x)) end
    local function clampT(t) return math.max(h, math.min(screenH, t)) end
    if al - COMPANION_GAP >= w then return al - COMPANION_GAP - w, clampT(at) end
    if screenW - ar - COMPANION_GAP >= w then return ar + COMPANION_GAP, clampT(at) end
    if ab - COMPANION_GAP >= h then return clampX(curL), ab - COMPANION_GAP end
    if screenH - at - COMPANION_GAP >= h then return clampX(curL), at + COMPANION_GAP + h end
end

-- No side has room where the bag window stands: it moves to the nearer screen edge with the companion
-- next to it, and both shrink when the screen is too narrow for the two at their own size.
local function StandAside(frame, bag)
    if Locked(bag) then return false end
    local ownScale, bagScale = OwnScale(frame), OwnScale(bag)
    frame:SetScale(ownScale)
    bag:SetScale(bagScale)
    local al, ar, at, ab = ScreenRect(bag)
    local fl, fr, ft, fb = ScreenRect(frame)
    local screenW, screenH = UIParent:GetWidth(), UIParent:GetHeight()
    local bagW, w = ar - al, fr - fl
    local shrink = math.min(1, (screenW - COMPANION_GAP) / (bagW + w))
    if shrink < 1 then
        ShrinkTo(bag, bagScale, shrink)
        ShrinkTo(frame, ownScale, shrink)
        bagW, w = bagW * shrink, w * shrink
    end
    local bagH, h = (at - ab) * shrink, (ft - fb) * shrink
    local function clampT(t, height) return math.max(height, math.min(screenH, t)) end
    local onRight = al + ar > screenW
    local bagX = onRight and screenW - bagW or 0
    PlaceTopLeft(bag, bagX, clampT(at, bagH))
    PlaceTopLeft(frame, onRight and bagX - COMPANION_GAP - w or bagW + COMPANION_GAP, clampT(at, h))
    _bagAside = true
    return true
end

-- Returns true when the window had to be moved off the bag window.
local function KeepClearOfBag(frame)
    local bag = BagFrame()
    if not (frame and bag and frame:IsShown() and bag:IsShown()) then return false end
    -- Never move a window from under the resize grip; the grip's release lays out again.
    if frame._resizing or bag._resizing or Locked(frame) then return false end
    local fl, fr, ft, fb = ScreenRect(frame)
    local al, ar, at, ab = ScreenRect(bag)
    if not (fl and al) then return false end
    if fr <= al or fl >= ar or ft <= ab or fb >= at then return false end
    local x, top = PickSpotBeside(fr - fl, ft - fb, al, ar, at, ab, fl)
    if not x then return StandAside(frame, bag) end
    PlaceTopLeft(frame, x, top)
    return true
end

local function ReturnBagToItsPlace()
    local bag = BagFrame()
    if not (_bagAside and bag) or Locked(bag) then return end
    _bagAside = false
    bag:SetScale(OwnScale(bag))
    if not RestoreWindowPos(bag, "bagPos") then
        bag:ClearAllPoints()
        bag:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -40, 72)
    end
end

local KeepCompanionsClearOfBag

-- Call after the frame's own scripts are set (the hook would be lost otherwise). onMoved lets a companion
-- persist its new position after being pushed aside; a shrunk one is only there for now.
local function RegisterBagCompanion(frame, onMoved)
    _companions[#_companions + 1] = { frame = frame, onMoved = onMoved }
    frame:HookScript("OnHide", function()
        if not Locked(frame) then frame:SetScale(OwnScale(frame)) end
        ReturnBagToItsPlace()
        KeepCompanionsClearOfBag()
    end)
end

function KeepCompanionsClearOfBag()
    for _, c in ipairs(_companions) do
        if KeepClearOfBag(c.frame) and c.onMoved and not IsShrunk(c.frame) then
            c.onMoved(c.frame)
        end
    end
end

-- Tooltips for header/sidebar widgets
local function ShowWidgetTooltip(owner, text, subtext)
    if not (GameTooltip and owner and text) then return end
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    GameTooltip:SetText(text, 1, 1, 1)
    if subtext and subtext ~= "" then
        GameTooltip:AddLine(subtext, 0.76, 0.76, 0.78, true)
    end
    GameTooltip:Show()
end

local function HideWidgetTooltip()
    if GameTooltip then GameTooltip:Hide() end
end

-- Escape stack registration (accepts a frame or its global name)
local function RegisterEscapeClose(frame)
    local name = type(frame) == "string" and frame or (frame and frame.GetName and frame:GetName())
    if not (name and name ~= "" and type(UISpecialFrames) == "table") then return end
    for i = 1, #UISpecialFrames do
        if UISpecialFrames[i] == name then return end
    end
    UISpecialFrames[#UISpecialFrames + 1] = name
end

-- Confirm / Input popups in our own boxes (Monra - Libraries)
local function EditBoxOf(dialog)
    return dialog.editBox or (dialog.GetEditBox and dialog:GetEditBox())
end

local function PopupOfEditBox(box)
    local p = box and box.GetParent and box:GetParent()
    if p and p.GetParent and not p.which and p:GetParent() and p:GetParent().which then
        return p:GetParent()
    end
    return p
end

local function ShowConfirmPopup(opts)
    if not opts then return end
    local key = "MBS_CONFIRM"
    Popup.Dialogs[key] = {
        text = opts.message or "",
        button1 = opts.confirmText or ACCEPT or "Accept",
        button2 = opts.cancelText or CANCEL or "Cancel",
        timeout = 0,
        whileDead = 1,
        hideOnEscape = 1,
        OnAccept = function()
            if opts.onConfirm then opts.onConfirm(true) end
        end,
        OnCancel = function()
            if opts.onCancel then opts.onCancel() end
        end,
    }
    Popup.Show(key)
end

local function ShowInputPopup(opts)
    if type(opts) ~= "table" then return end
    local key = "MBS_INPUT"
    Popup.Dialogs[key] = {
        text = opts.message or "",
        button1 = opts.confirmText or ACCEPT or "Accept",
        button2 = opts.cancelText or CANCEL or "Cancel",
        hasEditBox = 1,
        maxLetters = opts.maxLetters or 40,
        timeout = 0,
        whileDead = 1,
        hideOnEscape = 1,
        OnShow = function(self)
            local box = EditBoxOf(self)
            if box then
                box:SetText(opts.placeholder or "")
                box:HighlightText()
                box:SetFocus()
            end
        end,
        OnAccept = function(self)
            local box = EditBoxOf(self)
            if box and opts.onConfirm then
                opts.onConfirm(box:GetText())
            end
        end,
        EditBoxOnEnterPressed = function(box)
            -- (closed first: the answer may ask the next question in this same box)
            local typed = box:GetText()
            local dlg = PopupOfEditBox(box)
            if dlg and dlg.Hide then dlg:Hide() end
            if opts.onConfirm then opts.onConfirm(typed) end
        end,
        EditBoxOnEscapePressed = function(box)
            local dlg = PopupOfEditBox(box)
            if dlg and dlg.Hide then dlg:Hide() end
        end,
    }
    Popup.Show(key)
end

local function CopyTableSafe(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do
        out[k] = type(v) == "table" and CopyTableSafe(v) or v
    end
    return out
end

local function ItemStringFromLink(link)
    if type(link) ~= "string" then return nil end
    local s = link:match("|H(item:[^|]+)|h")
    return s or link
end

local function ItemIDFromString(s)
    if type(s) == "number" then return s end
    if type(s) ~= "string" then return nil end
    local kind, id = s:match("^(%a+):(%d+)")
    if not kind then kind, id = s:match("|H(%a+):(%d+)") end
    if kind == "battlepet" then return 82800 end
    return tonumber(id)
end

local function FormatAge(ts)
    if type(ts) ~= "number" then return L("snapshot_never") end
    local s = math.max((time and time() or 0) - ts, 0)
    if s < 60 then return L("snapshot_just_now") end
    local txt = SecondsToTime and SecondsToTime(s, false, false, 1) or (math.floor(s / 60) .. "m")
    return L("snapshot_saved_ago", txt)
end

local function HasBitOverlap(a, b)
    if type(a) ~= "number" or type(b) ~= "number" or a <= 0 or b <= 0 then return false end
    -- Plain arithmetic: Forever runs Lua 5.4, where the bit library is not guaranteed.
    while a > 0 and b > 0 do
        if a % 2 == 1 and b % 2 == 1 then return true end
        a = math.floor(a / 2)
        b = math.floor(b / 2)
    end
    return false
end

-- Quivers (0x1) and ammo pouches (0x2) hold only ammo, so their slots are no room for loot.
local AMMO_FAMILIES = 0x3
local function IsAmmoBagFamily(family)
    return HasBitOverlap(family, AMMO_FAMILIES)
end

ns.ADDON = ADDON
ns.DEFAULTS = DEFAULTS
ns.IsSecret = IsSecret
ns.HasBitOverlap, ns.IsAmmoBagFamily = HasBitOverlap, IsAmmoBagFamily
ns.Print, ns.FormatMoney, ns.QualityColor = Print, FormatMoney, QualityColor
ns.SpecialBags, ns.FifthSlotFamily, ns.SplitTargetBags = SpecialBags, FifthSlotFamily, SplitTargetBags
ns.ItemBagFamily = ItemBagFamily
ns.Snap, ns.CreateInsetBorder, ns.SetInsetBorderColor = Snap, CreateInsetBorder, SetInsetBorderColor
ns.SetInsetBorderThickness, ns.GetInsetBorderStyle = SetInsetBorderThickness, GetInsetBorderStyle
ns.PinItemButtonLevel = PinItemButtonLevel
ns.AnchorWindowToCorner, ns.SaveWindowPos, ns.RestoreWindowPos, ns.SettleWindowPos =
    AnchorWindowToCorner, SaveWindowPos, RestoreWindowPos, SettleWindowPos
ns.SetWindowScale = SetWindowScale
ns.KeepClearOfBag, ns.RegisterBagCompanion, ns.KeepCompanionsClearOfBag =
    KeepClearOfBag, RegisterBagCompanion, KeepCompanionsClearOfBag
ns.ShowWidgetTooltip, ns.HideWidgetTooltip = ShowWidgetTooltip, HideWidgetTooltip
ns.RegisterEscapeClose = RegisterEscapeClose
ns.ShowConfirmPopup, ns.ShowInputPopup = ShowConfirmPopup, ShowInputPopup
ns.CopyTableSafe, ns.ItemStringFromLink, ns.ItemIDFromString, ns.FormatAge = CopyTableSafe, ItemStringFromLink, ItemIDFromString, FormatAge

-------------------------------------------------------------------------------
--  Controller: the game's Gamepad interface style
-------------------------------------------------------------------------------

-- Asked of the game directly, so the bags work with a controller whatever version of the shared library is there.
function ns.IsPadStyle()
    local api, styles = C_InputInterfaceStyle, Enum and Enum.InputDeviceInterfaceType
    if not (api and api.GetCurrentStyle and styles) then return false end
    return api.GetCurrentStyle() == styles.Gamepad
end

-- Our own window for the controller: the bags' switch, under the one for all Monra addons.
function ns.PadWindowOn()
    local pad = _G.MonraGamepad
    if pad and pad.IsOff and pad.IsOff() then return false end
    return ns.db ~= nil and ns.db.padWindow ~= false
end

local styleListeners = {}
local styleWatcher

function ns.OnPadStyleChanged(fn)
    styleListeners[#styleListeners + 1] = fn
    if styleWatcher then return end
    styleWatcher = CreateFrame("Frame")
    -- pcall: the event only exists on clients that have the Gamepad style
    pcall(styleWatcher.RegisterEvent, styleWatcher, "INPUT_DEVICE_INTERFACE_TRANSITION")
    styleWatcher:SetScript("OnEvent", function()
        local isPad = ns.IsPadStyle()
        for _, listener in ipairs(styleListeners) do listener(isPad) end
    end)
end
