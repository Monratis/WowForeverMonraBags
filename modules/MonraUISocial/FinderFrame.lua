-- The large group finder's frame: dragged by its corner it shows more listings and longer notes (dragged in below the
-- size it was built at, everything gets smaller), and with a gamepad it is walked like our other windows and stands in
-- for the game's group finder, which stays one button away.
local UI = MonraUI.UI
local F, Art = UI.Finder, UI.FinderArt
if not F then return end
local T = UI.FinderText

local BASE_W, BASE_H, MAX_W, MAX_H, SMALLEST = 1200, 710, 1700, 1060, 0.6
local window, grip, theirs

local function between(value, low, high) return math.max(low, math.min(high, value)) end

-- the size asked for, kept on the screen as it is now
local function sized()
    local db = UI.DB()
    local size = db.finderSize or {}
    local w, h, scale = size.w or BASE_W, size.h or BASE_H, size.scale or 1
    local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
    if sw and sh and sw > 0 and sh > 0 then
        scale = math.min(scale, sw * 0.96 / w, sh * (size.scale and 0.92 or 0.75) / h)
    end
    return w, h, scale
end

local function lay(w, h, scale)
    F.width, F.height = w, h
    window:SetScale(scale)
    window:SetSize(w, h)
    for _, ink in ipairs(window.inks) do ink:SetHeight(h - 86) end
end

function F.place()
    window = F.window()
    lay(sized())
end

-- while the corner is held: the window follows the pointer, its top left corner stays
local function drag()
    local x, y = GetCursorPosition()
    local all = UIParent:GetEffectiveScale()
    x, y = x / all, y / all
    local wide, high = x - grip.left, grip.top - y
    local scale = between(math.min(1, wide / BASE_W, high / BASE_H), SMALLEST, 1)
    local w = between(wide / scale, BASE_W, MAX_W)
    local h = between(high / scale, BASE_H, MAX_H)
    lay(w, h, scale)
    window:ClearAllPoints()
    window:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", grip.left / scale, grip.top / scale)
    F.refresh()
end

local function release()
    if not grip.left then return end
    grip:SetScript("OnUpdate", nil)
    grip.left = nil
    UI.DB().finderSize = { w = math.floor(F.width), h = math.floor(F.height), scale = window:GetScale() }
end

local function buildGrip()
    grip = CreateFrame("Button", nil, window)
    grip:SetSize(26, 26)
    grip:SetPoint("BOTTOMRIGHT", 2, -2)
    grip:SetFrameLevel(window:GetFrameLevel() + 10)
    for i = 1, 3 do
        local line = grip:CreateLine(nil, "OVERLAY")
        line:SetColorTexture(Art.GOLD[1], Art.GOLD[2], Art.GOLD[3], 0.9)
        line:SetThickness(2)
        line:SetStartPoint("BOTTOMLEFT", 26 - i * 7, 3)
        line:SetEndPoint("BOTTOMRIGHT", -3, i * 7)
    end
    grip.padSkip = true
    grip:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    grip:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then return end
        local own = window:GetScale()
        self.left, self.top = window:GetLeft() * own, window:GetTop() * own
        self:SetScript("OnUpdate", drag)
    end)
    grip:SetScript("OnMouseUp", release)
    grip:SetScript("OnHide", release)
    -- the right button: back to the size it was built at
    grip:SetScript("OnClick", function(_, button)
        if button ~= "RightButton" then return end
        UI.DB().finderSize = nil
        window:ClearAllPoints()
        window:SetPoint("CENTER")
        F.place()
        F.refresh()
    end)
    grip:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(T("Drag to resize"))
        GameTooltip:AddLine(T("Right-click: the first size."), 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    grip:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

---------------------------------------------------------------------------
-- The gamepad
---------------------------------------------------------------------------
local function padInUse()
    return MonraGamepad and MonraGamepad.IsGamepadStyle() and true or false
end

F.padInUse = padInUse

local function rowOf(widget)
    local listing = widget and (widget.listing or widget.GetParent and widget:GetParent().listing)
    return listing and not listing.own and listing or nil
end

local function turnKind(delta)
    local ids = C_LFGList.GetAvailableCategories() or {}
    local at = 1
    for i, id in ipairs(ids) do
        if id == F.category() then at = i end
    end
    local next = window.categories[(at - 1 + delta) % math.max(1, #ids) + 1]
    if next and next:IsShown() then next:Click() end
end

-- listing the player's own group is only in the game's window
local function toTheirs()
    local Kit = UI.Kit
    local frame = _G.LFGParentFrame
    if frame and not Kit.PadLetThrough(frame) then return end
    window:Hide()
    Kit.Say(T("Now open it from the game's menu: this time the game's own window stays."))
end

local function pad()
    local G = MonraGamepad
    if not (G and G.AttachNav) then return end
    local help = G.CreatePromptBar(window, {
        { key = "A", label = T("Select") }, { key = "X", label = T("Options") }, { key = "Y", label = T("Whisper") },
        { key = "B", label = T("Close") },
    }, { height = 22, below = true })
    local marked
    local function unmark()
        if marked then G.MarkButton(marked, nil) marked = nil end
    end
    window.close.padSkip = true -- B closes
    G.AttachNav(window, {
        auto = true,
        promptBar = help,
        onFocus = function(widget)
            unmark()
            marked = widget
            G.MarkButton(widget, "PAD1", { size = math.min(20, math.floor(widget:GetHeight())) })
        end,
        onX = function(widget)
            if rowOf(widget) then F.rowClick(widget.listing and widget or widget:GetParent(), "RightButton") end
        end,
        onY = function(widget)
            local listing = rowOf(widget)
            if listing then ChatFrameUtil.SendTell(listing.name) end
        end,
        onTab = turnKind,
        onCancel = function()
            if F.closeMessages and F.closeMessages() then return end
            window:Hide()
        end,
    })
    window:HookScript("OnHide", unmark)

    theirs = F.push(window, 170, 24, false, toTheirs)
    theirs:SetPoint("LEFT", window, "TOPLEFT", 222, -88)
end

table.insert(F.parts, {
    build = function(frame)
        window = frame
        buildGrip()
        pad()
    end,
    refresh = function()
        if theirs then
            theirs:SetShown(padInUse())
            F.set(theirs, T("The game's window"), true)
        end
    end,
})

-- with the pad the game's window is swapped for ours as the game shows it (not for keyboard players, whose right click
-- on the menu button is the way to the game's own)
UI.Module("skinsocial", function()
    if not UI.Kit.PadSwap or UI.Yields and UI.Yields("ui.groupfinder") then return end
    UI.Kit.PadSwap("LFGParentFrame", function() UI.OpenFinder(nil, true) end, padInUse)
end)
