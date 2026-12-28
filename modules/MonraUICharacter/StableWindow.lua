-- Our own pet stable (with "New look: character windows"): the pet's figure, the one with you and the stabled ones.
-- our own question boxes (Monra - Libraries), never the game's StaticPopup: it taints the game's dialogs
local Popup = MonraPopup or { Dialogs = {}, Show = function()
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("Monra: please update Monra - Libraries.") end
end }
local UI = MonraUI.UI
local Kit, P, Shell = UI.Kit, UI.Painted, UI.Shell

local WIDTH, HEIGHT, ROW = 420, 620, 52
local stable

local function safeNum(val, fallback)
    if UI.Secret(val) or val == nil or type(val) ~= "number" then return fallback or 0 end
    return val
end

local function safeStr(val, fallback)
    if UI.Secret(val) or val == nil or type(val) ~= "string" then return fallback or "" end
    return val
end

local function slots() return Constants and Constants.PetConsts and Constants.PetConsts.NUM_PET_SLOTS_HUNTER or 3 end

Popup.Dialogs.MONRAUI_STABLE_SLOT = {
    text = "Buy a stable slot for %s?", button1 = YES or "Yes", button2 = NO or "No",
    OnAccept = function() C_StableInfo.BuyStableSlot() end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

-- a pet held on the cursor, put down on a slot (the two swap)
local function put(slot)
    local kind, from = GetCursorInfo()
    if kind ~= "pet" or not (slot and from) then return false end
    ClearCursor()
    C_StableInfo.SetPetSlot(from, slot.index)
    return true
end

local function lift(slot)
    if slot and slot.pet and C_StableInfo.PickupStablePet then C_StableInfo.PickupStablePet(slot.index) end
end

local function dragged(row)
    row:RegisterForDrag("LeftButton")
    row:SetScript("OnDragStart", function(self) lift(self.item) end)
    row:SetScript("OnReceiveDrag", function(self) put(self.item) end)
end

-- the model turns with a drag and comes closer with the wheel
local function handle(model)
    local facing, zoom, from = 0, 0, nil
    model:EnableMouse(true)
    model:EnableMouseWheel(true)
    model:SetScript("OnMouseDown", function() from = GetCursorPosition() end)
    model:SetScript("OnMouseUp", function() from = nil end)
    model:SetScript("OnHide", function() from = nil end)
    model:SetScript("OnUpdate", function(self)
        if not from then return end
        local x = GetCursorPosition()
        facing, from = facing + (x - from) / 100, x
        self:SetFacing(facing)
    end)
    model:SetScript("OnMouseWheel", function(self, delta)
        zoom = math.max(0, math.min(0.8, zoom + delta * 0.1))
        if self.SetPortraitZoom then self:SetPortraitZoom(zoom) end
    end)
end

-- one pet slot on `row`: the portrait in a ring, the name and level beside it
local function buildSlot(row)
    row.pick = Shell.picked(row)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    P.place(row.icon, row, 12, 9, 34, 34)
    if row.icon.SetMask then row.icon:SetMask(Shell.ROUND) end
    row.ring = Shell.img(row, "ring.tga", 3, 0, 52, 52, nil, 1, "OVERLAY")
    row.name = Shell.words(row, 13, 62, 10, P.TEXT, false, 270)
    row.note = Shell.words(row, 11, 62, 29, P.MUTED, false, 270)
end

local function drawSlot(page, row, slot)
    local pet = slot.pet
    row.pick:SetShown(page.picked == slot.index)
    row.icon:SetShown(pet ~= nil)
    if pet then row.icon:SetTexture(pet.icon) end
    row.ring:SetAlpha(pet and 1 or 0.45)
    row.name:SetText(pet and safeStr(pet.name, "?") or slot.empty)
    P.color(row.name, pet and P.TEXT or Shell.DIM)
    row.note:SetText(pet and ("level " .. safeNum(pet.level, 0)) or slot.note or "")
end

local function pick(slot)
    if put(slot) then return end
    stable:Page("pets").picked = slot.index
    stable:Refresh()
end

local pets = {
    key = "pets", label = "Pets", events = { "PET_STABLE_UPDATE", "UNIT_PET", "PLAYER_MONEY" },
    prompts = { { key = "A", label = "Select" }, { key = "B", label = "Close" } },
    build = function(page)
        Shell.ground(page, 14, 74, WIDTH - 28, 284)
        Shell.img(page, "glow.tga", 60, 90, 300, 262, { 0.6, 0.47, 0.31 }, 0.35, "BACKGROUND", 2)
        local model = CreateFrame("PlayerModel", nil, page)
        P.place(model, page, 40, 96, 340, 254)
        page.model = model
        handle(model)
        page.more = Shell.words(page, 11, 28, 340, P.MUTED, false, WIDTH - 60)
        page.name = Shell.words(page, 15, 28, 86, P.CREAM, true, WIDTH - 60)
        page.about = Shell.words(page, 11, 28, 108, P.MUTED, false, WIDTH - 60)

        local with = Shell.section(page)
        with:Place(20, 366, WIDTH - 40)
        with:Set("With you")
        local active = CreateFrame("Button", nil, page)
        P.place(active, page, 22, 384, WIDTH - 44, ROW - 1)
        buildSlot(active)
        active:SetScript("OnClick", function(self) if self.item then pick(self.item) end end)
        dragged(active)
        page.active = active

        local kept = Shell.section(page)
        kept:Place(20, 438, WIDTH - 40)
        kept:Set("In the stable")
        page.list = Kit.List(page, { x = 22, y = -456, width = WIDTH - 52, rows = 2, height = ROW,
            build = function(row)
                buildSlot(row)
                dragged(row)
            end,
            draw = function(row, slot) drawSlot(page, row, slot) end,
            click = pick })
        page.lists[1] = page.list

        local half = (WIDTH - 40) / 2
        local function button(x, label, main, act)
            return P.button(page, x, HEIGHT - 48, half, 30, label, { size = 12, main = main, click = act })
        end
        page.buy = button(14, "Buy a Slot", false, function()
            Popup.Show("MONRAUI_STABLE_SLOT", Kit.Coins(safeNum(C_StableInfo.GetNextStableSlotCost(), 0)))
        end)
        page.take = button(WIDTH - 14 - half, "Take with You", true, function()
            if page.picked then C_StableInfo.SetPetSlot(page.picked, 1) end
        end)
        page.keep = button(WIDTH - 14 - half, "Leave in Stable", true, function()
            if page.free then C_StableInfo.SetPetSlot(1, page.free) else Kit.Say("No free stable slot.") end
        end)
    end,
    refresh = function(page)
        local owned = safeNum(C_StableInfo.GetNumStableSlots(), 0)
        local items, count = {}, 0
        page.free = nil
        -- slot 1 is the pet at your side; past the owned ones, one more stands for what can be bought
        for i = 1, math.min(slots(), owned + 2) do
            local pet = C_StableInfo.GetStablePetInfo(i)
            if pet then count = count + 1 end
            local bought = i <= owned + 1
            if i == 1 then
                page.active.item = { index = i, pet = pet, empty = "No pet with you" }
            else
                items[#items + 1] = { index = i, pet = pet, empty = bought and "Empty slot" or "Slot for sale",
                    note = not bought and ("buy: " .. Kit.Coins(safeNum(C_StableInfo.GetNextStableSlotCost(), 0))) or nil }
                if bought and not pet then page.free = page.free or i end
            end
        end
        page.picked = page.picked or 1
        drawSlot(page, page.active, page.active.item)
        page.list:Set(items)
        local pet = C_StableInfo.GetStablePetInfo(page.picked)
        stable.sub:SetText(("%s · %d %s"):format(safeStr(UnitName("npc"), "Stable master"), count,
            count == 1 and "pet" or "pets"))
        page.name:SetText(pet and safeStr(pet.name, "?") or "")
        local family = pet and safeStr(pet.familyName)
        page.about:SetText(pet and ("level " .. safeNum(pet.level, 0)
            .. (family ~= "" and " · " .. family or "")) or "")
        local more = {}
        if pet then
            local loyalty = safeStr(pet.loyaltyName)
            if loyalty ~= "" then more[#more + 1] = loyalty end
            local mood = safeNum(pet.happinessLevel, 0)
            if mood > 0 then more[#more + 1] = safeStr(_G["PET_HAPPINESS" .. mood]) end
            local next = safeNum(pet.experienceNeeded, 0)
            if next > 0 then more[#more + 1] = ("XP %d / %d"):format(safeNum(pet.experience, 0), next) end
        end
        page.more:SetText(table.concat(more, " · "))
        page.model:SetShown(pet ~= nil)
        if pet and not UI.Secret(pet.displayID) and pet.displayID and pet.displayID > 0 then
            page.model:SetDisplayInfo(pet.displayID)
        else
            page.model:ClearModel()
        end
        page.take:SetShown(pet ~= nil and page.picked > 1)
        page.keep:SetShown(pet ~= nil and page.picked == 1)
        page.buy:SetShown(owned < slots() - 1)
    end,
    hidden = function(page)
        page.picked = nil
        if not stable._closing then C_StableInfo.ClosePetStables() end
    end,
}

local function leave()
    stable._closing = true
    pcall(stable.Hide, stable)
    stable._closing = nil
end

UI.Module("skinchar", function()
    if stable then return end
    stable = Kit.Window({ name = "MonraStableFrame", pages = { pets }, alone = true, width = WIDTH, height = HEIGHT,
        dress = Shell.dress("paw"), title = function() return "Stable", "" end })
    local events = CreateFrame("Frame")
    for _, event in ipairs({ "PET_STABLE_SHOW", "PET_STABLE_CLOSED" }) do
        pcall(events.RegisterEvent, events, event)
    end
    events:SetScript("OnEvent", function(_, event)
        if event == "PET_STABLE_CLOSED" then return leave() end
        stable:Show()
        stable:Refresh()
        if stable.nav then stable.nav.SetIndex(1) end
    end)
    -- the game's stable may be loaded after us (check both StableFrame and PetStableFrame)
    local muted = {}
    local function mute()
        for _, name in ipairs({ "StableFrame", "PetStableFrame" }) do
            local f = _G[name]
            if f and not muted[name] and not (f.IsForbidden and f:IsForbidden()) and f.UnregisterEvent then
                f:UnregisterEvent("PET_STABLE_SHOW")
                muted[name] = true
            end
        end
        return (muted.StableFrame and muted.PetStableFrame) and true or false
    end
    if not mute() then
        local wait = CreateFrame("Frame")
        wait:RegisterEvent("ADDON_LOADED")
        wait:SetScript("OnEvent", function(self, _, addon)
            if addon == "Blizzard_StableUI" or addon == "Blizzard_PetStableUI"
                or _G.StableFrame or _G.PetStableFrame then
                if mute() or addon == "Blizzard_StableUI" or addon == "Blizzard_PetStableUI" then
                    self:UnregisterAllEvents()
                end
            end
        end)
    end
end)
