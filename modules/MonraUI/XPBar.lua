local UI = MonraUI.UI

-- A bar of our own along the bottom: how far into the level, rested experience on top of it, the numbers on hover.
-- The edit mode moves it, makes it shorter or longer and smaller or bigger. Here in the core: unit frames and action
-- bars both show it. It takes the place of the game's own.
-- Two looks: "full", and "light" - a thin quiet line without the plate, the level badge and the percent.
local XP_MIN, XP_MAX = 200, 2400
local STYLES = {
    full = { height = 16, width = 900, alpha = 1, dress = true },
    light = { height = 7, width = 600, alpha = 0.6, dress = false },
}
UI.XP_STYLES = STYLES

function UI.XPStyle()
    local style = UI.DB().xpStyle
    return STYLES[style] and style or "full"
end

-- as long as the player made it, else the look's own length
function UI.XPWidth(style)
    return UI.DB().xpWidth or STYLES[style or UI.XPStyle()].width
end

-- The bar's picture, for the game and for the settings: Style(name) and Fill(now, max, rested, level).
function UI.XPBarArt(parent, name)
    local frame = CreateFrame("Frame", name, parent)

    -- painted like the health and mana bars: the same ink stroke, bar texture and edge
    local Frames = UI.Frames
    Frames.plate(frame)
    -- behind: where the rested experience reaches; in front (no backdrop of its own): what is earned
    local rested = Frames.bar(frame)
    rested:SetAllPoints()
    rested:SetStatusBarColor(0.20, 0.45, 0.85, 0.55)
    local xp = Frames.bar(frame)
    xp:SetAllPoints()
    xp.bg:Hide()
    xp:SetFrameLevel(rested:GetFrameLevel() + 1)
    local top = CreateFrame("Frame", nil, frame)
    top:SetAllPoints()
    top:SetFrameLevel(xp:GetFrameLevel() + 1)
    local edges = Frames.border(top)
    -- the level on a badge at the left end, the share of it at the right: the game's micro menu sits over the middle
    Frames.Badge(frame)
    local badge = frame.badge
    badge:ClearAllPoints()
    badge:SetPoint("CENTER", frame, "LEFT")
    badge:SetScale(1.3)
    badge:SetFrameLevel(top:GetFrameLevel() + 1)
    local percent = Frames.font(top, 14, "RIGHT")
    percent:SetPoint("RIGHT", -7, 0)

    function frame:Style(style)
        local look = STYLES[style] or STYLES.full
        self.look = look
        self:SetHeight(look.height)
        self:SetAlpha(look.alpha)
        for _, piece in ipairs(self.plate) do piece:SetShown(look.dress) end
        -- (off: the look's repaint leaves a hidden edge hidden)
        edges.off = not look.dress
        for _, edge in ipairs(edges) do edge:SetShown(look.dress and Frames.Look().border > 0) end
        badge:SetShown(look.dress)
        percent:SetShown(look.dress)
    end

    function frame:Fill(now, max, extra, level)
        rested:SetMinMaxValues(0, max)
        rested:SetValue(extra > 0 and math.min(now + extra, max) or 0)
        xp:SetMinMaxValues(0, max)
        xp:SetValue(now)
        badge.text:SetText(level)
        percent:SetFormattedText("%.1f%%", now / max * 100)
        if extra > 0 then
            xp:SetStatusBarColor(0.20, 0.55, 0.95)
            rested.bg:SetColorTexture(0.04, 0.09, 0.17, 0.95)
        else
            xp:SetStatusBarColor(0.66, 0.30, 0.90)
            rested.bg:SetColorTexture(0.12, 0.05, 0.16, 0.95)
        end
    end
    return frame
end

-- after the look was picked: its height and length, the place kept
function UI.ApplyXPStyle()
    local frame = UI.xpBar
    if not frame then return end
    frame:Style(UI.XPStyle())
    frame:SetWidth(UI.XPWidth())
    if MonraEditMode then MonraEditMode.Follow("MonraUI:xp") end
end

function UI.CreateXP()
    if UI.xpBar then return end
    local db = UI.DB()
    local frame = UI.XPBarArt(UIParent, "MonraUI_XP")
    UI.xpBar = frame
    for _, name in ipairs({ "MainStatusTrackingBarContainer", "StatusTrackingBarManager" }) do
        UI.HideGameFrame(name)
    end
    frame:Style(UI.XPStyle())
    frame:SetWidth(UI.XPWidth())
    frame:EnableMouse(true)
    -- the thin line is still easy to point at
    frame:SetHitRectInsets(0, 0, -5, -5)

    local function numbers()
        local now, rawMax, extra = UnitXP("player"), UnitXPMax("player"), GetXPExhaustion and GetXPExhaustion() or 0
        if UI.Secret(now) or now == nil then now = 0 end
        if UI.Secret(rawMax) or rawMax == nil then rawMax = 0 end
        if UI.Secret(extra) or extra == nil then extra = 0 end
        return now, rawMax, math.max(rawMax, 1), extra
    end
    local function update(_, event, newLevel)
        local now, rawMax, max, extra = numbers()
        -- PLAYER_LEVEL_UP fires before UnitLevel("player") reflects the new level
        local level = (event == "PLAYER_LEVEL_UP" and newLevel) or UnitLevel("player")
        if UI.Secret(level) or level == nil then level = 0 end
        local maxLevel = GetMaxPlayerLevel and GetMaxPlayerLevel()
        local capped = maxLevel and level >= maxLevel
        frame:SetShown(rawMax > 0 and not capped)
        frame:Fill(now, max, extra, level)
    end
    frame:SetScript("OnEnter", function(self)
        local now, _, max, extra = numbers()
        GameTooltip_SetDefaultAnchor(GameTooltip, self)
        self:SetAlpha(1)
        local level = UnitLevel("player")
        if UI.Secret(level) then level = nil end
        GameTooltip:SetText(level and ("Experience - level %d"):format(level) or "Experience")
        -- shares only: nobody reads the raw numbers
        local function line(label, share, r, g, blue)
            GameTooltip:AddDoubleLine(label, ("%d%%"):format(share), r, g, blue, r, g, blue)
        end
        local done = math.floor(now / max * 100)
        line("This level", done, 1, 1, 1)
        line("To the next level", 100 - done, 1, 1, 1)
        if extra > 0 then line("Rested", math.floor(extra / max * 100 + 0.5), 0.4, 0.65, 1) end
        -- counted in levels: the game does not say what the later ones cost
        local top = GetMaxPlayerLevel and GetMaxPlayerLevel()
        if level and top and top > 1 and level < top then
            line(("Levels to %d"):format(top), math.floor((level - 1 + now / max) / (top - 1) * 100), 0.62, 0.62, 0.66)
        end
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function(self)
        self:SetAlpha(self.look.alpha)
        GameTooltip:Hide()
    end)
    for _, event in ipairs({ "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "PLAYER_ENTERING_WORLD", "UPDATE_EXHAUSTION" }) do
        pcall(frame.RegisterEvent, frame, event)
    end
    frame:SetScript("OnEvent", update)

    UI.Movable(frame, "xp", "Experience bar", 0, -536, {
        scale = true,
        width = {
            step = 20,
            get = function() return frame:GetWidth() * frame:GetScale() end,
            set = function(value)
                db.xpWidth = math.floor(math.max(XP_MIN, math.min(XP_MAX, value / frame:GetScale())) + 0.5)
                frame:SetWidth(db.xpWidth)
                if MonraEditMode then MonraEditMode.Follow("MonraUI:xp") end
            end,
        },
    })
    update()
end
