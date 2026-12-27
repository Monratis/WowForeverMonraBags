-- Our own character window (with "New look: character windows"): a painted canvas, the figure with its side's crest
-- behind it, the gear with item names, and the numbers. It opens where the game would open its equipment page; the
-- other pages (reputation, skills, ...) are in CharacterPages.lua.
-- our own question boxes (Monra - Libraries), never the game's StaticPopup: it taints the game's dialogs
local Popup = MonraPopup or { Dialogs = {}, Show = function()
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("Monra: please update Monra - Libraries.") end
end }
local UI = MonraUI.UI
local Kit = UI.Kit
local tex, fade, text, frameLines, say = Kit.Tex, Kit.Fade, Kit.Text, Kit.Lines, Kit.Say
local GOLD, GOLD_TEXT, TEXT, MUTED, DIM = Kit.GOLD, Kit.GOLD_TEXT, Kit.TEXT, Kit.MUTED, Kit.DIM
local SLOT, STEP = 42, 52
local TOP = 96

local LEFT = { "HeadSlot", "NeckSlot", "ShoulderSlot", "BackSlot", "ChestSlot", "ShirtSlot", "TabardSlot",
    "WristSlot" }
local RIGHT = { "HandsSlot", "WaistSlot", "LegsSlot", "FeetSlot", "Finger0Slot", "Finger1Slot", "Trinket0Slot",
    "Trinket1Slot" }
local WEAPONS = { "MainHandSlot", "SecondaryHandSlot", "RangedSlot", "AmmoSlot" }
local LABELS = { HeadSlot = "Head", NeckSlot = "Neck", ShoulderSlot = "Shoulder", BackSlot = "Back",
    ChestSlot = "Chest", ShirtSlot = "Shirt", TabardSlot = "Tabard", WristSlot = "Wrist", HandsSlot = "Hands",
    WaistSlot = "Waist", LegsSlot = "Legs", FeetSlot = "Feet", Finger0Slot = "Finger", Finger1Slot = "Finger",
    Trinket0Slot = "Trinket", Trinket1Slot = "Trinket", MainHandSlot = "Main hand",
    SecondaryHandSlot = "Off hand", RangedSlot = "Ranged", AmmoSlot = "Ammo" }
-- which bag items go in which slot
local FITS = {
    HeadSlot = { INVTYPE_HEAD = true }, NeckSlot = { INVTYPE_NECK = true },
    ShoulderSlot = { INVTYPE_SHOULDER = true }, BackSlot = { INVTYPE_CLOAK = true },
    ChestSlot = { INVTYPE_CHEST = true, INVTYPE_ROBE = true }, ShirtSlot = { INVTYPE_BODY = true },
    TabardSlot = { INVTYPE_TABARD = true }, WristSlot = { INVTYPE_WRIST = true },
    HandsSlot = { INVTYPE_HAND = true }, WaistSlot = { INVTYPE_WAIST = true }, LegsSlot = { INVTYPE_LEGS = true },
    FeetSlot = { INVTYPE_FEET = true }, Finger0Slot = { INVTYPE_FINGER = true },
    Finger1Slot = { INVTYPE_FINGER = true }, Trinket0Slot = { INVTYPE_TRINKET = true },
    Trinket1Slot = { INVTYPE_TRINKET = true },
    MainHandSlot = { INVTYPE_WEAPON = true, INVTYPE_2HWEAPON = true, INVTYPE_WEAPONMAINHAND = true },
    SecondaryHandSlot = { INVTYPE_WEAPON = true, INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true,
        INVTYPE_WEAPONOFFHAND = true },
    RangedSlot = { INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true, INVTYPE_THROWN = true, INVTYPE_RELIC = true },
    AmmoSlot = { INVTYPE_AMMO = true },
}
local window, page, flyout
local slots, rows = {}, {}

local function quality(q)
    local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c then return c.r, c.g, c.b end
    return 0.7, 0.7, 0.72
end

local function colorLines(edges, r, g, b, a)
    for _, e in ipairs(edges) do e:SetColorTexture(r, g, b, a) end
