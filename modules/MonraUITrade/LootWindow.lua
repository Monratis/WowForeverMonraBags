-- Our own loot window (with "New look: trading windows"): the icon with its quality colour, the name beside it, one
-- press to take a thing or all of them. The game's loot frame is told to stay away.
local UI = MonraUI.UI
local Kit = UI.Kit
local text, tex = Kit.Text, Kit.Tex
local TEXT, MUTED = Kit.TEXT, Kit.MUTED

local WIDTH, ROW, TOP, ROWS = 320, 46, -58, 10
local window, ending

local function paint(row, slot)
    local icon, name, count, _, quality, locked, quest = GetLootSlotInfo(slot)
    local r, g, b = 0.62, 0.62, 0.62
    local c = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if c then r, g, b = c.r, c.g, c.b end
    if quest then r, g, b = 0.96, 0.82, 0.30 end
    row.slot = slot
    row.icon:SetTexture(icon)
    row.icon:SetDesaturated(locked and true or false)
    row.ring:SetColorTexture(r, g, b, 1)
    row.wash:SetGradient("HORIZONTAL", CreateColor(r, g, b, (quality or 0) > 1 and 0.30 or 0.12), CreateColor(r, g, b, 0))
    row.name:SetText(name or "")
    row.count:SetText((count or 0) > 1 and count or "")
    row.note:SetText(quest and (ITEM_BIND_QUEST or "Quest item") or (locked and (LOCKED or "Locked")) or "")
end

local function makeRow(i)
    local row = CreateFrame("Button", nil, window)
    row:SetSize(WIDTH - 20, ROW - 4)
    row:SetPoint("TOPLEFT", 10, TOP - (i - 1) * ROW)
    row.wash = tex(row, "BACKGROUND", 1)
    row.wash:SetPoint("TOPLEFT", 40, 0)
    row.wash:SetPoint("BOTTOMRIGHT")
    row.wash:SetTexture("Interface\\Buttons\\WHITE8X8")
    row.ring = tex(row, "BORDER", 0)
    row.ring:SetSize(40, 40)
    row.ring:SetPoint("LEFT")
    row.icon = tex(row, "ARTWORK", 0)
    row.icon:SetSize(36, 36)
    row.icon:SetPoint("CENTER", row.ring)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.count = text(row, 12, TEXT, "RIGHT")
    row.count:SetPoint("BOTTOMRIGHT", row.icon, -1, 2)
    row.count:SetShadowColor(0, 0, 0, 1)
    row.count:SetShadowOffset(1, -1)
    row.name = text(row, 13, TEXT)
    row.name:SetPoint("LEFT", 50, 0)
    row.name:SetPoint("RIGHT", -6, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.note = text(row, 11, MUTED)
    row.note:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -1)
    local hi = tex(row, "HIGHLIGHT", 0, 0.89, 0.75, 0.47, 0.14)
    hi:SetAllPoints()
    row:SetScript("OnClick", function(self)
        -- a modified click links the item in chat, as in the game's own window
        if IsModifiedClick() and HandleModifiedItemClick(GetLootSlotLink(self.slot)) then return end
        LootSlot(self.slot)
    end)
    row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if pcall(GameTooltip.SetLootItem, GameTooltip, self.slot) then GameTooltip:Show() else GameTooltip:Hide() end
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
    window.rows[i] = row
    return row
end

local function draw()
    local shown = 0
    for slot = 1, GetNumLootItems() or 0 do
        if shown < ROWS and LootSlotHasItem(slot) then
            shown = shown + 1
            local row = window.rows[shown] or makeRow(shown)
            paint(row, slot)
            row:Show()
        end
    end
    for i = shown + 1, #window.rows do window.rows[i]:Hide() end
    window:SetHeight(-TOP + shown * ROW + 40)
    window.all:SetShown(shown > 0)
    return shown
end

local function takeAll()
    for slot = GetNumLootItems() or 0, 1, -1 do
        if LootSlotHasItem(slot) then LootSlot(slot) end
    end
end

local function close()
    ending = true
    window:Hide()
    ending = nil
end

local function open()
    if draw() == 0 then return end
    window.title:SetText(UnitName("target") and UnitIsDead("target") and UnitName("target") or (LOOT or "Loot"))
    window:Show()
    if GetCVarBool and GetCVarBool("lootUnderMouse") and GetCursorPosition then
        local x, y = GetCursorPosition()
        local scale = window:GetEffectiveScale()
        -- with no pointer on screen (a gamepad) it keeps its own place
        if x > 0 and y > 0 then
            window:ClearAllPoints()
            window:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale - 40, y / scale + 70)
        end
    end
    if window.nav then window.nav.SetIndex(1) end
end

UI.Module("skintrade", function()
    if window then return end
    window = Kit.Small({ name = "MonraLootFrame", width = WIDTH, title = LOOT or "Loot",
        prompts = { { key = "A", label = "Take" }, { key = "X", label = "Take all" }, { key = "B", label = "Close" } },
        onX = takeAll,
        onHide = function() if not ending then CloseLoot() end end })
    window.rows = {}
    window.all = Kit.Button(window, "Take all", WIDTH - 20, takeAll)
    window.all:SetPoint("BOTTOM", 0, 10)
    UI.Movable(window, "loot", "Loot", -360, 80)
    UI.HideGameFrame("LootFrame", true)

    local events = CreateFrame("Frame")
    for _, event in ipairs({ "LOOT_OPENED", "LOOT_SLOT_CLEARED", "LOOT_SLOT_CHANGED", "LOOT_CLOSED" }) do
        events:RegisterEvent(event)
    end
    events:SetScript("OnEvent", function(_, event)
        if event == "LOOT_OPENED" then
            open()
        elseif event == "LOOT_CLOSED" then
            close()
        elseif window:IsShown() then
            draw()
        end
    end)
end)
