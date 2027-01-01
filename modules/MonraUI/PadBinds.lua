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
    { id = "sticks", sticks = { "L3", "R3" }, keys = {}, label = "L3 / R3" },
    -- the second spell of a held face button
    { id = "hold", hold = true, keys = {}, label = "Hold" },
}
Binds.LAYERS = LAYERS
local SOURCES = { { "spell", "Spells" }, { "item", "Items" }, { "macro", "Macros" }, { "command", "Actions" } }
local SLOT = 62
local ROWS = 12
local PAGES = 3
local LINGER = 1.5 -- seconds the result stays on screen

local window
local at, picked, source = 1, 1, "spell"
-- the form whose set is on screen; nil follows the player
local shownForm
local asked = 0 -- when Reset was first pressed
-- the page of the game's bar on screen; nil follows the game
local shownPage
-- what a window of ours handed over to be put on a button, and whether it has been
local carry, placed
-- true while the screen is only up under a held trigger
local peeking = false
local turnNo = 0
-- the window this screen was opened from (the spellbook): put away while it is up, back after it closes
local hiddenOwner, hidingOwner, sourceOwner

local function inFight()
    if InCombatLockdown and InCombatLockdown() then return true end
    if UnitAffectingCombat then
        local ok, yes = pcall(UnitAffectingCombat, "player")
        return ok and yes and not (UI.Secret and UI.Secret(yes)) and true or false
    end
    return false
end

-- everything of ours a button of the pad can be changed by
local SAVED = { "padBare", "padHold", "padBareForm", "padForms", "padBareMode", "padLayers", "paddles", "mapButton", "toolsCombo",
    "viewMap", "padLayout", "padShape", "padButtons" }

local function formNow()
    local assign = UI.PadAssign
    local forms = assign.Forms and assign.Forms() or 0
    if forms == 0 then return nil end
    local form = shownForm
    if not form then
        -- a warrior is always in a stance: until this one has a set of its own, start on the shared one
        form = assign.Form()
        if select(2, UnitClass("player")) == "WARRIOR" and not assign.FormSet(form) then form = 0 end
    end
    return form <= forms and form or 0
end

local function formName(form)
    if not form or form == 0 then return select(2, UnitClass("player")) == "WARRIOR" and "All stances" or "No form" end
    local id = GetShapeshiftFormInfo and select(4, GetShapeshiftFormInfo(form))
    return id and C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id) or ("Form " .. form)
end

-- what is on a stick's click, as an entry of this screen
local function stickRead(slot)
    local P = UI.Paddles
    local action = P and P.Get(slot) or "none"
    if action == "none" then return nil end
    local value = P.Value(slot)
    if action == "spell" then
        return (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(value)) or 134400, value
    elseif action == "item" then
        local id = tonumber(value:match("%d+"))
        return id and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id) or 134400, value
    elseif action == "macro" or action == "bind" then
        return 134400, value
    end
    return 134400, P.Preset(action).label
end

local function stickPut(slot, entry)
    local P = UI.Paddles
    if not P then return false, "The controller module is off." end
    if not entry then return P.Set(slot, "none") end
    if entry.kind == "spell" then
        -- a lower rank has to be named, or the highest one is cast
        local rank = C_Spell and C_Spell.GetSpellSubtext and C_Spell.GetSpellSubtext(entry.id)
        if not UI.Secret(rank) and rank and rank:find("%d") then
            return P.Set(slot, "spell", entry.name .. "(" .. rank .. ")")
        end
        return P.Set(slot, "spell", entry.name)
    end
    if entry.kind == "item" then return P.Set(slot, "item", "item:" .. entry.id) end
    if entry.kind == "macro" then return P.Set(slot, "macro", entry.name) end
    return P.Set(slot, "bind", entry.id)
end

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
    return shownPage or UI.PadAssign.CurrentPage()
end