end

---------------------------------------------------------------------------
-- Items
---------------------------------------------------------------------------
local function freeBag()
    for bag = 0, NUM_BAG_SLOTS or 4 do
        local free, family = C_Container.GetContainerNumFreeSlots(bag)
        if free and free > 0 and (family or 0) == 0 then return bag end
    end
end

local WEAPON_IDS = { [16] = true, [17] = true, [18] = true }

local function safeNum(val)
    if UI.Secret(val) or type(val) ~= "number" then return nil end
    return val
end

local function safeStr(val)
    if UI.Secret(val) or type(val) ~= "string" then return nil end
    return val
end

local function canSwapSlot(id)
    if InCombatLockdown() and not WEAPON_IDS[id] then
        say(ERR_NOT_IN_COMBAT or "Not in combat.")
        return false
    end
    return true
end

local function takeOff(id)
    if not canSwapSlot(id) then return end
    if not GetInventoryItemTexture("player", id) then return end
    local bag = freeBag()
    if not bag then return say(ERR_INV_FULL or "Your bags are full.") end
    PickupInventoryItem(id)
    if not CursorHasItem() then return end
    if bag == 0 then PutItemInBackpack() else PutItemInBag(C_Container.ContainerIDToInventoryID(bag)) end
end

local function wearable(slotName)
    local fits, list = FITS[slotName], {}
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for i = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, i)
            local link = info and safeStr(info.hyperlink)
            if link then
                local _, _, _, loc = C_Item.GetItemInfoInstant(link)
                if not UI.Secret(loc) and loc and fits[loc] then
                    local itemName = safeStr(C_Item.GetItemInfo(link)) or link:match("%[(.-)%]") or "?"
                    list[#list + 1] = { bag = bag, slot = i, link = link, icon = info.iconFileID,
                        quality = safeNum(info.quality), name = itemName }
                end
            end
        end
    end
    table.sort(list, function(a, b)
        if (a.quality or 0) ~= (b.quality or 0) then return (a.quality or 0) > (b.quality or 0) end
        return a.name < b.name
    end)
    return list
end

---------------------------------------------------------------------------
-- The pop-up list: bag items for a slot, titles, equipment sets
-- entry: { name, icon, color, act(button), tip(row) }
---------------------------------------------------------------------------
local ROWS = 9

local function hideFlyout()
    if flyout and flyout:IsShown() then
        flyout:Hide()
        if window.nav then window.nav.Refresh() end
    end
end

