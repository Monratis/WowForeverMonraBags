-- Contextual Quick Wheel in Monra UI's painted style: raid marks, party shortcuts, and quick consumables.
-- Opens via /mui wheel, a back paddle preset, or a Tap/Hold smart trigger. Item buttons are rebuilt only outside
-- combat so SecureActionButtonTemplate attributes never taint or fail during a fight.
local UI = MonraUI.UI
local P = UI.Painted

local Wheel = {}
UI.QuickWheel = Wheel

local GOLD = { 0.89, 0.75, 0.47 }
local TABS = {
    { id = "marks", label = "Marks" },
    { id = "party", label = "Party" },
    { id = "items", label = "Items" },
}
Wheel.TABS = TABS

local MARK_NAMES = { "Star", "Circle", "Diamond", "Triangle", "Moon", "Square", "Cross", "Skull", "Clear" }
local RAID_TEX = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_"

local CONSUMABLE_CLASS = 0 -- Enum.ItemClass.Consumable
local HEARTHSTONE_ID = 6948
local MAX_ITEMS = 8

local confirmState = nil -- { key = string, untilAt = number }

local function confirmOrRun(key, label, fn)
    local now = GetTime and GetTime() or 0
    if confirmState and confirmState.key == key and now <= confirmState.untilAt then
        confirmState = nil
        return true, fn()
    end
    confirmState = { key = key, untilAt = now + 4 }
    UI.Say("Press " .. label .. " again to confirm.")
    return false
end

local function partyActions()
    return {
        { label = "Ready Check", icon = "Interface\\RaidFrame\\ReadyCheck-Ready", run = function()
            local check = (C_PartyInfo and C_PartyInfo.DoReadyCheck) or DoReadyCheck
            if check then check() end
        end },
        { label = "Role Check", icon = "Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES", run = function()
            if InitiateRolePoll then InitiateRolePoll() end
        end },
        { label = "Pull 10s", icon = "Interface\\Icons\\INV_Misc_PocketWatch_01", run = function()
            if C_PartyInfo and C_PartyInfo.DoCountdown then
                C_PartyInfo.DoCountdown(10)
            elseif SlashCmdList and SlashCmdList.COUNTDOWN then
                SlashCmdList.COUNTDOWN("10")
            end
        end },
        { label = "Reset Instances", icon = "Interface\\Icons\\Spell_Holy_BorrowedTime", keepOpen = true,
            run = function()
            if confirmOrRun("reset", "Reset Instances", function()
                if ResetInstances then ResetInstances() end
            end) then
                return true
            end
        end },
        { label = "Group Finder", icon = "Interface\\Icons\\INV_Misc_GroupLooking", run = function()
            if InCombatLockdown() then return end
            local toggle = ToggleGroupFinderFrame or PVEFrame_ToggleFrame
            if toggle then toggle() end
        end },
        { label = "Chat Keyboard", icon = "Interface\\Icons\\INV_Misc_Note_01", run = function()
            if MonraKeyboard then MonraKeyboard.Toggle() end
        end },
        { label = "Leave Party", icon = "Interface\\RaidFrame\\ReadyCheck-NotReady", keepOpen = true,
            run = function()
            if confirmOrRun("leave", "Leave Party", function()
                local leave = (C_PartyInfo and C_PartyInfo.LeaveParty) or LeaveParty
                if leave then leave() end
            end) then
                return true
            end
        end },
    }
end

