-- Our own macro window (with "New look: character windows"): account and character macros on the left, the picked
-- one's picture, name and text on the right. Reached by the buttons under our windows; /macro still opens the
-- game's. As in the game's window, what was typed is kept when another macro is picked or the window closes.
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
    box.monraField = true -- the pad keyboard may fill it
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
    page.held, page.dirty = nil, nil
    -- no picture named: the macro keeps its own (the question mark goes on showing what the macro does)
    page.picked = EditMacro(i, name, nil, page.text:GetText()) or i
    page.loaded = nil
end

-- macros cannot be changed in a fight: what was typed is held until it is over
local drafts, after = {}, nil

local function draftOf(held)
    for i, draft in ipairs(drafts) do
        if held and draft.held.name == held.name and draft.held.body == held.body then return draft, i end
    end
end

local function saveDrafts(self)
    self:UnregisterAllEvents()
    for _, draft in ipairs(drafts) do
        local i = current(draft)
        if i then
            local saved = EditMacro(i, draft.name, nil, draft.text) or i
            local page = draft.page
            -- the window may be showing it: it takes the saved one, what was typed since stays in the boxes
            if page.held and page.held.name == draft.held.name and page.held.body == draft.held.body then
                page.picked, page.held = saved, { name = draft.name, body = draft.text }
                if not page.dirty then page.loaded = nil end
            end
        else
            Kit.Say("The macro " .. draft.held.name .. " is gone: what was typed for it was not saved.")
        end
    end
    drafts = {}
    if window then window:Refresh() end
end

-- what was typed and not saved yet
local function keep(page)
    if not page.dirty then return end
    if not InCombatLockdown() then return save(page) end
    if not (page.picked and page.held) then return end
    local name = page.name:GetText()
    local _, at = draftOf(page.held)
    drafts[at or #drafts + 1] = { page = page, picked = page.picked, held = page.held,
        name = name ~= "" and name or "Macro", text = page.text:GetText() }
    page.dirty = nil
    if not after then
        after = CreateFrame("Frame")
        after:SetScript("OnEvent", saveDrafts)
    end
    after:RegisterEvent("PLAYER_REGEN_ENABLED")
    Kit.Say("The macro is saved when the fight ends.")
end

---------------------------------------------------------------------------
-- The pictures, over the macro's text
---------------------------------------------------------------------------
local COLUMNS, LINES, CELL = 13, 9, 42

local function pictures(page)
    local pane = CreateFrame("Frame", nil, page)
    pane:SetPoint("TOPLEFT", 322, -92)
    pane:SetSize(582, 494)
    pane:SetFrameLevel((page:GetFrameLevel() or 0) + 20)
    pane:EnableMouse(true)
    pane:EnableMouseWheel(true)
    pane:Hide()
    local back = tex(pane, "BACKGROUND", 0, 0.03, 0.035, 0.05, 0.99)
    back:SetAllPoints()
    Kit.Heading(pane, 8, -8, 566, "Choose a picture")
    UI.EscapeCloses(pane, function() pane:Hide() end)
    pane.first, pane.cells = 0, {}
    local function draw()
        local count = pane.icons and pane.icons:GetNumIcons() or 0
        local most = math.max(0, math.ceil(count / COLUMNS) - LINES)
        pane.first = math.max(0, math.min(most, pane.first))
        for i, cell in ipairs(pane.cells) do
            local at = pane.first * COLUMNS + i
            local icon = at <= count and pane.icons:GetIconByIndex(at)
            cell.value = icon
            cell:SetShown(icon and true or false)
            if icon then cell.icon:SetTexture(icon) end
        end
    end
    for i = 1, COLUMNS * LINES do
        local cell = CreateFrame("Button", nil, pane)
        cell:SetSize(CELL - 4, CELL - 4)
        cell:SetPoint("TOPLEFT", 18 + (i - 1) % COLUMNS * CELL, -38 - math.floor((i - 1) / COLUMNS) * CELL)
        cell.icon = tex(cell, "ARTWORK", 0)
        cell.icon:SetAllPoints()
        local hi = tex(cell, "HIGHLIGHT", 0, GOLD[1], GOLD[2], GOLD[3], 0.35)
        hi:SetAllPoints()
        cell:SetScript("OnClick", function(self)
            pane:Hide()
            if not self.value or inFight() then return end
            keep(page)
            local index = current(page)
            if not index then return end
            page.held = nil
            page.picked = EditMacro(index, nil, self.value, nil) or index
            page.loaded = nil
            page.window:Refresh()
        end)
        pane.cells[i] = cell
    end
    local function turn(by) pane.first = pane.first + by draw() end
    pane:SetScript("OnMouseWheel", function(_, delta) turn(-delta * 2) end)
    local y = -454
    Kit.Button(pane, "Previous", 120, function() turn(-LINES) end):SetPoint("TOPLEFT", 18, y)
    Kit.Button(pane, "Next", 120, function() turn(LINES) end):SetPoint("TOPLEFT", 144, y)
    Kit.Button(pane, "Cancel", 120, function() pane:Hide() end):SetPoint("TOPLEFT", 444, y)
    function pane:Open()
        if not self.icons and IconDataProviderMixin then
            self.icons = CreateAndInitFromMixin(IconDataProviderMixin, IconDataProviderExtraType.Spellbook)
        end
        self.first = 0
        self:Show()
        draw()
    end
    pane:SetScript("OnHide", function(self)
        if self.icons then self.icons:Release() end
        self.icons = nil
    end)
    return pane
