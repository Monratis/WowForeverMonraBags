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
        return C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(value.name) or value.name, "Item",
            C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(value.name)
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
            local group = item and item.spellID and not item.isPassive and item.name
                and Healer.Offered(item.name, item.spellID)
            if group then
                local spell = byName[item.name]
                if not spell then
                    spell = { name = item.name, icon = item.iconID, group = group, ranks = {} }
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

---------------------------------------------------------------------------
-- A ready setup: the class's healing spells by what they are for, each the first of its list the player knows
---------------------------------------------------------------------------
-- rank 1 spell ids: only the name in the player's language is taken from them
local CLASS = {
    PRIEST = { fast = { 2061, 2050 }, big = { 2060, 2054, 2050 }, hot = { 139 }, extra = { 17 },
        dispel = { 527 }, cure = { 552, 528 }, res = { 2006 } },
    -- no Lay on Hands or Blessing of Protection: a stray click must not spend them
    PALADIN = { fast = { 19750, 635 }, big = { 635 }, dispel = { 4987, 1152 }, res = { 7328 } },
    DRUID = { fast = { 8936, 5185 }, big = { 5185 }, hot = { 774 }, extra = { 18562 }, dispel = { 2782 },
        cure = { 2893, 8946 }, res = { 20484 } },
    SHAMAN = { fast = { 8004, 331 }, big = { 331 }, hot = { 1064 }, dispel = { 526 }, cure = { 2870 },
        res = { 2008 } },
}
local ORDER = { "fast", "big", "hot", "extra", "dispel", "cure", "res" }
-- where each goes: a mouse button with its key, and a face button (1 to 4) of a controller set (1 to 4)
local MOUSE = { fast = "1", big = "2", hot = "3", extra = "shift-1", dispel = "shift-2", cure = "shift-3",
    res = "alt-1" }
local PAD = { fast = { 1, 1 }, big = { 1, 2 }, hot = { 1, 3 }, extra = { 1, 4 }, dispel = { 2, 1 },
    cure = { 2, 2 }, res = { 2, 3 } }

-- the known spells for each use, as names; a spell serves one use only
function Healer.ClassHeals()
    local class = UnitClass and select(2, UnitClass("player"))
    local wanted, found = CLASS[class or ""], {}
    if not wanted then return found end
    local known, taken = {}, {}
    for _, spell in ipairs(Healer.Spells()) do known[spell.name] = true end
    for _, use in ipairs(ORDER) do
        for _, id in ipairs(wanted[use] or {}) do
            local name = C_Spell.GetSpellName(id)
            if name and known[name] and not taken[name] then
                found[use], taken[name] = name, true
                break
            end
        end
    end
    return found
end

-- the spells already on some button, wherever it is
local function note(have, value)
    if type(value) == "string" then have[value] = true elseif value and value.name then have[value.name] = true end
end

-- puts heals on empty buttons only, and none that is on a button already; returns how many were set
local function fill(heals, places, have, get, set)
    local count = 0
    for _, use in ipairs(ORDER) do
        local name = heals[use]
        if name and not have[name] and get(places[use]) == nil then
            set(places[use], { kind = "spell", name = name })
            count = count + 1
        end
    end
    return count
end

function Healer.FillMouse()
    local clicks, have = Healer.DB().clicks, {}
    for _, value in pairs(clicks) do note(have, value) end
    for _, slot in ipairs(Healer.DB().keys or {}) do note(have, slot.spell) end
    local count = fill(Healer.ClassHeals(), MOUSE, have, function(key) return clicks[key] end,
        function(key, v) clicks[key] = v end)
    -- where a plain click now heals, targeting and the menu move to Ctrl
    for key, plain in pairs({ ["ctrl-1"] = { "1", "target" }, ["ctrl-2"] = { "2", "menu" } }) do
        if count > 0 and clicks[plain[1]] and not clicks[key] then clicks[key] = { kind = plain[2] } end
    end
    return count
end

function Healer.FillPad()
    local pad, have = UI.Selector.DB(), {}
    for set = 1, 4 do
        for i = 1, 4 do note(have, pad[set][i]) end
    end
    return fill(Healer.ClassHeals(), PAD, have, function(at) return pad[at[1]][at[2]] end,
        function(at, v) pad[at[1]][at[2]] = v end)
end

-- a spell, item or macro dragged from the game's windows; the second return is true for a spell no ally takes
function Healer.FromCursor()
    local kind, a, _, spellID = GetCursorInfo()
    local value
    if kind == "spell" and spellID then
        local name = C_Spell.GetSpellName(spellID)
        if not Healer.Offered(name, spellID) then
            ClearCursor()
            return nil, true
        end
        value = { kind = "spell", name = name }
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

-- what each click does here, under the unit's own tooltip: nothing to remember
local function cheatSheet(f)
    if not GameTooltip:IsShown() or GameTooltip:GetOwner() ~= f then return end
    local clicks, any = Healer.DB().clicks, false
    for _, mod in ipairs(Healer.MODS) do
        for _, button in ipairs(Healer.BUTTONS) do
            local name = Healer.Describe(clicks[mod .. button.n])
            if name then
                any = true
                local held = mod == "" and "" or (mod:sub(1, 1):upper() .. mod:sub(2, -2) .. " + ")
                GameTooltip:AddDoubleLine(held .. button.label, name, 0.6, 0.6, 0.6, 0.4, 1, 0.6)
            end
        end
    end
    if any then GameTooltip:Show() end
end

local function dress(f)
    if not wrapped[f] then
        wrapped[f] = true
        SecureHandlerWrapScript(f, "OnEnter", hover, ENTER)
        SecureHandlerWrapScript(f, "OnLeave", hover, LEAVE)
        SecureHandlerWrapScript(f, "OnHide", hover, LEAVE)
        f:HookScript("OnEnter", cheatSheet)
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

-- the names to pick a tank from
function Healer.Names()
    local names = {}
    for _, unit in ipairs(groupUnits()) do
        local name = plainName(unit)
        if name then names[#names + 1] = name end
    end
    return names
end

-- a tank has their own frame, so the party column leaves them out and closes the gap
local function placeTanks()
    local tanks, shown = Healer.Tanks(), {}
    for i, f in ipairs(tankButtons) do
        f:SetAttribute("unit", tanks[i])
        if tanks[i] then shown[tanks[i]] = true end
    end
    local row = 0
    for _, f in ipairs(UI.GroupButtons.party) do
        if shown[f:GetAttribute("unit")] then
            UnregisterUnitWatch(f)
            f:Hide()
        else
            f:ClearAllPoints()
            f:SetPoint("TOP", 0, -row * (f:GetHeight() + 3))
            RegisterUnitWatch(f)
            row = row + 1
        end
    end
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
