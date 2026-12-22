-- EasyBags with a controller (WoW Forever's Gamepad style).
--
-- The game still opens its own bags; this window is shown over them and they are faded, so the player only ever
-- sees ours. While it is up, the pad's buttons are override bindings: the D-pad moves a highlight of ours, and
-- A / X / Y click the highlighted item's own secure button, so using an item runs as a real press.
-- Never calls into the game's controller cursor (FrameControlsManager, SmartNavigation): that taints its bindings.
-- Beside a merchant, mail, bank, trade and the like the pad stays with that window: RT comes to the bags, LT goes
-- back. A fight that starts with the window open hands the D-pad to a secure header (see "In a fight").
local _, ns = ...
local L = ns.L
local BagWindow = ns.BagWindow

local Pad = {}
ns.Pad = Pad

local CHECK_EVERY = 0.1
local REPEAT_AFTER, REPEAT_EVERY = 0.35, 0.09
local ITEM_NAME = "^MonraBagItemBtn%d"
local OTHER_WINDOWS = { "MerchantFrame", "MailFrame", "SendMailFrame", "TradeFrame", "BankFrame", "GuildBankFrame",
    "AuctionHouseFrame", "CharacterFrame" }
local DIRECTIONS = { UP = "PADDUP", DOWN = "PADDDOWN", LEFT = "PADDLEFT", RIGHT = "PADDRIGHT" }

local owner = CreateFrame("Frame")
local buttons = {}
local active, dismissed = false, false
local away, besides, fighting = false, false, false
local focused, lastX, lastY, bound, shownTip
local marker, hints
local faded = {}
local held, wait

local function IsPadStyle()
    local pad = _G.MonraGamepad
    return type(pad) == "table" and type(pad.IsGamepadStyle) == "function" and pad.IsGamepadStyle() == true
end

local function GameBags()
    return _G.ContainerFrameCombinedBags
end

local function Wanted()
    if not (ns.db and ns.db.padWindow ~= false and IsPadStyle()) then return false end
    local bags = GameBags()
    if not (bags and bags:IsShown()) then return false end
    return not (ns.Conflicts and ns.Conflicts.Yields("bags.window"))
end

local function BesideAWindow()
    for _, name in ipairs(OTHER_WINDOWS) do
        local window = _G[name]
        if window and window:IsShown() then return true end
    end
    return false
end

-------------------------------------------------------------------------------
--  What can be stood on, and where it is
-------------------------------------------------------------------------------

local function IsItem(widget)
    local name = widget.GetName and widget:GetName()
    return name ~= nil and name:find(ITEM_NAME) ~= nil
end

local function Center(widget)
    local x, y = widget:GetCenter()
    if not x then return nil end
    local scale = widget:GetEffectiveScale()
    return x * scale, y * scale
end

local function CanStandOn(widget)
    local kind = widget:GetObjectType()
    if kind ~= "Button" and kind ~= "ItemButton" and kind ~= "CheckButton" then return false end
    if widget == marker or widget:GetWidth() < 12 or widget:GetHeight() < 12 then return false end
    if widget.IsEnabled and not widget:IsEnabled() then return false end
    return IsItem(widget) or widget:GetScript("OnClick") ~= nil
end

local function Collect(frame, out)
    for _, child in ipairs({ frame:GetChildren() }) do
        if child:IsShown() then
            if CanStandOn(child) then
                if Center(child) then out[#out + 1] = child end
            else
                Collect(child, out)
            end
        end
    end
    return out
end

function Pad.Candidates()
    local frame = BagWindow.GetFrame()
    return frame and Collect(frame, {}) or {}
end

-- The nearest widget that way: straight ahead counts for more than off to the side.
function Pad.Neighbour(from, direction, list)
    local fx, fy = Center(from)
    if not fx then return nil end
    local best, bestScore
    for _, widget in ipairs(list) do
        if widget ~= from then
            local x, y = Center(widget)
            local dx, dy = x - fx, y - fy
            local along, across
            if direction == "RIGHT" then along, across = dx, math.abs(dy)
            elseif direction == "LEFT" then along, across = -dx, math.abs(dy)
            elseif direction == "UP" then along, across = dy, math.abs(dx)
            else along, across = -dy, math.abs(dx) end
            if along > 1 then
                local score = along + 2.5 * across
                if not bestScore or score < bestScore then best, bestScore = widget, score end
            end
        end
    end
    return best
end

local function ScrollOf(widget)
    local parent = widget:GetParent()
    while parent do
        if parent:GetObjectType() == "ScrollFrame" then return parent end
        parent = parent:GetParent()
    end
end

local function ScrollTo(widget)
    local scroll = ScrollOf(widget)
    if not (scroll and widget:GetTop() and scroll:GetTop()) then return end
    local scale = widget:GetEffectiveScale() / scroll:GetEffectiveScale()
    local over = widget:GetTop() * scale - scroll:GetTop()
    local under = scroll:GetBottom() - widget:GetBottom() * scale
    local move = over > 0 and -(over + 4) or under > 0 and under + 4 or 0
    if move == 0 then return end
    local range = scroll:GetVerticalScrollRange()
    scroll:SetVerticalScroll(math.max(0, math.min(range, scroll:GetVerticalScroll() + move)))
end

local function Fade(widget)
    if widget and faded[widget] == nil then
        faded[widget] = widget:GetAlpha()
        widget:SetAlpha(0)
    end
end

local function Unfade()
    for widget, alpha in pairs(faded) do widget:SetAlpha(alpha) end
    faded = {}
end

-------------------------------------------------------------------------------
--  Bindings, highlight and tooltip for what is stood on
-------------------------------------------------------------------------------

local function ItemSlot(widget)
    local parent = widget:GetParent()
    return parent and parent:GetID(), widget:GetID()
end

local function ClickOf(name, button)
    return "CLICK " .. name .. ":" .. (button or "LeftButton")
end

-- What A, X, Y and B do where the highlight is. A rebinding only when something changed.
local function Bind()
    if fighting or InCombatLockdown() then return end
    if away then
        if bound == "away" then return end
        bound = "away"
        ClearOverrideBindings(owner)
        SetOverrideBinding(owner, true, "PADRTRIGGER", ClickOf("MonraBagPadBack"))
        return
    end
    local item = focused and IsItem(focused) and focused:GetName() or nil
    local holding = CursorHasItem() and true or false
    local key = (item or "") .. (holding and "+" or "") .. (besides and ">" or "")
    if key == bound then return end
    bound = key
    ClearOverrideBindings(owner)
    for direction, pad in pairs(DIRECTIONS) do
        SetOverrideBinding(owner, true, pad, ClickOf(buttons[direction]:GetName()))
    end
    local noop = ClickOf("MonraBagPadNothing")
    SetOverrideBinding(owner, true, "PAD1", item and ClickOf(item) or ClickOf("MonraBagPadConfirm"))
    SetOverrideBinding(owner, true, "PAD3", item and ClickOf(item, "RightButton") or noop)
    SetOverrideBinding(owner, true, "PAD4", item and ClickOf(item, "MiddleButton") or noop)
    if besides then SetOverrideBinding(owner, true, "PADLTRIGGER", ClickOf("MonraBagPadAway")) end
    -- B puts a held item back, else closes the bags the way the game's own key does
    SetOverrideBinding(owner, true, "PAD2", holding and ClickOf("MonraBagPadCancel") or "OPENALLBAGS")
end

local function HideTooltip()
    if focused and shownTip == "script" then
        local leave = focused:GetScript("OnLeave")
        if leave then pcall(leave, focused) end
    end
    if shownTip then GameTooltip:Hide() end
    shownTip = nil
end

local function ShowTooltip()
    if not focused then return end
    if IsItem(focused) then
        -- the slot's tooltip by bag and slot: the secure button's own OnEnter is never run from here
        local bag, slot = ItemSlot(focused)
        if bag and C_Container.GetContainerItemID(bag, slot) then
            GameTooltip:SetOwner(focused, "ANCHOR_LEFT")
            GameTooltip:SetBagItem(bag, slot)
            GameTooltip:Show()
            shownTip = "item:" .. bag .. ":" .. slot .. ":" .. C_Container.GetContainerItemID(bag, slot)
        end
        return
    end
    local enter = focused:GetScript("OnEnter")
    if enter then
        pcall(enter, focused)
        shownTip = "script"
    end
end

local function Stand(widget)
    if widget ~= focused then HideTooltip() end
    focused = widget
    if not widget or away then
        marker:Hide()
        Bind()
        return
    end
    ScrollTo(widget)
    lastX, lastY = Center(widget)
    marker:SetParent(widget:GetParent())
    marker:ClearAllPoints()
    marker:SetPoint("TOPLEFT", widget, "TOPLEFT", -2, 2)
    marker:SetPoint("BOTTOMRIGHT", widget, "BOTTOMRIGHT", 2, -2)
    marker:SetFrameStrata("DIALOG")
    marker:Show()
    Bind()
    ShowTooltip()
end

-- After a repaint the button stood on may be gone: stand on what is nearest to where it was.
local function Nearest(list)
    local best, bestDistance
    for _, widget in ipairs(list) do
        local x, y = Center(widget)
        local distance = lastX and ((x - lastX) ^ 2 + (y - lastY) ^ 2) or (IsItem(widget) and 0 or 1)
        if not bestDistance or distance < bestDistance then best, bestDistance = widget, distance end
    end
    return best
end

local function Move(direction)
    if not active then return end
    local list = Pad.Candidates()
    if not (focused and focused:IsVisible()) then
        Stand(Nearest(list))
        return
    end
    local to = Pad.Neighbour(focused, direction, list)
    if to then Stand(to) end
end

-- The pad to the window beside (its own cursor shows again), or back to the bags.
local function StepAway(go)
    away, bound = go, nil
    if go then
        HideTooltip()
        marker:Hide()
        local cursor = _G.SmartNavigation
        if cursor and faded[cursor] then
            cursor:SetAlpha(faded[cursor])
            faded[cursor] = nil
        end
        Bind()
    else
        Fade(_G.SmartNavigation)
        Stand(focused and focused:IsVisible() and focused or Nearest(Pad.Candidates()))
    end
end

local function Refresh()
    if away then
        Bind()
        return
    end
    if focused and not focused:IsVisible() then
        Stand(Nearest(Pad.Candidates()))
    elseif not focused then
        Stand(Nearest(Pad.Candidates()))
    else
        Bind()
        -- another item moved under the highlight
        if IsItem(focused) then
            local bag, slot = ItemSlot(focused)
            local id = bag and C_Container.GetContainerItemID(bag, slot)
            local now = id and ("item:" .. bag .. ":" .. slot .. ":" .. id) or nil
            if now ~= shownTip then
                HideTooltip()
                ShowTooltip()
            end
        end
    end
end

-------------------------------------------------------------------------------
--  Up and down
-------------------------------------------------------------------------------

local function Activate()
    local frame = BagWindow.ShowForPad()
    active, focused, bound, lastX = true, nil, nil, nil
    away, besides = false, BesideAWindow()
    -- the game's bags stay open underneath, unseen, with their cursor
    Fade(GameBags())
    Fade(_G.SmartNavigation)
    if not hints then
        local pad = _G.MonraGamepad
        hints = pad.CreatePromptBar(frame, {
            { key = "A", label = L("pad_pickup") }, { key = "X", label = L("pad_use") },
            { key = "Y", label = L("pad_pin") }, { key = "B", label = L("pad_close") },
            { key = "LT", label = L("pad_window_left") }, { key = "RT", label = L("pad_bags_right") },
        }, { below = true }) or false
    end
    if hints then hints:Show() end
    Refresh()
    -- the window the player walked up to keeps the pad
    if besides then StepAway(true) end
end

local function Deactivate()
    if not active then return end
    active, held, away, fighting = false, nil, false, false
    HideTooltip()
    focused, bound = nil, nil
    -- (in a fight this is B: the secure header has already let the pad go, and ours were cleared as it began)
    if not InCombatLockdown() then ClearOverrideBindings(owner) end
    marker:Hide()
    if hints then hints:Hide() end
    Unfade()
    BagWindow.Hide()
end

local function Check()
    -- in a fight nothing opens or closes from here: bindings cannot change, and what shows is what the pad drives
    if fighting or InCombatLockdown() then return end
    local bags = GameBags()
    if not (bags and bags:IsShown()) then dismissed = false end
    local wanted = Wanted()
    if active then
        local frame = BagWindow.GetFrame()
        if wanted and not (frame and frame:IsShown()) then
            -- closed by its own button: the game's bags are the player's until they are closed
            dismissed = true
            wanted = false
        end
        if wanted then
            local now = BesideAWindow()
            if now ~= besides then
                besides = now
                StepAway(now)
            end
            Refresh()
        else
            Deactivate()
        end
    elseif wanted and not dismissed then
        Activate()
    end
end
Pad.Check = Check

function Pad.IsActive() return active end
function Pad.Focused() return focused end
function Pad.Move(direction) Move(direction) end

-------------------------------------------------------------------------------
--  The buttons the bindings click
-------------------------------------------------------------------------------

local function MakeButton(name, onClick, holdable)
    local b = CreateFrame("Button", name, UIParent)
    b:SetSize(1, 1)
    b:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -20, 20)
    b:RegisterForClicks("AnyDown", "AnyUp")
    b:SetScript("OnClick", function(_, _, down)
        if holdable then
            held, wait = down and onClick or nil, REPEAT_AFTER
            if down then onClick() end
        elseif not down then
            onClick()
        end
    end)
    return b
end

for direction in pairs(DIRECTIONS) do
    buttons[direction] = MakeButton("MonraBagPad" .. direction, function() Move(direction) end, true)
end
MakeButton("MonraBagPadConfirm", function()
    if focused and not IsItem(focused) then focused:Click("LeftButton") end
end)
MakeButton("MonraBagPadAway", function() if active then StepAway(true) end end)
MakeButton("MonraBagPadBack", function() if active then StepAway(false) end end)
MakeButton("MonraBagPadCancel", function() ClearCursor() end)
MakeButton("MonraBagPadNothing", function() end)

marker = CreateFrame("Frame", nil, UIParent)
marker:Hide()
for _, edge in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true },
    { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
    local line = marker:CreateTexture(nil, "OVERLAY")
    line:SetColorTexture(1, 0.82, 0, 1)
    line:SetPoint(edge[1])
    line:SetPoint(edge[2])
    if edge[3] then line:SetHeight(3) else line:SetWidth(3) end
end

local elapsedSince = 0
owner:SetScript("OnUpdate", function(_, elapsed)
    if held then
        wait = wait - elapsed
        if wait <= 0 then
            wait = REPEAT_EVERY
            held()
        end
    end
    elapsedSince = elapsedSince + elapsed
    if elapsedSince < CHECK_EVERY then return end
    elapsedSince = 0
    Check()
end)
-------------------------------------------------------------------------------
--  In a fight: the game lets only secure code move the bindings
-------------------------------------------------------------------------------

-- Written out as a fight starts: which item button lies which way from which. The D-pad's snippet then walks it
-- and re-aims A / X / Y; the highlight and tooltip follow from the "at" attribute.
local header, closeButton
local steps = {}
local fightList = {}

local STEP = [[
    local head = self:GetFrameRef("head")
    local at = head:GetAttribute("at")
    local to = at and head:GetAttribute(self:GetAttribute("way") .. at)
    if not to then return end
    local name = head:GetAttribute("name" .. to)
    head:SetBindingClick(true, "PAD1", name, "LeftButton")
    head:SetBindingClick(true, "PAD3", name, "RightButton")
    head:SetBindingClick(true, "PAD4", name, "MiddleButton")
    head:SetAttribute("at", to)
]]

-- Made at the first fight that needs it (never in combat lockdown, which a /reload in a fight would be).
local function BuildFight()
    if header then return end
    header = CreateFrame("Frame", "MonraBagPadFight", UIParent, "SecureHandlerBaseTemplate")
    for direction in pairs(DIRECTIONS) do
        local step = CreateFrame("Button", "MonraBagPadFight" .. direction, UIParent, "SecureHandlerClickTemplate")
        step:RegisterForClicks("AnyDown")
        step:SetAttribute("way", direction)
        step:SetFrameRef("head", header)
        step:SetAttribute("_onclick", STEP)
        steps[direction] = step
    end

    -- B: the header lets the pad go, and the game's backpack button (clicked securely) shuts the bags
    closeButton = CreateFrame("Button", "MonraBagPadFightClose", UIParent, "SecureActionButtonTemplate")
    closeButton:RegisterForClicks("AnyDown")
    closeButton:SetAttribute("useOnKeyDown", true)
    if _G.MainMenuBarBackpackButton then
        closeButton:SetAttribute("type", "click")
        closeButton:SetAttribute("clickbutton", _G.MainMenuBarBackpackButton)
    end
    SecureHandlerWrapScript(closeButton, "OnClick", header, [[ owner:ClearBindings() ]])
    closeButton:HookScript("OnClick", function()
        Deactivate()
        dismissed = true
    end)

    header:HookScript("OnAttributeChanged", function(_, name, value)
        if name ~= "at" or not fighting then return end
        local widget = fightList[value]
        if widget then Stand(widget) end
    end)
end

local function StartFight()
    if not active then return end
    local list = {}
    for _, widget in ipairs(Pad.Candidates()) do
        if IsItem(widget) then list[#list + 1] = widget end
    end
    if #list == 0 then
        Deactivate()
        return
    end
    BuildFight()
    if away then StepAway(false) end
    local index = {}
    for i, widget in ipairs(list) do index[widget] = i end
    for i, widget in ipairs(list) do
        header:SetAttribute("name" .. i, widget:GetName())
        for direction in pairs(DIRECTIONS) do
            local to = Pad.Neighbour(widget, direction, list)
            header:SetAttribute(direction .. i, to and index[to] or nil)
        end
    end
    local at = focused and index[focused] or 1
    fightList, held = list, nil
    ClearOverrideBindings(owner)
    bound, fighting = nil, true
    for direction, pad in pairs(DIRECTIONS) do
        SetOverrideBindingClick(header, true, pad, steps[direction]:GetName())
    end
    local name = list[at]:GetName()
    SetOverrideBindingClick(header, true, "PAD1", name, "LeftButton")
    SetOverrideBindingClick(header, true, "PAD3", name, "RightButton")
    SetOverrideBindingClick(header, true, "PAD4", name, "MiddleButton")
    SetOverrideBindingClick(header, true, "PAD2", closeButton:GetName())
    header:SetAttribute("at", at)
    Stand(list[at])
end

local function EndFight()
    if not fighting then return end
    fighting, bound = false, nil
    ClearOverrideBindings(header)
    Check()
end

-- PLAYER_REGEN_DISABLED is the last moment bindings can still be set from here
owner:RegisterEvent("PLAYER_REGEN_DISABLED")
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then StartFight() else EndFight() end
end)

Pad.StartFight, Pad.EndFight = StartFight, EndFight
