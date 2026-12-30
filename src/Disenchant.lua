-- MonraUIBags: disenchanting without the spell book. With the mouse: hold Alt over an item and click it. With a
-- controller: stand on the item and press the right stick, or pick Disenchant under Y (Gamepad.lua).
-- Casting is protected, so both are secure buttons; they are only ever written out of combat.
local _, ns = ...

local L = ns.L

local Disenchant = {}
ns.Disenchant = Disenchant

local SPELL = 13262
local WEAPON, ARMOR = 2, 4
local NO_GOOD = { INVTYPE_BODY = true, INVTYPE_TABARD = true }

local function Known()
    local book = C_SpellBook
    if book and book.IsSpellKnown and book.IsSpellKnown(SPELL) then return true end
    return IsPlayerSpell ~= nil and IsPlayerSpell(SPELL) == true
end

-- True when the item in this carried bag slot can be taken apart by this character.
function Disenchant.Can(bag, slot)
    if not (bag and slot and bag >= 0 and bag <= 4 and Known()) then return false end
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if not info or ns.IsSecret(info.itemID) or ns.IsSecret(info.quality) then return false end
    local quality = info.quality or 0
    if quality < 2 or quality > 4 then return false end
    local _, _, _, equipLoc, _, classID = C_Item.GetItemInfoInstant(info.itemID)
    if classID ~= WEAPON and classID ~= ARMOR then return false end
    return not NO_GOOD[equipLoc]
end

-- One press only for green items: a rare, an epic or a pinned item is not to be lost to a brushed stick.
function Disenchant.Quick(bag, slot)
    if not Disenchant.Can(bag, slot) then return false end
    local info = C_Container.GetContainerItemInfo(bag, slot)
    return info.quality == 2 and not (ns.IsItemPinned and ns.IsItemPinned(info.hyperlink, info.itemID))
end

-- which item a button is aimed at, to tell whether it is still the same one
local function Stamp(button)
    if not Disenchant.Can(button.bag, button.slot) then return nil end
    local link = C_Container.GetContainerItemInfo(button.bag, button.slot).hyperlink
    if ns.IsSecret(link) or not link then return nil end
    return button.bag .. ":" .. button.slot .. ":" .. link
end

-- The action runs on the release. It runs only when the press began on the item still aimed at, and no other spell
-- waits for an item: an item taken apart does not come back.
local function PreClick(self, _, down)
    if down then
        self.armed = Stamp(self)
        return
    end
    if InCombatLockdown() then return end
    local safe = self.armed ~= nil and self.armed == Stamp(self) and not (SpellIsTargeting and SpellIsTargeting())
    self.armed = nil
    if safe then
        self:SetAttribute("*type1", "spell")
    else
        self:SetAttribute("*type1", nil)
    end
end

local function MakeButton(name)
    local button = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
    button:RegisterForClicks("AnyUp", "AnyDown")
    button:SetAttribute("useOnKeyDown", false)
    button:SetScript("PreClick", PreClick)
    return button
end

-- Writes the cast on a button; false when it cannot be written now. The game's button casts the spell and hands it
-- the item only while the spell waits for one: a refused cast leaves the item alone (never "/use", which would equip,
-- sell or mail it).
local function Aim(button, bag, slot)
    if InCombatLockdown() then return false end
    button.bag, button.slot = bag, slot
    button:SetAttribute("*type1", "spell")
    button:SetAttribute("*spell1", SPELL)
    button:SetAttribute("target-bag", bag)
    button:SetAttribute("target-slot", slot)
    return true
end

---------------------------------------------------------------------------
--  Controller
---------------------------------------------------------------------------
local pad

-- The name of the button that disenchants this slot, for a binding; nil when there is none.
function Disenchant.PadButton(bag, slot)
    if not Disenchant.Can(bag, slot) then return nil end
    if not pad then
        if InCombatLockdown() then return nil end
        pad = MakeButton("MonraBagDisenchantPad")
        pad:SetSize(1, 1)
        pad:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -20, 20)
        pad:HookScript("PostClick", function(_, _, down)
            if not down and Disenchant.OnPadDone then Disenchant.OnPadDone() end
        end)
    end
    if not Aim(pad, bag, slot) then return nil end
    return pad:GetName()
end

---------------------------------------------------------------------------
--  Mouse: Alt held over an item lays a button on it
---------------------------------------------------------------------------
local over, hovered

-- Alt-click already means something else at the mailbox, the trade window and the auction house.
local function AltTaken()
    for _, name in ipairs({ "MailFrame", "TradeFrame", "AuctionFrame", "AuctionHouseFrame", "MerchantFrame" }) do
        local frame = _G[name]
        if frame and frame:IsShown() then return true end
    end
    return false
end

local function Hide()
    if over and over:IsShown() and not InCombatLockdown() then over:Hide() end
end

local function Create()
    over = MakeButton("MonraBagDisenchantOver")
    over:SetFrameStrata("TOOLTIP")
    over:Hide()
    local glow = over:CreateTexture(nil, "OVERLAY")
    glow:SetAllPoints()
    glow:SetColorTexture(0.64, 0.21, 0.93, 0.45)
    over:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetBagItem(self.bag, self.slot)
        GameTooltip:AddLine(L("dis_click"), 0.64, 0.6, 1)
        GameTooltip:Show()
    end)
    over:SetScript("OnLeave", function()
        GameTooltip:Hide()
        hovered = nil
        Hide()
    end)
    over:HookScript("PostClick", function(_, _, down)
        if not down then Hide() end
    end)
    -- the item may move or its window close under a still mouse
    -- (a re-layout moves tiles, and a pooled button takes another slot)
    over:SetScript("OnUpdate", function(self)
        local host = self.host
        local left, bottom = host:GetRect()
        if not (host:IsVisible() and left == self.left and bottom == self.bottom and Stamp(self) == self.stamp
            and host:GetID() == self.slot and host:GetParent():GetID() == self.bag) then
            Hide()
        end
    end)
end

local function Lay()
    local host = hovered and hovered.button
    -- the mouse has since left that item
    if host and not (host:IsMouseOver() or (over and over:IsShown() and over:IsMouseOver())) then
        hovered, host = nil, nil
    end
    if not (host and IsAltKeyDown()) or InCombatLockdown() or AltTaken() or not host:IsVisible() then return Hide() end
    if not Disenchant.Can(hovered.bag, hovered.slot) then return Hide() end
    local left, bottom, width, height = host:GetRect()
    if not left then return end
    if not over then Create() end
    if not Aim(over, hovered.bag, hovered.slot) then return end
    local scale = host:GetEffectiveScale() / UIParent:GetEffectiveScale()
    over.host, over.left, over.bottom, over.stamp = host, left, bottom, Stamp(over)
    over:ClearAllPoints()
    over:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * scale, bottom * scale)
    over:SetSize(width * scale, height * scale)
    over:Show()
end

-- The mouse came onto an item of our bag window.
function Disenchant.Hover(button, bag, slot)
    if not Disenchant.Can(bag, slot) then
        hovered = nil
        return
    end
    hovered = { button = button, bag = bag, slot = slot }
    if not AltTaken() and GameTooltip:IsShown() then
        GameTooltip:AddLine(L("dis_alt"), 0.64, 0.6, 1)
        GameTooltip:Show()
    end
    Lay()
end

local watch = CreateFrame("Frame")
watch:RegisterEvent("MODIFIER_STATE_CHANGED")
watch:RegisterEvent("PLAYER_REGEN_DISABLED") -- the last moment a secure button can be hidden
watch:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then return Hide() end
    if hovered then Lay() end
end)
