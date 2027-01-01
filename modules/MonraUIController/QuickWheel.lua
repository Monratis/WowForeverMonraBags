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
local SUBCLASS_PRIORITY = {
    [1] = 1, -- Potion
    [7] = 2, -- Bandage
    [5] = 3, -- Food & Drink
    [3] = 4, -- Flask
    [2] = 5, -- Elixir
}
local BANDAGE_SUBCLASS = 7
local HEARTHSTONE_ID = 6948
local MAX_ITEMS = 8
local GUARD_SECONDS = 1.5

local combatLocked = false
local function locked()
    return combatLocked or InCombatLockdown()
end

-- True when secure buttons fire on key down (honors client ActionButtonUseKeyDown).
local function actionOnDown()
    if type(_G.GetCVarBool) == "function" then
        local ok, v = pcall(_G.GetCVarBool, "ActionButtonUseKeyDown")
        if ok and v ~= nil then return v == true end
    end
    return true
end

-- Bandages cast on a living friendly target if one is selected, otherwise on the player.
local SMART_UNIT_SNIPPET = [[
    if self:GetAttribute("monra-smartunit") then
        local onTarget = UnitExists("target") and PlayerCanAssist("target") and not UnitIsDead("target")
        self:SetAttribute("unit", onTarget and "target" or "player")
    else
        self:SetAttribute("unit", nil)
    end
]]

-- Post-use Jump Guard: catches one stray PAD1 press for 1.5s so double-tap does not jump and cancel food/HS.
local crossGuard, guardUntil, guardPressed = nil, nil, false

local function releaseCrossGuard()
    if guardUntil and crossGuard and not InCombatLockdown() and ClearOverrideBindings then
        pcall(ClearOverrideBindings, crossGuard)
        guardUntil, guardPressed = nil, false
    end
end

local function guardCross()
    if locked() or not SetOverrideBindingClick then return end
    if not crossGuard then
        crossGuard = CreateFrame("Button", "MonraUIWheelCrossGuard", UIParent)
        crossGuard:Hide()
        crossGuard:RegisterForClicks("AnyDown", "AnyUp")
        crossGuard:SetScript("PostClick", function(_, _, down)
            if down then
                guardPressed = true
            elseif guardPressed then
                releaseCrossGuard()
            end
        end)
    end
    local ok = pcall(SetOverrideBindingClick, crossGuard, true, "PAD1", crossGuard:GetName(), "LeftButton")
    if not ok then return end
    local now = GetTime and GetTime() or 0
    local mine = now + GUARD_SECONDS
    guardUntil, guardPressed = mine, false
    if _G.C_Timer and _G.C_Timer.After then
        _G.C_Timer.After(GUARD_SECONDS, function()
            if guardUntil == mine then releaseCrossGuard() end
        end)
    end
end

-- Safely hide Blizzard's SmartNavigation cursor and FrameGlow while the wheel is open (out of combat only).
local cursorHidden, savedGlow, savedGlowAlpha = false, nil, nil

local function isForbiddenSafe(obj)
    if type(obj) ~= "table" or type(obj.IsForbidden) ~= "function" then return false end
    local ok, forb = pcall(obj.IsForbidden, obj)
    return not ok or forb == true
end

local function isShownSafe(obj)
    if type(obj) ~= "table" or isForbiddenSafe(obj) or type(obj.IsShown) ~= "function" then return false end
    local ok, shown = pcall(obj.IsShown, obj)
    return ok and shown == true
end

local function setBlizzardCursorHidden(hide)
    if locked() then return end
    local nav = _G.SmartNavigation
    if hide then
        if not cursorHidden and type(nav) == "table" and not isForbiddenSafe(nav) and isShownSafe(nav)
            and type(nav.HideCursor) == "function" and type(nav.IsCursorHidden) == "function" then
            local okH, already = pcall(nav.IsCursorHidden, nav)
            if okH and not already then
                if pcall(nav.HideCursor, nav, true) then cursorHidden = true end
            end
        end
        if not savedGlow then
            local controls = _G.GamepadMode and _G.GamepadMode.FrameControlsManager
            local active
            if type(controls) == "table" and type(controls.GetActiveFrame) == "function" then
                local okA, f = pcall(controls.GetActiveFrame, controls)
                if okA then active = f end
            end
            local glow
            if type(active) == "table" and not isForbiddenSafe(active) then
                if type(active.GetFocusFrameGlow) == "function" then
                    local okG, g = pcall(active.GetFocusFrameGlow, active)
                    if okG then glow = g end
                end
                if not glow then glow = active.FrameGlow end
            end
            if type(glow) == "table" and not isForbiddenSafe(glow) and type(glow.GetAlpha) == "function"
                and type(glow.SetAlpha) == "function" then
                local okA, alpha = pcall(glow.GetAlpha, glow)
                if okA and type(alpha) == "number" then
                    savedGlow, savedGlowAlpha = glow, alpha
                    pcall(glow.SetAlpha, glow, 0)
                end
            end
        end
    else
        if cursorHidden and type(nav) == "table" and not isForbiddenSafe(nav)
            and type(nav.ShowCursor) == "function" then
            local shouldShow = true
            if type(nav.IsCursorHidden) == "function" then
                local okH, hidden = pcall(nav.IsCursorHidden, nav)
                shouldShow = okH and hidden == true
            end
            if shouldShow then pcall(nav.ShowCursor, nav, false) end
        end
        cursorHidden = false
        if savedGlow and savedGlowAlpha ~= nil and not isForbiddenSafe(savedGlow)
            and type(savedGlow.SetAlpha) == "function" then
            pcall(savedGlow.SetAlpha, savedGlow, savedGlowAlpha)
        end
        savedGlow, savedGlowAlpha = nil, nil
    end