-- Scans bags for hearthstone + usable consumables (potions, food, water, bandages). Returns up to MAX_ITEMS entries.
function Wheel.ScanItems()
    local out, seen = {}, {}
    local getNum = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
    local getInfo = (C_Container and C_Container.GetContainerItemInfo) or nil
    local getID = (C_Container and C_Container.GetContainerItemID) or GetContainerItemID
    local getItem = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local getIcon = (C_Item and C_Item.GetItemIconByID) or GetItemIconByID
    if not getNum then return out end
    for bag = 0, NUM_BAG_SLOTS or 4 do
        local slots = getNum(bag) or 0
        for slot = 1, slots do
            local itemID, icon = nil, nil
            if getInfo then
                local info = getInfo(bag, slot)
                if info then
                    itemID = info.itemID
                    icon = info.iconFileID
                end
            elseif getID then
                itemID = getID(bag, slot)
            end
            if type(itemID) ~= "nil" and not UI.Secret(itemID) and not seen[itemID] then
                local classID
                if getItem then
                    classID = select(6, getItem(itemID))
                end
                if itemID == HEARTHSTONE_ID or classID == CONSUMABLE_CLASS then
                    seen[itemID] = true
                    icon = icon or (getIcon and getIcon(itemID)) or "Interface\\Icons\\INV_Misc_QuestionMark"
                    local entry = { itemID = itemID, icon = icon, bag = bag, slot = slot }
                    -- the Hearthstone always has its place, first
                    if itemID == HEARTHSTONE_ID then table.insert(out, 1, entry) else out[#out + 1] = entry end
                end
            end
        end
    end
    while #out > MAX_ITEMS do table.remove(out) end
    return out
end

function Wheel.MarksList()
    local list = {}
    for i = 1, 9 do
        list[i] = {
            index = i <= 8 and i or 0,
            label = MARK_NAMES[i],
            icon = i <= 8 and (RAID_TEX .. i) or "Interface\\Buttons\\UI-GroupLoot-Pass-Up",
        }
    end
    return list
end

local frame, tabButtons, slots, itemSlots, markSlots, titleText
local currentTab = "marks"
local selected = 1
local owner
local pendingHide = false

local function styleBox(f, lineAlpha)
    local bg = P.slice(f, "box6.tga", 8, "BACKGROUND", -6)
    bg:SetAllPoints()
    bg:SetVertexColor(0.06, 0.055, 0.052, 0.96)
    local line = P.slice(f, "box6line.tga", 8, "BORDER", 0)
    line:SetAllPoints()
    line:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], lineAlpha or 0.45)
    f.bg, f.line = bg, line
end

local function styleTab(f, lineAlpha)
    local bg = f:CreateTexture(nil, "BACKGROUND", nil, -6)
    bg:SetAllPoints()
    bg:SetColorTexture(0.08, 0.072, 0.068, 0.92)
    local edges = {}
    for i = 1, 4 do
        edges[i] = f:CreateTexture(nil, "BORDER", nil, 0)
        edges[i]:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], lineAlpha or 0.30)
    end
    edges[1]:SetPoint("TOPLEFT") edges[1]:SetPoint("TOPRIGHT") edges[1]:SetHeight(1)
    edges[2]:SetPoint("BOTTOMLEFT") edges[2]:SetPoint("BOTTOMRIGHT") edges[2]:SetHeight(1)
    edges[3]:SetPoint("TOPLEFT") edges[3]:SetPoint("BOTTOMLEFT") edges[3]:SetWidth(1)
    edges[4]:SetPoint("TOPRIGHT") edges[4]:SetPoint("BOTTOMRIGHT") edges[4]:SetWidth(1)
    f.bg, f.edges = bg, edges
    function f:SetRimColor(r, g, b, a)
        for i = 1, 4 do edges[i]:SetColorTexture(r, g, b, a) end
    end
end

local function makeSlot(parent, secure, name)
    local tpl = secure and "SecureActionButtonTemplate" or nil
    local b = CreateFrame("Button", name, parent, tpl)
    b:SetSize(74, 74)
    styleBox(b, 0.30)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(34, 34)
    b.icon:SetPoint("TOP", 0, -10)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.count = P.words(b, 10, P.CREAM, false, "RIGHT")
    b.count:SetPoint("BOTTOMRIGHT", b.icon, "BOTTOMRIGHT", -1, 1)
    b.label = P.words(b, 10.5, P.TEXT, false, "CENTER")
    b.label:SetPoint("BOTTOMLEFT", 4, 7)
    b.label:SetPoint("BOTTOMRIGHT", -4, 7)
    b.label:SetWordWrap(false)
    local hover = b:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 0.93, 0.73, 0.10)
    return b
end

-- Marks and items are secure buttons (the game refuses both from addon code); party actions are plain ones.
local function listFor()
    if currentTab == "items" then return itemSlots end
    if currentTab == "marks" then return markSlots end
    return slots
end

local function refreshSelection()
    local activeList = listFor()
    for i, b in ipairs(activeList) do
        if b:IsShown() and b.line then
            if i == selected then
                b.line:SetVertexColor(1, 0.90, 0.62, 0.95)
            else
                b.line:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 0.30)
            end
        end
    end
end

local bindActivate
local function activeCount()
    local list = listFor()
    local n = 0
    for _, b in ipairs(list) do if b:IsShown() then n = n + 1 end end
    return n
