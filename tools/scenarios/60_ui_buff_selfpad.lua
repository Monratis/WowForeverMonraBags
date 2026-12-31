-- Held controller button for missing self-buffs: hidden until held, bound only out of combat while a buff is missing,
-- lower priority than windows' own tab buttons, and unused slots start hidden.
local sim = require("modules")

local function frame(name)
    local attrs, refs, shown, scripts = {}, {}, true, {}
    local f = {
        GetName = function() return name end,
        SetAttribute = function(_, k, v) attrs[k] = v end,
        GetAttribute = function(_, k) return attrs[k] end,
        GetFrameRef = function(_, k) return refs[k] end,
        _setRef = function(k, v) refs[k] = v end,
        SetScript = function(_, k, fn) scripts[k] = fn end,
        GetScript = function(_, k) return scripts[k] end,
        HookScript = function() end,
        Show = function() shown = true end,
        Hide = function() shown = false end,
        SetShown = function(_, on) shown = on and true or false end,
        IsShown = function() return shown end,
        IsVisible = function() return shown end,
        CreateTexture = function() return sim.blank() end,
        RegisterEvent = function() end,
        RegisterForClicks = function() end,
        SetSize = function() end,
        SetPoint = function() end,
        ClearAllPoints = function() end,
        SetFrameStrata = function() end,
        SetFrameLevel = function() end,
        GetFrameLevel = function() return 1 end,
        Click = function() end,
    }
    return f
end

local frames, bindings, marks, combat, gamepad = {}, {}, {}, false, true
local styleChanged
local db = { buffSettings = { thorns = true } }
local auras = {}
local builders = {}
local selectorRefreshed = 0
local selectorDB = { hold = "PADLTRIGGER" }
local picksByFrame = {}

local env
env = sim.environment({
    MonraUI = {
        UI = {
            STYLE = { accent = { 1, 1, 1 } },
            DB = function() return db end,
            Secret = function() return false end,
            Border = function() return {} end,
            Paint = function() end,
            Font = function() return sim.blank() end,
            Movable = function() end,
            HubPage = function() end,
            PadSettings = function() end,
            HubControls = function() return sim.blank() end,
            Module = function(name, fn) builders[name] = fn end,
            Selector = {
                DB = function() return selectorDB end,
                Use = function() end,
                SetPicks = function(f, list) picksByFrame[f] = list end,
                PicksChanged = function() end,
                Refresh = function() selectorRefreshed = selectorRefreshed + 1 end,
            },
        },
    },
    MonraGamepad = {
        IsGamepadStyle = function() return gamepad end,
        OnStyleChanged = function(fn) styleChanged = fn end,
        MarkButton = function(b, key, opts) marks[b] = { key = key, opts = opts } end,
        ButtonGlyph = function(k) return k end,
    },
    CreateFrame = function(_, name)
        local f = frame(name)
        if name then frames[name] = f; env[name] = f end
        return f
    end,
    SecureHandlerSetFrameRef = function(h, key, target) h._setRef(key, target) end,
    SetOverrideBindingClick = function(owner, isPrio, key, target, btn)
        bindings[owner] = bindings[owner] or {}
        bindings[owner][key] = { priority = isPrio, target = target, btn = btn or "LeftButton" }
    end,
    ClearOverrideBindings = function(owner) bindings[owner] = nil end,
    InCombatLockdown = function() return combat end,
    PlayerInCombat = function() return combat end,
    UnitClass = function() return "Druid", "DRUID" end,
    UnitExists = function() return true end,
    UnitCanAssist = function() return true end,
    UnitIsConnected = function() return true end,
    UnitIsDeadOrGhost = function() return false end,
    UnitIsUnit = function(a, b) return a == b end,
    UnitGUID = function(u) return "guid-" .. tostring(u) end,
    IsInGroup = function() return false end,
    IsInRaid = function() return false end,
    RegisterStateDriver = function() end,
    wipe = function(t) for k in pairs(t) do t[k] = nil end return t end,
    GetTime = function() return 100 end,
    UIParent = frame("UIParent"),
    GameTooltip = sim.blank(),
    Enum = { SpellBookSpellBank = { Player = 0 } },
    C_Spell = {
        GetSpellName = function(id) return ({ [1126] = "Mark of the Wild", [467] = "Thorns" })[id] end,
        GetSpellTexture = function(n) return n == "Thorns" and 136104 or 136078 end,
        IsSpellUsable = function() return true end,
        IsSpellInRange = function() return true end,
    },
    C_UnitAuras = {
        GetAuraDataByIndex = function(_, i) return auras[i] and { name = auras[i] } or nil end,
    },
    C_SpellBook = {
        GetNumSpellBookSkillLines = function() return 1 end,
        GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = 2 } end,
        GetSpellBookItemInfo = function(i)
            return ({ { name = "Mark of the Wild" }, { name = "Thorns" } })[i]
        end,
    },
})
env._G = env

