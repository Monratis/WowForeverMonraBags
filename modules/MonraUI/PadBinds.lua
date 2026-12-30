-- Every button of the pad on one screen: pick the layer, pick the button, pick what it does. The game's four
-- layers (no trigger, LT, RT, both) take spells, items and macros; our LB / RB layers take game actions too.
local F = MonraUI
local UI = F.UI
local Binds = {}
UI.PadBinds = Binds

local KEYS = { "PADDLEFT", "PADDUP", "PADDRIGHT", "PADDDOWN", "PAD3", "PAD4", "PAD2", "PAD1" }
local PLACE = { { -1, 0 }, { 0, 1 }, { 1, 0 }, { 0, -1 } }
local LAYERS = {
    { id = "none", base = 0, keys = {}, label = "No trigger" },
    { id = "lt", base = 8, keys = { "PADLTRIGGER" } },
    { id = "rt", base = 16, keys = { "PADRTRIGGER" } },
    { id = "ltrt", base = 24, keys = { "PADLTRIGGER", "PADRTRIGGER" } },
    { id = "lb", layer = "L", keys = { "PADLSHOULDER" }, side = "L" },
    { id = "rb", layer = "R", keys = { "PADRSHOULDER" }, side = "R" },
    { id = "lbrb", layer = "B", keys = { "PADLSHOULDER", "PADRSHOULDER" } },
}
Binds.LAYERS = LAYERS
local SOURCES = { { "spell", "Spells" }, { "item", "Items" }, { "macro", "Macros" }, { "command", "Actions" } }
local SLOT = 62
local ROWS = 12

local window
local at, picked, source = 1, 1, "spell"

local function glyph(key, size)
    if MonraGamepad and MonraGamepad.ButtonGlyph then return (MonraGamepad.ButtonGlyph(key, size)) end
    return key
end

