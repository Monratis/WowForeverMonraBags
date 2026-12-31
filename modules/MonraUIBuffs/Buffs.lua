-- Missing buffs, for every class that has one: out of combat a group or tank frame whose player lacks a buff of ours,
-- one we could cast on them now, shows its picture and the plain left click casts it. A fight gives the click back its
-- own job before the frames lock. The player, target, focus and pet frames are left alone: the player's buffs are
-- already by the map. The healer is not needed.
local F = MonraUI
local UI = F.UI
local Buffs = {}
UI.Buffs = Buffs

local MANA = { MAGE = true, PRIEST = true, WARLOCK = true, DRUID = true, SHAMAN = true, PALADIN = true, HUNTER = true }
-- by class: the spell (rank 1 id, the name comes in the client's language) and the others that give the same;
-- `self`: on the player only; `off`: not offered until switched on; `tank`: a tank gets it unless switched off
local BUFFS = {
    PRIEST = { { key = "fortitude", id = 1243, also = { 21562 } },
        { key = "spirit", id = 14752, classes = MANA, also = { 27681 } },
        { key = "shadow", id = 976, also = { 27683 } }, { key = "innerfire", id = 588, self = true } },
    DRUID = { { key = "wild", id = 1126, also = { 21849 } }, { key = "thorns", id = 467, off = true, tank = true } },
    MAGE = { { key = "intellect", id = 1459, classes = MANA, also = { 23028 } },
        -- `any`: one of these at a time, the player picks; a variant is its ranks of name, best first. `preset`: the
        -- variant offered before the player picks one (`presetInside` in a dungeon or raid, `combat` in a fight)
        { key = "armor", label = "Armor", self = true, any = { { 7302, 168 }, { 6117 } } } },
    WARLOCK = { { key = "demon", label = "Demon armor", self = true, any = { { 706, 687 } } },
        { key = "breath", id = 5697, off = true } },
    SHAMAN = { { key = "shield", id = 324, self = true } },
    -- Cheetah to run about, Hawk to fight (and in a dungeon, where a daze pulls)
    HUNTER = { { key = "aspect", label = "Aspect", self = true, preset = 3, presetInside = 1, combat = 1, spare = 2,
        any = { { 13165 }, { 13163 }, { 5118 }, { 13161 }, { 13159 }, { 20043 } } } },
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

local function safeBool(value)
    return not UI.Secret(value) and value and true or false
end

local function mine()
    local _, class = UnitClass("player")
    if UI.Secret(class) or not class then return {}, nil end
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

local function instanced()
    if not IsInInstance then return false end
    local inside, kind = IsInInstance()
    return not UI.Secret(inside) and inside and not UI.Secret(kind) and (kind == "party" or kind == "raid") or false
end

-- what the player chose for where we are: nil (nothing chosen), off, on, or the number of a variant
local function chosen(buff)
    local db = settings()
    if instanced() then
        local value = db[buff.key .. "Inside"]
        if value ~= nil then return value end
    end
    return db[buff.key]
end

local function wanted(buff)
    local value = chosen(buff)
    if value == nil then return not buff.off end
    return value
end

-- every spell the player knows, by name; kept until the book changes
local cached
local blessingAllSet
local function clearNameSets()
    blessingAllSet = nil
    for _, list in pairs(BUFFS) do
        for _, buff in ipairs(list) do buff.nameSet = nil end
    end
    for _, entry in ipairs(BLESSINGS) do entry.nameSet = nil end
end
function Buffs.Forget()
    cached = nil
    clearNameSets()
end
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

-- the names a unit's auras were last read as, kept until the game says they changed: reading them again for every
-- frame twice a second made about a thousand tables a time in a raid. By GUID, as one person has several tokens
-- (target, party1, raid3) and a change may be told about only one of them.
local scans = { ["HELPFUL"] = {}, ["HELPFUL|PLAYER"] = {} }
local MAX_AGE = 10 -- read again after this long anyway, in case a change went untold

-- the tokens with a UNIT_AURA of their own that our frames show
local HEARD = { player = true, pet = true, target = true, focus = true }
for i = 1, 4 do HEARD["party" .. i] = true end
for i = 1, 40 do HEARD["raid" .. i] = true end

local function dropScans(guid)
    for _, byGuid in pairs(scans) do byGuid[guid] = nil end
end

local function dropAllScans()
    for _, byGuid in pairs(scans) do wipe(byGuid) end
end

local function guidOf(unit)
    local guid = UnitGUID and UnitGUID(unit)
    if not UI.Secret(guid) then return guid end
end

-- nil where the auras cannot all be read
local function readAuras(unit, filter)
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if not get then return end
    local names = {}
    for i = 1, 40 do
        local ok, aura = pcall(get, unit, i, filter)
        if not ok then return end
        if not aura then return names end
        local name = aura.name
        if UI.Secret(name) then return end
        -- when it runs out, or just "there" for one without an end
        local ends = aura.expirationTime
        names[name] = not UI.Secret(ends) and ends and ends > 0 and ends or true
    end
    return names
end

local function scanAuras(unit, filter)
    local guid = HEARD[unit] and guidOf(unit)
    if not guid then return readAuras(unit, filter) end
    local byGuid = scans[filter]
    -- the client may hear nothing about a unit out of sight
    if UnitIsVisible and not safeBool(UnitIsVisible(unit)) then
        byGuid[guid] = nil
        return readAuras(unit, filter)
    end
    local kept, now = byGuid[guid], GetTime()
    if kept and now - kept.at < MAX_AGE then return kept.names end
    local names = readAuras(unit, filter)
    byGuid[guid] = names and { names = names, at = now } or nil
    return names
end

local function hasIn(set, names)
    if not set then return nil end
    for name in pairs(names) do
        if set[name] then return true end
    end
    return false
end

-- a buff this close to its end is as good as missing, to whoever asks for it (`soon`)
local SOON = 120

-- there, but every one of these runs out shortly
local function ending(set, names)
    local found = false
    for name, ends in pairs(names) do
        if set[name] then
            if ends == true or ends - GetTime() > SOON then return false end
            found = true
        end
    end
    return found
end

-- `anyway`: whether the spell can be cast as we stand is not asked (a shifted druid leaves the form first)
local function canCast(spell, unit, anyway)
    if not anyway then
        local usable = C_Spell.IsSpellUsable(spell)
        if UI.Secret(usable) or not usable then return false end
    end
    if C_Spell.IsSpellInRange then
        local reach = C_Spell.IsSpellInRange(spell, unit)
        if not UI.Secret(reach) and reach == false then return false end
    end
    return true
end

local function namesOf(buff, into)
    local name = spellName(buff.id)
    if name then into[name] = true end
    for _, id in ipairs(buff.also or {}) do
        local also = spellName(id)
        if also then into[also] = true end
    end
    return into
end

local function cachedNames(buff)
    if buff.nameSet then return buff.nameSet end
    local set = {}
    if buff.any then
        for _, ids in ipairs(buff.any) do
            for _, id in ipairs(ids) do
                local name = spellName(id)
                if name then set[name] = true end
            end
        end
    else
        namesOf(buff, set)
    end
    if next(set) then buff.nameSet = set end
    return set
end

local function allBlessingNames()
    if blessingAllSet then return blessingAllSet end
    local set = {}
    for _, entry in ipairs(BLESSINGS) do namesOf(entry, set) end
    if next(set) then blessingAllSet = set end
    return set
end

local function ready(entry, unit, known, helpful)
    local name = spellName(entry.id)
    if name and known[name] and wanted(entry) and hasIn(helpful, cachedNames(entry)) == false
        and canCast(name, unit) then
        return name
    end
end

-- what a paladin can give this unit: one name for the left click, or several to pick from
local function blessings(unit, class, known, soon)
    -- one of ours on them is enough: a second would only replace it, unless ours is running out
    local own = scanAuras(unit, "HELPFUL|PLAYER")
    if hasIn(own, allBlessingNames()) ~= false then
        if not (soon and own) then return end
        for _, entry in ipairs(BLESSINGS) do
            local name = spellName(entry.id)
            if name and known[name] and wanted(entry) and ending(cachedNames(entry), own) and canCast(name, unit) then
                return name
            end
        end
        return
    end
    local helpful = scanAuras(unit, "HELPFUL")
    if not helpful then return end
    if class and ONLY[class] then
        for _, key in ipairs(ONLY[class]) do
            for _, entry in ipairs(BLESSINGS) do
                local name = entry.key == key and ready(entry, unit, known, helpful)
                if name then return name end
            end
        end
        return
    end
    local rules, list = (class and CHOICE[class]) or {}, {}
    for _, entry in ipairs(BLESSINGS) do
        local name = rules[entry.key] ~= false and ready(entry, unit, known, helpful)
        if name then list[#list + 1] = name end
    end
    if #list > 1 then return nil, list end
    return list[1]
end

-- a class with nothing to give, or one which has learnt none of it yet, has no reason to read any aura
local function canOffer(known)
    local buffs, class = mine()
    for _, buff in ipairs(class == "PALADIN" and BLESSINGS or buffs) do
        if buff.any then
            for name in pairs(cachedNames(buff)) do
                if known[name] then return true end
            end
        else
            local name = spellName(buff.id)
            if name and known[name] then return true end
        end
    end
    return false
end

-- the same answer as the frames' role mark (the role, the raid's main tank, what is on them, one's own stance)
local function isTank(unit)
    return UI.Aggro ~= nil and UI.Aggro.IsTank(unit) and true or false
end

local function otherTank()
    local raid = IsInRaid and IsInRaid()
    for i = 1, raid and 40 or 4 do
        local unit = (raid and "raid" or "party") .. i
        if safeBool(UnitExists(unit)) and not safeBool(UnitIsUnit(unit, "player")) and isTank(unit) then return true end
    end
    return false
end

-- a tank's buff the player has not decided about (Thorns): the tanks', and one's own only while nobody else tanks
local function offeredTo(buff, unit, me)
    local value = chosen(buff)
    if buff.tank and (value == nil or value == "tanks") then
        return isTank(unit) or (me and not otherTank())
    end
    return wanted(buff)
end

-- the best rank the player knows of one variant
local function variantName(ids, known)
    for _, id in ipairs(ids or {}) do
        local name = spellName(id)
        if name and known[name] then return name end
    end
end

local function variantSet(ids)
    local set = {}
    for _, id in ipairs(ids) do
        local name = spellName(id)
        if name then set[name] = true end
    end
    return set
end

-- the pick for a fight: its own, else the class's; switching the buff off takes that one with it
local function combatPick(buff)
    local value = settings()[buff.key .. "Combat"]
    if value ~= nil then return value end
    if chosen(buff) == false then return false end
    return buff.combat
end

-- what the smart macro casts in a fight (a hunter's aspect), nil for none
function Buffs.CombatSpell(known)
    for _, buff in ipairs((mine())) do
        if buff.combat then
            local value = combatPick(buff)
            if not value then return end
            -- one not learnt yet: the class's, else what comes before it (never an aspect to run about in)
            return variantName(buff.any[value], known) or variantName(buff.any[buff.combat], known)
                or variantName(buff.spare and buff.any[buff.spare], known)
        end
    end
end

-- for the smart macro: the class's buffs by name, the most wanted first
function Buffs.Order()
    local order = {}
    for _, buff in ipairs((mine())) do
        local name = not buff.any and spellName(buff.id)
        if name then order[#order + 1] = name end
    end
    return order
end

-- the buff for the left click, and every missing one when there are several. opts, for the smart macro: `anyway` as
-- for canCast, `renew` lists what is already on the unit too, `soon` what is about to run out.
function Buffs.Missing(unit, known, opts)
    local anyway, renew, soon = opts and opts.anyway, opts and opts.renew, opts and opts.soon
    if not unit or not safeBool(UnitExists(unit)) or safeBool(UnitIsDeadOrGhost(unit))
        or not safeBool(UnitIsConnected(unit)) or not safeBool(UnitCanAssist("player", unit)) then
        return
    end
    local buffs, class = mine()
    local _, theirs = UnitClass(unit)
    if UI.Secret(theirs) then theirs = nil end
    local me = safeBool(UnitIsUnit(unit, "player"))
    if class == "PALADIN" then return blessings(unit, theirs, known, soon) end
    local helpful = scanAuras(unit, "HELPFUL")
    if not helpful then return end
    local own = renew and scanAuras(unit, "HELPFUL|PLAYER")
    -- what may be cast again over itself: our own single buff (not the group's stronger one, not somebody else's)
    local function again(buff)
        local name = renew and not buff.any and spellName(buff.id)
        return name and own and own[name] and true or false
    end
    local function lacking(names)
        return hasIn(helpful, names) == false or (soon and ending(names, helpful)) or false
    end
    local list = {}
    local function add(name)
        if name and known[name] and #list < 4 and canCast(name, unit, anyway) then list[#list + 1] = name end
    end
    for _, buff in ipairs(buffs) do
        if offeredTo(buff, unit, me) and (not buff.self or me) and (not buff.classes or (theirs and buff.classes[theirs])) then
            if buff.any then
                local value = chosen(buff)
                if type(value) ~= "number" and value == nil then value = instanced() and buff.presetInside or buff.preset end
                -- the picked one, if learnt: another of its kind does not do
                local ids = type(value) == "number" and buff.any[value]
                local picked = ids and variantName(ids, known)
                if picked then
                    if lacking(variantSet(ids)) then add(picked) end
                elseif lacking(cachedNames(buff)) then
                    -- one running out is renewed as it is; with none up, every one the player knows
                    local up
                    for _, other in ipairs(buff.any) do
                        if hasIn(helpful, variantSet(other)) then up = variantName(other, known) break end
                    end
                    if up then
                        add(up)
                    else
                        for _, other in ipairs(buff.any) do add(variantName(other, known)) end
                    end
                end
            elseif again(buff) or lacking(cachedNames(buff)) then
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
    local group = UI.GroupButtons
    for _, f in ipairs(group and group.party or {}) do fn(f) end
    for _, f in ipairs(group and group.raid or {}) do fn(f) end
    for _, f in ipairs(UI.Healer and UI.Healer.tankButtons or {}) do fn(f) end
end

local function setAttr(f, key, val)
    if f:GetAttribute(key) ~= val then f:SetAttribute(key, val) end
end

-- A missing buff never lies over a frame's bars and name: it stands beside the frame, and left of the first tank, whose
-- right side is the second one's. A raid's small buttons leave no room beside them: there it is a speck in the lower
-- corner.
local function sideOf(f)
    if f:GetWidth() < 120 then return nil end
    return f == _G.MonraUI_Tank1 and "LEFT" or "RIGHT"
end

local RAID_ICON = 10

local function mark(f, spell)
    local icon = marks[f]
    if not icon then
        if not spell then return end
        -- over the health bar, which is a frame of its own
        local holder = CreateFrame("Frame", nil, f)
        holder:SetAllPoints()
        holder:SetFrameLevel(f:GetFrameLevel() + 8)
        icon = holder:CreateTexture(nil, "OVERLAY")
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        marks[f] = icon
    end
    local side = sideOf(f)
    if icon.lastSide ~= (side or "corner") then
        icon.lastSide = side or "corner"
        icon:ClearAllPoints()
        if side == "LEFT" then
            icon:SetSize(18, 18)
            icon:SetPoint("RIGHT", f, "LEFT", -4, 0)
        elseif side then
            icon:SetSize(18, 18)
            icon:SetPoint("LEFT", f, "RIGHT", 4, 0)
        else
            icon:SetSize(RAID_ICON, RAID_ICON)
            icon:SetPoint("BOTTOMRIGHT", -1, 1)
        end
    end
    if icon.lastSpell == spell then return end
    icon.lastSpell = spell
    if spell then icon:SetTexture(C_Spell.GetSpellTexture(spell)) end
    icon:SetShown(spell ~= nil)
end

-- what the click did before we took it (someone else may have rewritten it since)
local function take(f, spell)
    local was = offered[f]
    if was and was.ours == spell and f:GetAttribute("type1") == "spell" and f:GetAttribute("spell1") == spell then
        return
    end
    if not was or f:GetAttribute("type1") ~= "spell" or f:GetAttribute("spell1") ~= was.ours then
        was = {}
        for _, field in ipairs(FIELDS) do was[field] = f:GetAttribute(field) end
        offered[f] = was
    end
    was.ours = spell
    setAttr(f, "type1", "spell")
    setAttr(f, "spell1", spell)
    setAttr(f, "item1", nil)
    setAttr(f, "macro1", nil)
end

local function giveBack(f)
    local was = offered[f]
    if not was then return end
    offered[f] = nil
    if f:GetAttribute("spell1") ~= was.ours then return end
    for _, field in ipairs(FIELDS) do setAttr(f, field, was[field]) end
end

-- secure buttons on the frame, one per blessing to pick from; made and hidden out of combat only
local pickers = {}

local FACE = { "PAD1", "PAD2", "PAD3", "PAD4" }
local PICK_MARK_OPTS = { size = 14, point = "BOTTOM", x = 0, y = -4 }

local function picks(f, list)
    local icons = pickers[f]
    if not icons then
        if not list then return end
        icons = {}
        pickers[f] = icons
    end
    local own = f == selfBar
    local side = not own and sideOf(f)
    local padStyle = MonraGamepad and MonraGamepad.IsGamepadStyle()
    -- under a controller each icon wears its button's picture: the raid's speck would be lost under it
    local corner = padStyle and 14 or RAID_ICON
    local size = own and 30 or side and math.max(14, math.min(22, f:GetHeight() - 4)) or corner
    local unit = f:GetAttribute("unit")
    local count = list and #list or 0
    for i = 1, math.max(#icons, count) do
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
                if b.lastSize ~= size then
                    b.lastSize = size
                    b:SetSize(size, size)
                end
                local pointKey = (own and "o" or side or "c") .. ":" .. count .. ":" .. i .. ":" .. size
                if b.lastPointKey ~= pointKey then
                    b.lastPointKey = pointKey
                    b:ClearAllPoints()
                    if own then
                        b:SetPoint("LEFT", f, "LEFT", (i - 1) * (size + 2), 0)
                    elseif side == "LEFT" then
                        b:SetPoint("RIGHT", f, "LEFT", -4 - (count - i) * (size + 2), 0)
                    elseif side then
                        b:SetPoint("LEFT", f, "RIGHT", 4 + (i - 1) * (size + 2), 0)
                    else
                        b:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1 - (count - i) * (size + 1), 1)
                    end
                end
                setAttr(b, "spell", spell)
                setAttr(b, "unit", unit)
                if b.lastSpell ~= spell then
                    b.lastSpell = spell
                    b.icon:SetTexture(C_Spell.GetSpellTexture(spell))
                end
                -- under a controller each icon wears the button that casts it
                if MonraGamepad then
                    local pad = padStyle and FACE[i] or nil
                    if b.lastPad ~= pad then
                        b.lastPad = pad
                        MonraGamepad.MarkButton(b, pad, PICK_MARK_OPTS)
                    end
                end
                if not b:IsShown() then b:Show() end
            else
                if b:IsShown() then b:Hide() end
            end
        end
    end
end

---------------------------------------------------------------------------
-- Your own buffs with a controller: nothing is on screen until the button is held, then each missing one stands with
-- its face button, and letting go puts them away. Out of combat only, and while nothing is missing the button is
-- the game's.
---------------------------------------------------------------------------
-- a trigger may also count as Shift or Ctrl for the game, so every key is bound with those too
local PREFIX = { "", "SHIFT-", "CTRL-", "CTRL-SHIFT-", "ALT-", "ALT-SHIFT-", "ALT-CTRL-", "ALT-CTRL-SHIFT-" }
local HELD_SIZE = 34
local HELD_MARK_OPTS = { size = 18, point = "BOTTOM", x = 0, y = -6 }

local SELF_SNIPPET = [=[
    local panel = self:GetFrameRef("panel")
    if not down then
        self:ClearBindings()
        panel:Hide()
        return
    end
    if PlayerInCombat() then return end
    for i = 1, self:GetAttribute("keys") do
        self:SetBindingClick(true, self:GetAttribute("key" .. i), self:GetAttribute("to" .. i), "LeftButton")
    end
    panel:Show()
]=]

local selfPad

-- the button to hold, nil where there is none: not a controller, switched off, or the walk over the group has it
function Buffs.PadKey()
    if not (MonraGamepad and MonraGamepad.IsGamepadStyle()) then return nil end
    local key = settings().selfPad or "off" -- no button is taken until the player picks one
    if key == "off" or key == UI.Selector.DB().hold then return nil end
    return key
end

local function createSelfPad()
    local hold = CreateFrame("Button", "MonraUI_SelfPad", UIParent, "SecureHandlerClickTemplate")
    hold:RegisterForClicks("AnyDown", "AnyUp")
    hold:SetAttribute("_onclick", SELF_SNIPPET)
    local panel = CreateFrame("Frame", "MonraUI_SelfPadPanel", UIParent, "SecureHandlerBaseTemplate")
    panel:SetFrameStrata("HIGH")
    panel:SetSize(4 * (HELD_SIZE + 8), HELD_SIZE)
    -- where "Your missing buffs" stands in the edit mode
    panel:SetPoint("LEFT", selfBar, "LEFT")
    panel:Hide()
    SecureHandlerSetFrameRef(hold, "panel", panel)
    local casts, n = {}, 0
    for i = 1, 4 do
        local b = CreateFrame("Button", "MonraUI_SelfCast" .. i, panel, "SecureActionButtonTemplate")
        b:SetSize(HELD_SIZE, HELD_SIZE)
        b:SetPoint("LEFT", (i - 1) * (HELD_SIZE + 8), 0)
        -- keep click registration and useOnKeyDown aligned so casts fire once on release
        b:RegisterForClicks("AnyUp")
        b:SetAttribute("useOnKeyDown", false)
        b:SetAttribute("type", "spell")
        b:SetAttribute("unit", "player")
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b:Hide()
        casts[i] = b
        for _, prefix in ipairs(PREFIX) do
            n = n + 1
            hold:SetAttribute("key" .. n, prefix .. FACE[i])
            hold:SetAttribute("to" .. n, "MonraUI_SelfCast" .. i)
        end
    end
    hold:SetAttribute("keys", n)
    return { hold = hold, owner = CreateFrame("Frame", nil, UIParent), panel = panel, casts = casts }
end

-- out of combat only: what stands on the held button, and whether the button is ours at all
local function updateSelfPad(key, list)
    local count = key and list and math.min(#list, 4) or 0
    if count == 0 and not selfPad then return end
    selfPad = selfPad or createSelfPad()
    for i, b in ipairs(selfPad.casts) do
        local spell = i <= count and list[i] or nil
        setAttr(b, "spell", spell)
        if b.lastSpell ~= spell then
            b.lastSpell = spell
            b.icon:SetTexture(spell and C_Spell.GetSpellTexture(spell))
            b:SetShown(spell ~= nil)
            MonraGamepad.MarkButton(b, spell and FACE[i], HELD_MARK_OPTS)
        end
    end
    local want = count > 0 and key or nil
    -- bound anew only on a change: rewriting while the button is down would lose its release
    if want == selfPad.bound then return end
    selfPad.bound = want
    ClearOverrideBindings(selfPad.hold)
    ClearOverrideBindings(selfPad.owner)
    selfPad.panel:Hide()
    if not want then return end
    -- no priority: a window's own use of the button, like its tabs, goes first
    for _, prefix in ipairs(PREFIX) do
        SetOverrideBindingClick(selfPad.owner, false, prefix .. want, "MonraUI_SelfPad")
    end
end

-- whether this character has a buff to give at all
function Buffs.CanOffer()
    return canOffer(Buffs.Known())
end

local built = false
local unitResults = {}

-- combat: true when the fight is starting (attributes can still be written during that event)
function Buffs.Refresh(combat)
    if not built or InCombatLockdown() then return end
    local known = not combat and Buffs.Known() or nil
    if known and not canOffer(known) then known = nil end -- the frames are still given back below
    -- the player's own frame counts as showing them: the small bar is only for those who have no such frame
    local own = _G.MonraUI_player
    local covered = own ~= nil and own:IsVisible() or false
    wipe(unitResults)
    eachFrame(function(f)
        if not f:IsVisible() then
            if offered[f] then giveBack(f) end
            mark(f, nil)
            picks(f, nil)
            UI.Selector.SetPicks(f, nil)
            return
        end
        local unit = f:GetAttribute("unit")
        if unit and safeBool(UnitExists(unit)) and safeBool(UnitIsUnit(unit, "player")) then covered = true end
        local spell, list
        if known and unit then
            local cachedResult = unitResults[unit]
            if not cachedResult then
                local s, l = Buffs.Missing(unit, known)
                cachedResult = { spell = s, list = l }
                unitResults[unit] = cachedResult
            end
            spell, list = cachedResult.spell, cachedResult.list
        end
        if spell then take(f, spell) else giveBack(f) end
        mark(f, not list and spell or nil)
        picks(f, list)
        -- the pad casts the same: one suggestion on A, or the icons on A, B, X, Y
        UI.Selector.SetPicks(f, list or (spell and { spell }))
    end)
    local key = Buffs.PadKey()
    local spell, list
    if known and (key or not covered) then
        local cachedResult = unitResults.player
        if cachedResult then
            spell, list = cachedResult.spell, cachedResult.list
        else
            spell, list = Buffs.Missing("player", known)
        end
    end
    list = list or (spell and { spell })
    updateSelfPad(key, list)
    -- the small bar is for those with no other way: with the held button nothing stays on screen
    if key or covered then list = nil end
    picks(selfBar, list)
    UI.Selector.SetPicks(selfBar, list)
    UI.Selector.PicksChanged()
end

UI.Module("buffs", function()
    built = true
    -- protected in its own right: the pad's highlight is anchored to it from a restricted snippet
    selfBar = CreateFrame("Frame", "MonraUI_SelfBuffs", UIParent, "SecureHandlerBaseTemplate")
    selfBar:SetSize(126, 32)
    selfBar:SetAttribute("unit", "player")
    UI.Movable(selfBar, "selfbuffs", "Your missing buffs", 0, -170)
    -- its buttons are secure, so the game has to hide it in a fight
    RegisterStateDriver(selfBar, "visibility", "[combat] hide; show")
    UI.Selector.Use("buffs")
    if MonraGamepad and MonraGamepad.OnStyleChanged then
        MonraGamepad.OnStyleChanged(function() Buffs.Refresh() end)
    end
    local watch = CreateFrame("Frame")
    for _, event in ipairs({ "UNIT_AURA", "GROUP_ROSTER_UPDATE", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
        "PLAYER_ENTERING_WORLD", "SPELLS_CHANGED", "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "UNIT_PET" }) do
        pcall(watch.RegisterEvent, watch, event)
    end
    local dirty, since = true, 0
    watch:SetScript("OnEvent", function(_, event, unit)
        if event == "UNIT_AURA" then
            -- nothing is read in a fight and everything afresh after it
            if InCombatLockdown() then return dropAllScans() end
            if UI.Secret(unit) then
                dropAllScans()
            else
                -- a nameplate may be someone we show under another token, so what is kept of them goes too
                local guid = guidOf(unit)
                if guid then
                    dropScans(guid)
                elseif HEARD[unit] then
                    dropAllScans()
                end
                -- but only our own tokens are worth a redraw: nameplates, arena and bosses have no frame here
                if not HEARD[unit] then return end
            end
        elseif event == "PLAYER_TARGET_CHANGED" or event == "PLAYER_FOCUS_CHANGED" then
            -- nothing was heard about them while they were neither
            local guid = guidOf(event == "PLAYER_TARGET_CHANGED" and "target" or "focus")
            if guid then dropScans(guid) end
        elseif event == "UNIT_PET" then
            local guid = guidOf("pet")
            if guid then dropScans(guid) end
        elseif event ~= "SPELLS_CHANGED" then
            dropAllScans() -- roster, loading screen, start and end of a fight
        end
        if event == "SPELLS_CHANGED" or event == "PLAYER_ENTERING_WORLD" then Buffs.Forget() end
        if event == "PLAYER_REGEN_DISABLED" then return Buffs.Refresh(true) end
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

local HOLD = { { "off", "Off" }, { "PADLTRIGGER", "Left trigger" }, { "PADRTRIGGER", "Right trigger" },
    { "PADRSHOULDER", "Right bumper" } }

UI.HubPage(function(api, parent)
    local page, layout = api.Settings.RegisterVerticalLayoutSubcategory(parent, "Buffs")
    local C = UI.HubControls(api, page)
    local function changed()
        Buffs.Refresh()
        if UI.SmartMacros then UI.SmartMacros.Refresh() end
    end
    -- the saved value <-> a dropdown's word
    local function word(value)
        if value == nil then return "default" end
        if value == true then return "any" end
        if value == false then return "off" end
        return tostring(value)
    end
    local function value(chosenWord)
        if chosenWord == "default" then return nil end
        if chosenWord == "any" then return true end
        if chosenWord == "off" then return false end
        return tonumber(chosenWord) or chosenWord
    end
    local function dropdown(id, label, key, list, tip)
        C.choice(id, label, list,
            function() return word(settings()[key]) end,
            function(picked)
                settings()[key] = value(picked)
                changed()
            end, tip)
    end
    local function labelOf(buff)
        return buff.label or spellName(buff.id) or buff.key
    end
    -- "Ice Armor", "Mage Armor", ...
    local function variants(buff, list)
        for i, ids in ipairs(buff.any) do list[#list + 1] = { tostring(i), spellName(ids[1]) or ("#" .. i) } end
        list[#list + 1] = { "off", "Off" }
        return list
    end
    local function several(buff)
        return buff.any and #buff.any > 1
    end
    local entries = {}
    for _, buff in ipairs((mine())) do entries[#entries + 1] = buff end
    if select(2, mine()) == "PALADIN" then
        for _, entry in ipairs(BLESSINGS) do entries[#entries + 1] = entry end
    end
    for _, buff in ipairs(entries) do
        local label = labelOf(buff)
        if buff.tank then
            -- untouched: offered to the tanks, or to the player while nobody else tanks
            dropdown("buff_" .. buff.key, label, buff.key,
                { { "default", "Tanks, else you" }, { "any", "Everyone" }, { "off", "Off" } })
        elseif several(buff) then
            local tip = "The one the reminder asks for outside dungeons and raids."
            if buff.preset then
                local first = spellName(buff.any[buff.preset][1]) or "?"
                dropdown("buff_" .. buff.key, label, buff.key,
                    variants(buff, { { "default", first .. " (default)" }, { "any", "Any of them" } }), tip)
            else
                -- with no preset, the default is any of them
                C.choice("buff_" .. buff.key, label, variants(buff, { { "default", "Any of them" } }),
                    function()
                        local v = settings()[buff.key]
                        return v == true and "default" or word(v)
                    end,
                    function(picked)
                        settings()[buff.key] = value(picked)
                        changed()
                    end, tip)
            end
        else
            C.check("buff_" .. buff.key, label,
                function()
                    local v = settings()[buff.key]
                    if v == nil then return not buff.off end
                    return v and true or false
                end,
                function(on)
                    settings()[buff.key] = on
                    changed()
                end)
        end
        if buff.combat then
            local list = variants(buff, {})
            C.choice("buff_" .. buff.key .. "Combat", label .. " in combat", list,
                function()
                    local v = settings()[buff.key .. "Combat"]
                    if v == nil then v = settings()[buff.key] ~= false and buff.combat end
                    return word(v)
                end,
                function(picked)
                    settings()[buff.key .. "Combat"] = value(picked)
                    changed()
                end, "Smart buff casts it when you press it in a fight.")
        end
    end
    if #entries > 0 then
        layout:AddInitializer(api.CreateSettingsListSectionHeaderInitializer("In dungeons and raids"))
    end
    for _, buff in ipairs(entries) do
        local list = { { "default", "Same as outside" } }
        if buff.presetInside then
            list[1][2] = "Default (" .. (spellName(buff.any[buff.presetInside][1]) or "?") .. " if none picked)"
        end
        if several(buff) then
            list[#list + 1] = { "any", "Any of them" }
            variants(buff, list)
        else
            if buff.tank then list[#list + 1] = { "tanks", "Tanks, else you" } end
            list[#list + 1] = { "any", buff.tank and "Everyone" or "On" }
            list[#list + 1] = { "off", "Off" }
        end
        dropdown("buffInside_" .. buff.key, labelOf(buff), buff.key .. "Inside", list)
    end
    if not UI.SmartMacros then return end
    C.check("smart_reminder", "Show the Smart buff reminder",
        function() return UI.DB().smartReminder ~= false end,
        function(on)
            UI.DB().smartReminder = on
            UI.SmartMacros.Refresh()
        end, "An icon while somebody lacks a buff: click it to cast.")
    layout:AddInitializer(api.CreateSettingsButtonInitializer("Smart buff key", "Set a key",
        function() UI.SmartMacros.AskKey() end))
end)

UI.PadSettings(function(api, page, layout)
    local C = UI.HubControls(api, page)
    layout:AddInitializer(api.CreateSettingsListSectionHeaderInitializer("Buffs"))
    C.choice("buff_hold", "Hold to pick who", HOLD,
        function() return UI.Selector.DB().hold or "off" end,
        function(value)
            UI.Selector.DB().hold = value ~= "off" and value or nil
            UI.Selector.Refresh()
            Buffs.Refresh()
        end)
    C.choice("buff_selfpad", "Hold for your own buffs", HOLD,
        function() return settings().selfPad or "off" end,
        function(value)
            settings().selfPad = value
            Buffs.Refresh()
            UI.Selector.Refresh()
        end, "Nothing shows until you hold it. The same button as above keeps its job there.")
end)
