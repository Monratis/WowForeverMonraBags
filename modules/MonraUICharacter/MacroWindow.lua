-- Our own macro window (with "New look: character windows"): account and character macros on the left, the picked
-- one's name and text on the right. Reached by the buttons under our windows; /macro still opens the game's.
-- our own question boxes (Monra - Libraries), never the game's StaticPopup: it taints the game's dialogs
local Popup = MonraPopup or { Dialogs = {}, Show = function()
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("Monra: please update Monra - Libraries.") end
end }
local UI = MonraUI.UI
local Kit = UI.Kit
local text, tex = Kit.Text, Kit.Tex
local GOLD, TEXT, MUTED = Kit.GOLD, Kit.TEXT, Kit.MUTED

local window
local ROWS, ROW_H = 17, 28
local X = 330
local ICON = 134400 -- the question mark: the game shows the picture of what the macro does

local function account() return MAX_ACCOUNT_MACROS or 120 end

local function inFight()
    if not InCombatLockdown() then return false end
    Kit.Say(ERR_NOT_IN_COMBAT or "Not in combat.")
    return true
end

local function field(page, x, y, width, height, multi)
    local holder = CreateFrame("Frame", nil, page)
    holder:SetPoint("TOPLEFT", x, y)
    holder:SetSize(width, height)
    local back = tex(holder, "BACKGROUND", 0, 0, 0, 0, 0.62)
    back:SetAllPoints()
    Kit.Lines(holder, GOLD[1], GOLD[2], GOLD[3], 0.35)
    local box = CreateFrame("EditBox", nil, holder)
    box:SetPoint("TOPLEFT", 8, -6)
    box:SetPoint("BOTTOMRIGHT", -8, 6)
    box:SetAutoFocus(false)
    box:SetMultiLine(multi and true or false)
    if multi and box.SetJustifyV then box:SetJustifyV("TOP") end
    box:SetFont(STANDARD_TEXT_FONT, 13, "")
    box:SetTextColor(TEXT[1], TEXT[2], TEXT[3])
    box:SetScript("OnEscapePressed", box.ClearFocus)
    return box
end

-- The game keeps macros in the order of their names: when one is made, renamed or deleted (here, in the game's
-- window or by another addon) the numbers of the others move. The number the shown macro has now; nil when it is gone.
local function current(page)
    local held = page.held
    if not held or not page.picked then return page.picked end
    local name, _, body = GetMacroInfo(page.picked)
    if name == held.name and body == held.body then return page.picked end
    local shared, mine = GetNumMacros()
    local first, last = 1, shared or 0
    if page.picked > account() then first, last = account() + 1, account() + (mine or 0) end
    local named, count
    for i = first, last do
        local other, _, text_ = GetMacroInfo(i)
        if other == held.name then
            if text_ == held.body then return i end
            named, count = i, (count or 0) + 1
        end
    end
    -- its text was changed elsewhere: still the same macro, when no other has that name
    return count == 1 and named or nil
end

local function save(page)
    if not page.picked or inFight() then return end
    local i = current(page)
    if not i then return Kit.Say("That macro is no longer there: nothing was saved.") end
    local name = page.name:GetText()
    if name == "" then name = "Macro" end
    local _, icon = GetMacroInfo(i)
    page.held = nil
    page.picked = EditMacro(i, name, icon or ICON, page.text:GetText()) or i
    page.loaded = nil
end

local function create(page, own)
    if inFight() then return end
    local shared, mine = GetNumMacros()
    shared, mine = shared or 0, mine or 0
    local full
    if own then full = mine >= (MAX_CHARACTER_MACROS or 30) else full = shared >= account() end
    if full then return Kit.Say("No room for another macro.") end
    page.picked = CreateMacro("New macro", ICON, "", own and 1 or nil)
    page.loaded = nil
end

