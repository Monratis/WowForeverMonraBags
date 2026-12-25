-- Our own spellbook (with "New look: character windows"): the schools on the left, their spells on the right. Spells
-- are picked up here and dropped on the action bar; casting, talents and professions stay in the game's windows,
-- which the micro menu still opens. The spellbook key opens this one.
local UI = MonraUI.UI
local Kit = UI.Kit
local text, color, tex = Kit.Text, Kit.Color, Kit.Tex
local GOLD, GOLD_TEXT, TEXT, MUTED = Kit.GOLD, Kit.GOLD_TEXT, Kit.TEXT, Kit.MUTED

local window

local function bank() return Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0 end

local function lines()
    local out = {}
    for i = 1, C_SpellBook.GetNumSpellBookSkillLines() or 0 do
        local info = C_SpellBook.GetSpellBookSkillLineInfo(i)
        if info and not info.shouldHide and (info.numSpellBookItems or 0) > 0 and not info.offSpecID then
            info.id = i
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

local function pickUp(info)
    if info.isPassive or future(info) then return end
    if InCombatLockdown() then return Kit.Say(ERR_NOT_IN_COMBAT or "Not in combat.") end
    C_SpellBook.PickupSpellBookItem(info.slot, bank())
end

local book = {
    key = "spells", label = "Spells",
    events = { "SPELLS_CHANGED", "LEARNED_SPELL_IN_TAB", "PLAYER_LEVEL_UP" },
    prompts = { { key = "A", label = "Pick up" }, { key = "B", label = "Close" } },
    build = function(page)
        Kit.Panel(page, 14, -92, 242, 494)
        Kit.Panel(page, 264, -92, 640, 494)
        page.schools = Kit.List(page, { x = 22, y = -100, width = 220, rows = 14, height = 34,
            build = function(row)
                row.pick = tex(row, "BACKGROUND", 1, GOLD[1], GOLD[2], GOLD[3], 0.2)
                row.pick:SetAllPoints()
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
        page.spells = Kit.List(page, { x = 276, y = -100, width = 614, rows = 11, height = 44,
            build = function(row)
                row.band:Hide()
                row:EnableMouse(false)
                row.padSkip = true
                row.cells = {}
                for i = 1, 2 do
                    local cell = CreateFrame("Button", nil, row)
                    cell:SetSize(302, 40)
                    cell:SetPoint("LEFT", (i - 1) * 310, 0)
                    local back = tex(cell, "BACKGROUND", 0, 1, 1, 1, 0.045)
                    back:SetAllPoints()
                    local hi = tex(cell, "HIGHLIGHT", 0, GOLD[1], GOLD[2], GOLD[3], 0.16)
                    hi:SetAllPoints()
                    cell.icon = tex(cell, "ARTWORK", 0)
                    cell.icon:SetSize(34, 34)
                    cell.icon:SetPoint("LEFT", 3, 0)
                    cell.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
                    cell.name = text(cell, 12, TEXT)
                    cell.name:SetPoint("TOPLEFT", 46, -7)
                    cell.name:SetWidth(248)
                    cell.sub = text(cell, 10, MUTED)
                    cell.sub:SetPoint("BOTTOMLEFT", 46, 7)
                    cell.sub:SetWidth(248)
                    cell:RegisterForDrag("LeftButton")
                    cell:SetScript("OnClick", function(self)
                        if not self.spell then return end
                        local link = IsModifiedClick("CHATLINK") and C_SpellBook.GetSpellBookItemLink
                            and C_SpellBook.GetSpellBookItemLink(self.spell.slot, bank())
                        if link then ChatEdit_InsertLink(link) else pickUp(self.spell) end
                    end)
                    cell:SetScript("OnDragStart", function(self) if self.spell then pickUp(self.spell) end end)
                    cell:SetScript("OnEnter", function(self)
                        if not self.spell then return end
                        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                        if GameTooltip.SetSpellBookItem then GameTooltip:SetSpellBookItem(self.spell.slot, bank())
                        else GameTooltip:SetText(self.spell.name) end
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
                    end
                end
            end })
        page.lists[1], page.lists[2] = page.schools, page.spells
        page.empty = text(page, 13, MUTED, "CENTER")
        page.empty:SetPoint("CENTER", page, "TOPLEFT", 584, -300)
    end,
    onPage = function(page, dir) page.spells:Scroll(dir * 5) end,
    refresh = function(page)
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
        page.empty:SetText(#pairs_ == 0 and "No spells here." or "")
    end,
}

local function title() return "Spellbook", "Click or drag a spell onto your action bar" end

UI.Module("skinchar", function()
    if window then return end
    window = Kit.Window({ name = "MonraSpellFrame", pages = { book }, title = title })
    UI.spellWindow = window
    Kit.Keys({ { "TOGGLESPELLBOOK", "MonraSpellToggle", function() window:Toggle("spells") end } })
end)
