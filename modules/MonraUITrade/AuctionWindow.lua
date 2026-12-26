-- Our own auction window. The game's window stays open underneath, shrunk and see-through: it holds the visit (hiding
-- it closes the auction house) and is what other addons' pages live on. Their tabs in our header turn back to it, and a
-- button there returns to ours. With a controller on, the game's window is left as it is: it has the controller's
-- cursor, ours has not. The pages are AuctionBuy.lua, AuctionSell.lua and AuctionMine.lua.
--
-- Other addons come first: nothing of theirs or of the game's is replaced, only hooked; when one of them opens its
-- page or has already taken the game's window out of sight, ours stands aside; while ours is closed it hears nothing.
local UI = MonraUI.UI
local A = UI.Auction

local W, H = 1120, 660
A.W, A.H = W, H

local window, dialog, house, events
local saved -- the game window's own scale and alpha while it is out of sight
local switching, current
local tabs, spare, moreMenu = {}, {}, nil

local function padOn()
    return C_GamePad and C_GamePad.IsEnabled and C_GamePad.IsEnabled()
end

---------------------------------------------------------------------------
-- The game's window: out of sight, never hidden
---------------------------------------------------------------------------
local function tuckAway()
    if not saved then saved = { scale = house:GetScale(), alpha = house:GetAlpha() } end
    house:SetAlpha(0)
    house:SetScale(0.001)
end

local function bringBack()
    if not saved then return end
    house:SetScale(saved.scale)
    house:SetAlpha(saved.alpha)
    saved = nil
end