end

local function gridCols(count)
    if count <= 0 then return 1 end
    if count <= 3 then return count end
    if count == 4 then return 2 end
    return 3
end

function Wheel.Move(direction)
    if not frame or not frame:IsShown() then return false end
    local count = activeCount()
    if count <= 0 then return false end
    local cols = gridCols(count)
    local c = (selected - 1) % cols
    local r = math.floor((selected - 1) / cols)
    local rows = math.ceil(count / cols)
    if direction == "LEFT" or direction == "RIGHT" then
        local rowStart = r * cols + 1
        local rowEnd = math.min(count, rowStart + cols - 1)
        local rowLen = rowEnd - rowStart + 1
        c = (c + (direction == "LEFT" and -1 or 1)) % rowLen
        selected = rowStart + c
    else
        r = (r + (direction == "UP" and -1 or 1)) % rows
        local idx = r * cols + c + 1
        if idx > count then idx = count end
        selected = idx
    end
    refreshSelection()
    if bindActivate then bindActivate() end
    return true
end

function Wheel.Activate()
    if not frame or not frame:IsShown() then return false end
    if currentTab ~= "party" then return false end -- marks and items: PAD1 clicks the secure button itself
    local b = slots[selected]
    if b and b:IsShown() and b.run then
        b.run()
        return true
    end
    return false
end

function Wheel.Selected()
    return selected
end

local function placeGrid(list, count)
    local cols = gridCols(count)
    local rows = math.ceil(count / cols)
    local cell, gap = 74, 8
    local gridW = cols * cell + (cols - 1) * gap
    local startX = -gridW / 2 + cell / 2
    local startY = -66 - (3 - rows) * 18
    for i = 1, count do
        local b = list[i]
        local c = (i - 1) % cols
        local r = math.floor((i - 1) / cols)
        b:ClearAllPoints()
        b:SetPoint("CENTER", frame, "TOP", startX + c * (cell + gap), startY - r * (cell + gap) - cell / 2)
    end
end

