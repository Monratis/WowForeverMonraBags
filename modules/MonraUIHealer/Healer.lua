-- Click casting on the party and raid frames, and the tank's own frame at the head of the group. Spells on secure
-- buttons are only set out of combat; a change made in a fight waits for its end.
local F = MonraUI
local UI = F.UI
local Healer = {}
UI.Healer = Healer

-- mouse buttons as the secure templates number them; the wheel is bound while the cursor is on a frame
Healer.BUTTONS = { { n = 1, label = "Left" }, { n = 2, label = "Right" }, { n = 3, label = "Wheel click" },
    { n = "wheelup", label = "Wheel up", key = "MOUSEWHEELUP" },
    { n = "wheeldown", label = "Wheel down", key = "MOUSEWHEELDOWN" },
    { n = 4, label = "Button 4" }, { n = 5, label = "Button 5" } }
Healer.MODS = { "", "shift-", "ctrl-", "alt-" }
local TANKS, TW, TH = 2, 150, 44

function Healer.DB()
    local db = UI.DB()
    db.heal = db.heal or {}
    db.heal.clicks = db.heal.clicks or {}
    -- keyboard keys that cast on the frame under the cursor
    db.heal.keys = db.heal.keys or { {}, {}, {}, {}, {}, {}, {}, {} }
    UI.Selector.DB()
    return db.heal
end

---------------------------------------------------------------------------
-- What a button can do. A choice is nil (nothing of ours), or { kind = "spell", name, id, rank } with no id for the
-- highest rank known, or { kind = "item" | "macro", name }, or { kind = "target" | "menu" }.
---------------------------------------------------------------------------
-- earlier settings held only the spell's name
local function choice(value)
    if type(value) == "string" then return { kind = "spell", name = value } end
    return value
end

-- the secure attributes of a choice: the action type, then the name and value of what it needs
function Healer.Action(value)
    value = choice(value)
    if not value then return nil end
    if value.kind == "spell" then return "spell", "spell", value.id or value.name end
    if value.kind == "item" or value.kind == "macro" then return value.kind, value.kind, value.name end
    return value.kind == "menu" and "togglemenu" or "target"
end

-- what to write and draw for a choice: its name, a second line, its picture
function Healer.Describe(value)
    value = choice(value)
    if not value then return nil end
    if value.kind == "spell" then
        return value.name, value.rank or "Highest rank", C_Spell.GetSpellTexture(value.id or value.name)
    end
    if value.kind == "item" then
        return value.name, "Item", C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(value.name)
    end
    if value.kind == "macro" then return value.name, "Macro" end
    return value.kind == "menu" and "Menu" or "Target", nil
end