end

local function create(page, own)
    if inFight() then return end
    keep(page)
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
                local before = page.picked
                if page.dirty then
                    keep(page)
                    -- the same one again: the list still shows what it was called before the save
                    if macro.index == before then
                        page.loaded = nil
                        return window:Refresh()
                    end
                end
                -- saving may have changed its number: it is found again by what it holds
                page.picked, page.held = macro.index, { name = macro.name, body = macro.body }
                page.picked = current(page) or macro.index
                page.loaded = nil
                page.pictures:Hide()
                window:Refresh()
            end })
        page.lists[1] = page.list
        page.empty = text(page, 13, MUTED, "CENTER")
        page.empty:SetPoint("CENTER", page, "TOPLEFT", 162, -260)

        Kit.Heading(page, X, -100, 566, "Picture and name")
        page.icon = CreateFrame("Button", nil, page)
        page.icon:SetSize(30, 30)
        page.icon:SetPoint("TOPLEFT", X, -128)
        page.icon.art = tex(page.icon, "ARTWORK", 0)
        page.icon.art:SetAllPoints()
        page.icon:SetScript("OnClick", function() page.pictures:Open() end)
        page.icon:SetScript("OnDragStart", function()
            local i = current(page)
            if i and not inFight() then keep(page) PickupMacro(current(page) or i) end
        end)
        page.icon:RegisterForDrag("LeftButton")
        page.name = field(page, X + 38, -128, 528, 30)
        page.name:SetMaxLetters(16)
        Kit.Heading(page, X, -172, 566, "Text")
        page.text = field(page, X, -200, 566, 300, true)
        page.text:SetMaxLetters(255)
        page.count = text(page, 11, MUTED, "RIGHT")
        page.count:SetPoint("TOPRIGHT", page, "TOPLEFT", X + 566, -506)
        page.text:SetScript("OnTextChanged", function(self, typed)
            page.count:SetText(#self:GetText() .. " / 255")
            if typed then page.dirty = true end
        end)
        page.name:SetScript("OnTextChanged", function(_, typed) if typed then page.dirty = true end end)
        -- a shift-click on a spell or an item writes it into the text, as in the game's window
        UI.macroText = page.text
        local function written(link)
            local box = page.text
            if not (link and box:IsVisible() and box:HasFocus()) then return end
            local item = link:find("item:", 1, true) and C_Item.GetItemInfo(link)
            local at = box:GetCursorPosition()
            if at == 0 or box:GetText():sub(at, at) == "\n" then
                local slash = item and (C_Item.GetItemSpell(link) and SLASH_USE1 or SLASH_EQUIP1) or SLASH_CAST1
                box:Insert(slash .. " " .. (item or link) .. "\n")
            else
                box:Insert(item or link)
            end
            page.dirty = true
        end
        -- the game calls it by its new name, older code (ours too) by the old one
        if ChatFrameUtil and ChatFrameUtil.InsertLink then hooksecurefunc(ChatFrameUtil, "InsertLink", written) end
        if ChatEdit_InsertLink then hooksecurefunc("ChatEdit_InsertLink", written) end
        page.pictures = pictures(page)

        local function button(i, label, act)
            local b = Kit.Button(page, label, 108, function() act() window:Refresh() end)
            b:SetPoint("TOPLEFT", X + (i - 1) * 114, -542)
            return b
        end
        page.save = button(1, "Save", function() save(page) end)
        page.take = button(2, "Pick up", function()
            keep(page)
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
        -- back to what is saved
        page.undo = Kit.Button(page, "Undo typing", 108, function()
            page.dirty, page.loaded = nil, nil
            window:Refresh()
        end)
        page.undo:SetPoint("TOPRIGHT", page, "TOPLEFT", X + 566, -170)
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
            page.dirty = nil
            local draft = draftOf(page.held) -- typed in this fight and still waiting to be saved
            page.name:SetText(draft and draft.name or chosen and chosen.name or "")
            page.text:SetText(draft and draft.text or chosen and chosen.body or "")
        end
        page.icon:SetShown(chosen ~= nil)
        if chosen then page.icon.art:SetTexture(chosen.icon) end
        page.undo:SetShown(chosen ~= nil)
        page.save:SetShown(chosen ~= nil)
        page.take:SetShown(chosen ~= nil)
        page.drop:SetShown(chosen ~= nil)
    end,
    onCancel = function(page)
        if not page.pictures:IsShown() then return false end
        page.pictures:Hide()
        return true
    end,
    onX = function(_, widget)
        if widget.item and not inFight() then PickupMacro(widget.item.index) end
    end,
    hidden = function(page)
        keep(page)
        page.dirty = nil
        page.pictures:Hide()
        page.name:ClearFocus()
        page.text:ClearFocus()
        page.loaded = nil
    end,
}

local function title() return "Macros", "Save, then pick up and drop onto your action bar" end

UI.Module("skinchar", function()
    if window then return end
    window = Kit.Window({ name = "MonraMacroFrame", pages = { macros }, title = title })
    -- a pad puts the macro it is on straight onto a button, as from the spellbook
    UI.PadAssign.Attach(window, function()
        local row = window.marked
        local macro = row and row:IsVisible() and row.item
        if macro and macro.index then
            return macro.name, function() PickupMacro(macro.index) end, macro.icon
        end
    end)
end)