Popup.Dialogs.MONRAUI_DELETE_MACRO = {
    text = "Delete the macro %s?", button1 = YES or "Yes", button2 = NO or "No",
    OnAccept = function(_, data)
        if InCombatLockdown() or not data or not data.index then return end
        local curName = GetMacroInfo(data.index)
        if curName ~= data.name or select(3, GetMacroInfo(data.index)) ~= data.body then return end
        DeleteMacro(data.index)
        data.page.picked, data.page.loaded = nil, nil
        data.page.window:Refresh()
    end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

local macros = {
    key = "macros", label = "Macros", events = { "UPDATE_MACROS" },
    prompts = { { key = "A", label = "Select" }, { key = "X", label = "Pick up" }, { key = "B", label = "Close" } },
    build = function(page)
        Kit.Panel(page, 14, -92, 300, 494)
        Kit.Panel(page, 322, -92, 582, 494)
        page.list = Kit.List(page, { x = 22, y = -100, width = 280, rows = ROWS, height = ROW_H,
            build = function(row)
                row.pick = tex(row, "BACKGROUND", 1, GOLD[1], GOLD[2], GOLD[3], 0.2)
                row.pick:SetAllPoints()
                row.icon = tex(row, "ARTWORK", 0)
                row.icon:SetSize(22, 22)
                row.icon:SetPoint("LEFT", 6, 0)
                row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
                row.name = text(row, 12, TEXT)
                row.name:SetPoint("LEFT", 36, 0)
                row.name:SetWidth(170)
                row.who = text(row, 10, MUTED, "RIGHT")
                row.who:SetPoint("RIGHT", -8, 0)
                row:RegisterForDrag("LeftButton")
                row:SetScript("OnDragStart", function(self)
                    if self.item and not inFight() then PickupMacro(self.item.index) end
                end)
            end,
            draw = function(row, macro)
                row.icon:SetTexture(macro.icon)
                row.name:SetText(macro.name)
                row.who:SetText(macro.index > account() and "character" or "account")
                row.pick:SetShown(page.picked == macro.index)
            end,
            click = function(macro)
                page.picked, page.loaded = macro.index, nil
                window:Refresh()
            end })
        page.lists[1] = page.list
        page.empty = text(page, 13, MUTED, "CENTER")
        page.empty:SetPoint("CENTER", page, "TOPLEFT", 162, -260)

        Kit.Heading(page, X, -100, 566, "Name")
        page.name = field(page, X, -128, 566, 30)
        page.name:SetMaxLetters(16)
        Kit.Heading(page, X, -172, 566, "Text")
        page.text = field(page, X, -200, 566, 300, true)
        page.text:SetMaxLetters(255)
        page.count = text(page, 11, MUTED, "RIGHT")
        page.count:SetPoint("TOPRIGHT", page, "TOPLEFT", X + 566, -506)
        page.text:SetScript("OnTextChanged", function(self) page.count:SetText(#self:GetText() .. " / 255") end)

        local function button(i, label, act)
            local b = Kit.Button(page, label, 108, function() act() window:Refresh() end)
            b:SetPoint("TOPLEFT", X + (i - 1) * 114, -542)
            return b
        end
        page.save = button(1, "Save", function() save(page) end)
        page.take = button(2, "Pick up", function()
            local i = current(page)
            if i and not inFight() then PickupMacro(i) end
        end)
        page.drop = button(3, "Delete", function()
            local i = current(page)
            if i and not inFight() then
                local name, _, body = GetMacroInfo(i)
                if not name then return end
                local popup = Popup.Show("MONRAUI_DELETE_MACRO", name)
                if popup then
                    popup.data = { index = i, name = name, body = body, page = page }
                end
            end
        end)
        button(4, "New (account)", function() create(page) end)
        button(5, "New (character)", function() create(page, true) end)
    end,
    refresh = function(page)
        local items, chosen = {}, nil
        if page.loaded then -- the shown macro may have another number now: it is followed, its typed text kept
            page.picked = current(page)
            page.loaded = page.picked
        end
        local shared, mine = GetNumMacros()
        local function add(i)
            local name, icon, body = GetMacroInfo(i)
            if name then
                local macro = { index = i, name = name, icon = icon, body = body }
                items[#items + 1] = macro
                if i == page.picked then chosen = macro end
            end
        end
        for i = 1, shared or 0 do add(i) end
        for i = 1, mine or 0 do add(account() + i) end
        chosen = chosen or items[1]
        page.picked = chosen and chosen.index
        page.list:Set(items)
        page.empty:SetText(#items == 0 and "No macros yet." or "")
        -- only when another macro is picked: typing is not overwritten by a refresh
        if page.loaded ~= page.picked then
            page.loaded = page.picked
            page.held = chosen and { name = chosen.name, body = chosen.body }
            page.name:SetText(chosen and chosen.name or "")
            page.text:SetText(chosen and chosen.body or "")
        end
        page.save:SetShown(chosen ~= nil)
        page.take:SetShown(chosen ~= nil)
        page.drop:SetShown(chosen ~= nil)
    end,
    onX = function(_, widget)
        if widget.item and not inFight() then PickupMacro(widget.item.index) end
    end,
    hidden = function(page)
        page.name:ClearFocus()
        page.text:ClearFocus()
        page.loaded = nil
    end,
}

local function title() return "Macros", "Save, then pick up and drop onto your action bar" end

UI.Module("skinchar", function()
    if window then return end
    window = Kit.Window({ name = "MonraMacroFrame", pages = { macros }, title = title })
end)