-- The player's healing spells, each with the ranks known, lowest first (the game lists every rank)
function Healer.Spells()
    local list, byName = {}, {}
    local book = C_SpellBook
    if not (book and book.GetNumSpellBookSkillLines) then return list end
    local bank = Enum.SpellBookSpellBank.Player
    for line = 1, book.GetNumSpellBookSkillLines() do
        local info = book.GetSpellBookSkillLineInfo(line)
        for i = 1, info and info.numSpellBookItems or 0 do
            local item = book.GetSpellBookItemInfo(info.itemIndexOffset + i, bank)
            if item and item.spellID and not item.isPassive and item.name and C_Spell.IsSpellHelpful(item.spellID) then
                local spell = byName[item.name]
                if not spell then
                    spell = { name = item.name, icon = item.iconID, ranks = {} }
                    byName[item.name] = spell
                    list[#list + 1] = spell
                end
                local rank = item.subName
                if not rank or rank == "" then rank = C_Spell.GetSpellSubtext(item.spellID) end
                if rank and rank ~= "" then spell.ranks[#spell.ranks + 1] = { id = item.spellID, rank = rank } end
            end
        end
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    for _, spell in ipairs(list) do
        table.sort(spell.ranks, function(a, b)
            return (tonumber(a.rank:match("%d+")) or 0) < (tonumber(b.rank:match("%d+")) or 0)
        end)
    end
    return list
end

-- a spell, item or macro dragged from the game's windows
function Healer.FromCursor()
    local kind, a, _, spellID = GetCursorInfo()
    local value
    if kind == "spell" and spellID then
        value = { kind = "spell", name = C_Spell.GetSpellName(spellID) }
    elseif kind == "item" and a then
        value = { kind = "item", name = "item:" .. a }
    elseif kind == "macro" and a then
        value = { kind = "macro", name = GetMacroInfo(a) }
    end
    if value then ClearCursor() end
    return value
end

---------------------------------------------------------------------------
-- Click casting
---------------------------------------------------------------------------
local tankButtons = {}

local function eachFrame(fn)
    local group = UI.GroupButtons
    for _, f in ipairs(group and group.party or {}) do fn(f) end
    for _, f in ipairs(group and group.raid or {}) do fn(f) end
    for _, f in ipairs(tankButtons) do fn(f) end
end

---------------------------------------------------------------------------
-- Hover keys: bound to the frame under the cursor while it is there, so elsewhere they keep their job
---------------------------------------------------------------------------
local hover, wrapped = nil, {}

local ENTER = [=[
    owner:ClearBindings()
    for i = 1, owner:GetAttribute("keys") or 0 do
        owner:SetBindingClick(true, owner:GetAttribute("key" .. i), self:GetName(), owner:GetAttribute("as" .. i))
    end
]=]
local LEAVE = [=[ owner:ClearBindings() ]=]

local function hoverKeys()
    hover = hover or CreateFrame("Frame", "MonraUI_HealHover", UIParent, "SecureHandlerBaseTemplate")
    ClearOverrideBindings(hover)
    local db, n = Healer.DB(), 0
    local function add(key, as)
        n = n + 1
        hover:SetAttribute("key" .. n, key)
        hover:SetAttribute("as" .. n, as)
    end
    for _, mod in ipairs(Healer.MODS) do
        for _, button in ipairs(Healer.BUTTONS) do
            if button.key and db.clicks[mod .. button.n] then add(mod:upper() .. button.key, button.n) end
        end
    end
    for i, slot in ipairs(db.keys) do
        if slot.key and slot.spell then add(slot.key, "hover" .. i) end
    end
    hover:SetAttribute("keys", n)
end

-- writes one choice on the attributes of a mouse button or a named click
local function write(f, prefix, suffix, value, fallback)
    local kind, field, what = Healer.Action(value)
    f:SetAttribute(prefix .. "type" .. suffix, kind or fallback)
    for _, name in ipairs({ "spell", "item", "macro" }) do
        f:SetAttribute(prefix .. name .. suffix, field == name and what or nil)
    end
end

local function dress(f)
    if not wrapped[f] then
        wrapped[f] = true
        SecureHandlerWrapScript(f, "OnEnter", hover, ENTER)
        SecureHandlerWrapScript(f, "OnLeave", hover, LEAVE)
        SecureHandlerWrapScript(f, "OnHide", hover, LEAVE)
    end
    local db = Healer.DB()
    for _, mod in ipairs(Healer.MODS) do
        for _, button in ipairs(Healer.BUTTONS) do
            local suffix = button.key and ("-" .. button.n) or button.n
            -- an unbound left click still targets; an unbound right click falls to the frame's menu
            write(f, mod, suffix, db.clicks[mod .. button.n], mod == "" and button.n == 1 and "target" or nil)
        end
    end
    -- "*": a key may be bound with Shift or Ctrl, which the click then carries
    for i, slot in ipairs(db.keys) do write(f, "*", "-hover" .. i, slot.spell) end
end

---------------------------------------------------------------------------
-- The tank: a role given by the group, a main tank of the raid, or the player's own pick
---------------------------------------------------------------------------
local function groupUnits()
    local units = {}
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do units[#units + 1] = "raid" .. i end
    else
        units[1] = "player"
        for i = 1, 4 do
            if UnitExists("party" .. i) then units[#units + 1] = "party" .. i end
        end
    end
    return units
end
Healer.Units = groupUnits

local function plainName(unit)
    local name = UnitName(unit)
    if not UI.Secret(name) then return name end
end

function Healer.Tanks()
    local pick, found, picked = Healer.DB().tank, {}, {}
    local function add(unit)
        if #found < TANKS and not picked[unit] then
            picked[unit] = true
            found[#found + 1] = unit
        end
    end
    local units = groupUnits()
    if pick then
        for _, unit in ipairs(units) do
            if plainName(unit) == pick then add(unit) end
        end
    end
    if IsInGroup() then
        for _, unit in ipairs(units) do
            local role = UnitGroupRolesAssigned and UnitGroupRolesAssigned(unit)
            local main = GetPartyAssignment and GetPartyAssignment("MAINTANK", unit)
            if (not UI.Secret(role) and role == "TANK") or (not UI.Secret(main) and main) then add(unit) end
        end
    end
    return found
end

-- "Auto", then each member of the group in turn
function Healer.NextTank()
    local db, names = Healer.DB(), {}
    for _, unit in ipairs(groupUnits()) do
        local name = plainName(unit)
        if name then names[#names + 1] = name end
    end
    local at = 0
    for i, name in ipairs(names) do
        if name == db.tank then at = i end
    end
    db.tank = names[at + 1]
end

local function placeTanks()
    local tanks = Healer.Tanks()
    for i, f in ipairs(tankButtons) do f:SetAttribute("unit", tanks[i]) end
end

---------------------------------------------------------------------------
-- Everything that has to be written on secure buttons, after a change of the roster or of a setting
---------------------------------------------------------------------------
local built, waitingRoster, waitingBindings = false, false, false

local function refreshRoster()
    if not built then return end
    if InCombatLockdown() then waitingRoster = true return end
    waitingRoster = false
    placeTanks()
    UI.Selector.Refresh()
    -- the buff module takes the left click back over what was just written
    if UI.Buffs then UI.Buffs.Refresh() end
end

local function refreshBindings()
    if not built then return end
    if InCombatLockdown() then waitingBindings = true return end
    waitingBindings = false
    hoverKeys()
    eachFrame(dress)
end

function Healer.Refresh()
    if not built then return end
    if InCombatLockdown() then
        waitingRoster = true
        waitingBindings = true
        return
    end
    refreshBindings()
    refreshRoster()
end

Healer.tankButtons = tankButtons

UI.Module("healer", function()
    if not UI.GroupButtons then return end -- the raid frames are not drawn
    local Frames = UI.Frames
    local holder = CreateFrame("Frame", "MonraUI_Tanks", UIParent)
    holder:SetSize(TANKS * (TW + 4) - 4, TH)
    for i = 1, TANKS do
        local f = Frames.unitButton("MonraUI_Tank" .. i, holder, nil, TW, TH)
        f:SetPoint("LEFT", (i - 1) * (TW + 4), 0)
        Frames.Dress(f, { power = 6, center = true, fades = true })
        local mark = UI.Font(f, 10)
        mark:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 0, 2)
        mark:SetTextColor(1, 0.82, 0.2)
        mark:SetText("TANK")
        RegisterUnitWatch(f)
        tankButtons[i] = f
    end
    -- above the party column
    UI.Movable(holder, "tanks", "Tanks", -563, 140)
    built = true
    UI.Selector.Use("healer")
    Healer.Refresh()

    local events = CreateFrame("Frame")
    for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED", "PLAYER_ENTERING_WORLD",
        "PLAYER_REGEN_ENABLED", "SPELLS_CHANGED" }) do
        pcall(events.RegisterEvent, events, event)
    end
    local queuedRoster, queuedFull = false, false
    local function run()
        local full = queuedFull
        queuedRoster, queuedFull = false, false
        if full then
            Healer.Refresh()
        else
            refreshRoster()
        end
    end
    events:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_ENABLED" then
            if not waitingRoster and not waitingBindings then return end
            if waitingBindings then queuedFull = true end
            if waitingRoster then queuedRoster = true end
        else
            queuedRoster = true
        end
        if not queuedRoster and not queuedFull then return end
        C_Timer.After(0, run)
    end)
end)