local function renderTab()
    if not frame then return end
    for _, b in ipairs(slots) do b:Hide() end
    for _, b in ipairs(itemSlots) do b:Hide() end
    for _, b in ipairs(markSlots) do b:Hide() end
    for _, tb in ipairs(tabButtons) do
        local active = tb.tabId == currentTab
        tb:SetRimColor(active and 1 or GOLD[1], active and 0.90 or GOLD[2], active and 0.62 or GOLD[3],
            active and 0.95 or 0.30)
        P.color(tb.words, active and P.CREAM or P.MUTED)
    end
    if currentTab == "marks" then
        titleText:SetText("Raid Marks")
        local marks = Wheel.MarksList()
        if InCombatLockdown() then return end
        for i in ipairs(marks) do markSlots[i]:Show() end
        placeGrid(markSlots, #marks)
        selected = math.min(selected, #marks)
    elseif currentTab == "party" then
        titleText:SetText("Party Actions")
        local actions = partyActions()
        for i, a in ipairs(actions) do
            local b = slots[i]
            b.icon:SetTexture(a.icon)
            b.count:SetText("")
            b.label:SetText(a.label)
            b.run = function()
                if a.keepOpen then
                    if a.run() then Wheel.Hide() end
                else
                    Wheel.Hide()
                    a.run()
                end
            end
            b:Show()
        end
        placeGrid(slots, #actions)
        selected = math.min(selected, #actions)
    else
        titleText:SetText("Quick Items")
        if InCombatLockdown() then
            titleText:SetText("Quick Items (locked in combat)")
            if bindActivate and frame:IsShown() then bindActivate() end
            return
        end
        local items = Wheel.ScanItems()
        if #items == 0 then
            titleText:SetText("No usable items in bags")
            if bindActivate and frame:IsShown() then bindActivate() end
            return
        end
        local getName = (C_Item and C_Item.GetItemNameByID) or GetItemInfo
        local getCount = (C_Item and C_Item.GetItemCount) or GetItemCount
        for i, entry in ipairs(items) do
            local b = itemSlots[i]
            b.icon:SetTexture(entry.icon)
            local total = getCount and getCount(entry.itemID, false, true) or 0
            if type(total) ~= "nil" and not UI.Secret(total) and type(total) == "number" and total > 1 then
                b.count:SetText(tostring(total))
            else
                b.count:SetText("")
            end
            local name = getName and getName(entry.itemID) or ("Item " .. entry.itemID)
            b.label:SetText(name)
            b:SetAttribute("type", "item")
            b:SetAttribute("item", "item:" .. entry.itemID)
            b:Show()
        end
        placeGrid(itemSlots, #items)
        selected = math.min(selected, #items)
    end
    refreshSelection()
    if bindActivate and frame:IsShown() then bindActivate() end
end

function Wheel.Tab()
    return currentTab
end

function Wheel.SetTab(id)
    for _, t in ipairs(TABS) do
        if t.id == id then
            currentTab = id
            selected = 1
            if frame and frame:IsShown() then renderTab() end
            return true
        end
    end
    return false
end

function Wheel.CycleTab(step)
    local idx = 1
    for i, t in ipairs(TABS) do if t.id == currentTab then idx = i end end
    local nextIdx = (idx - 1 + (step or 1)) % #TABS + 1
    return Wheel.SetTab(TABS[nextIdx].id)
end

local function unbind()
    if owner and not InCombatLockdown() then ClearOverrideBindings(owner) end
end

local function bind()
    if not (owner and SetOverrideBindingClick and ClearOverrideBindings) or InCombatLockdown() then return end
    ClearOverrideBindings(owner)
    local map = {
        { "PAD2", "MonraUIWheelClose" },
        { "PADLSHOULDER", "MonraUIWheelPrev" },
        { "PADRSHOULDER", "MonraUIWheelNext" },
        { "PADDUP", "MonraUIWheelUp" },
        { "PADDDOWN", "MonraUIWheelDown" },
        { "PADDLEFT", "MonraUIWheelLeft" },
        { "PADDRIGHT", "MonraUIWheelRight" },
    }
    for _, pair in ipairs(map) do
        SetOverrideBindingClick(owner, true, pair[1], pair[2], "LeftButton")
    end
    if bindActivate then bindActivate() end
end

-- Points PAD1 at the selected slot (directly to the secure item button on the Items tab).
bindActivate = function()
    if not (owner and SetOverrideBindingClick) or InCombatLockdown() then return end
    if not (frame and frame:IsShown()) then return end
    if currentTab ~= "party" then
        local b = listFor()[selected]
        if b and b:IsShown() and b:GetName() then
            SetOverrideBindingClick(owner, true, "PAD1", b:GetName(), "LeftButton")
        else
            -- Keep PAD1 swallowed by our no-op handler instead of leaking Jump/Interact behind the wheel.
            SetOverrideBindingClick(owner, true, "PAD1", "MonraUIWheelAccept", "LeftButton")
        end
    else
        SetOverrideBindingClick(owner, true, "PAD1", "MonraUIWheelAccept", "LeftButton")
    end
end

-- The game binds its own buttons again when its focus moves, which can land on top of ours.
local function overridden()
    if not GetBindingAction then return false end
    local now = GetBindingAction("PADDUP", true)
    return now ~= nil and now ~= "CLICK MonraUIWheelUp:LeftButton"
end

local function build()
    frame = CreateFrame("Frame", "MonraUIQuickWheel", UIParent)
    frame:SetSize(288, 346)
    frame:SetPoint("CENTER", 0, 20)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:Hide()
    styleBox(frame, 0.55)

    titleText = P.words(frame, 14, P.CREAM, true, "CENTER")
    titleText:SetPoint("TOP", 0, -12)

    local close = CreateFrame("Button", "MonraUIWheelClose", frame)
    close:SetSize(22, 22)
    close:SetPoint("TOPRIGHT", -8, -8)
    local cx = P.words(close, 13, P.MUTED, false, "CENTER")
    cx:SetPoint("CENTER")
    cx:SetText("x")
    close:SetScript("OnClick", Wheel.Hide)

    tabButtons = {}
    local tabW = 84
    for i, t in ipairs(TABS) do
        local tb = CreateFrame("Button", nil, frame)
        tb:SetSize(tabW, 22)
        tb:SetPoint("TOPLEFT", 12 + (i - 1) * (tabW + 6), -34)
        styleTab(tb, 0.30)
        tb.tabId = t.id
        tb.words = P.words(tb, 11.5, P.MUTED, false, "CENTER")
        tb.words:SetPoint("CENTER")
        tb.words:SetText(t.label)
        tb:SetScript("OnClick", function() Wheel.SetTab(t.id) end)
        tabButtons[i] = tb
    end

    slots, itemSlots, markSlots = {}, {}, {}
    for i = 1, 9 do
        local b = makeSlot(frame, false)
        b:SetScript("OnClick", function(self) if self.run then self.run() end end)
        b:Hide()
        slots[i] = b
    end
    for i, m in ipairs(Wheel.MarksList()) do
        local b = makeSlot(frame, true, "MonraUIWheelMark" .. i)
        b.icon:SetTexture(m.icon)
        b.label:SetText(m.label)
        b:SetAttribute("type", "macro")
        b:SetAttribute("macrotext", "/tm " .. m.index)
        b:SetAttribute("useOnKeyDown", false)
        b:RegisterForClicks("AnyUp")
        b:HookScript("PostClick", function() Wheel.Hide() end)
        b:Hide()
        markSlots[i] = b
    end
    for i = 1, MAX_ITEMS do
        local b = makeSlot(frame, true, "MonraUIWheelItem" .. i)
        -- Always fire on release regardless of ActionButtonUseKeyDown so PAD1/clicks reliably use items.
        b:SetAttribute("useOnKeyDown", false)
        b:RegisterForClicks("AnyUp")
        b:HookScript("PostClick", function() Wheel.Hide() end)
        b:Hide()
        itemSlots[i] = b
    end

    local hint = P.words(frame, 10, P.MUTED, false, "CENTER")
    hint:SetPoint("BOTTOM", 0, 12)
    hint:SetText("D-pad: move   A: use   LB/RB: tab   B: close")

    owner = CreateFrame("Frame", "MonraUIWheelOwner", UIParent)
    owner:RegisterEvent("PLAYER_REGEN_DISABLED")
    owner:RegisterEvent("PLAYER_REGEN_ENABLED")
    owner:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then
            -- Last safe moment before combat locks down override bindings and secure item children.
            unbind()
            if frame:IsShown() then
                if not InCombatLockdown() then
                    frame:Hide()
                else
                    pendingHide = true
                end
            end
        elseif event == "PLAYER_REGEN_ENABLED" and pendingHide and not InCombatLockdown() then
            pendingHide = false
            frame:Hide()
        end
    end)
    frame:HookScript("OnHide", unbind)
    local since = 0
    frame:SetScript("OnUpdate", function(_, elapsed)
        since = since + (elapsed or 0)
        if since < 0.1 then return end
        since = 0
        if InCombatLockdown() or not overridden() then return end
        local now = GetBindingAction("PADDUP", true)
        -- our keyboard or bags opened over the wheel: they have the buttons now, two guards must not fight
        if now:find("^CLICK MonraKeyboardPad") or now:find("^CLICK MonraBagPad") then return Wheel.Hide() end
        bind()
    end)
    local function makeNav(name, fn)
        local b = CreateFrame("Button", name, UIParent)
        b:SetSize(1, 1)
        b:SetPoint("TOPLEFT", -40, 40)
        b:SetScript("OnClick", fn)
    end
    makeNav("MonraUIWheelPrev", function() Wheel.CycleTab(-1) end)
    makeNav("MonraUIWheelNext", function() Wheel.CycleTab(1) end)
    makeNav("MonraUIWheelUp", function() Wheel.Move("UP") end)
    makeNav("MonraUIWheelDown", function() Wheel.Move("DOWN") end)
    makeNav("MonraUIWheelLeft", function() Wheel.Move("LEFT") end)
    makeNav("MonraUIWheelRight", function() Wheel.Move("RIGHT") end)
    makeNav("MonraUIWheelAccept", function() Wheel.Activate() end)
end

function Wheel.IsOpen()
    return frame ~= nil and frame:IsShown()
end

function Wheel.Show(tab)
    if InCombatLockdown() then
        UI.Say("Quick Wheel cannot open in combat.")
        return false
    end
    if not frame then build() end
    if tab then Wheel.SetTab(tab) end
    frame:Show()
    renderTab()
    bind()
    return true
end

function Wheel.Hide()
    confirmState = nil
    unbind()
    if not frame then return end
    -- Calling Hide() on a frame with SecureActionButtonTemplate children is blocked during combat lockdown.
    if InCombatLockdown() then
        pendingHide = true
        return
    end
    pendingHide = false
    frame:Hide()
end

function Wheel.Toggle(tab)
    if Wheel.IsOpen() then
        Wheel.Hide()
        return false
    end
    return Wheel.Show(tab)
end
