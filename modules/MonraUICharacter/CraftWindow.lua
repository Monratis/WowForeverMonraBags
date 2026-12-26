-- Our own crafting window and pet stable (with "New look: character windows"). The game's professions window is one
-- button away, for what ours does not do (enchanting a chosen item, recrafting, orders).
-- our own question boxes (Monra - Libraries), never the game's StaticPopup: it taints the game's dialogs
local Popup = MonraPopup or { Dialogs = {}, Show = function()
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("Monra: please update Monra - Libraries.") end
end }
local UI = MonraUI.UI
local Kit = UI.Kit
local text, tex = Kit.Text, Kit.Tex
local GOLD, TEXT, MUTED = Kit.GOLD, Kit.TEXT, Kit.MUTED

local craft, stable
local gameProfessions
local useGameProfessions

local function safeNum(val, fallback)
    if UI.Secret(val) or val == nil or type(val) ~= "number" then return fallback or 0 end
    return val
end

local function safeStr(val, fallback)
    if UI.Secret(val) or val == nil or type(val) ~= "string" then return fallback or "" end
    return val
end

local function leave(window)
    if not window then return end
    window._closing = true
    pcall(window.Hide, window)
    window._closing = nil
end

local function open(window, key)
    window:Go(key)
    window:Show()
    if window.nav then window.nav.SetIndex(1) end
end