sim.load("modules/MonraUIBuffs/Buffs.lua", env)
builders.buffs()

local Buffs = env.MonraUI.UI.Buffs
assert(Buffs.PadKey() == nil, "no button is taken by default")
db.buffSettings = db.buffSettings or {}
db.buffSettings.selfPad = "PADRSHOULDER"
assert(Buffs.PadKey() == "PADRSHOULDER", "the chosen button is held")
Buffs.Refresh()

-- Find the owner frame (the anonymous frame with PADRSHOULDER bound)
local function ownerOf(key)
    for owner, map in pairs(bindings) do
        if map[key] then return owner, map[key] end
    end
end

local owner, rb = ownerOf("PADRSHOULDER")
assert(owner and rb.priority == false and rb.target == "MonraUI_SelfPad", "RB bound at lower priority than windows")
local hold = frames.MonraUI_SelfPad
local panel = frames.MonraUI_SelfPadPanel
assert(hold and panel and not panel:IsShown(), "panel hidden until RB held")
assert(frames.MonraUI_SelfCast1:IsShown() and frames.MonraUI_SelfCast2:IsShown(), "missing buff slots shown")
assert(not frames.MonraUI_SelfCast3:IsShown() and not frames.MonraUI_SelfCast4:IsShown(), "unused slots start hidden")
assert(marks[frames.MonraUI_SelfCast1].key == "PAD1" and marks[frames.MonraUI_SelfCast2].key == "PAD2", "face marks assigned")
assert(not picksByFrame[frames.MonraUI_SelfBuffs], "small self bar stays empty with held button")

-- Execute the exact _onclick snippet in a minimal restricted env (down=true then down=false)
local function runSnippet(down)
    local selfProxy = setmetatable({
        GetFrameRef = function(_, k) return hold:GetFrameRef(k) end,
        GetAttribute = function(_, k) return hold:GetAttribute(k) end,
        SetBindingClick = function(_, prio, key, to, btn)
            bindings[hold] = bindings[hold] or {}
            bindings[hold][key] = { priority = prio, target = to, btn = btn }
        end,
        ClearBindings = function() bindings[hold] = nil end,
    }, {})
    local chunk = assert(load(hold:GetAttribute("_onclick"), "SELF_SNIPPET", "t", {
        self = selfProxy, down = down, PlayerInCombat = function() return combat end,
    }))
    chunk()
end

runSnippet(true)
assert(panel:IsShown(), "holding RB shows panel")
assert(bindings[hold].PAD1.target == "MonraUI_SelfCast1" and bindings[hold].PAD1.priority == true, "PAD1 bound to slot 1")
assert(bindings[hold]["SHIFT-PAD2"].target == "MonraUI_SelfCast2", "modifier prefix bound")

runSnippet(false)
assert(not panel:IsShown(), "releasing RB hides panel")
assert(not bindings[hold], "releasing RB clears hold bindings")
assert(bindings[owner] and bindings[owner].PADRSHOULDER, "releasing RB keeps owner RB binding")

-- Entering combat while held clears both bindings and hides panel
runSnippet(true)
assert(panel:IsShown(), "panel shown before combat")
Buffs.Refresh(true)
assert(not panel:IsShown() and not bindings[hold] and not bindings[owner], "combat start clears self pad")

-- Back out of combat: all buffed leaves RB unbound
auras = { "Mark of the Wild", "Thorns" }
env.MonraUI.UI.Buffs.Refresh()
-- Clear scan cache via PLAYER_ENTERING_WORLD-style fresh spell book/aura change: simulate empty aura cache
-- by switching unit GUID
env.UnitGUID = function(u) return "guid2-" .. tostring(u) end
Buffs.Refresh()
assert(not ownerOf("PADRSHOULDER") and not panel:IsShown(), "no missing buffs leaves RB to the game")