local function itemIcon(id)
    return (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or 134400
end

-- What is on button i of a layer: its picture and, when it can be told, its name.
function Binds.Read(layer, i)
    if layer.hold then
        local entry = UI.PadAssign.GetHold(i)
        if entry then return UI.PadAssign.EntryIcon(entry), entry.name end
        return nil
    end
    if layer.sticks then
        if not layer.sticks[i] then return nil end
        return stickRead(layer.sticks[i])
    end
    if layer.layer then
        local entry = UI.PadLayers.Get(layer.layer, i, formNow())
        if entry then return UI.PadLayers.Icon(entry), entry.name end
        return nil
    end
    local id = layer.base + i
    if UI.PadAssign.IsBare(id) then
        local entry = UI.PadAssign.GetBare(id, formNow())
        if entry then return UI.PadAssign.EntryIcon(entry), entry.name end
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

-- Only a Put that changed something ends the window in which Undo keeps the first backup.
local function done(ok, ...)
    if ok then UI.DB().padUndoFresh = nil end
    return ok, ...
end

-- entry = nil takes away. Returns false and why when the game or the layer does not take it.
function Binds.Put(layer, i, entry)
    if InCombatLockdown() then return false, "Not in combat." end
    local pickUp = entry and entry.pickUp
    if entry and entry.smart then
        local made, why = UI.SmartMacros.Ensure(entry.smart)
        if not made then return false, why end
    end
    if entry then
        -- only the game's own slots take what we cannot name, and nothing but the thing itself is saved
        if entry.kind == "cursor" and (layer.sticks or layer.layer or layer.hold or UI.PadAssign.IsBare(layer.base + i)) then
            return false, "Only the D-pad and trigger buttons take this one."
        end
        entry = { kind = entry.kind, id = entry.id, name = entry.name, icon = entry.icon }
    end
    if layer.hold then
        if not UI.PadAssign.IsBare(i) then return false end
        if entry and entry.kind == "command" then return false, "Game actions go on the LB and RB layers only." end
        return done(UI.PadAssign.SetHold(i, entry))
    end
    if layer.sticks then
        if not layer.sticks[i] then return false end
        return done(stickPut(layer.sticks[i], entry))
    end
    if layer.layer then
        return done(UI.PadLayers.Set(layer.layer, i, entry, formNow()))
    end
    if entry and entry.kind == "command" then
        return false, "Game actions go on the LB and RB layers only."
    end
    local id = layer.base + i
    if UI.PadAssign.IsBare(id) then
        return done(UI.PadAssign.SetBare(id, entry, formNow()))
    end
    local slot = UI.PadAssign.LiveSlot(page(), id)
    if not slot then return false, "The game has no slot there." end
    -- a game action slot cannot hold our macro: such an item goes on a button or a layer of ours
    if entry and entry.kind == "item" and UI.GroundItems and UI.GroundItems.Command(entry.id) then
        return false, "This item asks where to place it: put it on X / Y / B / A or an LB / RB layer."
    end
    ClearCursor()
    if entry then
        if pickUp then pickUp() else UI.PadAssign.PickUpEntry(entry) end
        if not GetCursorInfo() then return false, "The game would not pick that up." end
        PlaceAction(slot)
    elseif HasAction(slot) then
        PickupAction(slot)
    end
    -- what was there before is now on the cursor
    ClearCursor()
    return done(true)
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
    local Smart = UI.SmartMacros
    for _, entry in ipairs(Smart and Smart.Entries() or {}) do out[#out + 1] = entry end
    if not (GetNumMacros and GetMacroInfo) then return end
    local account, character = GetNumMacros()
    local first = (MAX_ACCOUNT_MACROS or 120) + 1
    for _, range in ipairs({ { 1, account or 0 }, { first, first + (character or 0) - 1 } }) do
        for i = range[1], range[2] do
            local name, icon = GetMacroInfo(i)
            if name and not (Smart and Smart.IsOurs(name)) then
                out[#out + 1] = { kind = "macro", id = name, name = name, label = name, icon = icon }
            end
        end
    end
end

local function commandSources(out)
    for _, command in ipairs(UI.PadLayers.COMMANDS) do
        local name = _G["BINDING_NAME_" .. command[1]] or command[2]
        out[#out + 1] = { kind = "command", id = command[1], name = name, label = name, icon = command[3] }
    end
end

-- Which of the player's spells a form can cast, by what the game itself says of each spell.
local tips = {} -- spell id -> its tooltip lines
-- druid forms that cannot cast what costs mana: bear, dire bear, cat, travel, aquatic
local NO_MANA = { [5487] = true, [9634] = true, [768] = true, [783] = true, [1066] = true }

local function tipLines(id)
    if tips[id] then return tips[id] end
    local data = C_TooltipInfo and C_TooltipInfo.GetSpellByID and C_TooltipInfo.GetSpellByID(id)
    local out = {}
    for _, line in ipairs(data and data.lines or {}) do
        for _, side in ipairs({ "leftText", "rightText" }) do
            local text = line[side]
            if not UI.Secret(text) and text then out[#out + 1] = text end
        end
    end
    if #out > 0 then tips[id] = out end
    return out
end

local function costsMana(id)
    local costs = C_Spell and C_Spell.GetSpellPowerCost and C_Spell.GetSpellPowerCost(id)
    for _, cost in ipairs(not UI.Secret(costs) and costs or {}) do
        if not UI.Secret(cost.type) and not UI.Secret(cost.cost) and cost.type == 0 and (cost.cost or 0) > 0 then
            return true
        end
    end
    return false
end

-- False for a spell that cannot be cast in this form (0: in no form).
function Binds.UsableIn(id, form)
    if not GetShapeshiftFormInfo then return true end
    local spells, names = {}, {}
    for i = 1, UI.PadAssign.Forms() do
        local spell = select(4, GetShapeshiftFormInfo(i))
        if not UI.Secret(spell) and spell then
            if spell == id then return true end -- changing form is possible from any
            spells[i] = spell
            names[i] = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spell)
        end
    end
    local requires = (_G.SPELL_REQUIRED_FORM or "Requires %s"):match("^(.-)%%s") or ""
    local named, here = false, false
    for _, text in ipairs(tipLines(id)) do
        if requires ~= "" and text:find(requires, 1, true) then
            for i, name in pairs(names) do
                if text:find(name, 1, true) then
                    named = true
                    here = here or i == form
                end
            end
        end
    end
    if named then return here end
    return not (NO_MANA[spells[form] or 0] and costsMana(id))
end

-- every spell, however the form stands
local allSpells = false

local READERS = { spell = spellSources, item = itemSources, macro = macroSources, command = commandSources }

function Binds.Sources(kind)
    local out = {}
    READERS[kind](out)
    return out
end

local function apply()
    UI.PadAssign.ApplyBare()
    if UI.PadLayers then UI.PadLayers.Refresh() end
    if UI.Paddles and not (UI.PadOff and UI.PadOff()) then UI.Paddles.Apply() end
end

local function deep(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = deep(v) end
    return out
end

-- what changes with the talent set; the layout on screen does not
local PER_SPEC = { "padBare", "padHold", "padBareForm", "padForms", "padLayers", "paddles", "padUndo", "padUndoFresh" }

-- Each talent set has its own spells on our buttons. A set met for the first time starts as a copy of the one just
-- left. False when it has to wait for the end of a fight.
function Binds.FollowSpec()
    local info = C_SpecializationInfo
    local now = info and info.GetActiveSpecGroup and info.GetActiveSpecGroup()
    if UI.Secret(now) or not now then return true end
    local db = UI.DB()
    if not db.padSpec then db.padSpec = now end
    if db.padSpec == now then return true end
    if InCombatLockdown() then return false end
    db.padSpecs = db.padSpecs or {}
    local left, own = {}, db.padSpecs[now]
    for _, key in ipairs(PER_SPEC) do
        left[key] = deep(db[key])
        if own then db[key] = own[key] end
    end
    db.padSpecs[db.padSpec], db.padSpecs[now] = left, nil
    db.padSpec = now
    if not own then db.padUndo, db.padUndoFresh = nil, nil end
    apply()
    return true
end

local follow = CreateFrame("Frame")
if follow.RegisterEvent then
    follow:RegisterEvent("PLAYER_LOGIN")
    follow:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
    follow:SetScript("OnEvent", function(self)
        if Binds.FollowSpec() then
            self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        else
            self:RegisterEvent("PLAYER_REGEN_ENABLED")
        end
    end)
end

-- Our bindings and layout as a new player has them. The spells on the game's own LT / RT slots are not touched.
function Binds.Reset()
    if InCombatLockdown() then return false end
    local db, before = UI.DB(), {}
    for _, key in ipairs(SAVED) do before[key], db[key] = deep(db[key]), nil end
    -- a second reset with nothing put since must not replace the backup with an empty one
    if not (db.padUndo and db.padUndoFresh) then db.padUndo = before end
    db.padUndoFresh = true
    apply()
    return true
end

function Binds.Undo()
    local db = UI.DB()
    if InCombatLockdown() or not db.padUndo then return false end
    for _, key in ipairs(SAVED) do db[key] = db.padUndo[key] end
    db.padUndo, db.padUndoFresh = nil, nil
    apply()
    return true
end

-- The first press asks, a second one within five seconds does it.
function Binds.AskReset()
    if InCombatLockdown() then return UI.Say("Not in combat.") end
    local now = GetTime()
    if now - asked > 5 then
        asked = now
        if window and window:IsShown() then
            window:Refresh()
            -- the button says "Press again" only while a press still counts
            C_Timer.After(5.1, function() if window:IsShown() then window:Refresh() end end)
        end
        return UI.Say("Press Reset again to put every button back to default.")
    end
    asked = 0
    Binds.Reset()
    UI.Say("Buttons are back to default. Undo is on /mui binds; /reload redraws the bar's layout.")
    if window and window:IsShown() then window:Refresh() end
end

local function drop()
    carry, placed, peeking = nil, nil, false
    turnNo = turnNo + 1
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
        local key = layer.sticks and (i == 1 and "PADLSTICK" or "PADRSTICK") or KEYS[i]
        cell:SetShown(layer.hold and i >= 5 or not layer.hold and (not layer.sticks or i <= #layer.sticks))
        cell.icon:SetTexture(icon)
        cell.glyph:SetText(glyph(key, icon and 24 or 34))
        cell.glyph:ClearAllPoints()
        if icon then cell.glyph:SetPoint("BOTTOMRIGHT", 8, -8) else cell.glyph:SetPoint("CENTER") end
        cell.picked:SetShown(i == picked)
    end
    local _, name = Binds.Read(layer, picked)
    local icon = Binds.Read(layer, picked)
    view.status:SetText(glyph(layer.sticks and (picked == 1 and "PADLSTICK" or "PADRSTICK") or KEYS[picked], 22) .. "  " .. (name or (icon and "Something of the game's") or "Empty"))
    if layer.sticks then
        view.note:SetText("A stick's click. Empty: it does what the game has there.")
    elseif layer.side then
        local on = UI.PadLayers.On(layer.side)
        view.switch:SetText((on and "Layer is on - turn off" or "Turn this layer on"))
        view.note:SetText((on and "While it is on, holding " or "Off now. Turned on, holding ")
            .. glyph(layer.keys[1], 20) .. " no longer targets.")
    elseif layer.layer then
        view.note:SetText("Works when both shoulders are turned on and held together.")
    elseif layer.hold then
        view.note:SetText("Hold X / Y / B / A for half a second for this; a tap does what the first page has there. "
            .. "A button with this acts when you let go.")
    elseif layer.base == 0 then
        view.note:SetText("X / Y / B / A alone cast all the time. The controller page changes when they act.")
    else
        view.note:SetText("The game's own LT / RT slots, the same ones as on its controller bar."
            .. (formNow() and " In a form, one of the triggers shows that form's own bar." or ""))
    end
    view.switch:SetShown(layer.side ~= nil)
    view.page:SetShown(layer.base ~= nil)
    view.page:SetText(("Bar page %d of %d"):format(page(), PAGES))
    Kit.Color(view.hint, (carry or placed) and Kit.GOLD_TEXT or Kit.MUTED)
    view.hint:SetText(placed and ("Done: " .. placed)
        or carry and ("Placing " .. carry.label .. ": pick the button.")
        or "Pick a button, then what it does. Right-click a button to empty it.")
    local form = formNow()
    local per = form ~= nil and not layer.sticks and (layer.layer ~= nil or layer.base == 0)
    local first, last = 0, -1
    if per then
        last = UI.PadAssign.Forms()
    end
    local x = 280 - (last - first + 1) * 19 + 4
    for i = 0, 6 do
        local f = view.forms[i]
        local shown = i >= first and i <= last
        f:SetShown(shown)
        if shown then
            -- no form: the character's class
            local tex = i > 0 and GetShapeshiftFormInfo and GetShapeshiftFormInfo(i)
            if i == 0 then
                f.icon:SetTexture("Interface\\Icons\\ClassIcon_" .. select(2, UnitClass("player")))
            else
                f.icon:SetTexture(tex or 134400)
            end
            f.on:SetShown(i == form)
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", view, "TOPLEFT", x + (i - first) * 38, -124)
        end
    end
    local label = ""
    if per then
        label = formName(form) .. (form > 0 and form == UI.PadAssign.Form() and " (now)" or "")
        if form > 0 then
            label = label .. "\n" .. (UI.PadAssign.FormSet(form) and "its own buttons"
                or ("same as " .. formName(0):lower() .. " until changed"))
        end
    end
    view.formLabel:SetText(label)
    -- said only to who has used a second talent set: its buttons are its own
    local db = UI.DB()
    local spec = db.padSpec and (db.padSpec > 1 or (db.padSpecs and next(db.padSpecs))) and db.padSpec
    view.spec:SetText(spec and ("Buttons of talent set " .. spec .. ". The other set has its own.") or "")
    view.reset:SetText(GetTime() - asked <= 5 and "Press again" or "Reset all")
    view.undo:SetShown(UI.DB().padUndo ~= nil)
    for i, tab in ipairs(view.sources) do tab.on:SetShown(SOURCES[i][1] == source) end
    local rows = Binds.Sources(source)
    -- a form shows its own spells; "All stances" is every stance's, so nothing is left out there
    local filtering = per and source == "spell" and not (form == 0 and select(2, UnitClass("player")) == "WARRIOR")
    view.all:SetShown(filtering)
    view.all:SetText(allSpells and "Form only" or "All spells")
    if filtering and not allSpells then
        local usable = {}
        for _, row in ipairs(rows) do
            if Binds.UsableIn(row.id, form) then usable[#usable + 1] = row end
        end
        rows = usable
    end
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

-- What is in hand goes on button i of the layer on screen.
local function place(i)
    picked = i
    local ok, why = Binds.Put(LAYERS[at], i, carry)
    if not ok then
        UI.Say(why or (carry.label .. " could not be placed there."))
        return false
    end
    placed, carry = carry.label, nil
    -- readable for a moment, then back to where it came from; under a held trigger it stays with the trigger
    if not peeking then
        turnNo = turnNo + 1
        local mine = turnNo
        C_Timer.After(LINGER, function()
            if turnNo == mine and window then window:Hide() end
        end)
    end
    return true
end

-- what stands behind a choice in the list
local function choose(item)
    carry, placed = nil, nil
    turnNo = turnNo + 1
    say(Binds.Put(LAYERS[at], picked, { kind = item.kind, id = item.id, name = item.name, icon = item.icon, smart = item.smart }))
end

local function turnLayer(view, dir)
    at = (at - 1 + dir) % #LAYERS + 1
    picked = LAYERS[at].hold and 5 or 1
    turnNo = turnNo + 1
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
        local b = chip(Kit, view, view, "", 94, function()
            at, picked = i, LAYERS[i].hold and 5 or 1
            turnNo = turnNo + 1
            view.list.offset = 0
            paint(view)
        end)
        b:SetPoint("TOPLEFT", 20 + (i - 1) * 98, -86)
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
            turnNo = turnNo + 1
            if button == "RightButton" then
                say(Binds.Put(LAYERS[at], i, nil))
            elseif carry then
                place(i)
            end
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
    view.page = Kit.Button(view, "", 240, function() Binds.TurnPage(1) end)
    view.page:SetPoint("TOP", view, "TOPLEFT", 280, -402)
    view.note = Kit.Paragraph(view, 12, 500)
    view.note:SetPoint("TOP", view, "TOPLEFT", 280, -440)
    view.note:SetJustifyH("CENTER")

    view.spec = Kit.Text(view, 12, Kit.MUTED, "CENTER")
    view.spec:SetPoint("TOP", view, "TOPLEFT", 280, -482)

    -- one icon per form, the form's own; the first stands for no form
    view.forms = {}
    for form = 0, 6 do
        local f = CreateFrame("Button", nil, view)
        f:SetSize(30, 30)
        f.on = f:CreateTexture(nil, "BACKGROUND")
        f.on:SetColorTexture(1, 0.85, 0.45, 0.9)
        f.on:SetPoint("TOPLEFT", -3, 3)
        f.on:SetPoint("BOTTOMRIGHT", 3, -3)
        f.icon = f:CreateTexture(nil, "ARTWORK")
        f.icon:SetAllPoints()
        f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local hover = Kit.Tex(f, "HIGHLIGHT", 0, 1, 0.85, 0.45, 0.3)
        hover:SetAllPoints()
        f:SetScript("OnClick", function()
            shownForm = form
            paint(view)
        end)
        view.forms[form] = f
    end
    view.formLabel = Kit.Text(view, 12, Kit.GOLD_TEXT, "CENTER")
    view.formLabel:SetPoint("TOP", view, "TOPLEFT", 280, -170)
    view.formLabel:SetWidth(204)
    view.all = Kit.Button(view, "All spells", 88, function()
        allSpells = not allSpells
        view.list.offset = 0
        paint(view)
    end)
    view.all:SetPoint("BOTTOMLEFT", view, "BOTTOMLEFT", 560, 16)
    view.reset = Kit.Button(view, "Reset all", 120, function() Binds.AskReset() end)
    view.reset:SetPoint("BOTTOMRIGHT", view, "BOTTOMRIGHT", -20, 16)
    view.undo = Kit.Button(view, "Undo reset", 120, function()
        Binds.Undo()
        paint(view)
    end)
    view.undo:SetPoint("RIGHT", view.reset, "LEFT", -8, 0)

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
            choose(item)
            paint(view)
        end,
    })
    view.lists[#view.lists + 1] = view.list
    view.empty = Kit.Text(view, 13, Kit.MUTED, "CENTER")
    view.empty:SetPoint("TOP", view, "TOPLEFT", 727, -200)
    view.empty:SetText("Nothing here.")
    view.hint = Kit.Text(view, 12, Kit.MUTED, "CENTER")
    view.hint:SetPoint("BOTTOM", view, "BOTTOMLEFT", 280, 22)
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
    window:HookScript("OnHide", function()
        drop()
        local owner = hiddenOwner
        hiddenOwner, sourceOwner = nil, nil
        if owner and not owner:IsShown() and owner.Show and not inFight() then owner:Show() end
    end)
end

local hooked = {}

local function open(entry, owner, keepOwner)
    if not window then create() end
    local wasPeeking = peeking
    drop()
    carry, shownForm, shownPage, allSpells = entry, nil, nil, false
    if owner then
        -- opened from the spellbook or the macro window: that window steps aside, so the screen is the one from settings
        if not keepOwner and owner:IsShown() and (not window:IsShown() or wasPeeking) then
            hiddenOwner = owner
            hidingOwner = true
            owner:Hide()
            hidingOwner = false
        end
        sourceOwner = owner
        if owner.HookScript and not hooked[owner] then
            hooked[owner] = true
            -- the window it came from closed for a fight or by the game: this screen goes, and it stays closed
            owner:HookScript("OnHide", function()
                if hidingOwner or sourceOwner ~= owner then return end
                sourceOwner = nil
                if hiddenOwner == owner then hiddenOwner = nil end
                if window:IsShown() then window:Hide() end
            end)
        end
    end
end

-- entry: a spell or macro of one of our windows (owner) to be put on a button; none for the whole screen.
function Binds.Show(entry, owner)
    if InCombatLockdown() then return UI.Say("Not in combat.") end
    open(entry, owner)
    if entry then at, picked = 1, 1 end
    window:Show()
    window:Raise()
    refresh()
end

-- What is in hand, and whether the player has the screen open (a held trigger's look at it does not count).
function Binds.Holding()
    local shown = window ~= nil and window:IsShown() and not peeking
    if shown then return carry, true end
    return nil, false
end

-- A trigger held in one of our windows: the layer it picks, with the thing in hand.
function Binds.Peek(entry, owner, base)
    local shown = window ~= nil and window:IsShown()
    if not shown then
        open(entry, owner, true)
        peeking = true
    end
    carry, placed = entry, nil
    turnNo = turnNo + 1
    for i, layer in ipairs(LAYERS) do
        if layer.base == base then at = i end
    end
    if not shown then
        window:Show()
        window:Raise()
    end
    refresh()
end

function Binds.PlaceAt(i)
    if carry then place(i) end
    refresh()
end

-- The trigger is let go: a screen that was only a look goes, after a moment when something was placed.
function Binds.Release()
    if not (peeking and window and window:IsShown()) then return end
    if not placed then return window:Hide() end
    turnNo = turnNo + 1
    local mine = turnNo
    C_Timer.After(LINGER, function()
        if turnNo == mine then window:Hide() end
    end)
end

function Binds.TurnPage(dir)
    shownPage = (page() - 1 + dir) % PAGES + 1
    turnNo = turnNo + 1
    refresh()
end
