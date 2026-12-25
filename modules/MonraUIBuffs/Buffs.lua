-- Missing buffs, for every class that has one: out of combat a Monra UI frame whose player lacks a buff of ours, one
-- we could cast on them now, shows its picture and the plain left click casts it. A fight gives the click back its
-- own job before the frames lock. Works with the unit frames, the raid frames or both; the healer is not needed.
local F = MonraUI
local UI = F.UI
local Buffs = {}
UI.Buffs = Buffs

local MANA = { MAGE = true, PRIEST = true, WARLOCK = true, DRUID = true, SHAMAN = true, PALADIN = true, HUNTER = true }
-- by class: the spell (rank 1 id, the name comes in the client's language) and the others that give the same;
-- `self`: on the player only; `off`: not offered until switched on; `tank`: a tank gets it unless switched off
local BUFFS = {
    PRIEST = { { key = "fortitude", id = 1243, also = { 21562 } }, { key = "spirit", id = 14752, also = { 27681 } },
        { key = "shadow", id = 976, also = { 27683 } }, { key = "innerfire", id = 588, self = true } },
    DRUID = { { key = "wild", id = 1126, also = { 21849 } }, { key = "thorns", id = 467, off = true, tank = true } },
    MAGE = { { key = "intellect", id = 1459, classes = MANA, also = { 23028 } },
        -- `any`: one of these at a time, the player picks; a variant is its ranks of name, best first
        { key = "armor", label = "Armor", self = true, any = { { 7302, 168 }, { 6117 } } } },
    WARLOCK = { { key = "demon", label = "Demon armor", self = true, any = { { 706, 687 } } },
        { key = "breath", id = 5697, off = true } },
    SHAMAN = { { key = "shield", id = 324, self = true } },
    HUNTER = { { key = "aspect", label = "Aspect", self = true, off = true, any = { { 13165 }, { 13163 }, { 5118 } } } },
}

-- A paladin gives one blessing per player. Where the class alone does not say which (a druid may be a cat, a bear,
-- a moonkin or a healer), the frame shows the blessings as icons and the player clicks the one to give.
local BLESSINGS = {
    { key = "might", id = 19740, also = { 25782 } }, { key = "wisdom", id = 19742, also = { 25894 } },
    { key = "kings", id = 20217, also = { 25898 } }, { key = "salvation", id = 1038, also = { 25895 }, off = true },
    { key = "light", id = 19977, also = { 25890 }, off = true },
    { key = "sanctuary", id = 20911, also = { 25899 }, off = true },
}
-- blessings that make no sense for the class are left out
local CHOICE = {
    WARRIOR = { wisdom = false }, HUNTER = {}, DRUID = {}, SHAMAN = {}, PALADIN = {},
}
-- one obvious blessing: the plain left click, as with the other classes' buffs
local ONLY = { ROGUE = { "might", "kings" }, MAGE = { "wisdom", "kings" }, PRIEST = { "wisdom", "kings" },
    WARLOCK = { "wisdom", "kings" } }

local function mine()
    local _, class = UnitClass("player")
    return BUFFS[class] or {}, class
end

local function spellName(id)
    return C_Spell.GetSpellName(id)
end

local function settings()
    local db = UI.DB()
    db.buffSettings = db.buffSettings or {}
    return db.buffSettings
end

local function wanted(buff)
    local value = settings()[buff.key]
    if value == nil then return not buff.off end
    return value
end

-- every spell the player knows, by name; kept until the book changes
local cached
function Buffs.Forget() cached = nil end
function Buffs.Known()
    if cached then return cached end
    local known, book = {}, C_SpellBook
    if not (book and book.GetNumSpellBookSkillLines) then return known end
    local bank = Enum.SpellBookSpellBank.Player
    for line = 1, book.GetNumSpellBookSkillLines() do
        local info = book.GetSpellBookSkillLineInfo(line)
        for i = 1, info and info.numSpellBookItems or 0 do
            local item = book.GetSpellBookItemInfo(info.itemIndexOffset + i, bank)
            if item and item.name and not item.isPassive then known[item.name] = true end
        end
    end
    -- (an empty book is one not loaded yet: asked again)
    if next(known) then cached = known end
    return known
end

-- true, false, or nil when the game hides the auras
local function has(unit, names, filter)
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if not get then return nil end
    for i = 1, 40 do
        local ok, aura = pcall(get, unit, i, filter or "HELPFUL")
        if not ok then return nil end
        if not aura then return false end
        local name = aura.name
        if UI.Secret(name) then return nil end
        if names[name] then return true end
    end
    return false
end

local function canCast(spell, unit)
    local usable = C_Spell.IsSpellUsable(spell)
    if UI.Secret(usable) or not usable then return false end
    if C_Spell.IsSpellInRange then
        local reach = C_Spell.IsSpellInRange(spell, unit)
        if not UI.Secret(reach) and reach == false then return false end
    end
    return true
end

local function namesOf(buff, into)
    into[spellName(buff.id) or ""] = true
    for _, id in ipairs(buff.also or {}) do into[spellName(id) or ""] = true end
    return into
end

local function ready(entry, unit, known)
    local name = spellName(entry.id)
    if name and known[name] and wanted(entry) and has(unit, namesOf(entry, {})) == false and canCast(name, unit) then
        return name
    end
end

-- what a paladin can give this unit: one name for the left click, or several to pick from
local function blessings(unit, class, known)
    local all = {}
    for _, entry in ipairs(BLESSINGS) do namesOf(entry, all) end
    -- one of ours on them is enough: a second would only replace it
    if has(unit, all, "HELPFUL|PLAYER") ~= false then return end
    if ONLY[class] then
        for _, key in ipairs(ONLY[class]) do
            for _, entry in ipairs(BLESSINGS) do
                local name = entry.key == key and ready(entry, unit, known)
                if name then return name end
            end
        end
        return
    end
    local rules, list = CHOICE[class] or {}, {}
    for _, entry in ipairs(BLESSINGS) do
        local name = rules[entry.key] ~= false and ready(entry, unit, known)
        if name then list[#list + 1] = name end
    end
    if #list > 1 then return nil, list end
    return list[1]
end

local function isTank(unit)
    local role = UnitGroupRolesAssigned and UnitGroupRolesAssigned(unit)
    if not UI.Secret(role) and role == "TANK" then return true end
    local main = GetPartyAssignment and GetPartyAssignment("MAINTANK", unit)
    if not UI.Secret(main) and main then return true end
    -- the healer module's tank frames, with the player's own pick
    for _, f in ipairs(UI.Healer and UI.Healer.tankButtons or {}) do
        local tank = f:GetAttribute("unit")
        if tank and UnitIsUnit(tank, unit) then return true end
    end
    return false
end

local function offeredTo(buff, unit)
    if buff.tank and settings()[buff.key] == nil and (UnitIsUnit(unit, "player") or isTank(unit)) then return true end
    return wanted(buff)
end

-- the buff for the left click, and every missing one when there are several
function Buffs.Missing(unit, known)
    if not unit or not UnitExists(unit) or UnitIsDeadOrGhost(unit) or not UnitIsConnected(unit)
        or not UnitCanAssist("player", unit) then return end
    local buffs, class = mine()
    local _, theirs = UnitClass(unit)
    local me = UnitIsUnit(unit, "player")
    if class == "PALADIN" then return blessings(unit, theirs, known) end
    local list = {}
    local function add(name)
        if name and known[name] and #list < 4 and canCast(name, unit) then list[#list + 1] = name end
    end
    for _, buff in ipairs(buffs) do
        if offeredTo(buff, unit) and (not buff.self or me) and (not buff.classes or buff.classes[theirs]) then
            if buff.any then
                local all = {}
                for _, ids in ipairs(buff.any) do
                    for _, id in ipairs(ids) do all[spellName(id) or ""] = true end
                end
                if has(unit, all) == false then
                    for _, ids in ipairs(buff.any) do
                        for _, id in ipairs(ids) do
                            local name = spellName(id)
                            if name and known[name] then add(name) break end
                        end
                    end
                end
            elseif has(unit, namesOf(buff, {})) == false then
                add(spellName(buff.id))
            end
        end
    end
    return list[1], #list > 1 and list or nil
end

---------------------------------------------------------------------------
-- The frames
---------------------------------------------------------------------------
local FIELDS = { "type1", "spell1", "item1", "macro1" }
local offered, marks = {}, {}

-- your own missing buffs, when no Monra UI frame shows you (alone without the unit frames): a small bar to click
local selfBar

local function eachFrame(fn)
    for _, unit in ipairs({ "player", "target", "focus", "pet" }) do
        local f = _G["MonraUI_" .. unit]
        if f then fn(f) end
    end
    local group = UI.GroupButtons
    for _, f in ipairs(group and group.party or {}) do fn(f) end
    for _, f in ipairs(group and group.raid or {}) do fn(f) end
    for _, f in ipairs(UI.Healer and UI.Healer.tankButtons or {}) do fn(f) end
end

local function mark(f, spell)
    local icon = marks[f]
    if not icon then
        if not spell then return end
        -- over the health bar, which is a frame of its own
        local holder = CreateFrame("Frame", nil, f)
        holder:SetAllPoints()
        holder:SetFrameLevel(f:GetFrameLevel() + 8)
        icon = holder:CreateTexture(nil, "OVERLAY")
        icon:SetSize(18, 18)
        -- a frame with a health text keeps it readable
        icon:SetPoint("RIGHT", f.percent and f.percent:IsShown() and -48 or -3, 0)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        marks[f] = icon
    end
    if spell then icon:SetTexture(C_Spell.GetSpellTexture(spell)) end
    icon:SetShown(spell ~= nil)
end

-- what the click did before we took it (someone else may have rewritten it since)
local function take(f, spell)
    local was = offered[f]
    if not was or f:GetAttribute("type1") ~= "spell" or f:GetAttribute("spell1") ~= was.ours then
        was = {}
        for _, field in ipairs(FIELDS) do was[field] = f:GetAttribute(field) end
        offered[f] = was
    end
    was.ours = spell
    f:SetAttribute("type1", "spell")
    f:SetAttribute("spell1", spell)
    f:SetAttribute("item1", nil)
    f:SetAttribute("macro1", nil)
end

local function giveBack(f)
    local was = offered[f]
    if not was then return end
    offered[f] = nil
    if f:GetAttribute("spell1") ~= was.ours then return end
    for _, field in ipairs(FIELDS) do f:SetAttribute(field, was[field]) end
end

-- secure buttons on the frame, one per blessing to pick from; made and hidden out of combat only
local pickers = {}

local FACE = { "PAD1", "PAD2", "PAD3", "PAD4" }

local function picks(f, list)
    local icons = pickers[f]
    if not icons then
        if not list then return end
        icons = {}
        pickers[f] = icons
    end
    -- party and tank frames have free room beside them; the unit and raid frames take the icons inside
    local own = f == selfBar
    local outside = own or (not f.percent and f:GetWidth() >= 120)
    local size = own and 30 or f:GetWidth() < 120 and 16 or math.min(22, f:GetHeight() - 4)
    for i = 1, math.max(#icons, list and #list or 0) do
        local spell, b = list and list[i], icons[i]
        if spell and not b then
            b = CreateFrame("Button", nil, f, "SecureActionButtonTemplate")
            b:SetFrameLevel(f:GetFrameLevel() + 10)
            b:RegisterForClicks("AnyUp", "AnyDown")
            b:SetAttribute("type", "spell")
            b.icon = b:CreateTexture(nil, "ARTWORK")
            b.icon:SetAllPoints()
            b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            b:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(self:GetAttribute("spell"))
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            icons[i] = b
        end
        if b then
            if spell then
                b:SetSize(size, size)
                b:ClearAllPoints()
                if own then
                    b:SetPoint("LEFT", f, "LEFT", (i - 1) * (size + 2), 0)
                elseif outside then
                    b:SetPoint("LEFT", f, "RIGHT", 4 + (i - 1) * (size + 2), 0)
                else
                    local right = f.percent and f.percent:IsShown() and -48 or -3
                    b:SetPoint("RIGHT", f, "RIGHT", right - (#list - i) * (size + 2), 0)
                end
                b:SetAttribute("spell", spell)
                b:SetAttribute("unit", f:GetAttribute("unit"))
                b.icon:SetTexture(C_Spell.GetSpellTexture(spell))
                -- under a controller each icon wears the button that casts it
                if MonraGamepad then
                    local pad = MonraGamepad.IsGamepadStyle() and FACE[i] or nil
                    MonraGamepad.MarkButton(b, pad, { size = 14, point = "BOTTOM", x = 0, y = -4 })
                end
                b:Show()
            else
                b:Hide()
            end
        end
    end
end

local built = false

-- combat: true when the fight is starting (attributes can still be written during that event)
function Buffs.Refresh(combat)
    if not built or InCombatLockdown() then return end
    local known = not combat and Buffs.Known() or nil
    local covered = false
    eachFrame(function(f)
        local unit = f:GetAttribute("unit")
        if f:IsVisible() and unit and UnitExists(unit) and UnitIsUnit(unit, "player") then covered = true end
        local spell, list
        if known then spell, list = Buffs.Missing(f:GetAttribute("unit"), known) end
        if spell then take(f, spell) else giveBack(f) end
        mark(f, not list and spell or nil)
        picks(f, list)
        -- the pad casts the same: one suggestion on A, or the icons on A, B, X, Y
        UI.Selector.SetPicks(f, list or (spell and { spell }))
    end)
    local spell, list
    if known and not covered then spell, list = Buffs.Missing("player", known) end
    list = list or (spell and { spell })
    picks(selfBar, list)
    UI.Selector.SetPicks(selfBar, list)
    UI.Selector.PicksChanged()
end

UI.Module("buffs", function()
    built = true
    selfBar = CreateFrame("Frame", "MonraUI_SelfBuffs", UIParent)
    selfBar:SetSize(126, 32)
    selfBar:SetAttribute("unit", "player")
    UI.Movable(selfBar, "selfbuffs", "Your missing buffs", 0, -170)
    -- its buttons are secure, so the game has to hide it in a fight
    RegisterStateDriver(selfBar, "visibility", "[combat] hide; show")
    UI.Selector.Use("buffs")
    local watch = CreateFrame("Frame")
    for _, event in ipairs({ "UNIT_AURA", "GROUP_ROSTER_UPDATE", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
        "PLAYER_ENTERING_WORLD", "SPELLS_CHANGED", "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED" }) do
        pcall(watch.RegisterEvent, watch, event)
    end
    local dirty, since = true, 0
    watch:SetScript("OnEvent", function(_, event, unit)
        if event == "SPELLS_CHANGED" or event == "PLAYER_ENTERING_WORLD" then Buffs.Forget() end
        -- nameplates have auras too, and no frame of ours
        if event == "UNIT_AURA" and type(unit) == "string" and unit:find("^nameplate") then return end
        if event == "PLAYER_REGEN_DISABLED" then return Buffs.Refresh(true) end
        if event == "PLAYER_TARGET_CHANGED" or event == "PLAYER_FOCUS_CHANGED" then return Buffs.Refresh() end
        dirty = true
    end)
    -- auras come in bursts, and walking into range has no event: at most twice a second, at least every two
    watch:SetScript("OnUpdate", function(_, elapsed)
        since = since + elapsed
        if since < 0.5 or (not dirty and since < 2) then return end
        since, dirty = 0, false
        Buffs.Refresh()
    end)
    Buffs.Refresh()
end)

local rows = {}
for _, buff in ipairs((mine())) do
    rows[#rows + 1] = { page = "buffs",
        label = function() return buff.label or spellName(buff.id) or buff.key end,
        text = function()
            if buff.tank and settings()[buff.key] == nil then return "You and tanks" end
            return wanted(buff) and "Offered" or "Off"
        end,
        click = function() settings()[buff.key] = not wanted(buff) end }
end
if select(2, mine()) == "PALADIN" then
    for _, entry in ipairs(BLESSINGS) do
        rows[#rows + 1] = { page = "buffs",
            label = function() return spellName(entry.id) or entry.key end,
            text = function() return wanted(entry) and "Offered" or "Off" end,
            click = function() settings()[entry.key] = not wanted(entry) end }
    end
end

if #rows == 0 then
    rows[1] = { page = "buffs", label = "Your class has no buff to offer",
        text = function() return "-" end, click = function() end }
end
local HOLD = { PADLTRIGGER = "Left trigger", PADRTRIGGER = "Right trigger", PADRSHOULDER = "Right bumper" }
rows[#rows + 1] = { page = "buffs", label = "Pad: hold to pick who",
    text = function() return HOLD[UI.Selector.DB().hold] or "Off" end,
    click = function()
        local pad = UI.Selector.DB()
        pad.hold = pad.hold == "PADLTRIGGER" and "PADRTRIGGER" or pad.hold == "PADRTRIGGER" and "PADRSHOULDER"
            or pad.hold == "PADRSHOULDER" and nil or "PADLTRIGGER"
        UI.Selector.Refresh()
    end }
UI.AddPages({ { key = "buffs", label = "Buffs" } }, rows, function() Buffs.Refresh() end)