local function pickRow(row)
    row.pick = tex(row, "BACKGROUND", 1, GOLD[1], GOLD[2], GOLD[3], 0.22)
    row.pick:SetAllPoints()
    row.icon = tex(row, "ARTWORK", 0)
    row.icon:SetSize(22, 22)
    row.icon:SetPoint("LEFT", 6, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.name = text(row, 12, TEXT)
    row.name:SetPoint("LEFT", 36, 0)
    row.name:SetWidth(200)
    row.note = text(row, 11, MUTED, "RIGHT")
    row.note:SetPoint("RIGHT", -8, 0)
end

---------------------------------------------------------------------------
-- Crafting
---------------------------------------------------------------------------
local X = 330

local function needed(recipeID)
    local list, ids = {}, {}
    local schematic = C_TradeSkillUI.GetRecipeSchematic(recipeID, false)
    for _, slot in ipairs(schematic and schematic.reagentSlotSchematics or {}) do
        local reagent = slot.reagents and slot.reagents[1]
        local need = safeNum(slot.quantityRequired, 0)
        if reagent and not UI.Secret(reagent.itemID) and reagent.itemID and slot.required ~= false and need > 0 then
            local have = safeNum(C_Item.GetItemCount(reagent.itemID, true), 0)
            local name = safeStr(C_Item.GetItemNameByID(reagent.itemID), "...")
            ids[reagent.itemID] = true
            list[#list + 1] = { id = reagent.itemID, need = need, have = have,
                name = name ~= "" and name or "...",
                icon = C_Item.GetItemIconByID(reagent.itemID) }
        end
    end
    return list, ids
end

local recipes = {
    key = "craft", label = "Recipes",
    events = { "TRADE_SKILL_LIST_UPDATE", "BAG_UPDATE_DELAYED" },
    prompts = { { key = "A", label = "Select" }, { key = "B", label = "Close" } },
    build = function(page)
        Kit.Panel(page, 14, -92, 300, 494)
        Kit.Panel(page, 322, -92, 582, 494)
        page.list = Kit.List(page, { x = 22, y = -100, width = 280, rows = 17, height = 28, build = pickRow,
            draw = function(row, recipe)
                row.icon:SetTexture(recipe.icon or 134400)
                row.name:SetText(recipe.can > 0 and recipe.name or ("|cff888888" .. recipe.name .. "|r"))
                row.note:SetText(recipe.can > 0 and tostring(recipe.can) or "")
                row.pick:SetShown(page.picked == recipe.id)
            end,
            click = function(recipe)
                page.picked = recipe.id
                craft:Refresh()
            end })
        page.lists[1] = page.list
        page.empty = text(page, 13, MUTED, "CENTER")
        page.empty:SetPoint("CENTER", page, "TOPLEFT", 162, -300)

        Kit.Heading(page, X, -136, 566, "Needs")
        page.name = text(page, 18, Kit.GOLD_TEXT)
        page.name:SetPoint("TOPLEFT", X, -102)
        page.reagents = Kit.List(page, { x = X, y = -164, width = 560, rows = 8, height = 30, build = pickRow,
            draw = function(row, item)
                row.pick:Hide()
                row.icon:SetTexture(item.icon or 134400)
                row.name:SetText(item.name)
                row.note:SetText((item.have >= item.need and "|cff73d973" or "|cffd96a5a") .. item.have .. " / " ..
                    item.need .. "|r")
            end,
            click = function() end,
            enter = function(row, item)
                GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
                if pcall(GameTooltip.SetItemByID, GameTooltip, item.id) then GameTooltip:Show() end
            end })

        local function button(x, width, label, act)
            local b = Kit.Button(page, label, width, act)
            b:SetPoint("TOPLEFT", x, -542)
            return b
        end
        page.one = button(X, 130, "Create", function()
            if page.picked then C_TradeSkillUI.CraftRecipe(page.picked, 1) end
        end)
        page.all = button(X + 138, 160, "Create all", function()
            if page.picked and page.most > 0 then C_TradeSkillUI.CraftRecipe(page.picked, page.most) end
        end)
        button(X + 390, 176, "Game window", function()
            if not gameProfessions then return end
            if InCombatLockdown() then return Kit.Say(ERR_NOT_IN_COMBAT or "Not in combat.") end
            useGameProfessions = true
            leave(craft) -- the profession stays open for the game's window
            pcall(gameProfessions)
            useGameProfessions = nil
        end)

        -- filter GET_ITEM_INFO_RECEIVED so unrelated item lookups don't redraw the whole recipe list
        local itemInfo = CreateFrame("Frame", nil, page)
        itemInfo:RegisterEvent("GET_ITEM_INFO_RECEIVED")
        itemInfo:SetScript("OnEvent", function(_, _, itemID)
            if craft and craft:IsShown() and not UI.Secret(itemID) and itemID
                and page.reagentIDs and page.reagentIDs[itemID] then
                craft:Refresh()
            end
        end)
    end,
    refresh = function(page)
        local items, chosen = {}, nil
        for _, id in ipairs(C_TradeSkillUI.GetFilteredRecipeIDs() or {}) do
            local info = C_TradeSkillUI.GetRecipeInfo(id)
            if info and info.learned then
                local name = safeStr(info.name, "?")
                local can = safeNum(info.numAvailable, 0)
                local recipe = { id = id, name = name, icon = info.icon, can = can }
                items[#items + 1] = recipe
                if id == page.picked then chosen = recipe end
            end
        end
        table.sort(items, function(a, b)
            if (a.can > 0) ~= (b.can > 0) then return a.can > 0 end
            return a.name < b.name
        end)
        chosen = chosen or items[1]
        page.picked, page.most = chosen and chosen.id, chosen and chosen.can or 0
        page.list:Set(items)
        page.empty:SetText(#items == 0 and "No recipes learned yet." or "")
        page.name:SetText(chosen and chosen.name or "")
        local reagents, ids = {}, {}
        if chosen then reagents, ids = needed(chosen.id) end
        page.reagentIDs = ids
        page.reagents:Set(reagents)
        page.one:SetShown(page.most > 0)
        page.all:SetShown(page.most > 1)
        if page.most > 1 then page.all:SetText("Create all (" .. page.most .. ")") end
    end,
    hidden = function()
        if not craft._closing then C_TradeSkillUI.CloseTradeSkill() end
    end,
}

---------------------------------------------------------------------------
-- The hunter's stable
---------------------------------------------------------------------------
local function slots() return Constants and Constants.PetConsts and Constants.PetConsts.NUM_PET_SLOTS_HUNTER or 3 end

Popup.Dialogs.MONRAUI_STABLE_SLOT = {
    text = "Buy a stable slot for %s?", button1 = YES or "Yes", button2 = NO or "No",
    OnAccept = function() C_StableInfo.BuyStableSlot() end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

local pets = {
    key = "pets", label = "Pets", events = { "PET_STABLE_UPDATE", "UNIT_PET", "PLAYER_MONEY" },
    prompts = { { key = "A", label = "Select" }, { key = "B", label = "Close" } },
    build = function(page)
        Kit.Panel(page, 14, -92, 300, 494)
        local model = CreateFrame("PlayerModel", nil, page)
        model:SetPoint("TOPLEFT", 330, -96)
        model:SetSize(566, 440)
        page.model = model
        page.list = Kit.List(page, { x = 22, y = -100, width = 280, rows = 8, height = 34, build = pickRow,
            draw = function(row, slot)
                row.icon:SetShown(slot.pet ~= nil)
                if slot.pet then row.icon:SetTexture(slot.pet.icon) end
                local petName = slot.pet and safeStr(slot.pet.name, "?")
                row.name:SetText(petName or ("|cff666666" .. slot.empty .. "|r"))
                row.note:SetText(slot.pet and ("level " .. safeNum(slot.pet.level, 0)) or "")
                row.pick:SetShown(page.picked == slot.index)
            end,
            click = function(slot)
                page.picked = slot.index
                stable:Refresh()
            end })
        page.lists[1] = page.list
        local function button(x, label, act)
            local b = Kit.Button(page, label, 180, act)
            b:SetPoint("TOPLEFT", x, -546)
            return b
        end
        page.take = button(330, "Take with you", function()
            if page.picked then C_StableInfo.SetPetSlot(page.picked, 1) end
        end)
        page.keep = button(330, "Leave in stable", function()
            if page.free then C_StableInfo.SetPetSlot(1, page.free) else Kit.Say("No free stable slot.") end
        end)
        page.buy = button(716, "Buy a slot", function()
            Popup.Show("MONRAUI_STABLE_SLOT", Kit.Coins(safeNum(C_StableInfo.GetNextStableSlotCost(), 0)))
        end)
    end,
    refresh = function(page)
        local items, owned = {}, safeNum(C_StableInfo.GetNumStableSlots(), 0)
        page.free = nil
        for i = 1, math.min(slots(), owned + 1) do
            local pet = C_StableInfo.GetStablePetInfo(i)
            items[#items + 1] = { index = i, pet = pet, empty = i == 1 and "no pet with you" or "empty slot" }
            if i > 1 and not pet then page.free = page.free or i end
        end
        page.picked = page.picked or 1
        page.list:Set(items)
        local pet = C_StableInfo.GetStablePetInfo(page.picked)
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

UI.Module("skinchar", function()
    if craft then return end
    craft = Kit.Window({ name = "MonraCraftFrame", pages = { recipes }, alone = true, title = function()
        local info = C_TradeSkillUI.GetBaseProfessionInfo and C_TradeSkillUI.GetBaseProfessionInfo()
        if not info then return "Professions", "" end
        local profName = safeStr(info.professionName, "Professions")
        local lvl = math.floor(safeNum(info.skillLevel, 0))
        local maxLvl = math.floor(safeNum(info.maxSkillLevel, 0))
        return profName ~= "" and profName or "Professions", ("Skill %d / %d"):format(lvl, maxLvl)
    end })
    stable = Kit.Window({ name = "MonraStableFrame", pages = { pets }, alone = true,
        title = function()
            local npc = safeStr(UnitName("npc"), "Stable")
            return npc ~= "" and npc or "Stable", ""
        end })

    if ShowProfessionsFrame and C_TradeSkillUI then
        local original = ShowProfessionsFrame
        gameProfessions = original
        -- ProfessionsFrame:Hide() triggers OnHide -> CloseTradeSkill, so pass through only when requested. Not in a
        -- fight: the game's function called from here would be blocked and blamed on us.
        ShowProfessionsFrame = function(...)
            if InCombatLockdown() then
                C_TradeSkillUI.CloseTradeSkill()
                return Kit.Say(ERR_NOT_IN_COMBAT or "Not in combat.")
            end
            if useGameProfessions then return original(...) end
            open(craft, "craft")
        end
    end
    local events = CreateFrame("Frame")
    for _, event in ipairs({ "TRADE_SKILL_CLOSE", "PET_STABLE_SHOW", "PET_STABLE_CLOSED" }) do
        pcall(events.RegisterEvent, events, event)
    end
    events:SetScript("OnEvent", function(_, event)
        if event == "PET_STABLE_SHOW" then open(stable, "pets")
        elseif event == "PET_STABLE_CLOSED" then leave(stable)
        else leave(craft) end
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
