-- The row of buttons at the side of the main window: which show, in what order, how they look and where.
local F = MonraUI
local UI = F.UI
local STYLE = UI.STYLE
local Chat = UI.Chat

local side

-- in the order they stand until the player moves them
Chat.ICONS = {
    { key = "copy", label = "Copy the chat text", click = function() Chat.CopyWindow() end },
    { key = "friends", label = "Friends", click = function()
        -- ours directly: the game's function cannot open anything for an addon in a fight
        if UI.socialWindow then UI.socialWindow:Toggle("friends")
        elseif ToggleFriendsFrame then ToggleFriendsFrame() end
    end },
    { key = "guild", label = "Guild", click = function()
        if UI.socialWindow then UI.socialWindow:Toggle(IsInGuild() and "guild" or "communities")
        elseif ToggleGuildFrame then ToggleGuildFrame() end
    end },
    { key = "durability", label = "Durability of your gear",
        click = function()
            if UI.characterWindow then UI.characterWindow:Toggle("PaperDollFrame")
            elseif ToggleCharacter then ToggleCharacter("PaperDollFrame") end
        end },
    { key = "menu", label = "Chat menu", game = "ChatFrameMenuButton" },
    { key = "voice", label = "Channels and voice", game = "ChatFrameChannelButton" },
    { key = "settings", label = "Chat settings", click = function()
        UI.OpenSettings("Chat")
    end },
}

