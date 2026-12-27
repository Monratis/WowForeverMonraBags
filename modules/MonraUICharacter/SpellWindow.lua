-- Our own spellbook (with "New look: character windows"): the schools on the left, their spells on the right. Spells
-- are picked up here and dropped on the action bar; casting, talents and professions stay in the game's windows,
-- which the micro menu still opens. The spellbook key opens this one.
local UI = MonraUI.UI
local Kit = UI.Kit
local text, color, tex = Kit.Text, Kit.Color, Kit.Tex
local GOLD, TEXT, MUTED = Kit.GOLD, Kit.TEXT, Kit.MUTED

local window

local function bank() return Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0 end

local function lines()
    local out = {}
    for i = 1, C_SpellBook.GetNumSpellBookSkillLines() or 0 do
        local info = C_SpellBook.GetSpellBookSkillLineInfo(i)
        if info and not info.shouldHide and (info.numSpellBookItems or 0) > 0 and not info.offSpecID then
            info.id = info.skillLineID or info.name
            out[#out + 1] = info
        end
    end
    return out
end

-- the game marks what is learned later as its own item type
local function future(info)
    return Enum.SpellBookItemType and info.itemType == Enum.SpellBookItemType.FutureSpell
end

local function spells(line)
    local out = {}
    for slot = (line.itemIndexOffset or 0) + 1, (line.itemIndexOffset or 0) + line.numSpellBookItems do
        local info = C_SpellBook.GetSpellBookItemInfo(slot, bank())
        if info then
            info.slot = slot
            out[#out + 1] = info
        end
    end
    return out
end

local function underPad()
    return MonraGamepad and MonraGamepad.IsGamepadStyle() and UI.PadAssign.Available()
end

local function wantsHighest()
    return UI.SpellRanks ~= nil and UI.DB().spellHighestRank ~= false
end

-- The highest rank known of this spell, when the player wants that one mapped and it is not the one pointed at.
local function higher(info)
    if not wantsHighest() then return nil end
    local best = UI.SpellRanks.HighestKnown()[info.name]
    if best and best.spellID and best.spellID ~= info.spellID then return best end
end

local function pickUp(info)
    if info.isPassive or future(info) then return end
    if InCombatLockdown() then return Kit.Say(ERR_NOT_IN_COMBAT or "Not in combat.") end
    local best = higher(info)
    if best then
        C_Spell.PickupSpell(best.spellID)
    else
        C_SpellBook.PickupSpellBookItem(info.slot, bank())
    end
end

-- What the pad's panel calls it: the rank that will really be mapped.
local function mapped(info)
    local best = higher(info)
    local rank = best and best.subName or info.subName
    if rank and rank ~= "" then return info.name .. " (" .. rank .. ")" end
    return info.name
end

-- A click: the mouse carries the spell to the bar; a pad cannot, so it names the button instead.
local function take(info)
    if info.isPassive or future(info) then return end
    if not underPad() then return pickUp(info) end
    UI.PadAssign.Show(mapped(info), function() pickUp(info) end, info.iconID, window)
end

local book = {
    key = "spells", label = "Spells",
    events = { "SPELLS_CHANGED", "LEARNED_SPELL_IN_TAB", "PLAYER_LEVEL_UP" },
    prompts = { { key = "LT/RT", label = "Hold and press a button" },
        { key = "A", label = "Show the bar" }, { key = "B", label = "Close" } },
    build = function(page)
        Kit.Panel(page, 14, -92, 242, 494)
        Kit.Panel(page, 264, -92, 640, 494)
        page.head = Kit.Heading(page, 276, -100, 610, "")
        -- the trees those schools are learned in: the game's own window
        Kit.Button(page, "Talents", 220, function()
            if InCombatLockdown() then return Kit.Say(ERR_NOT_IN_COMBAT or "Not in combat.") end
            window:Hide()
            Kit.OpenTalents()
        end):SetPoint("TOPLEFT", 25, -548)
        page.arrange = Kit.Button(page, "Move gamepad icons", 180, function() UI.PadArrange.Show(window) end)
        -- under the schools, so the pad starts on the list and not on a switch
        page.arrange:SetPoint("TOPLEFT", 45, -516)
        page.highest = Kit.Button(page, "", 180, function()
            UI.DB().spellHighestRank = not wantsHighest()
            window:Refresh()
        end)
        page.highest:SetPoint("TOPLEFT", 45, -484)
        page.schools = Kit.List(page, { x = 22, y = -100, width = 220, rows = 10, height = 36,
            build = function(row)
                row.pick = Kit.Picked(row)
                row.icon = tex(row, "ARTWORK", 0)
                row.icon:SetSize(26, 26)
                row.icon:SetPoint("LEFT", 6, 0)
                row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
                row.name = text(row, 13, TEXT)
                row.name:SetPoint("LEFT", 40, 0)
                row.name:SetWidth(170)
            end,
            draw = function(row, line)
                row.icon:SetTexture(line.iconID)
                row.name:SetText(line.name)
                row.pick:SetShown(page.picked == line.id)
            end,
            click = function(line)
                page.picked = line.id
                page.spells.offset = 0
                window:Refresh()
            end })
        -- two columns of spells: one list of pairs
        page.spells = Kit.List(page, { x = 276, y = -130, width = 614, rows = 10, height = 45,
            build = function(row)
                row.band:Hide()
                row:EnableMouse(false)
                row.padSkip = true
                row.cells = {}
                for i = 1, 2 do
                    local cell = CreateFrame("Button", nil, row)
                    cell:SetSize(302, 40)
                    cell:SetPoint("LEFT", (i - 1) * 310, 0)
                    local rule = tex(cell, "BACKGROUND", 0, 1, 1, 1, 0.07)
                    rule:SetPoint("BOTTOMLEFT", 46, -2)
                    rule:SetPoint("BOTTOMRIGHT", -2, -2)
                    rule:SetHeight(1)
                    local hi = tex(cell, "HIGHLIGHT", 0, GOLD[1], GOLD[2], GOLD[3], 0.16)
                    hi:SetAllPoints()
                    cell.icon = tex(cell, "ARTWORK", 0)
                    cell.icon:SetSize(34, 34)
                    cell.icon:SetPoint("LEFT", 3, 0)
                    cell.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
                    cell.name = text(cell, 13, TEXT)
                    cell.name:SetWidth(248)
                    cell.sub = text(cell, 11, MUTED)
                    cell.sub:SetPoint("BOTTOMLEFT", 46, 5)
                    cell.sub:SetWidth(248)
                    cell:RegisterForDrag("LeftButton")
                    cell:SetScript("OnClick", function(self)
                        if not self.spell then return end
                        local link = IsModifiedClick("CHATLINK") and C_SpellBook.GetSpellBookItemLink
                            and C_SpellBook.GetSpellBookItemLink(self.spell.slot, bank())
                        if link then ChatEdit_InsertLink(link) else take(self.spell) end
                    end)
                    cell:SetScript("OnDragStart", function(self) if self.spell then pickUp(self.spell) end end)
                    cell:SetScript("OnEnter", function(self)
                        if not self.spell then return end
                        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                        if GameTooltip.SetSpellBookItem then
                            if not pcall(GameTooltip.SetSpellBookItem, GameTooltip, self.spell.slot, bank()) then
                                GameTooltip:SetText(self.spell.name or "")
                            end
                        else
                            GameTooltip:SetText(self.spell.name or "")
                        end
                        GameTooltip:Show()
                    end)
                    cell:SetScript("OnLeave", GameTooltip_Hide)
                    row.cells[i] = cell
                end
            end,
            draw = function(row, pair)
                for i, cell in ipairs(row.cells) do
                    local info = pair[i]
                    cell.spell = info
                    cell:SetShown(info ~= nil)
                    if info then
                        cell.icon:SetTexture(info.iconID)
                        cell.icon:SetDesaturated(future(info) and true or false)
                        cell.name:SetText(info.name)
                        color(cell.name, future(info) and MUTED or TEXT)
                        local sub = info.subName or ""
                        if info.isPassive then sub = sub ~= "" and (sub .. " · passive") or "Passive" end
                        if future(info) then sub = "Not learned yet" end
                        cell.sub:SetText(sub)
                        -- a lone name sits in the middle of its row
                        cell.name:ClearAllPoints()
                        if sub == "" then cell.name:SetPoint("LEFT", 46, 0)
                        else cell.name:SetPoint("TOPLEFT", 46, -6) end
                    end
                end
            end })
        page.lists[1], page.lists[2] = page.schools, page.spells
        page.empty = text(page, 13, MUTED, "CENTER")
        page.empty:SetPoint("CENTER", page, "TOPLEFT", 584, -300)
    end,
    onPage = function(page, dir) page.spells:Scroll(dir * 5) end,
    refresh = function(page)
        page.arrange:SetShown(underPad() and true or false)
        page.highest:SetShown(UI.SpellRanks ~= nil)
        page.highest:SetText("Highest rank: " .. (wantsHighest() and "on" or "off"))
        local schools = lines()
        local chosen
        for _, line in ipairs(schools) do
            if line.id == page.picked then chosen = line end
        end
        chosen = chosen or schools[2] or schools[1]
        page.picked = chosen and chosen.id
        page.schools:Set(schools)
        local pairs_ = {}
        for i, info in ipairs(chosen and spells(chosen) or {}) do
            if i % 2 == 1 then pairs_[#pairs_ + 1] = { info } else pairs_[#pairs_][2] = info end
        end
        page.spells:Set(pairs_)
        page.head:SetText(chosen and chosen.name or "")
        page.empty:SetText(#pairs_ == 0 and "No spells here." or "")
    end,
}

local function title() return "Spellbook", "Click or drag a spell onto your action bar" end

UI.Module("skinchar", function()
    if window then return end
    window = Kit.Window({ name = "MonraSpellFrame", pages = { book }, title = title })
    UI.spellWindow = window
    UI.PadAssign.Attach(window, function()
        local cell = window.marked
        local spell = cell and cell:IsVisible() and cell.spell
        if spell and not spell.isPassive and not future(spell) then
            return mapped(spell), function() pickUp(spell) end, spell.iconID
        end
    end)
    Kit.Keys({ { "TOGGLESPELLBOOK", "MonraSpellToggle", function() window:Toggle("spells") end } })
    -- the micro menu asks the game for its spellbook: ours takes its place; talents stay the game's
    local function takeOver()
        local theirs = PlayerSpellsFrame
        if not (theirs and theirs:IsShown()) then return end
        if not theirs:IsFrameTabActive(PlayerSpellsUtil.FrameTabs.SpellBook) then return end
        if Kit.Dismiss(theirs) then window:Toggle("spells") end
    end
    Kit.Cover("SpellbookMicroButton", function() window:Toggle("spells") end)
    if PlayerSpellsUtil then
        for _, name in ipairs({ "TogglePlayerSpellsFrame", "ToggleSpellBookFrame" }) do
            if PlayerSpellsUtil[name] then hooksecurefunc(PlayerSpellsUtil, name, takeOver) end
        end
    end
end)