local function layerName(layer)
    if layer.label then return layer.label end
    local names = {}
    for _, key in ipairs(layer.keys) do names[#names + 1] = glyph(key, 24) end
    return table.concat(names, " + ")
end

local function page()
    return UI.PadAssign.CurrentPage()
end

local function itemIcon(id)
    return (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or 134400
end

-- What is on button i of a layer: its picture and, when it can be told, its name.
function Binds.Read(layer, i)
    if layer.layer then
        local entry = UI.PadLayers.Get(layer.layer, i)
        if entry then return UI.PadLayers.Icon(entry), entry.name end
        return nil
    end
    local id = layer.base + i
    if UI.PadAssign.IsBare(id) then
        local entry = UI.PadAssign.GetBare(id)
        if entry then return UI.PadAssign.BareIcon(id), entry.name end
        return nil
    end
    local slot = UI.PadAssign.LiveSlot(page(), id)
    if not (slot and HasAction(slot)) then return nil end
    local kind, actionID = nil, nil
    if GetActionInfo then kind, actionID = GetActionInfo(slot) end
    local name
    if kind == "spell" and actionID and C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(actionID)
        name = info and info.name
    elseif kind == "item" and actionID and C_Item and C_Item.GetItemNameByID then
        name = C_Item.GetItemNameByID(actionID)
    elseif kind == "macro" and GetActionText then
        name = GetActionText(slot)
    end
    return GetActionTexture(slot), name
end

-- entry = nil takes away. Returns false and why when the game or the layer does not take it.
function Binds.Put(layer, i, entry)
    if InCombatLockdown() then return false, "Not in combat." end
    if layer.layer then
        return UI.PadLayers.Set(layer.layer, i, entry)
    end
    if entry and entry.kind == "command" then
        return false, "Game actions go on the LB and RB layers only."
    end
    local id = layer.base + i
    if UI.PadAssign.IsBare(id) then
        return UI.PadAssign.SetBare(id, entry)
    end
    local slot = UI.PadAssign.LiveSlot(page(), id)
    if not slot then return false, "The game has no slot there." end
    ClearCursor()
    if entry then
        UI.PadAssign.PickUpEntry(entry)
        if not GetCursorInfo() then return false, "The game would not pick that up." end
        PlaceAction(slot)
    elseif HasAction(slot) then
        PickupAction(slot)
    end
    -- what was there before is now on the cursor
    ClearCursor()
    return true
end

local function spellSources(out)
    local book = C_SpellBook
    if not (book and book.GetNumSpellBookSkillLines) then return end
    local bank = Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
    local future = Enum.SpellBookItemType and Enum.SpellBookItemType.FutureSpell
    local seen = {}
    for line = 1, book.GetNumSpellBookSkillLines() or 0 do
        local info = book.GetSpellBookSkillLineInfo(line)
        if info and not info.shouldHide and not info.offSpecID then
            for slot = (info.itemIndexOffset or 0) + 1, (info.itemIndexOffset or 0) + (info.numSpellBookItems or 0) do
                local spell = book.GetSpellBookItemInfo(slot, bank)
                local id = spell and spell.spellID
                if id and spell.name and not spell.isPassive and not (future and spell.itemType == future)
                    and not seen[id] then
                    seen[id] = true
                    local rank = spell.subName and spell.subName ~= "" and (" (" .. spell.subName .. ")") or ""
                    out[#out + 1] = { kind = "spell", id = id, name = spell.name, label = spell.name .. rank,
                        icon = spell.iconID }
                end
            end
        end
    end
end

-- things in the bags that do something when used
local function itemSources(out)
    local seen = {}
    if not (C_Container and C_Container.GetContainerNumSlots) then return end
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local id = C_Container.GetContainerItemID(bag, slot)
            if type(id) ~= "nil" and not UI.Secret(id) and not seen[id] and C_Item.GetItemSpell(id) then
                seen[id] = true
                local name = C_Item.GetItemNameByID(id) or tostring(id)
                out[#out + 1] = { kind = "item", id = id, name = name, label = name, icon = itemIcon(id) }
            end
        end
    end
end

local function macroSources(out)
    if not (GetNumMacros and GetMacroInfo) then return end
    local account, character = GetNumMacros()
    local first = (MAX_ACCOUNT_MACROS or 120) + 1
    for _, range in ipairs({ { 1, account or 0 }, { first, first + (character or 0) - 1 } }) do
        for i = range[1], range[2] do
            local name, icon = GetMacroInfo(i)
            if name then out[#out + 1] = { kind = "macro", id = name, name = name, label = name, icon = icon } end
        end
    end
end

local function commandSources(out)
    for _, command in ipairs(UI.PadLayers.COMMANDS) do
        local name = _G["BINDING_NAME_" .. command[1]] or command[2]
        out[#out + 1] = { kind = "command", id = command[1], name = name, label = name, icon = command[3] }
    end
end

local READERS = { spell = spellSources, item = itemSources, macro = macroSources, command = commandSources }

function Binds.Sources(kind)
    local out = {}
    READERS[kind](out)
    return out
end

local function paint(view)
    local Kit = UI.Kit
    local layer = LAYERS[at]
    for i, chip in ipairs(view.chips) do
        chip.text:SetText(layerName(LAYERS[i]))
        chip.on:SetShown(i == at)
    end
    for i, cell in ipairs(view.cells) do
        local icon = Binds.Read(layer, i)
        cell.icon:SetTexture(icon)
        cell.glyph:SetText(glyph(KEYS[i], icon and 24 or 34))
        cell.glyph:ClearAllPoints()
        if icon then cell.glyph:SetPoint("BOTTOMRIGHT", 8, -8) else cell.glyph:SetPoint("CENTER") end
        cell.picked:SetShown(i == picked)
    end
    local _, name = Binds.Read(layer, picked)
    local icon = Binds.Read(layer, picked)
    view.status:SetText(glyph(KEYS[picked], 22) .. "  " .. (name or (icon and "Something of the game's") or "Empty"))
    if layer.side then
        local on = UI.PadLayers.On(layer.side)
        view.switch:SetText((on and "Layer is on - turn off" or "Turn this layer on"))
        view.note:SetText("While it is on, holding " .. glyph(layer.keys[1], 20)
            .. " no longer targets.")
    elseif layer.layer then
        view.note:SetText("Works when both shoulders are turned on and held together.")
    elseif layer.base == 0 then
        view.note:SetText("X / Y / B / A alone act in a fight or with a hostile target, else as the game has them.")
    else
        view.note:SetText(("The game's own slots, page %d."):format(page()))
    end
    view.switch:SetShown(layer.side ~= nil)
    for i, tab in ipairs(view.sources) do tab.on:SetShown(SOURCES[i][1] == source) end
    local rows = Binds.Sources(source)
    view.empty:SetShown(#rows == 0)
    view.list:Set(rows)
    Kit.Color(view.status, Kit.GOLD_TEXT)
end

local function refresh()
    if window then window:Refresh() end
end

local function say(ok, why)
    if not ok and why then UI.Say(why) end
end

local function turnLayer(view, dir)
    at = (at - 1 + dir) % #LAYERS + 1
    view.list.offset = 0
    paint(view)
end

local function chip(Kit, view, parent, label, width, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, 30)
    b.on = Kit.Picked(b)
    b.on:SetShown(false)
    local hover = Kit.Tex(b, "HIGHLIGHT", 0, 1, 0.85, 0.45, 0.14)
    hover:SetAllPoints()
    Kit.Lines(b, 0.89, 0.75, 0.47, 0.25)
    b.text = Kit.Text(b, 13, Kit.TEXT, "CENTER")
    b.text:SetPoint("CENTER")
    b.text:SetText(label)
    b:SetScript("OnClick", function() onClick(view) end)
    return b
end

local function build(view)
    local Kit = UI.Kit
    view.chips = {}
    for i = 1, #LAYERS do
        local b = chip(Kit, view, view, "", 122, function()
            at = i
            view.list.offset = 0
            paint(view)
        end)
        b:SetPoint("TOPLEFT", 20 + (i - 1) * 126, -86)
        view.chips[i] = b
    end

    view.cells = {}
    for i = 1, 8 do
        local cell = CreateFrame("Button", nil, view)
        cell:SetSize(SLOT, SLOT)
        local back = Kit.Tex(cell, "BACKGROUND", 0, 0.02, 0.025, 0.04, 0.85)
        back:SetAllPoints()
        Kit.Lines(cell, 0.89, 0.75, 0.47, 0.35)
        cell.picked = Kit.Tex(cell, "BORDER", 0, 1, 0.85, 0.45, 0.45)
        cell.picked:SetPoint("TOPLEFT", -4, 4)
        cell.picked:SetPoint("BOTTOMRIGHT", 4, -4)
        cell.icon = cell:CreateTexture(nil, "ARTWORK")
        cell.icon:SetPoint("TOPLEFT", 3, -3)
        cell.icon:SetPoint("BOTTOMRIGHT", -3, 3)
        cell.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        cell.glyph = UI.Font(cell, 14, "CENTER")
        local hover = Kit.Tex(cell, "HIGHLIGHT", 0, 1, 0.85, 0.45, 0.25)
        hover:SetAllPoints()
        cell.place = i
        cell:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        cell:SetScript("OnClick", function(_, button)
            picked = i
            if button == "RightButton" then say(Binds.Put(LAYERS[at], i, nil)) end
            paint(view)
        end)
        local side, place = i <= 4 and -1 or 1, PLACE[(i - 1) % 4 + 1]
        cell:SetPoint("CENTER", view, "TOPLEFT", 280 + side * 136 + place[1] * (SLOT + 4),
            -250 + place[2] * (SLOT + 4))
        view.cells[i] = cell
    end
    view.cells[8].padStart = true

    view.status = Kit.Text(view, 17, Kit.GOLD_TEXT, "CENTER")
    view.status:SetPoint("TOP", view, "TOPLEFT", 280, -370)
    view.switch = Kit.Button(view, "", 240, function()
        local layer = LAYERS[at]
        if InCombatLockdown() then return UI.Say("Not in combat.") end
        UI.PadLayers.SetOn(layer.side, not UI.PadLayers.On(layer.side))
        paint(view)
    end)
    view.switch:SetPoint("TOP", view, "TOPLEFT", 280, -402)
    view.note = Kit.Paragraph(view, 12, 500)
    view.note:SetPoint("TOP", view, "TOPLEFT", 280, -440)
    view.note:SetJustifyH("CENTER")

    view.sources = {}
    for i, entry in ipairs(SOURCES) do
        local b = chip(Kit, view, view, entry[2], 82, function()
            source = entry[1]
            view.list.offset = 0
            paint(view)
        end)
        b:SetPoint("TOPLEFT", 560 + (i - 1) * 85, -126)
        view.sources[i] = b
    end
    view.list = Kit.List(view, {
        x = 560, y = -164, width = 334, rows = ROWS, height = 31,
        build = function(row)
            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetSize(24, 24)
            row.icon:SetPoint("LEFT", 6, 0)
            row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            row.text = Kit.Text(row, 13, Kit.TEXT)
            row.text:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
            row.text:SetWidth(290)
        end,
        draw = function(row, item)
            row.icon:SetTexture(item.icon)
            row.text:SetText(item.label)
        end,
        click = function(item)
            say(Binds.Put(LAYERS[at], picked, { kind = item.kind, id = item.id, name = item.name, icon = item.icon }))
            paint(view)
        end,
    })
    view.lists[#view.lists + 1] = view.list
    view.empty = Kit.Text(view, 13, Kit.MUTED, "CENTER")
    view.empty:SetPoint("TOP", view, "TOPLEFT", 727, -200)
    view.empty:SetText("Nothing here.")
    view.hint = Kit.Text(view, 12, Kit.MUTED, "CENTER")
    view.hint:SetPoint("BOTTOM", view, "BOTTOMLEFT", 280, 22)
    view.hint:SetText("Pick a button, then what it does. Right-click a button to empty it.")
end

local function create()
    window = UI.Kit.Window({
        name = "MonraPadBindsFrame",
        title = function() return "Controller bindings", "Every button, every layer" end,
        pages = { {
            key = "binds", label = "Bindings",
            build = build, refresh = paint,
            events = { "ACTIONBAR_SLOT_CHANGED", "UPDATE_MACROS", "SPELLS_CHANGED", "BAG_UPDATE_DELAYED" },
            onTab = turnLayer,
            onX = function(view, widget)
                if not widget.place then return end
                picked = widget.place
                say(Binds.Put(LAYERS[at], picked, nil))
                paint(view)
            end,
            prompts = { { key = "A", label = "Select" }, { key = "X", label = "Empty" },
                { key = "LB", label = "Layer" }, { key = "RB", label = "Layer" }, { key = "B", label = "Close" } },
        } },
    })
    window:RegisterEvent("PLAYER_REGEN_DISABLED")
    window:HookScript("OnEvent", function(self, event)
        if event == "PLAYER_REGEN_DISABLED" then self:Hide() end
    end)
end

function Binds.Show()
    if InCombatLockdown() then return UI.Say("Not in combat.") end
    if not window then create() end
    window:Show()
    refresh()
end