local function flyoutRow(i)
    local row = CreateFrame("Button", nil, flyout)
    row:SetSize(232, 32)
    row:SetPoint("TOPLEFT", 8, -30 - (i - 1) * 33)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.wash = tex(row, "BACKGROUND", 0, 1, 1, 1, 0.04)
    row.wash:SetAllPoints()
    row.icon = tex(row, "ARTWORK", 0)
    row.icon:SetSize(28, 28)
    row.icon:SetPoint("LEFT", 2, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.name = text(row, 12, TEXT)
    local hi = tex(row, "HIGHLIGHT", 0, GOLD[1], GOLD[2], GOLD[3], 0.16)
    hi:SetAllPoints()
    row:SetScript("OnEnter", function(self)
        if not (self.item and self.item.tip) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        self.item.tip()
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
    row:SetScript("OnClick", function(self, button)
        GameTooltip:Hide()
        local item = self.item
        hideFlyout()
        item.act(button)
    end)
    return row
end

local function fillFlyout()
    local entries = flyout.entries
    flyout.offset = math.max(0, math.min(flyout.offset, #entries - ROWS))
    for i = 1, ROWS do
        local row, item = flyout.rows[i], entries[i + flyout.offset]
        row.item = item
        row:SetShown(item ~= nil)
        if item then
            row.icon:SetShown(item.icon ~= nil)
            row.icon:SetTexture(item.icon)
            row.name:ClearAllPoints()
            row.name:SetPoint("LEFT", item.icon and 38 or 8, 0)
            row.name:SetWidth(item.icon and 188 or 218)
            row.name:SetText(item.name)
            local c = item.color or TEXT
            row.name:SetTextColor(c[1], c[2], c[3])
        end
    end
    local shown = math.min(ROWS, #entries)
    flyout.title:SetText(flyout.heading .. (shown == 0 and ": nothing here" or ""))
    flyout:SetHeight(38 + shown * 33)
end

-- point, relative, x, y: where the list hangs from its anchor
local function openList(anchor, heading, entries, point, relative, x, y)
    if flyout:IsShown() and flyout.anchor == anchor then return hideFlyout() end
    flyout.anchor, flyout.heading, flyout.entries, flyout.offset = anchor, heading, entries, 0
    flyout:ClearAllPoints()
    flyout:SetPoint(point, anchor, relative, x, y)
    fillFlyout()
    flyout:Show()
    if window.nav then window.nav.SetIndex(1) end
end

local function openFlyout(slot)
    local entries, id = {}, slot.id
    local worn = GetInventoryItemTexture("player", id)
    if worn then
        entries[1] = { name = "Take off", icon = worn, color = MUTED, act = function() takeOff(id) end,
            tip = function() GameTooltip:SetText("Put into your bags") end }
    end
    for _, item in ipairs(wearable(slot.slotName)) do
        entries[#entries + 1] = { name = item.name, icon = item.icon, color = { quality(item.quality) },
            act = function()
                if not canSwapSlot(id) then return end
                local curLink = safeStr(C_Container.GetContainerItemLink(item.bag, item.slot))
                if not curLink or curLink ~= item.link then return end
                ClearCursor()
                C_Container.PickupContainerItem(item.bag, item.slot)
                PickupInventoryItem(id)
            end,
            tip = function() GameTooltip:SetBagItem(item.bag, item.slot) end }
    end
    if slot.side == "RIGHT" then openList(slot, LABELS[slot.slotName], entries, "TOPRIGHT", "TOPLEFT", -8, 0)
    elseif slot.side == "BOTTOM" then openList(slot, LABELS[slot.slotName], entries, "BOTTOM", "TOP", 0, 8)
    else openList(slot, LABELS[slot.slotName], entries, "TOPLEFT", "TOPRIGHT", 8, 0) end
end

-- the known titles; the game keeps them as numbers with gaps
local function openTitles(anchor)
    local now = GetCurrentTitle and GetCurrentTitle() or 0
    local entries = { { name = "No title", color = now <= 0 and GOLD_TEXT or TEXT,
        act = function() SetCurrentTitle(-1) end } }
    for i = 1, GetNumTitles and GetNumTitles() or 0 do
        local name = IsTitleKnown(i) and GetTitleName(i)
        if name then
            entries[#entries + 1] = { name = strtrim(name), color = now == i and GOLD_TEXT or TEXT,
                act = function() SetCurrentTitle(i) end }
        end
    end
    openList(anchor, "Titles", entries, "BOTTOMLEFT", "TOPLEFT", 0, 6)
end

Popup.Dialogs.MONRAUI_NEW_SET = {
    text = "Name of the new equipment set:", button1 = ACCEPT or "Accept", button2 = CANCEL or "Cancel",
    hasEditBox = true, maxLetters = 31,
    OnAccept = function(self)
        local box = self.GetEditBox and self:GetEditBox() or self.editBox
        local name = box and box:GetText()
        if name and name ~= "" then
            C_EquipmentSet.CreateEquipmentSet(name, GetInventoryItemTexture("player", 16) or 134400)
        end
    end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}
Popup.Dialogs.MONRAUI_SAVE_SET = {
    text = "Save what you wear over the set %s?", button1 = YES or "Yes", button2 = NO or "No",
    OnAccept = function(_, id) C_EquipmentSet.SaveEquipmentSet(id) end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

local function openSets(anchor)
    local entries = {}
    for _, id in ipairs(C_EquipmentSet and C_EquipmentSet.GetEquipmentSetIDs() or {}) do
        local name, icon, _, worn = C_EquipmentSet.GetEquipmentSetInfo(id)
        entries[#entries + 1] = { name = name, icon = icon, color = worn and GOLD_TEXT or TEXT,
            act = function(button)
                if button == "RightButton" then
                    local popup = Popup.Show("MONRAUI_SAVE_SET", name)
                    if popup then popup.data = id end
                else
                    C_EquipmentSet.UseEquipmentSet(id)
                end
            end,
            tip = function()
                GameTooltip:SetText(name)
                GameTooltip:AddLine("Click to wear. Right click (X) to save what you wear into it.", 1, 1, 1, true)
            end }
    end
    entries[#entries + 1] = { name = "New set from what I wear", color = MUTED,
        act = function() Popup.Show("MONRAUI_NEW_SET") end }
    openList(anchor, "Equipment sets", entries, "BOTTOMLEFT", "TOPLEFT", 0, 6)
end

---------------------------------------------------------------------------
-- The equipment slots
---------------------------------------------------------------------------
local function paintSlot(slot)
    local id = slot.id
    local icon = GetInventoryItemTexture("player", id)
    local link = icon and safeStr(GetInventoryItemLink("player", id))
    local q = icon and safeNum(GetInventoryItemQuality("player", id))
    slot.icon:SetTexture(icon or slot.empty)
    slot.icon:SetDesaturated(not icon)
    slot.icon:SetAlpha(icon and 1 or 0.4)
    local dur = icon and safeNum(GetInventoryItemDurability(id))
    local broken = dur == 0
    slot.icon:SetVertexColor(1, broken and 0.25 or 1, broken and 0.25 or 1)
    local count = icon and safeNum(GetInventoryItemCount("player", id)) or 0
    slot.count:SetText(count > 1 and count or "")
    if icon then
        local r, g, b = quality(q)
        if slot.washR ~= r or slot.washG ~= g or slot.washB ~= b or slot.washOn ~= true then
            slot.washR, slot.washG, slot.washB, slot.washOn = r, g, b, true
            colorLines(slot.edges, r, g, b, 1)
            if slot.wash then
                local from, to = 0.14, 0
                if slot.side == "RIGHT" then from, to = 0, 0.14 end
                fade(slot.wash, "HORIZONTAL", r, g, b, from, to)
            end
        end
        if slot.wash then slot.wash:Show() end
    else
        if slot.washOn ~= false then
            slot.washOn = false
            colorLines(slot.edges, 1, 1, 1, 0.14)
        end
        if slot.wash then slot.wash:Hide() end
    end
    if slot.name then
        local name = link and link:match("%[(.-)%]")
        slot.name:SetText(name or LABELS[slot.slotName])
        slot.kind:SetText(icon and LABELS[slot.slotName] or "empty")
        local c = icon and TEXT or DIM
        slot.name:SetTextColor(c[1], c[2], c[3])
        c = icon and MUTED or DIM
        slot.kind:SetTextColor(c[1], c[2], c[3])
    end
end

local function makeSlot(slotName, where)
    local id, empty = GetInventorySlotInfo(slotName)
    local b = CreateFrame("Button", "MonraCharacter" .. slotName, page)
    b:SetSize(SLOT, SLOT)
    b:SetFrameLevel(page:GetFrameLevel() + 5)
    b.id, b.empty, b.slotName, b.side = id, empty, slotName, where
    if where ~= "BOTTOM" then
        b.wash = tex(b, "BACKGROUND", -1)
        b.wash:SetSize(190, SLOT)
        b.wash:SetPoint(where, b, where)
    end
    local back = tex(b, "BACKGROUND", 0, 0.04, 0.045, 0.06, 0.85)
    back:SetAllPoints()
    b.icon = tex(b, "ARTWORK", 0)
    b.icon:SetPoint("TOPLEFT", 2, -2)
    b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.edges = frameLines(b, 1, 1, 1, 0.14, 2)
    b.count = text(b, 11, TEXT, "RIGHT")
    b.count:SetPoint("BOTTOMRIGHT", -3, 3)
    local hi = tex(b, "HIGHLIGHT", 0, 1, 1, 1, 0.14)
    hi:SetAllPoints()
    if where ~= "BOTTOM" then
        local point, to, x = "LEFT", "RIGHT", 10
        if where == "RIGHT" then point, to, x = "RIGHT", "LEFT", -10 end
        b.name = text(b, 12, TEXT, point)
        b.name:SetPoint("BOTTOM" .. point, b, to == "RIGHT" and "RIGHT" or "LEFT", x, 1)
        b.name:SetWidth(148)
        b.kind = text(b, 10, DIM, point)
        b.kind:SetPoint("TOP" .. point, b, to == "RIGHT" and "RIGHT" or "LEFT", x, -3)
        b.kind:SetWidth(148)
    end
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnClick", function(self, button)
        if CursorHasItem() then
            PickupInventoryItem(self.id)
        elseif IsModifiedClick("CHATLINK") and GetInventoryItemLink("player", self.id) then
            ChatEdit_InsertLink(GetInventoryItemLink("player", self.id))
        elseif button == "RightButton" then
            takeOff(self.id)
        else
            openFlyout(self)
        end
    end)
    b:SetScript("OnDragStart", function(self) hideFlyout() PickupInventoryItem(self.id) end)
    b:SetScript("OnReceiveDrag", function(self) PickupInventoryItem(self.id) end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, self.side == "RIGHT" and "ANCHOR_LEFT" or "ANCHOR_RIGHT")
        if not GameTooltip:SetInventoryItem("player", self.id) then GameTooltip:SetText(LABELS[self.slotName]) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    slots[#slots + 1] = b
    return b
end

---------------------------------------------------------------------------
-- The numbers
---------------------------------------------------------------------------
local function whole(n)
    n = safeNum(n)
    if not n then return nil end
    local v = math.floor(n + 0.5)
    return BreakUpLargeNumbers and BreakUpLargeNumbers(v) or v
end
local function percent(fn)
    return function()
        if not fn then return nil end
        local v = safeNum(fn())
        return v and ("%.1f%%"):format(v) or nil
    end
end

local function stat(i)
    return function()
        local _, value = UnitStat("player", i)
        return whole(value)
    end
end

local STATS = {
    { "General", {
        { "Health", function() return whole(UnitHealthMax("player")) end },
        { function() local _, token = UnitPowerType("player") return (not UI.Secret(token) and token and _G[token]) or "Power" end,
            function() return whole(UnitPowerMax("player")) end },
        { "Item level", function()
            if not GetAverageItemLevel then return nil end
            local _, worn = GetAverageItemLevel()
            return whole(worn)
        end },
        { "Movement speed", function()
            local _, run = GetUnitSpeed("player")
            run = safeNum(run)
            return run and ("%d%%"):format(math.floor(run / (BASE_MOVEMENT_SPEED or 7) * 100 + 0.5))
        end },
    } },
    { "Attributes", {
        { "Strength", stat(1) }, { "Agility", stat(2) }, { "Stamina", stat(3) }, { "Intellect", stat(4) },
        { "Spirit", stat(5) },
    } },
    { "Combat", {
        { "Damage", function()
            local low, high = UnitDamage("player")
            low, high = whole(low), whole(high)
            return low and high and ("%s - %s"):format(low, high)
        end },
        { "Attack power", function()
            local base, up, down = UnitAttackPower("player")
            base, up, down = safeNum(base), safeNum(up) or 0, safeNum(down) or 0
            return base and whole(base + up + down)
        end },
        { "Attack speed", function()
            local speed = safeNum(UnitAttackSpeed("player"))
            return speed and ("%.2f"):format(speed)
        end },
        { "Critical strike", percent(GetCritChance) },
    } },
    { "Defense", {
        { "Armor", function() local _, armor = UnitArmor("player") return whole(armor) end },
        { "Dodge", percent(GetDodgeChance) },
        { "Parry", percent(GetParryChance) },
        { "Block", percent(GetBlockChance) },
    } },
}

local function makeStats()
    local x, y, width = 640, -TOP + 2, 260
    for _, section in ipairs(STATS) do
        Kit.Heading(page, x, y, width, section[1])
        y = y - 26
        for i, entry in ipairs(section[2]) do
            if i % 2 == 1 then Kit.Band(page, x, y, width, 21) end
            local label, value = text(page, 12, MUTED), text(page, 12, TEXT, "RIGHT")
            label:SetPoint("TOPLEFT", x + 12, y - 4)
            value:SetPoint("TOPRIGHT", page, "TOPLEFT", x + width - 8, y - 4)
            rows[#rows + 1] = { label = label, value = value, name = entry[1], read = entry[2] }
            y = y - 21
        end
        y = y - 8
    end
end

local function paintStats()
    for _, row in ipairs(rows) do
        local ok, value = pcall(row.read)
        if not ok or UI.Secret(value) or value == nil then value = "-" end
        row.value:SetText(value)
        if type(row.name) == "function" then
            local okN, label = pcall(row.name)
            row.label:SetText((okN and not UI.Secret(label) and label) and label or "")
        else
            row.label:SetText(row.name or "")
        end
    end
end

---------------------------------------------------------------------------
-- The equipment page
---------------------------------------------------------------------------
local function paintAll()
    for _, slot in ipairs(slots) do
        -- the ammo slot only for those who use it
        if slot.slotName == "AmmoSlot" then slot:SetShown(UnitUsesAmmo and UnitUsesAmmo("player") or false) end
        if slot:IsShown() then paintSlot(slot) end
    end
    local shown = {}
    for _, slot in ipairs(slots) do
        if slot.side == "BOTTOM" and slot:IsShown() then shown[#shown + 1] = slot end
    end
    for i, slot in ipairs(shown) do
        slot:ClearAllPoints()
        slot:SetPoint("BOTTOM", page, "BOTTOMLEFT", 320 + (i - (#shown + 1) / 2) * 52, 22)
    end
    paintStats()
    local parts = {}
    for _, school in ipairs({ { 2, "ff7043", "Fire" }, { 3, "7ccc5a", "Nature" }, { 4, "6fc3ff", "Frost" },
        { 5, "b39ddb", "Shadow" }, { 6, "f48fb1", "Arcane" } }) do
        local _, value = UnitResistance("player", school[1])
        value = safeNum(value)
        if value and value ~= 0 then
            parts[#parts + 1] = ("|cff%s%s %d|r"):format(school[2], school[3], math.floor(value))
        end
    end
    page.resist:SetText(#parts > 0 and ("Resist: " .. table.concat(parts, "  ")) or "")
    if page.remodel ~= false then
        page.remodel = false
        page.model:SetUnit("player")
        page.model:SetFacing(page.model.facing)
    end
end

local function model()
    local m = CreateFrame("DressUpModel", nil, page)
    m:SetPoint("TOPLEFT", 190, -90)
    m:SetPoint("BOTTOMRIGHT", page, "BOTTOMLEFT", 450, 70)
    m:SetFrameLevel(page:GetFrameLevel() + 2)
    m.facing = 0
    local function turn(by)
        m.facing = m.facing + by
        m:SetFacing(m.facing)
    end
    page.turn = turn
    -- drag to turn the figure
    local grip = CreateFrame("Frame", nil, m)
    grip:SetAllPoints()
    grip:EnableMouse(true)
    grip.padSkip = true
    grip:SetScript("OnMouseDown", function(self)
        hideFlyout()
        local last = safeNum(GetCursorPosition())
        if not last then return end
        self:SetScript("OnUpdate", function(s)
            if not IsMouseButtonDown("LeftButton") then
                s:SetScript("OnUpdate", nil)
                return
            end
            local now = safeNum(GetCursorPosition())
            if not now then return end
            turn((now - last) * 0.012)
            last = now
        end)
    end)
    grip:SetScript("OnMouseUp", function(self) self:SetScript("OnUpdate", nil) end)
    page.grip = grip
    page.model = m
    if MonraGamepad then
        for i, key in ipairs({ "PADLTRIGGER", "PADRTRIGGER" }) do
            local f = text(m, 12, TEXT, "CENTER")
            f:SetPoint(i == 1 and "BOTTOMLEFT" or "BOTTOMRIGHT", i == 1 and 8 or -8, 4)
            f:SetText(MonraGamepad.ButtonGlyph(key, 20))
            f:SetShown(MonraGamepad.IsGamepadStyle())
            MonraGamepad.OnStyleChanged(function() f:SetShown(MonraGamepad.IsGamepadStyle()) end)
        end
    end
end

local function build(made)
    page, window = made, made.window
    -- (what was put on while another page or nothing was up is on the figure the next time it is looked at)
    made:HookScript("OnShow", function() made.remodel = true end)
    -- the side's crest stands behind the figure, here and nowhere else
    local side, r, g, b = Kit.Side()
    local paint = Kit.Tex(page, "BACKGROUND", -7)
    paint:SetTexture(Kit.MEDIA .. "paint.tga")
    paint:SetVertexColor(r * 1.6, g * 1.6, b * 1.6, 0.7)
    paint:SetPoint("TOPLEFT", 1, -76)
    paint:SetPoint("BOTTOMRIGHT", page, "BOTTOMLEFT", 630, 1)
    local calm = Kit.Tex(page, "BACKGROUND", -6)
    Kit.Fade(calm, "HORIZONTAL", 0.055, 0.062, 0.082, 0, 1)
    calm:SetPoint("TOPLEFT", 470, -76)
    calm:SetPoint("BOTTOMRIGHT", page, "BOTTOMLEFT", 630, 1)
    local glow = Kit.Tex(page, "BACKGROUND", -5)
    glow:SetTexture(Kit.MEDIA .. "glow.tga")
    glow:SetVertexColor(r * 1.4, g * 1.4, b * 1.4, 0.55)
    glow:SetSize(520, 500)
    glow:SetPoint("CENTER", page, "TOPLEFT", 320, -340)
    local crest = Kit.Tex(page, "BACKGROUND", 1)
    crest:SetTexture("Interface\\Timer\\" .. side .. "-Logo")
    crest:SetSize(330, 330)
    crest:SetPoint("CENTER", page, "TOPLEFT", 320, -290)
    crest:SetAlpha(side == "Horde" and 0.42 or 0.3)
    model()
    for i, slotName in ipairs(LEFT) do
        makeSlot(slotName, "LEFT"):SetPoint("TOPLEFT", 22, -TOP - (i - 1) * STEP)
    end
    for i, slotName in ipairs(RIGHT) do
        makeSlot(slotName, "RIGHT"):SetPoint("TOPLEFT", 576, -TOP - (i - 1) * STEP)
    end
    for _, slotName in ipairs(WEAPONS) do makeSlot(slotName, "BOTTOM") end
    makeStats()
    if C_EquipmentSet then
        Kit.Button(page, "Sets", 76, openSets):SetPoint("TOPLEFT", 22, -548)
    end
    if GetNumTitles then
        Kit.Button(page, "Titles", 76, openTitles):SetPoint("TOPLEFT", 104, -548)
    end
    page.resist = text(page, 12, TEXT, "CENTER")
    page.resist:SetPoint("TOP", page, "TOPLEFT", 320, -512)

    flyout = CreateFrame("Frame", nil, page)
    flyout:SetWidth(248)
    flyout:SetFrameLevel(page:GetFrameLevel() + 30)
    flyout:EnableMouse(true)
    flyout:SetClampedToScreen(true)
    flyout.padSkip = true
    flyout:Hide()
    local back = tex(flyout, "BACKGROUND", 0, 0.03, 0.035, 0.05, 0.98)
    back:SetAllPoints()
    frameLines(flyout, GOLD[1], GOLD[2], GOLD[3], 0.5)
    flyout.title = text(flyout, 13, GOLD_TEXT)
    flyout.title:SetPoint("TOPLEFT", 10, -9)
    flyout.rows = {}
    for i = 1, ROWS do flyout.rows[i] = flyoutRow(i) end
    flyout:EnableMouseWheel(true)
    flyout:SetScript("OnMouseWheel", function(_, delta)
        flyout.offset = flyout.offset - delta
        fillFlyout()
    end)
end

-- the pages of the character window; CharacterPages.lua adds the lists
UI.CharacterPages = {
    {
        key = "PaperDollFrame", label = "Character", build = build, refresh = paintAll,
        events = { "PLAYER_EQUIPMENT_CHANGED", "UNIT_INVENTORY_CHANGED", "UNIT_STATS", "UNIT_AURA",
            "UNIT_ATTACK_POWER", "UNIT_DAMAGE", "UNIT_RESISTANCES", "UNIT_MAXHEALTH", "PLAYER_LEVEL_UP",
            "UNIT_MODEL_CHANGED", "BAG_UPDATE_DELAYED", "UPDATE_INVENTORY_DURABILITY", "GET_ITEM_INFO_RECEIVED" },
        root = function() return flyout:IsShown() and flyout or nil end,
        onX = function(_, widget)
            if widget.slotName then hideFlyout() takeOff(widget.id) end
        end,
        onCancel = function()
            if not flyout:IsShown() then return false end
            hideFlyout()
            return true
        end,
        onPage = function(made, dir) made.turn(dir * 0.4) end,
        event = function(made, event)
            if event == "PLAYER_EQUIPMENT_CHANGED" or event == "UNIT_MODEL_CHANGED" then made.remodel = true end
        end,
        hidden = function(made)
            flyout:Hide()
            if made and made.grip then made.grip:SetScript("OnUpdate", nil) end
        end,
        prompts = { { key = "A", label = "Change item" }, { key = "X", label = "Take off" },
            { key = "B", label = "Close" } },
    },
}

local function title()
    local name = UnitPVPName and safeStr(UnitPVPName("player"))
    if not name or name == "" then name = safeStr(UnitName("player")) or "" end
    local class, token = UnitClass("player")
    class, token = safeStr(class) or "", safeStr(token)
    local race = safeStr(UnitRace("player")) or ""
    local level = math.floor(safeNum(UnitLevel("player")) or 0)
    local c = token and RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]
    return name, ("Level %d %s |c%s%s|r"):format(level, race, c and c.colorStr or "ffffffff", class)
end

UI.Module("skinchar", function()
    if UI.characterWindow then return end
    local own = Kit.Window({ name = "MonraCharacterFrame", pages = UI.CharacterPages, title = title })
    UI.characterWindow = own

    local function toggle(key)
        if not InCombatLockdown() then UI.Kit.Dismiss(CharacterFrame) end
        own:Toggle(key)
    end
    Kit.Keys({
        { "TOGGLECHARACTER0", "MonraCharacterToggle", function() toggle("PaperDollFrame") end },
        { "TOGGLECHARACTER2", "MonraReputationToggle", function() toggle("ReputationFrame") end },
        { "TOGGLECURRENCY", "MonraCurrencyToggle", function() toggle("TokenFrame") end },
        { "TOGGLECHARACTER4", "MonraPvPToggle", function() toggle("PVPRankFrame") end },
    })
    -- with the controller theirs is swapped for ours as the game shows it
    UI.Kit.PadSwap("CharacterFrame", function()
        for _, tab in ipairs({ "ReputationFrame", "TokenFrame", "PVPRankFrame", "PaperDollFrame" }) do
            local page = _G[tab]
            if page and page:IsShown() and own:Page(tab) then return own:Toggle(tab) end
        end
        own:Toggle("PaperDollFrame")
    end)
    -- the micro menu, the pad's menu and everything else that asks the game for one of these pages
    UI.Kit.Cover("CharacterMicroButton", function() own:Toggle("PaperDollFrame") end)
    hooksecurefunc("ToggleCharacter", function(tab, onlyShow)
        -- with the controller the swap above has done it already
        if UI.Kit.PadOwnsPanels() then return end
        if own:Page(tab) then
            -- in a fight theirs may have to stay (protected): ours still comes up over it
            UI.Kit.Dismiss(CharacterFrame)
            if onlyShow then
                own:Go(tab)
                own:Show()
            else
                own:Toggle(tab)
            end
        else
            own:Hide()
        end
    end)
end)