-- Conflict guard: same button as hold disables selfPad
auras = {}
env.UnitGUID = function(u) return "guid3-" .. tostring(u) end
selectorDB.hold = "PADRSHOULDER"
Buffs.Refresh()
assert(Buffs.PadKey() == nil and not ownerOf("PADRSHOULDER"), "same button as hold yields to walk")
selectorDB.hold = "PADLTRIGGER"

-- Switching gamepad style off immediately unbinds via OnStyleChanged
Buffs.Refresh()
assert(ownerOf("PADRSHOULDER"), "RB rebound after conflict cleared")
assert(styleChanged, "OnStyleChanged registered")
gamepad = false
styleChanged()
assert(not ownerOf("PADRSHOULDER") and Buffs.PadKey() == nil, "turning off gamepad unbinds immediately")

-- Selector excludes MonraUI_SelfBuffs when selfPad is active (no MonraUI_player frame)
gamepad = true
local selEnv
selEnv = sim.environment({
    MonraUI = {
        UI = {
            STYLE = { accent = { 1, 1, 1 } },
            DB = function() return { heal = { pad = { hold = "PADLTRIGGER" } } } end,
            Border = function() return {} end,
            Paint = function() end,
            Font = function() return sim.blank() end,
            Buffs = { PadKey = function() return db.buffSettings.selfPad ~= "off" and "PADRSHOULDER" or nil end },
        },
    },
    MonraGamepad = { IsGamepadStyle = function() return true end, OnStyleChanged = function() end },
    CreateFrame = function(_, name)
        local f = frame(name)
        if name then selEnv[name] = f end
        return f
    end,
    SecureHandlerSetFrameRef = function(h, key, target) h._setRef(key, target) end,
    SetOverrideBindingClick = function() end,
    ClearOverrideBindings = function() end,
    InCombatLockdown = function() return false end,
    IsInGroup = function() return false end,
    IsInRaid = function() return false end,
    wipe = function(t) for k in pairs(t) do t[k] = nil end return t end,
    GetTime = function() return 100 end,
    UIParent = frame("UIParent"),
})
selEnv._G = selEnv
selEnv.MonraUI_SelfBuffs = frame("MonraUI_SelfBuffs")
sim.load("modules/MonraUI/Selector.lua", selEnv)
selEnv.MonraUI.UI.Selector.Use("buffs")
assert(selEnv.MonraUI_HealPad:GetAttribute("count") == 0, "solo walk skips SelfBuffs when selfPad is active")
db.buffSettings.selfPad = "off"
selEnv.MonraUI.UI.Selector.Refresh()
assert(selEnv.MonraUI_HealPad:GetAttribute("count") == 1, "solo walk includes SelfBuffs when selfPad is off")

-- Buffs changing while the walk is on screen: the game refuses a Click from addon code on a secure handler, so
-- the redraw has to go through SecureHandlerExecute, which gives the snippet `self` alone
local body
selEnv.SecureHandlerExecute = function(_, code) body = code end
local pad = selEnv.MonraUI_HealPad
pad.Click = function() error("Cannot call restricted closure from insecure code") end
selEnv.MonraUI_HealTarget:Show()
selEnv.MonraUI.UI.Selector.SetPicks(selEnv.MonraUI_SelfBuffs, { "Thorns" })
selEnv.MonraUI.UI.Selector.PicksChanged()
assert(body, "a shown highlight is redrawn")
assert(load(body, "REDRAW", "t", { self = pad, PlayerInCombat = function() return false end }))()
assert(pad:GetFrameRef("cast1"):GetAttribute("spell") == "Thorns", "the redraw puts the buff on the face button")

print("PASS buff selfpad")

-- Thorns: oneself while nobody else tanks, the tank's alone once somebody does
do
    local tank
    env.UnitExists = function(unit) return unit == "player" or unit == "party1" end
    env.UnitIsDeadOrGhost = function() return false end
    env.UnitIsConnected = function() return true end
    env.UnitCanAssist = function() return true end
    env.UnitIsUnit = function(a, b) return a == b end
    env.IsInRaid = function() return false end
    env.MonraUI.UI.Aggro = { IsTank = function(unit) return unit == tank end }
    auras = {}
    db.buffSettings.thorns = nil -- the player has not decided
    local known = { ["Mark of the Wild"] = true, Thorns = true }
    local function thorns(unit)
        local spell, list = Buffs.Missing(unit, known, { anyway = true })
        for _, name in ipairs(list or { spell }) do
            if name == "Thorns" then return true end
        end
        return false
    end
    assert(thorns("player") and not thorns("party1"), "no tank: Thorns on oneself")
    tank = "party1"
    assert(thorns("party1") and not thorns("player"), "a tank: Thorns for the tank only")
    print("PASS thorns go to the tank")
