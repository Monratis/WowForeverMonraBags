-- The whole list in a window of its own: a column of the finder holds only a few players, a raid or a popular
-- dungeon has many more. One row each: role, name, level, how far from the entrance, and the invite where there is one.
local UI = MonraUI.UI
local F = UI.Finder
if not F then return end
local Art = UI.FinderArt
local T = UI.FinderText

local ROWS, ROW = 14, 30
local window, source, first = nil, nil, 0

local function fill()
    if not window or not window:IsShown() then return end
    local title, list = source()
    if not list then return window:Hide() end
    first = math.max(0, math.min(first, #list - ROWS))
    window.title:SetText(title .. " (" .. #list .. ")")
    for i, row in ipairs(window.rows) do
        local who = list[i + first]
        row.who = who
        row:SetShown(who ~= nil)
        if who then
            for _, part in ipairs({ row.icon, row.name, row.level, row.far }) do part:SetAlpha(who.spare and 0.5 or 1) end
            row.icon:SetShown(who.role ~= nil)
            if who.role then Art.roleArt(row.icon, who.role) end
            row.name:SetText(who.name)
            F.paint(row.name, F.classColor(who.class))
            row.level:SetText(who.level and tostring(who.level) or "")
            row.far:SetText(who.reach or "")
            F.paint(row.far, who.color or Art.MUTED)
            row.button:SetShown(who.label ~= nil)
            if who.label then F.set(row.button, who.label, who.on and true or false) end
        end
    end
    local hidden = #list - ROWS
    window.more:SetText(hidden > 0 and T("%d more below"):format(math.max(0, hidden - first)) or "")
end

local function newRow(i)
    local row = CreateFrame("Button", nil, window)
    row:SetSize(420, ROW - 2)
    row:SetPoint("TOPLEFT", 30, -70 - (i - 1) * ROW)
    local glow = Art.piece(row, "HIGHLIGHT", 0, "stroke.tga", Art.GOLD[1], Art.GOLD[2], Art.GOLD[3], 0.18)
    glow:SetAllPoints()
    row.icon = F.role(row, 20)
    row.icon:SetPoint("LEFT", 4, 0)
    local function column(x, width, size, list, justify)
        local text = F.words(row, size, list, Art.CREAM, justify)
        text:SetPoint("LEFT", x, 0)
        text:SetWidth(width)
        return text
    end
    row.name = column(32, 130, 14, Art.HEADLINE)
    row.level = column(166, 26, 12, Art.BODY, "RIGHT")
    row.far = column(204, 140, 14, Art.HEADLINE)
    row.button = F.push(row, 64, 24, true, function()
        if row.who and row.who.click then row.who.click() end
        fill()
    end)
    row.button:SetPoint("RIGHT", -2, 0)
    row:RegisterForClicks("LeftButtonUp")
    row:SetScript("OnClick", function(self) ChatFrameUtil.SendTell(self.who.name) end)
    row:SetScript("OnEnter", function(self)
        if not (self.who and self.who.tip) then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(self.who.name)
        GameTooltip:AddLine(self.who.tip, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end

local function build()
    window = CreateFrame("Frame", "MonraFinderList", UIParent)
    window:SetSize(480, 530)
    window:SetPoint("CENTER")
    window:SetFrameStrata("DIALOG")
    window:SetToplevel(true)
    window:EnableMouse(true)
    window:SetMovable(true)
    window:SetClampedToScreen(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    window:Hide()
    table.insert(UISpecialFrames, "MonraFinderList")
    local canvas = Art.piece(window, "BACKGROUND", -8, "canvas_wide.tga")
    canvas:SetPoint("TOPLEFT", -20, 14)
    canvas:SetPoint("BOTTOMRIGHT", 20, -14)
    window.title = F.stroke(window, 34, 38, 300, "")
    local close = CreateFrame("Button", nil, window)
    close:SetSize(30, 30)
    close:SetPoint("TOPRIGHT", -16, -14)
    local cross = F.words(close, 26, Art.BODY, Art.GOLD, "CENTER")
    cross:SetPoint("CENTER")
    cross:SetText("\195\151")
    close:SetScript("OnClick", function() window:Hide() end)
    window.more = F.words(window, 11, Art.BODY, Art.MUTED, "CENTER")
    window.more:SetPoint("BOTTOM", 0, 18)
    window.rows = {}
    for i = 1, ROWS do window.rows[i] = newRow(i) end
    window:EnableMouseWheel(true)
    window:SetScript("OnMouseWheel", function(_, delta)
        first = first - delta * 3
        fill()
    end)
    F.listWindow = window
    local G = MonraGamepad
    if G and G.AttachNav then
        close.padSkip = true -- B closes
        G.AttachNav(window, { auto = true, onCancel = function() window:Hide() end })
    end
end

-- provide() answers the title and the players, or nothing once there is no such list any more
function F.openList(provide)
    if not window then build() end
    source, first = provide, 0
    window:Show()
    window:Raise()
    fill()
end

-- the finder redrew: so does the list
function F.redrawList() fill() end
