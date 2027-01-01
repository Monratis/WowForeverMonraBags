-- EasyBags with a controller (WoW Forever's Gamepad style).
--
-- The game still opens its own bags; this window is shown over them and they are faded, so the player only ever
-- sees ours. While it is up, the pad's buttons are override bindings: the D-pad moves a highlight of ours, and
-- A / X click the highlighted item's own secure button, so using an item runs as a real press. Y lists the other
-- actions, LB / RB jump between sections, View goes to the search box.
-- Never calls into the game's controller cursor (FrameControlsManager, SmartNavigation): that taints its bindings.
-- Beside a merchant, mail, bank, trade and the like the pad stays with that window: RT comes to the bags, LT goes
-- back. In a fight no button is ours: our window goes, the game's bags and buttons are the player's, and it comes
-- back after (see "In a fight").
local _, ns = ...
local L = ns.L
local BagWindow = ns.BagWindow

local Pad = {}
ns.Pad = Pad

local CHECK_EVERY = 0.1
local REPEAT_AFTER, REPEAT_EVERY = 0.35, 0.09
local ITEM_NAME = "^MonraBagItemBtn%d"
local OTHER_WINDOWS = { "MerchantFrame", "MailFrame", "SendMailFrame", "TradeFrame", "BankFrame", "GuildBankFrame",
    "AuctionHouseFrame", "CharacterFrame", "StaticPopup1", "StaticPopup2" }
-- Our own windows that open off the bags: the pad walks them as it walks the bags. In the order they lie: what
-- pops up on top comes first and takes the pad whole.
local EXTRA_WINDOWS = { "MonraGuildTabEditPopup", "MonraBagSidebarMenu", "MonraBagIconPicker",
    "MonraBagKeyringFrame", "MonraBankSnapshotFrame" }
local WHOLE = { MonraGuildTabEditPopup = true, MonraBagSidebarMenu = true, MonraBagIconPicker = true }
local DIRECTIONS = { UP = "PADDUP", DOWN = "PADDDOWN", LEFT = "PADDLEFT", RIGHT = "PADDRIGHT" }

local owner = CreateFrame("Frame")
local buttons = {}
local active, dismissed = false, false
local closed = false -- the player pressed our window's own close button
local asked = false -- the player opened this window by itself (/eb, its key, "Open bags"), without the game's bags
local away, besides, fighting = false, false, false
local focused, lastX, lastY, bound, shownTip
local marker, hints, menu
local useButton, useText
local menuAt = 0
local lastExtra
local faded = {}
local held, wait
local resume = false -- a window opened by itself went for a fight and comes back after it

-- The game's open bags: the combined frame, or with separate bags any of the single ones.
local function StockFrames()
    local list = { _G.ContainerFrameCombinedBags }
    for i = 1, 13 do list[#list + 1] = _G["ContainerFrame" .. i] end
    return list
end

local function GameBags()
    for _, frame in pairs(StockFrames()) do
        if frame:IsShown() then return frame end
    end
    return _G.ContainerFrameCombinedBags
end

local function FadeGameBags(fade)
    for _, frame in pairs(StockFrames()) do
        if frame:IsShown() then fade(frame) end
    end
end

local function Wanted()
    if not (ns.PadWindowOn() and ns.IsPadStyle()) then return false end
    local bags = GameBags()
    if not (asked or bags and bags:IsShown()) then return false end
    return not (ns.Conflicts and ns.Conflicts.Yields("bags.window"))
end

-- Controller Forever draws bags of its own under the same style and knows only EllesmereUI as another bag addon:
-- while this window is the player's, tell it the bags are taken.
local function ClaimFromControllerForever()
    local compat = _G.ControllerForever and _G.ControllerForever.Compat
    if not (compat and compat.takenBy) then return end
    local theirs = compat.takenBy
    compat.takenBy = function(part)
        if part == "bags" and ns.PadWindowOn()
            and not (ns.Conflicts and ns.Conflicts.Yields("bags.window")) then
            return "Monra UI"
        end
        return theirs(part)
    end
end

local claim = CreateFrame("Frame")
claim:RegisterEvent("PLAYER_LOGIN")
claim:SetScript("OnEvent", ClaimFromControllerForever)

-- Our own bank or guild bank window, while it is up: the pad walks it together with the bags.
local function Bank()
    for _, name in ipairs({ "MonraBankFrame", "MonraGuildBankFrame" }) do
        local window = _G[name]
        if window and window:IsShown() then return window end
    end
end

-- A guild bank slot is a plain button of ours, not the game's item button: X has to right-click it.
local function InGuildBank(widget)
    local parent = widget and widget:GetParent()
    while parent do
        if parent == _G.MonraGuildBankFrame then return true end
        parent = parent:GetParent()
    end
    return false
end

local function BesideAWindow()
    if MonraPopup and MonraPopup.Asking and MonraPopup.Asking() then return true end -- any of our questions
    for _, name in ipairs(OTHER_WINDOWS) do
        local window = _G[name]
        -- the game's bank is parked unseen while ours is up: nothing to step over to
        if window and window:IsShown() and not ((name == "BankFrame" or name == "GuildBankFrame") and Bank()) then return true end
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
    if widget.padSkip then return false end -- a close cross: B does that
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

local function ShownExtra()
    for _, name in ipairs(EXTRA_WINDOWS) do
        local window = _G[name]
        if window and window:IsShown() then return window end
    end
end

local function TakesAll(window)
    return window ~= nil and WHOLE[window:GetName() or ""] == true
end

function Pad.Candidates()
    local frame = BagWindow.GetFrame()
    local out = frame and Collect(frame, {}) or {}
    if Bank() then Collect(Bank(), out) end
    local extra = ShownExtra()
    if not extra then return out end
    -- a pop-up menu takes the pad whole; the keyring stands beside the bags
    if TakesAll(extra) then out = {} end
    return Collect(extra, out)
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

-- (the action bar screen, or the on-screen chat keyboard: every button is theirs)
local function EditingBar()
    local bars, keyboard = _G.GamepadActionBarEditFrame, _G.MonraKeyboardFrame
    return (bars ~= nil and bars:IsShown()) or (keyboard ~= nil and keyboard:IsShown()) or false
end

-- The game binds its own bag buttons again whenever its frame focus changes, which can land on top of ours.
local function Overridden()
    if not (bound and bound ~= "bar" and GetBindingAction) then return false end
    local key, name = "PADDUP", "CLICK " .. buttons.UP:GetName() .. ":LeftButton"
    if away then key, name = "PADRTRIGGER", ClickOf("MonraBagPadBack") end
    local now = GetBindingAction(key, true)
    return now ~= nil and now ~= name
end

-- What the face buttons do where the highlight is. A rebinding only when something changed.
local function Bind()
    if fighting or InCombatLockdown() then return end
    if EditingBar() then
        -- every button belongs to the action bar screen
        if bound ~= "bar" then
            -- the button's release will never reach us now, so a held repeat would run on for ever
            bound, held = "bar", nil
            ClearOverrideBindings(owner)
        end
        return
    end
    if away then
        if bound == "away" then return end
        bound, held = "away", nil
        ClearOverrideBindings(owner)
        SetOverrideBinding(owner, true, "PADRTRIGGER", ClickOf("MonraBagPadBack"))
        return
    end
    local item = focused and IsItem(focused) and focused:GetName() or nil
    local holding = CursorHasItem() and true or false
    local typing = BagWindow.SearchHasFocus()
    -- pin, junk and the other marking modes: the item buttons mark instead of picking up or using
    local marking = ns.Select.IsActive()
    -- an item that asks where to put it down (a sleeping bag, a campfire kit, a bomb): one press places it.
    -- Not while a bank, vendor, mail, trade, or auction window is open: there X has to move, sell, attach or post it.
    local groundCommand
    local panelOpen = Bank() or InGuildBank(focused) or besides
        or (ns.Data and ns.Data.IsAnyItemPanelOpen and ns.Data.IsAnyItemPanelOpen())
    if item and not marking and not panelOpen then
        local bag, slot = ItemSlot(focused)
        local id = bag and C_Container.GetContainerItemID(bag, slot)
        local ui = _G.MonraUI and _G.MonraUI.UI
        local ground = ui and ui.GroundItems
        if ground and id then groundCommand = ground.Command(id) end
    end
    -- what the right stick takes apart here, and whether the menu stands on that line
    local disenchant, onLine
    if item and not marking and ns.Disenchant then
        local bag, slot = ItemSlot(focused)
        local line = menu:IsShown() and menu.actions and menu.actions[menuAt]
        -- a blue or an epic is aimed at only while the menu stands on its own line
        if (line and line.secure) or ns.Disenchant.Quick(bag, slot) then
            disenchant = ns.Disenchant.PadButton(bag, slot)
            onLine = disenchant and line and line.secure
        end
    end
    -- the window was opened by itself and the game's bags are not up: B closes ours
    local bags = GameBags()
    local alone = asked and not (bags and bags:IsShown())
    local key = (disenchant and "d" .. tostring(C_Container.GetContainerItemID(ItemSlot(focused))) or "")
        .. (onLine and "!" or "") .. (typing and "t" or "") .. (item or "") .. (groundCommand and ("u" .. groundCommand) or "")
        .. (holding and "+" or "") .. (besides and ">" or "") .. (menu:IsShown() and "m" or "")
        .. (ShownExtra() and "x" or "") .. (Bank() and "b" or "") .. (InGuildBank(focused) and "g" or "") .. (marking and "s" or "")
        .. (alone and "a" or "")
    if key == bound then return end
    bound = key
    if groundCommand and groundCommand ~= useText then
        useText = groundCommand
        useButton:SetAttribute("type", "macro")
        useButton:SetAttribute("macrotext", groundCommand)
    end
    ClearOverrideBindings(owner)
    for direction, pad in pairs(DIRECTIONS) do
        SetOverrideBinding(owner, true, pad, ClickOf(buttons[direction]:GetName()))
    end
    local noop = ClickOf("MonraBagPadNothing")
    local open = menu:IsShown()
    local mark = item and not open and marking and ClickOf("MonraBagPadMark")
    SetOverrideBinding(owner, true, "PAD1", mark or item and not open and ClickOf(item) or ClickOf("MonraBagPadConfirm"))
    local useClick = item and (groundCommand and ClickOf("MonraBagPadUse") or ClickOf(item, "RightButton"))
    SetOverrideBinding(owner, true, "PAD3", mark or item and not open and useClick
        or not open and InGuildBank(focused) and ClickOf("MonraBagPadTake") or noop)
    SetOverrideBinding(owner, true, "PAD4", item and ClickOf("MonraBagPadMenu") or noop)
    SetOverrideBinding(owner, true, "PADLSHOULDER", ClickOf("MonraBagPadPrevious"))
    SetOverrideBinding(owner, true, "PADRSHOULDER", ClickOf("MonraBagPadNext"))
    SetOverrideBinding(owner, true, "PADBACK", ClickOf("MonraBagPadSearch"))
    if disenchant and ns.Disenchant.Quick(ItemSlot(focused)) then
        SetOverrideBinding(owner, true, "PADRSTICK", ClickOf(disenchant))
    end
    if onLine then SetOverrideBinding(owner, true, "PAD1", ClickOf(disenchant)) end
    if typing then
        SetOverrideBinding(owner, true, "PAD1", ClickOf("MonraBagPadSearch"))
        SetOverrideBinding(owner, true, "PAD2", ClickOf("MonraBagPadSearch"))
        return
    end
    if besides then SetOverrideBinding(owner, true, "PADLTRIGGER", ClickOf("MonraBagPadAway")) end
    -- B puts a held item back, else closes the bags the way the game's own key does
    SetOverrideBinding(owner, true, "PAD2",
        (holding or open or marking or ShownExtra() or Bank() or alone) and ClickOf("MonraBagPadCancel") or "OPENALLBAGS")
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
            if ns.Disenchant and ns.Disenchant.Quick(bag, slot) then
                GameTooltip:AddLine(L("dis_pad"), 0.64, 0.6, 1)
            end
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

-------------------------------------------------------------------------------
--  Y: what else can be done with the item (the game's "more actions")
-------------------------------------------------------------------------------

local FEED_PET_SPELL = 6991

local function CanFeed(itemID)
    return C_Spell and C_Spell.IsSpellUsable and C_PetInfo and C_PetInfo.CanPetEatItem
        and C_Spell.IsSpellUsable(FEED_PET_SPELL) and C_PetInfo.CanPetEatItem(itemID) == true
end

local function Actions(bag, slot, info)
    local list = {}
    local function Add(label, run, confirm)
        list[#list + 1] = { label = label, run = run, confirm = confirm }
    end
    local widget = focused
    Add(L("pad_pin"), function() ns.Slots.TogglePinOf(widget) end)
    -- never the first line: a second A must not take an item apart by itself
    if ns.Disenchant and ns.Disenchant.Can(bag, slot) then
        -- A is bound to the secure button while the menu stands on this line: nothing to run here
        Add(L("dis_label"), function() end)
        list[#list].secure = true
    end
    if (info.stackCount or 1) > 1 then
        -- left / right choose how many come off the stack
        local split
        Add(nil, function()
            ClearCursor()
            C_Container.SplitContainerItem(bag, slot, split.count)
        end)
        split = list[#list]
        split.count, split.most = math.floor(info.stackCount / 2), info.stackCount - 1
    end
    if info.hasLoot and C_AutoLoot and C_AutoLoot.SetUseAutoLootToggle then
        -- the game's "hold X": open and take everything
        Add(L("pad_open_all"), function()
            C_AutoLoot.SetUseAutoLootToggle(true)
            -- the toggle must go back off even if opening fails
            local ok, err = pcall(C_Container.UseContainerItem, bag, slot)
            C_AutoLoot.SetUseAutoLootToggle(false)
            if not ok then error(err, 0) end
        end)
    end
    if info.hyperlink and ChatFrameUtil and ChatFrameUtil.InsertLink and ChatFrameUtil.OpenChat then
        Add(L("pad_link"), function()
            if not ChatFrameUtil.InsertLink(info.hyperlink) then ChatFrameUtil.OpenChat(info.hyperlink) end
        end)
    end
    if C_Item and C_Item.DropItemOnUnit and CanFeed(info.itemID) then
        Add(L("pad_feed"), function()
            ClearCursor()
            C_Container.PickupContainerItem(bag, slot)
            C_Item.DropItemOnUnit("pet")
            ClearCursor()
        end)
    end
    local bars = _G.GamepadActionBarEditFrame
    if bars and bars.BindItem and C_Item and C_Item.IsUsableItem and C_Item.IsUsableItem(info.itemID) then
        -- the game's own "bind to action bar" screen; it takes the pad until it closes
        Add(L("pad_bind"), function() bars:BindItem(info.itemID) end)
    end
    -- A second press destroys: the game's own question is left to the rare items it types a word for.
    Add(L("pad_destroy"), function()
        ClearCursor()
        C_Container.PickupContainerItem(bag, slot)
        -- only ever the item the list was opened for
        local kind, itemID = GetCursorInfo()
        if kind == "item" and itemID == info.itemID then
            DeleteCursorItem()
        else
            ClearCursor()
        end
    end, L("pad_destroy_sure"))
    return list
end

local function PaintMenu()
    for i, row in ipairs(menu.rows) do
        local action = menu.actions[i]
        row:SetShown(action ~= nil)
        if action then
            local label = action.count and L("pad_split"):format(action.count) or action.label
            row.text:SetText(menu.asking == i and action.confirm or label)
            row.text:SetTextColor(1, i == menuAt and 0.82 or 1, i == menuAt and 0 or 1)
        end
    end
end

local function CloseMenu()
    if not menu:IsShown() then return end
    menu:Hide()
    menu.actions, menu.asking, menu.item = nil, nil, nil
    bound = nil
end

-- The bags change by themselves (loot, a sort, a finished quest): the open list belongs to one item, and must
-- never be run on whatever has taken its slot since.
local function MenuItemMoved()
    local item = menu.item
    if not (item and focused and IsItem(focused)) then return true end
    local bag, slot = ItemSlot(focused)
    if bag ~= item.bag or slot ~= item.slot then return true end
    local info = C_Container.GetContainerItemInfo(bag, slot)
    return not info or info.itemID ~= item.itemID or info.hyperlink ~= item.hyperlink
end

local function OpenMenu()
    if menu:IsShown() then
        CloseMenu()
        Bind()
        return
    end
    if not (focused and IsItem(focused)) or CursorHasItem() then return end
    local bag, slot = ItemSlot(focused)
    local info = bag and C_Container.GetContainerItemInfo(bag, slot)
    if not info then return end
    menu.actions, menuAt, bound = Actions(bag, slot, info), 1, nil
    menu.item = { bag = bag, slot = slot, itemID = info.itemID, hyperlink = info.hyperlink }
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", focused, "TOPRIGHT", 4, 0)
    menu:SetHeight(#menu.actions * 20 + 10)
    menu:Show()
    HideTooltip()
    PaintMenu()
    bound = nil
    Bind()
end

local function RunMenu()
    local index = menuAt
    local action = menu.actions[index]
    if not action then return end
    if MenuItemMoved() then
        CloseMenu()
        Bind()
        ShowTooltip()
        return
    end
    if action.confirm and menu.asking ~= index then
        menu.asking = index
        PaintMenu()
        return
    end
    CloseMenu()
    action.run()
    Bind()
    if not EditingBar() then ShowTooltip() end
end

local function MoveMenu(direction)
    local action = menu.actions[menuAt]
    if action.count and (direction == "LEFT" or direction == "RIGHT") then
        local by = direction == "LEFT" and -1 or 1
        action.count = math.max(1, math.min(action.most, action.count + by))
        PaintMenu()
        return
    end
    local step = direction == "UP" and -1 or direction == "DOWN" and 1 or 0
    if step == 0 then return end
    menuAt = (menuAt - 1 + step) % #menu.actions + 1
    menu.asking = nil
    PaintMenu()
    Bind()
end

-- LB / RB: the first item of the section above or below the one stood in.
local function Jump(step)
    if not active or menu:IsShown() then return end
    local tops = {}
    for _, header in ipairs(BagWindow.SectionHeaders()) do
        local _, y = Center(header)
        if y then tops[#tops + 1] = y end
    end
    table.sort(tops, function(a, b) return a > b end)
    local first, here = {}, nil
    for _, widget in ipairs(Pad.Candidates()) do
        if IsItem(widget) then
            local x, y = Center(widget)
            local section = 0
            for i, top in ipairs(tops) do
                if y < top then section = i end
            end
            local best = first[section]
            if not best or y > best.y + 1 or (y > best.y - 1 and x < best.x) then
                first[section] = { widget = widget, x = x, y = y }
            end
            if widget == focused then here = section end
        end
    end
    local order = {}
    for section in pairs(first) do order[#order + 1] = section end
    if #order == 0 then return end
    table.sort(order)
    local at = step > 0 and 0 or 1
    for i, section in ipairs(order) do
        if section == here then at = i end
    end
    Stand(first[order[(at - 1 + step) % #order + 1]].widget)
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
    if menu:IsShown() then
        MoveMenu(direction)
        return
    end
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
    CloseMenu()
    away, bound, held = go, nil, nil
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
    if EditingBar() then
        HideTooltip()
        marker:Hide()
        Bind()
        return
    end
    if bound == "bar" then
        bound = nil
        Stand(focused and focused:IsVisible() and focused or Nearest(Pad.Candidates()))
        return
    end
    if Overridden() then bound = nil end
    if menu:IsShown() then
        if focused and focused:IsVisible() and not MenuItemMoved() then
            Bind()
            return
        end
        CloseMenu()
    end
    if away then
        Bind()
        return
    end
    local extra = ShownExtra()
    if extra ~= lastExtra then
        lastExtra = extra
        -- a menu opened or closed: stand inside it, or back where the bags are
        if TakesAll(extra) then
            Stand(Pad.Candidates()[1])
            return
        end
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
    closed = false
    away, besides = false, BesideAWindow()
    -- the game's bags stay open underneath, unseen, with their cursor
    FadeGameBags(Fade)
    Fade(_G.SmartNavigation)
    if not hints then
        hints = CreateFrame("Frame", nil, frame)
        -- as wide as the window, wrapping: a window in a screen corner must not push the text off it
        hints:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, -4)
        hints:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", 0, -4)
        local plate = hints:CreateTexture(nil, "BACKGROUND")
        plate:SetAllPoints()
        plate:SetColorTexture(0, 0, 0, 0.85)
        local text = hints:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        text:SetPoint("TOP", 0, -5)
        text:SetWidth(frame:GetWidth() - 12)
        text:SetText(L("pad_hints"))
        hints:SetHeight((text:GetStringHeight() or 12) + 10)
    end
    hints:Show()
    Refresh()
    -- the window the player walked up to keeps the pad
    if besides then StepAway(true) end
end

local function Deactivate()
    if not active then return end
    active, held, away, fighting, asked = false, nil, false, false, false
    CloseMenu()
    HideTooltip()
    focused, bound = nil, nil
    -- (bindings cannot be touched in a fight, and none are ours then)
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
            if closed or asked then
                -- closed by the player: the game's bags are theirs until they are closed
                dismissed = bags and bags:IsShown() or false
                wanted = false
            else
                -- hidden by something else (the game closing its windows, the style flickering): the game's bags
                -- are still open, so ours stays over them
                frame = BagWindow.ShowForPad()
            end
        end
        if wanted then
            local now = BesideAWindow()
            if now ~= besides then
                besides = now
                StepAway(now)
            end
            FadeGameBags(Fade) -- one opened since
            Refresh()
        else
            Deactivate()
        end
    elseif wanted and not dismissed then
        Activate()
    end
end
Pad.Check = Check

-- Our window's close button was pressed.
function Pad.Closed()
    closed = true
end

-- This window was opened on its own: the pad drives it as it does over the game's bags.
function Pad.Open()
    asked, dismissed = true, false
    Check()
end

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
    if menu:IsShown() then
        RunMenu()
    elseif focused and not IsItem(focused) then
        focused:Click("LeftButton")
    end
end)
MakeButton("MonraBagPadTake", function()
    if focused and InGuildBank(focused) then focused:Click("RightButton") end
end)
MakeButton("MonraBagPadMark", function() ns.Select.ApplyToButton(focused) end)
MakeButton("MonraBagPadMenu", function() if active then OpenMenu() end end)
MakeButton("MonraBagPadPrevious", function() Jump(-1) end)
MakeButton("MonraBagPadNext", function() Jump(1) end)
MakeButton("MonraBagPadSearch", function()
    if not active then return end
    if BagWindow.SearchHasFocus() then BagWindow.ClearSearchFocus() else BagWindow.FocusSearch() end
    Bind()
end)
MakeButton("MonraBagPadAway", function() if active then StepAway(true) end end)
MakeButton("MonraBagPadBack", function() if active then StepAway(false) end end)
MakeButton("MonraBagPadCancel", function()
    if menu:IsShown() then
        CloseMenu()
        Bind()
        ShowTooltip()
    elseif CursorHasItem() then
        ClearCursor()
    elseif ns.Select.IsActive() then
        ns.Select.ExitMode()
    elseif ShownExtra() then
        ShownExtra():Hide()
    elseif Bank() then
        Bank():Hide() -- its OnHide tells the banker we are done
    elseif asked then
        asked = false
        Check()
    end
end)
MakeButton("MonraBagPadNothing", function() end)
-- an ordinary button of ours clicked for an item that would otherwise leave its ground circle up for a mouse
useButton = CreateFrame("Button", "MonraBagPadUse", UIParent, "SecureActionButtonTemplate")
useButton:SetSize(1, 1)
useButton:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -20, 20)
useButton:RegisterForClicks("AnyDown", "AnyUp")
if ns.Disenchant then
    ns.Disenchant.OnPadDone = function()
        CloseMenu()
        Bind()
    end
end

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

menu = CreateFrame("Frame", nil, UIParent)
menu:Hide()
menu:SetWidth(190)
menu:SetFrameStrata("FULLSCREEN_DIALOG")
menu:SetClampedToScreen(true)
if MonraScale then MonraScale.Register(menu) end
local menuPlate = menu:CreateTexture(nil, "BACKGROUND")
menuPlate:SetAllPoints()
menuPlate:SetColorTexture(0.05, 0.05, 0.05, 0.96)
menu.rows = {}
for i = 1, 7 do
    local row = CreateFrame("Frame", nil, menu)
    row:SetSize(180, 20)
    row:SetPoint("TOPLEFT", 8, -5 - (i - 1) * 20)
    row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.text:SetPoint("LEFT")
    menu.rows[i] = row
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
--  In a fight: no button is ours
-------------------------------------------------------------------------------

-- Bindings cannot be changed once a fight has begun, so anything still held would stay held after the window is
-- closed. Everything goes as it starts, while that is still allowed.
local function StartFight()
    resume = active and asked
    Deactivate()
    fighting = true
end

local function EndFight()
    if not fighting then return end
    fighting = false
    if resume then asked, resume = true, false end
    Check()
end

-- PLAYER_REGEN_DISABLED is the last moment bindings can still be set from here
owner:RegisterEvent("PLAYER_REGEN_DISABLED")
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then StartFight() else EndFight() end
end)

Pad.StartFight, Pad.EndFight = StartFight, EndFight