end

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

-- Scans bags for hearthstone + usable consumables (prioritizing potions, bandages, food/drink, flasks, elixirs).
-- Returns up to MAX_ITEMS entries.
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
                local classID, subClassID
                if getItem then
                    classID, subClassID = select(6, getItem(itemID))
                end
                if itemID == HEARTHSTONE_ID or classID == CONSUMABLE_CLASS then
                    seen[itemID] = true
                    icon = icon or (getIcon and getIcon(itemID)) or "Interface\\Icons\\INV_Misc_QuestionMark"
                    local prio = itemID == HEARTHSTONE_ID and 0 or (SUBCLASS_PRIORITY[subClassID] or 9)
                    out[#out + 1] = {
                        itemID = itemID,
                        icon = icon,
                        bag = bag,
                        slot = slot,
                        subClassID = subClassID,
                        priority = prio,
                        smartUnit = subClassID == BANDAGE_SUBCLASS,
                    }
                end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.priority ~= b.priority then return a.priority < b.priority end
        if a.bag ~= b.bag then return a.bag < b.bag end
        return a.slot < b.slot
    end)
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
local owner, wheelHeader, stickCapture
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
            local kind, value, text = UI.PadAssign.Secure({ kind = "item", id = entry.itemID })
            b:SetAttribute("type", kind or "item")
            b:SetAttribute("item", kind == "item" and value or nil)
            b:SetAttribute("macrotext", text)
            b:SetAttribute("monra-smartunit", entry.smartUnit and 1 or nil)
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
    if not (owner and SetOverrideBindingClick and ClearOverrideBindings) or locked() then return end
    releaseCrossGuard()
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
    if not (owner and SetOverrideBindingClick) or locked() then return end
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

-- The game binds its own buttons again when its focus moves; yield instead of fighting over them.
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

    -- Capture sticks while open so moving the right stick does not spin the camera behind the wheel.
    stickCapture = CreateFrame("Frame", nil, frame)
    stickCapture:SetAllPoints(frame)
    if stickCapture.EnableGamePadStick then
        stickCapture:SetScript("OnGamePadStick", function() end)
        pcall(stickCapture.EnableGamePadStick, stickCapture, true)
    end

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
        b:RegisterForClicks("AnyDown", "AnyUp")
        b:HookScript("PostClick", function(_, _, down)
            if down == nil or down == actionOnDown() then
                Wheel.Hide()
            end
        end)
        b:Hide()
        markSlots[i] = b
    end
    if type(_G.SecureHandlerWrapScript) == "function" and not wheelHeader then
        wheelHeader = CreateFrame("Frame", "MonraUIWheelHeader", UIParent, "SecureHandlerBaseTemplate")
    end
    for i = 1, MAX_ITEMS do
        local b = makeSlot(frame, true, "MonraUIWheelItem" .. i)
        b:RegisterForClicks("AnyDown", "AnyUp")
        if wheelHeader and type(_G.SecureHandlerWrapScript) == "function" then
            pcall(_G.SecureHandlerWrapScript, b, "OnClick", wheelHeader, SMART_UNIT_SNIPPET)
        end
        b:HookScript("PostClick", function(_, _, down)
            if down == nil or down == actionOnDown() then
                Wheel.Hide()
                guardCross()
            end
        end)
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
            -- Restore cursor/glow while locked() is still false, since it returns early once combatLocked is set.
            setBlizzardCursorHidden(false)
            combatLocked = true
            releaseCrossGuard()
            unbind()
            if frame:IsShown() then
                if not InCombatLockdown() then
                    frame:Hide()
                else
                    pendingHide = true
                end
            end
        elseif event == "PLAYER_REGEN_ENABLED" then
            combatLocked = false
            releaseCrossGuard()
            if pendingHide and not InCombatLockdown() then
                pendingHide = false
                frame:Hide()
            end
        end
    end)
    frame:HookScript("OnHide", function()
        unbind()
        setBlizzardCursorHidden(false)
    end)
    local since = 0
    frame:SetScript("OnUpdate", function(_, elapsed)
        since = since + (elapsed or 0)
        if since < 0.1 then return end
        since = 0
        if locked() or not overridden() then return end
        -- Yield whenever a Blizzard panel, radial wheel, binding set, or our own keyboard/bags took the buttons.
        local mg = _G.MonraGamepad
        if type(mg) == "table" and type(mg.IsGameUIFocused) == "function" then
            local okF, focused = pcall(mg.IsGameUIFocused, frame, false)
            if okF and focused == true then return Wheel.Hide() end
        end
        local now = GetBindingAction("PADDUP", true)
        if now and (now:find("^CLICK MonraKeyboardPad") or now:find("^CLICK MonraBagPad")) then
            return Wheel.Hide()
        end
        -- Do not re-assert priority=true over another addon's or Blizzard's active binding.
        return Wheel.Hide()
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
    if locked() then
        UI.Say("Quick Wheel cannot open in combat.")
        return false
    end
    if not frame then build() end
    local wasShown = frame:IsShown()
    frame:Show()
    setBlizzardCursorHidden(true)
    if tab then
        Wheel.SetTab(tab)
    elseif not wasShown then
        renderTab()
    end
    bind()
    return true
end

function Wheel.Hide()
    confirmState = nil
    unbind()
    setBlizzardCursorHidden(false)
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