end

-- a fresh buff is left alone; one running out within two minutes is due again for who asks for that
do
    local ends
    env.C_UnitAuras.GetAuraDataByIndex = function(_, i)
        return i == 1 and { name = "Mark of the Wild", expirationTime = ends } or nil
    end
    local known = { ["Mark of the Wild"] = true }
    local opts = { anyway = true, soon = true }
    -- (later each time: what was last read of a unit is kept for ten seconds)
    env.GetTime = function() return 200 end
    ends = 200 + 3600
    assert(not Buffs.Missing("player", known, opts), "an hour left: nothing to say")
    env.GetTime = function() return 300 end
    ends = 300 + 90
    assert(Buffs.Missing("player", known, opts) == "Mark of the Wild", "running out: offered again")
    assert(not Buffs.Missing("player", known, { anyway = true }), "the frames still offer only what is missing")
    print("PASS buff running out")
end

-- a picked armor is asked for even while another is up; a dungeon may have its own pick
do
    local up, inside = "Ice Armor", false
    env.UnitClass = function() return "Mage", "MAGE" end
    env.C_Spell.GetSpellName = function(id)
        return ({ [7302] = "Ice Armor", [6117] = "Mage Armor" })[id]
    end
    env.C_UnitAuras.GetAuraDataByIndex = function(_, i) return i == 1 and { name = up } or nil end
    env.IsInInstance = function() return inside, inside and "party" or "none" end
    Buffs.Forget()
    local known = { ["Ice Armor"] = true, ["Mage Armor"] = true }
    local now = 1000
    local function asked()
        now = now + 100 -- what was last read of a unit is kept for a while
        env.GetTime = function() return now end
        return Buffs.Missing("player", known, { anyway = true })
    end
    db.buffSettings.armor, db.buffSettings.armorInside = nil, nil
    assert(not asked(), "any armor will do until one is picked")
    db.buffSettings.armorInside = 2
    assert(not asked(), "the dungeon's pick is not for outside")
    inside = true
    assert(asked() == "Mage Armor", "in a dungeon the picked armor is asked for")
    up = "Mage Armor"
    assert(not asked(), "and is enough once on")
    db.buffSettings.armorInside = false
    up = "none"
    assert(not asked(), "off in dungeons")
    db.buffSettings.armorInside = nil
    print("PASS buff choices")
end

-- with any armor wanted both are offered; a pick not learnt yet falls back
do
    env.IsInInstance = function() return false, "none" end
    env.C_UnitAuras.GetAuraDataByIndex = function() return nil end
    env.GetTime = function() return 5000 end
    Buffs.Forget()
    local both = { ["Ice Armor"] = true, ["Mage Armor"] = true }
    db.buffSettings.armor = nil
    local spell, list = Buffs.Missing("player", both, { anyway = true })
    assert(spell == "Ice Armor" and list and list[2] == "Mage Armor", "both armors to pick from")
    db.buffSettings.armor = 2
    assert(Buffs.Missing("player", { ["Ice Armor"] = true }, { anyway = true }) == "Ice Armor",
        "the picked one is not learnt: what there is")
    db.buffSettings.armor = nil
    print("PASS buff fallback")
end

-- a hunter's aspect in a fight: off together with the aspect unless picked by itself, never Cheetah for want of Hawk
do
    env.UnitClass = function() return "Hunter", "HUNTER" end
    env.C_Spell.GetSpellName = function(id)
        return ({ [13165] = "Hawk", [13163] = "Monkey", [5118] = "Cheetah" })[id]
    end
    Buffs.Forget()
    local all = { Hawk = true, Monkey = true, Cheetah = true }
    db.buffSettings.aspect, db.buffSettings.aspectCombat = nil, nil
    assert(Buffs.CombatSpell(all) == "Hawk", "Hawk by default")
    assert(Buffs.CombatSpell({ Monkey = true }) == "Monkey", "no Hawk yet: Monkey")
    db.buffSettings.aspect = false
    assert(not Buffs.CombatSpell(all), "the aspect switched off takes the fight's with it")
    db.buffSettings.aspectCombat = 1
    assert(Buffs.CombatSpell(all) == "Hawk", "unless picked for itself")
    db.buffSettings.aspect, db.buffSettings.aspectCombat = nil, nil
    print("PASS hunter combat aspect")
end