local function iconSettings()
    local set = Chat.Settings()
    set.icons = set.icons or {}
    set.order = set.order or {}
    set.places = set.places or {}
    for _, info in ipairs(Chat.ICONS) do
        if set.icons[info.key] == nil then set.icons[info.key] = true end
        local there
        for _, key in ipairs(set.order) do there = there or key == info.key end
        if not there then set.order[#set.order + 1] = info.key end
    end
    return set
end
Chat.IconSettings = iconSettings

function Chat.MoveIcon(key, by)
    local order = iconSettings().order
    for i, other in ipairs(order) do
        if other == key then
            table.remove(order, i)
            table.insert(order, (i - 1 + by) % (#order + 1) + 1, key)
            break
        end
    end
end

function Chat.Durability()
    local lowest
    for slot = 1, 18 do
        local now, most = GetInventoryItemDurability(slot)
        if now and most and most > 0 then
            local part = now / most
            if not lowest or part < lowest then lowest = part end
        end
    end
    return lowest
end

local function counts(b)
    local text, color = "", STYLE.text
    if b.key == "friends" then
        local n = C_FriendList and C_FriendList.GetNumOnlineFriends and C_FriendList.GetNumOnlineFriends() or 0
        local _, battle = 0, 0
        if BNGetNumFriends then _, battle = BNGetNumFriends() end
        text = tostring((n or 0) + (battle or 0))
    elseif b.key == "guild" then
        if IsInGuild and IsInGuild() and GetNumGuildMembers then
            local _, online = GetNumGuildMembers()
            text = tostring(online or 0)
        end
    elseif b.key == "durability" then
        local part = Chat.Durability()
        if part then
            text = ("%d%%"):format(math.floor(part * 100 + 0.5))
            color = part < 0.25 and { 1, 0.3, 0.25 } or part < 0.6 and { 1, 0.82, 0.2 } or STYLE.text
        end
    end
    b.count:SetText(text)
    UI.Color(b.count, color)
end

local function tint(b, over)
    local set = Chat.Settings()
    local c = Chat.Color(set.iconColor, "iconColor")
    if over then c = set.iconColor == "accent" and { 1, 1, 1 } or STYLE.accent end
    b.icon:SetVertexColor(c[1], c[2], c[3], 1)
end

local function iconOn(b, key, label)
    b.key = key
    b.icon = b:CreateTexture(nil, "OVERLAY", nil, 7)
    b.icon:SetPoint("CENTER")
    b.icon:SetTexture(Chat.MEDIA .. key)
    b.count = UI.Font(b, 9, "CENTER")
    b.count:SetPoint("TOP", b.icon, "BOTTOM", 0, 1)
    b:HookScript("OnEnter", function(self)
        tint(self, true)
        if label then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(label)
            if Chat.Settings().freeIcons then GameTooltip:AddLine("Shift and drag to move it", 0.7, 0.7, 0.7) end
            GameTooltip:Show()
        end
    end)
    b:HookScript("OnLeave", function(self)
        tint(self)
        if label then GameTooltip:Hide() end
    end)
    -- moved freely: Shift and drag, kept from the strip's corner
    b:SetMovable(true)
    b:RegisterForDrag("LeftButton")
    b:HookScript("OnDragStart", function(self)
        if Chat.Settings().freeIcons and IsShiftKeyDown() and not (self.isGame and InCombatLockdown()) then
            self.moving = true
            self:StartMoving()
        end
    end)
    b:HookScript("OnDragStop", function(self)
        if not self.moving then return end
        self.moving = nil
        self:StopMovingOrSizing()
        local bl, bt = self:GetLeft(), self:GetTop()
        local sl, st = side and side:GetLeft(), side and side:GetTop()
        if bl and bt and sl and st then
            iconSettings().places[key] = { bl - sl, bt - st }
        end
        Chat.Sidebar()
    end)
end

local function build(main)
    -- not a child of the first window: the game hides that one when another tab is picked, and the strip went with it
    side = CreateFrame("Frame", "MonraUIChatSidebar", UIParent)
    side:SetFrameStrata(main:GetFrameStrata())
    side:SetFrameLevel(main:GetFrameLevel() + 1)
    Chat.side = side
    side.bg = side:CreateTexture(nil, "BACKGROUND")
    side.bg:SetAllPoints()
    side.edges = UI.Border(side)
    side.buttons = {}
    for _, info in ipairs(Chat.ICONS) do
        local b
        if info.game then
            -- the game's own button: its picture unseen, ours in its place, its click and tooltip kept
            b = _G[info.game]
            if b then
                b.isGame = true
                for _, get in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture",
                    "GetHighlightTexture" }) do
                    local art = b[get] and b[get](b)
                    if art then art:SetAlpha(0) end
                end
                for _, region in ipairs({ b:GetRegions() }) do region:SetAlpha(0) end
                if not InCombatLockdown() then b:SetParent(side) else b.needsParent = true end
                iconOn(b, info.key)
            end
        else
            b = CreateFrame("Button", nil, side)
            b:SetScript("OnClick", info.click)
            iconOn(b, info.key, info.label)
        end
        side.buttons[info.key] = b
    end
    local down = CreateFrame("Button", nil, side)
    down:SetScript("OnClick", function() (SELECTED_CHAT_FRAME or main):ScrollToBottom() end)
    iconOn(down, "down", "To the newest line")
    side.down = down
    -- the chat made lower or higher: the icons are fitted to it again
    local again -- (anchoring the strip anew can report its size from inside this)
    side:SetScript("OnSizeChanged", function()
        if again then return end
        again = true
        UI.Try(Chat.Sidebar)
        again = false
    end)
end

-- left of the panel unless the player or the screen's edge says right
local function onRight(main)
    local set = Chat.Settings()
    local left = main:GetLeft()
    -- (the game's own first place leaves it a unit short: that still counts as room)
    local room = left and left - Chat.PAD - set.borderOut - (set.sideWidth - 1)
    return set.side == "right" or (set.side == "auto" and room ~= nil and room < -2)
end

-- the room the strip takes beside the panel, to the left and to the right
function Chat.SideSpace()
    local set, main = Chat.Settings(), _G.ChatFrame1
    if not main or set.sidebar == "never" then return 0, 0 end
    local reach = set.sideWidth - 1 + math.max(0, set.sideApart)
    if onRight(main) then return 0, reach end
    return reach, 0
end

-- how far a strip that touches the panel widens it, to the left and to the right
function Chat.SideReach()
    local set, main = Chat.Settings(), _G.ChatFrame1
    if not main or set.sidebar ~= "always" or not set.sideBg or set.sideApart ~= 0 then return 0, 0 end
    local reach = set.sideWidth - 1
    if onRight(main) then return 0, reach end
    return reach, 0
end

local COUNTED = { friends = true, guild = true, durability = true }
local TOP, BOTTOM = 6, 4

-- how much smaller the icons are drawn so that all of them, and the arrow under them, stay inside a low chat
local function fitting(set, size)
    if set.freeIcons then return 1 end
    local need = TOP + size + BOTTOM
    for _, key in ipairs(set.order) do
        if side.buttons[key] and set.icons[key] then
            need = need + size + set.iconSpace + (COUNTED[key] and 7 or 0)
        end
    end
    local height = side:GetHeight()
    if not height or height <= 0 then return 1 end
    return math.min(1, height / need)
end

local function place(main)
    local set = Chat.Settings()
    local PAD, HEAD, FOOT = Chat.PAD, Chat.HEAD, Chat.FOOT
    local left = main:GetLeft()
    local right = onRight(main)
    local gap = set.sideApart - 1
    side:ClearAllPoints()
    side:SetWidth(set.sideWidth)
    if right then
        side:SetPoint("TOPLEFT", main, "TOPRIGHT", PAD + gap, HEAD)
        side:SetPoint("BOTTOMLEFT", main, "BOTTOMRIGHT", PAD + gap, -FOOT)
    else
        side:SetPoint("TOPRIGHT", main, "TOPLEFT", -PAD - gap, HEAD)
        side:SetPoint("BOTTOMRIGHT", main, "BOTTOMLEFT", -PAD - gap, -FOOT)
    end
    side.left = left
    Chat.Bounds()
end

function Chat.Sidebar()
    local main = _G.ChatFrame1
    if not main then return end
    if not side then build(main) end
    local set = iconSettings()
    place(main)
    UI.Paint(side.bg, STYLE.bar, set.alpha)
    side.bg:SetShown(set.sideBg)
    if set.sideBg then
        Chat.Pattern(side, side.bg, side)
    elseif side.pattern then
        side.pattern[1]:Hide()
        side.pattern[2]:Hide()
    end
    local r, g, b, a = Chat.EdgeColor()
    local thick = math.max(1, set.border)
    for i, edge in ipairs(side.edges) do
        edge:SetColorTexture(r, g, b, a)
        edge:SetShown(set.sideBg and set.border > 0 and set.alpha > 0)
        if i <= 2 then edge:SetHeight(thick) else edge:SetWidth(thick) end
    end
    local inCombat = InCombatLockdown()
    local size, y = math.min(set.iconSize + 4, set.sideWidth), TOP
    local fit = fitting(set, size)
    for _, key in ipairs(set.order) do
        local button = side.buttons[key]
        if button then
            if button.isGame and inCombat then
                button.icon:SetSize(set.iconSize, set.iconSize)
                tint(button)
                counts(button)
            else
                if button.needsParent then
                    button:SetParent(side)
                    button.needsParent = nil
                end
                button:SetShown(set.icons[key])
                button:SetSize(size, size)
                button.icon:SetSize(set.iconSize, set.iconSize)
                tint(button)
                local own = set.freeIcons and set.places[key]
                button:ClearAllPoints()
                -- (the offsets below are in the button's units, so the spacing shrinks with it)
                button:SetScale(fit)
                if own then
                    button:SetPoint("TOPLEFT", side, "TOPLEFT", own[1], own[2])
                elseif set.icons[key] then
                    button:SetPoint("TOP", side, "TOP", 0, -y)
                    y = y + size + set.iconSpace + (COUNTED[key] and 7 or 0)
                end
                counts(button)
            end
        end
    end
    side.down:SetSize(size, size)
    side.down.icon:SetSize(set.iconSize, set.iconSize)
    tint(side.down)
    side.down:ClearAllPoints()
    side.down:SetScale(fit)
    side.down:SetPoint("BOTTOM", 0, BOTTOM)
    side:SetShown(set.sidebar ~= "never")
end

local since = 0
function Chat.SidebarTick(alpha, over)
    if not side then return end
    local set = Chat.Settings()
    side:SetAlpha(set.sidebar == "mouseover" and not over and 0 or alpha)
    -- the window may be moved in the game's Edit Mode: the strip follows to the side with room
    local main = _G.ChatFrame1
    if main then
        local left = main:GetLeft()
        if left and math.abs(left - (side.left or 0)) > 0.5 then place(main) end
    end
    if not side:IsShown() then return end
    since = since + 1
    if since < 10 then return end
    since = 0
    for _, button in pairs(side.buttons) do counts(button) end
end
