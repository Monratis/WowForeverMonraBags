-- Our own loot window (with "New look: trading windows"): the icon with its quality colour, the name beside it, one
-- press to take a thing or all of them. The game's loot frame is told to stay away.
-- With auto loot on, everything is taken as soon as the game has the list, and the window only comes up for what
-- could not be taken.
local UI = MonraUI.UI
local Kit = UI.Kit
local text, tex = Kit.Text, Kit.Tex
local TEXT, MUTED = Kit.TEXT, Kit.MUTED

local WIDTH, ROW, TOP, ROWS = 300, 42, -52, 10
local FOOT = 44
-- how long nothing has to leave the corpse before what is left is shown (longer than a slow connection's answer)
local SETTLE = 0.6
local window
-- the loot that is open now: nil until the game says whether it is auto loot; the wait before the window shows
local auto, waiting

-- what the thing is, under its name: its kind and sort as the game names them
local function kind(link)
    if not (not UI.Secret(link) and link and C_Item and C_Item.GetItemInfoInstant) then return "" end
    local _, sort, sub = C_Item.GetItemInfoInstant(link)
    if UI.Secret(sort) or not sort then return "" end
    if not UI.Secret(sub) and sub and sub ~= "" and sub ~= sort then
        return sort .. "  \194\183  " .. sub
    end
    return sort
end

local function paint(row, slot)
    local icon, name, count, _, quality, locked, quest = GetLootSlotInfo(slot)
    local link = GetLootSlotLink(slot)
    if UI.Secret(quality) or type(quality) ~= "number" then quality = 0 end
    if UI.Secret(count) or type(count) ~= "number" then count = 0 end
    local isLocked = (not UI.Secret(locked)) and locked and true or false
    local isQuest = (not UI.Secret(quest)) and quest and true or false
    local hasLink = (UI.Secret(link) or link and link ~= "") and true or false

    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    local r, g, b = 0.62, 0.62, 0.62
    if c then r, g, b = c.r, c.g, c.b end
    if isQuest then r, g, b = 0.96, 0.82, 0.30 end
    local fine = quality > 1 or isQuest

    row.slot = slot
    row.icon:SetTexture(icon)
    row.icon:SetDesaturated(isLocked)
    -- only what is worth a second look is framed in its colour and lit
    if row.washFine ~= fine or row.washR ~= r or row.washG ~= g or row.washB ~= b then
        row.washFine, row.washR, row.washG, row.washB = fine, r, g, b
        if fine then
            row.ring:SetColorTexture(r, g, b, 1)
            row.wash:SetGradient("HORIZONTAL", CreateColor(r, g, b, 0.13), CreateColor(r, g, b, 0))
        else
            row.ring:SetColorTexture(0.32, 0.30, 0.28, 1)
        end
    end
    row.wash:SetShown(fine)

    -- coins come as several lines
    if UI.Secret(name) then
        row.name:SetText(name)
    elseif name then
        row.name:SetText(name:gsub("\n", ", "))
    else
        row.name:SetText("")
    end
    -- plain things and coins (no link to them) are written in the window's own white
    if (quality == 1 or not hasLink) and not isQuest then r, g, b = TEXT[1], TEXT[2], TEXT[3] end
    row.name:SetTextColor(r, g, b)
    row.count:SetText(count > 1 and count or "")
    local note = isQuest and (ITEM_BIND_QUEST or "Quest item") or (isLocked and (LOCKED or "Locked")) or kind(link)
    row.note:SetText(note)
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", 48, note ~= "" and 7 or 0)
    row.name:SetPoint("RIGHT", -6, note ~= "" and 7 or 0)
end

local function makeRow(i)
    local row = CreateFrame("Button", nil, window)
    row:SetSize(WIDTH - 20, ROW)
    row:SetPoint("TOPLEFT", 10, TOP - (i - 1) * ROW)
    row.wash = tex(row, "BACKGROUND", 1)
    row.wash:SetPoint("TOPLEFT", 38, -3)
    row.wash:SetPoint("BOTTOMRIGHT", 0, 3)
    row.wash:SetTexture("Interface\\Buttons\\WHITE8X8")
    local line = tex(row, "BACKGROUND", 2, 1, 1, 1, 0.07)
    line:SetPoint("BOTTOMLEFT", 48, 0)
    line:SetPoint("BOTTOMRIGHT")
    line:SetHeight(1)
    row.ring = tex(row, "BORDER", 0)
    row.ring:SetSize(36, 36)
    row.ring:SetPoint("LEFT")
    row.icon = tex(row, "ARTWORK", 0)
    row.icon:SetSize(34, 34)
    row.icon:SetPoint("CENTER", row.ring)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.count = text(row, 12, TEXT, "RIGHT")
    row.count:SetPoint("BOTTOMRIGHT", row.icon, -1, 2)
    row.count:SetShadowColor(0, 0, 0, 1)
    row.count:SetShadowOffset(1, -1)
    row.name = text(row, 13, TEXT)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.note = text(row, 11, MUTED)
    row.note:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -2)
    local hi = tex(row, "HIGHLIGHT", 0, 0.89, 0.75, 0.47, 0.14)
    hi:SetAllPoints()
    row:SetScript("OnClick", function(self)
        -- a modified click links the item in chat, as in the game's own window
        if not self.slot then return end
        local link = GetLootSlotLink(self.slot)
        if IsModifiedClick() and link and HandleModifiedItemClick(link) then return end
        LootSlot(self.slot)
    end)
    row:SetScript("OnEnter", function(self)
        if not self.slot then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if pcall(GameTooltip.SetLootItem, GameTooltip, self.slot) then GameTooltip:Show() else GameTooltip:Hide() end
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
    window.rows[i] = row
    return row
end

local function updateScroll(total, shown)
    local overflow = total > ROWS
    window.thumb:SetShown(overflow)
    window.track:SetShown(overflow)
    window.prevBtn:SetShown(overflow)
    window.nextBtn:SetShown(overflow)
    window.scrollInfo:SetShown(overflow)
    if not overflow then return end
    local maxOffset = total - ROWS
    local listH = shown * ROW
    local thumbH = math.max(20, math.floor(listH * ROWS / total))
    window.track:SetHeight(listH)
    window.thumb:SetHeight(thumbH)
    window.thumb:ClearAllPoints()
    local offsetY = maxOffset > 0 and (listH - thumbH) * window.offset / maxOffset or 0
    window.thumb:SetPoint("TOPRIGHT", window, "TOPRIGHT", -4, TOP - offsetY)
    window.scrollInfo:SetText(("%d-%d / %d"):format(window.offset + 1, math.min(total, window.offset + shown), total))
    window.prevBtn:SetAlpha(window.offset > 0 and 1 or 0.35)
    window.nextBtn:SetAlpha(window.offset < maxOffset and 1 or 0.35)
end

local function draw()
    local total = GetNumLootItems and GetNumLootItems() or 0
    if UI.Secret(total) or type(total) ~= "number" then total = 0 end
    local slots = window.slots
    local n = 0
    for slot = 1, total do
        if LootSlotHasItem(slot) then
            n = n + 1
            slots[n] = slot
        end
    end
    for i = n + 1, #slots do slots[i] = nil end

    local maxOffset = math.max(0, n - ROWS)
    window.offset = math.max(0, math.min(window.offset or 0, maxOffset))

    local shown = math.min(ROWS, n - window.offset)
    local rowWidth = n > ROWS and (WIDTH - 28) or (WIDTH - 20)
    for i = 1, shown do
        local row = window.rows[i] or makeRow(i)
        row:SetWidth(rowWidth)
        paint(row, slots[window.offset + i])
        row:Show()
    end
    for i = shown + 1, #window.rows do window.rows[i]:Hide() end

    local footerH = n > ROWS and (FOOT + 22) or FOOT
    window:SetHeight(-TOP + shown * ROW + footerH)
    window.all:SetShown(n > 0)
    updateScroll(n, shown)
    return n
end

local function scrollBy(delta)
    if not window or not window.slots then return end
    local maxOffset = math.max(0, #window.slots - ROWS)
    local nextOffset = math.max(0, math.min((window.offset or 0) + delta, maxOffset))
    if nextOffset ~= window.offset then
        window.offset = nextOffset
        draw()
    end
end

local function takeAll()
    local total = GetNumLootItems and GetNumLootItems() or 0
    if UI.Secret(total) or type(total) ~= "number" then return end
    for slot = total, 1, -1 do
        if LootSlotHasItem(slot) then LootSlot(slot) end
    end
end

-- what a group rolls for or the loot master gives out is not ours to grab
local function groupThreshold()
    if not (IsInGroup() and C_PartyInfo and C_PartyInfo.GetLootMethod) then return end
    local method, m = C_PartyInfo.GetLootMethod(), Enum.LootMethod
    if method == m.Group or method == m.Needbeforegreed or method == m.Masterlooter then
        return GetLootThreshold()
    end
end

-- every slot in one go, without the game's pause between items
local function sweep()
    -- SpeedyAutoLoot does the same with its own settings
    if C_AddOns.IsAddOnLoaded("SpeedyAutoLoot") then return end
    local total = GetNumLootItems()
    if UI.Secret(total) or type(total) ~= "number" then return end
    local threshold = groupThreshold()
    for slot = total, 1, -1 do
        local _, _, _, _, quality, locked = GetLootSlotInfo(slot)
        local rolled = threshold and not UI.Secret(quality) and quality and quality >= threshold
        if not (UI.Secret(locked) or locked or rolled) then LootSlot(slot) end
    end
end

local function stopWaiting()
    if waiting then waiting:Cancel() end
    waiting = nil
end

local function close()
    stopWaiting()
    if not window then return end
    window._closing = true
    pcall(window.Hide, window)
    window._closing = nil
end

local function lootTitle()
    if IsFishingLoot and IsFishingLoot() then
        return LOOT or "Loot"
    end
    if UnitExists("target") and UnitIsDead("target") then
        local name = UnitName("target")
        local targetGUID = UnitGUID("target")
        local matches = true
        if GetLootSourceInfo and not UI.Secret(targetGUID) and targetGUID then
            local num = GetNumLootItems and GetNumLootItems() or 0
            if not UI.Secret(num) and num > 0 then
                local src = GetLootSourceInfo(1)
                if not UI.Secret(src) and src and src ~= targetGUID then matches = false end
            end
        end
        if matches and not UI.Secret(name) and name and name ~= "" then
            return name
        end
    end
    return LOOT or "Loot"
end

local function open()
    window.offset = 0
    if draw() == 0 then
        if CloseLoot then CloseLoot() end
        return
    end
    window.title:SetText(lootTitle())
    if window.errText then window.errText:SetText("") window.errText:Hide() end
    window:Show()
    if GetCVarBool and GetCVarBool("lootUnderMouse") and GetCursorPosition then
        local x, y = GetCursorPosition()
        local scale = window:GetEffectiveScale()
        -- with no pointer on screen (a gamepad) it keeps its own place
        if x and y and scale and not UI.Secret(x) and not UI.Secret(y) and not UI.Secret(scale)
            and scale > 0 and x > 0 and y > 0 then
            window:ClearAllPoints()
            window:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale - 40, y / scale + 70)
        end
    end
    if window.nav then window.nav.SetIndex(1) end
end

local function wait()
    stopWaiting()
    waiting = C_Timer.NewTimer(SETTLE, function()
        waiting = nil
        open()
    end)
end

-- the window now, for what auto loot has to leave to the player
local function stopAuto()
    if not waiting then return end
    stopWaiting()
    open()
end

UI.Module("skintrade", function()
    if window then return end
    window = Kit.Small({ name = "MonraLootFrame", width = WIDTH, title = LOOT or "Loot",
        prompts = { { key = "A", label = "Take" }, { key = "X", label = "Take all" }, { key = "B", label = "Close" } },
        onX = takeAll,
        onHide = function()
            if not window._closing then CloseLoot() end
            -- (with the pad the player answers it: hiding it from here would taint the pad's bindings)
            if StaticPopup_Hide and not (MonraGamepad and MonraGamepad.IsGamepadStyle()) then
                StaticPopup_Hide("LOOT_BIND")
                StaticPopup_Hide("CONFIRM_LOOT_DISTRIBUTION")
            end
        end })
    window.rows = {}
    window.slots = {}
    window.offset = 0

    window.track = tex(window, "BACKGROUND", 2, 1, 1, 1, 0.08)
    window.track:SetWidth(3)
    window.track:SetPoint("TOPRIGHT", window, "TOPRIGHT", -4, TOP)
    window.track:Hide()

    window.thumb = tex(window, "OVERLAY", 1, 0.89, 0.75, 0.47, 0.65)
    window.thumb:SetWidth(3)
    window.thumb:Hide()

    window.scrollInfo = text(window, 11, MUTED, "CENTER")
    window.scrollInfo:SetPoint("BOTTOM", window, "BOTTOM", 0, 42)
    window.scrollInfo:Hide()

    window.prevBtn = CreateFrame("Button", nil, window)
    window.prevBtn:SetSize(24, 18)
    window.prevBtn:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", 12, 39)
    local prevLabel = text(window.prevBtn, 14, TEXT, "CENTER")
    prevLabel:SetPoint("CENTER")
    prevLabel:SetText("▲")
    window.prevBtn:SetScript("OnClick", function() scrollBy(-ROWS) end)
    window.prevBtn:Hide()

    window.nextBtn = CreateFrame("Button", nil, window)
    window.nextBtn:SetSize(24, 18)
    window.nextBtn:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -12, 39)
    local nextLabel = text(window.nextBtn, 14, TEXT, "CENTER")
    nextLabel:SetPoint("CENTER")
    nextLabel:SetText("▼")
    window.nextBtn:SetScript("OnClick", function() scrollBy(ROWS) end)
    window.nextBtn:Hide()

    window:EnableMouseWheel(true)
    window:SetScript("OnMouseWheel", function(_, delta)
        scrollBy(delta > 0 and -2 or 2)
    end)

    window.errText = text(window, 11, { 1, 0.35, 0.3 }, "CENTER")
    window.errText:SetPoint("BOTTOM", window, "TOP", 0, 4)
    window.errText:Hide()

    window.all = Kit.Button(window, "Take all", WIDTH - 20, takeAll)
    window.all:SetPoint("BOTTOM", 0, 10)
    UI.Movable(window, "loot", "Loot", -360, 80)
    UI.HideGameFrame("LootFrame", true)

    local events = CreateFrame("Frame")
    for _, event in ipairs({ "LOOT_READY", "LOOT_OPENED", "LOOT_SLOT_CLEARED", "LOOT_SLOT_CHANGED", "LOOT_CLOSED",
        "LOOT_BIND_CONFIRM", "UI_ERROR_MESSAGE" }) do
        events:RegisterEvent(event)
    end
    events:SetScript("OnEvent", function(_, event, first, message)
        if event == "LOOT_READY" then
            -- it can come several times for one corpse: only the first one counts
            if auto == nil then
                auto = not UI.Secret(first) and first and true or false
                if auto then sweep() end
            end
        elseif event == "LOOT_OPENED" then
            if auto or not UI.Secret(first) and first then
                wait()
            else
                open()
            end
        elseif event == "LOOT_CLOSED" then
            auto = nil
            close()
        elseif event == "LOOT_BIND_CONFIRM" then
            stopAuto()
        elseif event == "UI_ERROR_MESSAGE" then
            if not UI.Secret(message) and message and ERR_INV_FULL and message == ERR_INV_FULL then
                stopAuto()
                if window:IsShown() then
                    window.errText:SetText(ERR_INV_FULL)
                    window.errText:Show()
                end
            end
        elseif waiting then
            -- still being taken: wait on
            wait()
        elseif window:IsShown() then
            if event == "LOOT_SLOT_CLEARED" and window.errText then
                window.errText:Hide()
            end
            draw()
        end
    end)
end)
