local UI = MonraUI.UI

-- A bar of our own along the bottom: how far into the level, rested experience on top of it, the numbers on hover.
-- The edit mode moves it and makes it shorter or longer. Here in the core: unit frames and action bars both show it.
-- It takes the place of the game's own.
local XP_HEIGHT, XP_MIN, XP_MAX = 16, 200, 2400

function UI.CreateXP()
    if UI.xpBar then return end
    local db = UI.DB()
    local frame = CreateFrame("Frame", "MonraUI_XP", UIParent)
    UI.xpBar = frame
    for _, name in ipairs({ "MainStatusTrackingBarContainer", "StatusTrackingBarManager" }) do
        UI.HideGameFrame(name)
    end
    frame:SetSize(db.xpWidth or 900, XP_HEIGHT)
    frame:EnableMouse(true)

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
    Frames.border(top)
    -- the level on a badge at the left end, the share of it at the right: the game's micro menu sits over the middle
    Frames.Badge(frame)
    local badge = frame.badge
    badge:ClearAllPoints()
    badge:SetPoint("CENTER", frame, "LEFT")
    badge:SetScale(1.3)
    badge:SetFrameLevel(top:GetFrameLevel() + 1)
    local percent = Frames.font(top, 14, "RIGHT")
    percent:SetPoint("RIGHT", -7, 0)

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
    frame:SetScript("OnEnter", function(self)
        local now, _, max, extra = numbers()
        GameTooltip_SetDefaultAnchor(GameTooltip, self)
        GameTooltip:SetText("Experience")
        GameTooltip:AddLine(("%d / %d"):format(math.floor(now), math.floor(max)), 1, 1, 1)
        GameTooltip:AddLine(("%d to the next level"):format(math.floor(max - now)), 1, 1, 1)
        if extra > 0 then GameTooltip:AddLine(("%d rested"):format(math.floor(extra)), 0.4, 0.65, 1) end
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
    for _, event in ipairs({ "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "PLAYER_ENTERING_WORLD", "UPDATE_EXHAUSTION" }) do
        pcall(frame.RegisterEvent, frame, event)
    end
    frame:SetScript("OnEvent", update)

    UI.Movable(frame, "xp", "Experience bar", 0, -536, {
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