---------------------------------------------------------------------------
-- Other addons' pages: Auctionator's and ours from QuestTrackerPro stand on the game's window
---------------------------------------------------------------------------
local function plainText(value)
    return (tostring(value or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

local function foreignTabs()
    local list, seen = {}, {}
    local function add(button)
        if type(button) ~= "table" or seen[button] or not button.GetText or not button:IsShown() then return end
        seen[button] = true
        local label = plainText(button:GetText())
        if label == "" then return end
        local name = button.GetName and button:GetName()
        local first = name and name:find("QuestTrackerPro") and true
        if first then label = "Upgrades" end
        local entry = { button = button, label = label }
        if first then table.insert(list, 1, entry) else list[#list + 1] = entry end
    end
    local lib = _G.LibStub and _G.LibStub("LibAHTab-1-0", true)
    for _, button in ipairs(lib and lib.internalState and lib.internalState.Tabs or {}) do add(button) end
    for i = 4, #(house.Tabs or {}) do add(house.Tabs[i]) end
    return list
end

function A.ShowGame(button)
    switching = true
    window:Hide()
    switching = false
    bringBack()
    if A.back then A.back:Show() end
    if button and button.Click then button:Click() end
end

---------------------------------------------------------------------------
-- The header: our pages, then the others' in what room is left, the rest under "More"
---------------------------------------------------------------------------
local PAGES = { { "buy", "Buy", 70 }, { "sell", "Sell", 70 }, { "mine", "My auctions", 116 } }
local RIGHT, GAP, MORE = W - 24, 6, 82

local function tabAt(index, click)
    local tab = tabs[index]
    if not tab then
        tab = A.tab(window, function(self) if self.act then self.act(self) end end)
        tabs[index] = tab
    end
    tab.act = click
    tab:Show()
    return tab
end

local function showMore(anchor)
    if not moreMenu then
        moreMenu = CreateFrame("Frame", nil, window)
        moreMenu:SetFrameLevel(window:GetFrameLevel() + 40)
        moreMenu:EnableMouse(true)
        local back = moreMenu:CreateTexture(nil, "BACKGROUND")
        back:SetColorTexture(0.07, 0.062, 0.055, 0.98)
        back:SetAllPoints()
        moreMenu.buttons = {}
        moreMenu:Hide()
    end
    if moreMenu:IsShown() then moreMenu:Hide() return end
    for i, entry in ipairs(spare) do
        local b = moreMenu.buttons[i]
        if not b then
            b = A.button(moreMenu, 6, 6 + (i - 1) * 34, 148, 30, "")
            moreMenu.buttons[i] = b
        end
        b:SetLabel(entry.label)
        b:SetScript("OnClick", function()
            moreMenu:Hide()
            A.ShowGame(entry.button)
        end)
        b:Show()
    end
    for i = #spare + 1, #moreMenu.buttons do moreMenu.buttons[i]:Hide() end
    moreMenu:SetSize(160, 8 + #spare * 34)
    moreMenu:ClearAllPoints()
    moreMenu:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -2)
    moreMenu:Show()
end

local function header()
    local x, used = 330, 0
    for _, page in ipairs(PAGES) do
        used = used + 1
        local tab = tabAt(used, function() A.Select(page[1]) end)
        tab:Set(x, page[3], page[2], current == page[1])
        x = x + page[3] + GAP
    end
    local others = foreignTabs()
    local widths, total = {}, 0
    for i, entry in ipairs(others) do
        local probe = tabAt(used + 1)
        probe.words:SetText(entry.label)
        widths[i] = math.max(84, math.floor((probe.words:GetStringWidth() or 0) + 36))
        total = total + widths[i] + GAP
    end
    local room = x + total - GAP <= RIGHT and RIGHT or RIGHT - MORE - GAP
    spare = {}
    for i, entry in ipairs(others) do
        if #spare == 0 and x + widths[i] <= room then
            used = used + 1
            local tab = tabAt(used, function() A.ShowGame(entry.button) end)
            tab:Set(x, widths[i], entry.label, false)
            x = x + widths[i] + GAP
        else
            spare[#spare + 1] = entry
        end
    end
    if #spare > 0 then
        used = used + 1
        local tab = tabAt(used, showMore)
        tab:Set(x, MORE, "More", false)
        tab.words:SetPoint("CENTER", -7, 0)
        if not tab.mark then
            tab.mark = A.chevron(tab.over, false, A.CREAM)
            tab.mark:SetPoint("LEFT", tab.words, "RIGHT", 6, -1)
        end
        tab.mark:Show()
        tabs.more = tab
    end
    for i = 1, #tabs do
        if i > used then tabs[i]:Hide() end
        local marked = #spare > 0 and i == used
        if tabs[i].mark and not marked then
            tabs[i].mark:Hide()
            tabs[i].words:SetPoint("CENTER", 0, 0)
        end
    end
end

---------------------------------------------------------------------------
-- The question before anything is paid or taken down
---------------------------------------------------------------------------
local function closeDialog()
    if not dialog or not dialog:IsShown() then return end
    dialog:Hide()
end
A.CloseDialog = closeDialog

local function buildDialog()
    dialog = CreateFrame("Frame", nil, window)
    dialog:SetPoint("TOPLEFT", 0, -64)
    dialog:SetPoint("BOTTOMRIGHT")
    dialog:SetFrameLevel(window:GetFrameLevel() + 60)
    dialog:EnableMouse(true)
    dialog:EnableMouseWheel(true)
    dialog:SetScript("OnMouseWheel", function() end)
    local dim = dialog:CreateTexture(nil, "BACKGROUND", nil, -8)
    dim:SetColorTexture(0.024, 0.02, 0.02, 0.59)
    dim:SetAllPoints()
    -- the box of the design stands at 370, 210 of the window; the dialog frame begins 64 lower
    local x, y = 370, 146
    A.box(dialog, x + 8, y + 10, 364, 214, 0.063, 0.055, 0.059, 1, "BACKGROUND", -4)
    A.img(dialog, "popup.tga", x - 6, y - 2, 392, 238, nil, 1, "BORDER")
    dialog.title = A.label(dialog, x + 190, y + 40, "", 20, A.CREAM, true, "CENTER", 340)
    dialog.icon = A.icon(dialog, 36):At(x + 96, y + 66)
    dialog.name = A.label(dialog, x + 144, y + 84, "", 15, A.TEXT, false, "LEFT", 210)
    dialog.what = A.label(dialog, x + 128, y + 130, "", 13, A.MUTED)
    dialog.price = A.coins(dialog, 13):At(x + 310, y + 130)
    dialog.note = A.label(dialog, x + 190, y + 150, "", 11, A.MUTED, false, "CENTER", 340)
    dialog.yes = A.button(dialog, x + 46, y + 164, 170, 36, "", { main = true, size = 15, click = function()
        local act = dialog.act
        if not act then return end
        -- one click, one deed
        dialog.act = nil
        dialog.yes:SetOff(true)
        act()
    end })
    dialog.no = A.button(dialog, x + 236, y + 164, 104, 36, "Cancel", { click = closeDialog })
    dialog:SetScript("OnHide", function()
        dialog.act = nil
        local cancel = dialog.onCancel
        dialog.onCancel = nil
        if cancel then cancel() end
        dialog:Hide()
    end)
    dialog:Hide()
end

-- info: title, what, name, quality, icon, price, yes, no, act, cancel (also runs after a finished deed), waiting
function A.Ask(info)
    closeDialog()
    dialog.title:SetText(info.title)
    dialog.icon:Set(info.icon, info.quality)
    dialog.name:SetText(info.name or "")
    A.color(dialog.name, A.quality(info.quality))
    dialog.what:SetText(info.what or "")
    dialog.price:Set(info.price)
    dialog.note:SetText(info.note or "")
    dialog.yes:SetLabel(info.yes)
    dialog.no:SetLabel(info.no or "Cancel")
    dialog.act, dialog.onCancel = info.act, info.cancel
    dialog.yes:SetOff(info.waiting)
    dialog:Show()
    return dialog
end

---------------------------------------------------------------------------
-- The window itself
---------------------------------------------------------------------------
local function place()
    local wide, high = UIParent:GetWidth(), UIParent:GetHeight()
    local scale = 1
    if wide and high and wide > 0 and high > 0 then
        scale = math.min(1, (wide - 32) / W, high * 0.92 / H)
    end
    window:SetScale(scale)
    window:ClearAllPoints()
    local at = UI.DB().auctionAt
    if type(at) == "table" and type(at[1]) == "number" and type(at[2]) == "number" then
        window:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", at[1], at[2])
    else
        -- where the game puts its own, so the bags keep the right side
        window:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16 / scale, -math.min(104, (high or H) - H * scale) / scale)
    end
end

local function leave()
    local page = current and A.pages[current]
    if not page then return end
    page.frame:Hide()
    if page.close then page.close() end
end

local function build()
    window = CreateFrame("Frame", "MonraAuctionFrame", UIParent)
    window:Hide()
    window:SetSize(W, H)
    window:SetFrameStrata("MEDIUM")
    window:SetToplevel(true)
    window:SetClampedToScreen(true)
    window:EnableMouse(true)
    window:SetMovable(true)
    table.insert(UISpecialFrames, "MonraAuctionFrame") -- Escape closes it
    A.window = window

    A.img(window, "canvas_wide.tga", -24, -18, W + 48, H + 36, nil, 1, "BACKGROUND", -8)
    A.img(window, "stroke.tga", 16, 8, 300, 50, A.STROKE, 0.55, "BACKGROUND", -6)
    A.label(window, 36, 34, "Auction House", 28, A.CREAM, true)
    A.rule(window, 24, 62, W - 48, 0.59)

    -- dragged by the header
    local grip = CreateFrame("Frame", nil, window)
    A.place(grip, window, 0, 0, 320, 60)
    grip:EnableMouse(true)
    grip:RegisterForDrag("LeftButton")
    grip:SetScript("OnDragStart", function() window:StartMoving() end)
    grip:SetScript("OnDragStop", function()
        window:StopMovingOrSizing()
        window:SetUserPlaced(false)
        local left, top = window:GetLeft(), window:GetTop()
        if left and top then UI.DB().auctionAt = { left, top } end
    end)

    local close = CreateFrame("Button", nil, window)
    A.place(close, window, W - 42, 16, 28, 28)
    local cross = A.words(close, 28, A.GOLD, false, "CENTER")
    cross:SetPoint("CENTER")
    cross:SetText("\195\151")
    close:SetScript("OnEnter", function() cross:SetTextColor(1, 1, 1) end)
    close:SetScript("OnLeave", function() A.color(cross, A.GOLD) end)
    close:SetScript("OnClick", function() window:Hide() end)

    -- the game's window with everything other addons put on it
    local other = CreateFrame("Button", nil, window)
    A.place(other, window, W - 148, 3, 96, 18)
    local words = A.words(other, 11, A.MUTED, false, "RIGHT")
    words:SetPoint("RIGHT")
    words:SetText("Game window")
    other:SetScript("OnEnter", function() words:SetTextColor(1, 1, 1) end)
    other:SetScript("OnLeave", function() A.color(words, A.MUTED) end)
    other:SetScript("OnClick", function() A.ShowGame() end)

    buildDialog()
    for _, page in pairs(A.pages) do
        local frame = CreateFrame("Frame", nil, window)
        frame:SetAllPoints()
        frame:Hide()
        page.frame = frame
        page.build(frame)
    end

    window:SetScript("OnShow", function()
        for event in pairs(A.handlers) do pcall(events.RegisterEvent, events, event) end
    end)
    window:SetScript("OnHide", function(self)
        -- the whole interface hidden (Alt-Z) is not a closed window
        if self:IsShown() then return end
        events:UnregisterAllEvents()
        closeDialog()
        if moreMenu then moreMenu:Hide() end
        leave()
        current = nil
        if not switching and house:IsShown() then C_AuctionHouse.CloseAuctionHouse() end
    end)

    -- a controller switched on in the middle of a visit: the game's window has its cursor
    local function pad()
        if padOn() then A.ShowGame() end
    end
    A.on("GAME_PAD_ACTIVE_CHANGED", pad)
    A.on("CVAR_UPDATE", pad)

    events = CreateFrame("Frame")
    events:SetScript("OnEvent", function(_, event, ...)
        for _, fn in ipairs(A.handlers[event] or {}) do fn(...) end
    end)
end

-- stands clear of a window on the right (the bags on the Sell page): shifted and, at most by a fifth, made smaller.
-- nil puts it back.
function A.Beside(other)
    if not window then return end
    place()
    if not other or not other:IsShown() then return end
    local left, scale = other:GetLeft(), window:GetScale()
    local right, top = window:GetRight(), window:GetTop()
    if not (left and right and top) then return end
    left = left * other:GetEffectiveScale() / UIParent:GetEffectiveScale()
    if left < UIParent:GetWidth() / 2 or right * scale <= left - 8 then return end
    local smaller = math.max(scale * 0.8, math.min(scale, (left - 16) / W))
    window:SetScale(smaller)
    window:ClearAllPoints()
    window:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", 8 / smaller, top * scale / smaller)
end

function A.Select(key)
    if not window or not window:IsShown() then return end
    closeDialog()
    if moreMenu then moreMenu:Hide() end
    if current ~= key then
        leave()
        current = key
        A.pages[key].frame:Show()
        if A.pages[key].open then A.pages[key].open() end
    end
    header()
end

function A.Current() return current end

function A.Open()
    if not house or not house:IsShown() or padOn() then return end
    -- another addon keeps the game's window out of sight for a window of its own
    if not saved and (house:GetAlpha() < 0.1 or house:GetScale() < 0.1) then return end
    if not window then build() end
    if A.back then A.back:Hide() end
    tuckAway()
    place()
    local fresh = not window:IsShown()
    window:Show()
    if fresh then A.Select("buy") end
    -- other addons make their tabs as the auction house opens
    C_Timer.After(0, function() if window:IsShown() then header() end end)
    C_Timer.After(1, function() if window:IsShown() then header() end end)
end

local function closed()
    switching = true
    if window then window:Hide() end
    switching = false
    -- hidden along with the whole interface, a window hears no OnHide
    if window then
        closeDialog()
        leave()
        current = nil
    end
    for _, page in pairs(A.pages) do
        if page.frame and page.reset then page.reset() end
    end
    bringBack()
    if A.back then A.back:Hide() end
end

function A.Attach(frame)
    if house or not frame or (frame.IsForbidden and frame:IsForbidden()) then return end
    house = frame
    A.house = frame

    local back = A.button(frame, 0, 0, 120, 26, "Monra view", { main = true, click = function()
        -- off another addon's page first, so that it stops listening to clicks in the bags
        if frame.displayMode == nil and frame.BuyTab then frame.BuyTab:Click() end
        A.Open()
    end })
    back:ClearAllPoints()
    back:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", -4, 2)
    back:Hide()
    A.back = back

    frame:HookScript("OnShow", A.Open)
    frame:HookScript("OnHide", closed)
    -- another addon opening its page asks the game for no page of its own (Auctionator's start tab, a slash command)
    if frame.SetDisplayMode then
        hooksecurefunc(frame, "SetDisplayMode", function(_, mode)
            if type(mode) == "table" and #mode == 0 and window and window:IsShown() then A.ShowGame() end
        end)
    end
    -- an item right-clicked in the bags, and a name shift-clicked into the search
    if frame.SetPostItem then
        hooksecurefunc(frame, "SetPostItem", function(_, location)
            if window and window:IsShown() and A.TakeItem then A.TakeItem(location) end
        end)
    end
    if frame.SetSearchText then
        hooksecurefunc(frame, "SetSearchText", function(_, value)
            if window and window:IsShown() and A.TakeSearch then A.TakeSearch(value) end
        end)
    end
    if frame:IsShown() then A.Open() end
end

UI.Module("skintrade", function()
    UI.Skin.When("AuctionHouseFrame", function() A.Attach(AuctionHouseFrame) end)
end)
