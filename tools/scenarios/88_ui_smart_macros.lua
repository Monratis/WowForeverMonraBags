-- The "Smart buff" and "Use quest item" macros: made when first put on a button, rewritten out of a fight only.
local function check(cond, msg)
    if not cond then error("ASSERT FAILED: " .. msg, 2) end
end

local macros, combat, room, edits = {}, false, true, 0
local friendly, missing, tracked = false, { player = "Thorns", target = "Mark of the Wild" }, nil
local bagItem = 111
local renew, form, usable = {}, 0, true
local isPlayer = {}

local UI = { Secret = function() return false end,
    Buffs = { Known = function() return {} end,
    Order = function() return { "Mark of the Wild", "Thorns" } end,
    Missing = function(unit, _, opts)
        if opts and opts.renew then return renew[unit] end
        return missing[unit]
    end } }
local onEvent
local slots, cursor, said, canBuff = {}, nil, {}, true
local env = setmetatable({
    MonraUI = { UI = UI },
    UnitGUID = function() return "Player-1" end,
    MonraGamepad = { IsGamepadStyle = function() return true end },
    HasAction = function(slot) return slots[slot] ~= nil end,
    PickupMacro = function(name) cursor = macros[name] and name end,
    PlaceAction = function(slot) slots[slot], cursor = cursor, nil end,
    GetCursorInfo = function() return cursor end,
    ClearCursor = function() cursor = nil end,
    CreateFrame = function()
        return { RegisterEvent = function() end, SetScript = function(_, _, fn) onEvent = fn end }
    end,
    InCombatLockdown = function() return combat end,
    IsInRaid = function() return false end,
    UnitClass = function() return "Druid", "DRUID" end,
    GetShapeshiftForm = function() return form end,
    C_Spell = { IsSpellUsable = function() return usable end },
    IsInGroup = function() return true end,
    CreateMacro = function(name, _, text) if room then macros[name] = text end end,
    EditMacro = function(name, _, _, text) macros[name], edits = text, edits + 1 end,
    GetMacroBody = function(name) return macros[name] end,
    GetMacroIndexByName = function(name) return macros[name] and 1 or 0 end,
    UnitExists = function(unit) return unit == "player" or (friendly and unit == "target") end,
    UnitIsPlayer = function(unit) return isPlayer[unit] ~= false end,
    UnitCanAssist = function() return true end,
    UnitIsDeadOrGhost = function() return false end,
    C_SuperTrack = { GetSuperTrackedQuestID = function() return tracked end },
    C_QuestLog = { GetLogIndexForQuestID = function() return 1 end },
    GetQuestLogSpecialItemInfo = function() return "|Hitem:222::|h[Net]|h" end,
    NUM_BAG_SLOTS = 0,
    C_Timer = { After = function(_, fn) fn() end },
    C_Container = {
        GetContainerNumSlots = function() return 1 end,
        GetContainerItemID = function() return bagItem end,
        GetContainerItemQuestInfo = function() return { isQuestItem = true } end,
    },
    C_Item = { GetItemSpell = function() return "Use" end },
}, { __index = _G })

assert(loadfile("modules/MonraUI/GroundItems.lua", "t", env))()
assert(loadfile("modules/MonraUI/SmartMacros.lua", "t", env))()
local Smart = UI.SmartMacros

check(#Smart.Entries() == 2, "both actions are listed")
check(next(macros) == nil, "no macro is made until one is put on a button")
check(Smart.Ensure("buff"), "the buff macro is made")
check(macros.MonraBuff == "#showtooltip\n/cast [@player] Thorns", "with no friendly target it buffs the player")

friendly = true
onEvent(nil, "PLAYER_TARGET_CHANGED")
check(macros.MonraBuff == "#showtooltip\n/cast [@target,help,nodead] Mark of the Wild", "the friendly target comes first")

-- a friendly NPC is not somebody to buff: the player is
isPlayer.target = false
onEvent(nil, "PLAYER_TARGET_CHANGED")
check(macros.MonraBuff == "#showtooltip\n/cast [@player] Thorns", "an NPC target is ignored")
isPlayer.target = nil
missing.target = "Mark of the Wild"
onEvent(nil, "PLAYER_TARGET_CHANGED")

combat = true
missing.target = nil
onEvent(nil, "PLAYER_TARGET_CHANGED")
Smart.Update()
check(macros.MonraBuff:find("Mark of the Wild", 1, true), "nothing is rewritten in a fight")
combat = false
onEvent(nil, "PLAYER_REGEN_ENABLED")
check(macros.MonraBuff == "#showtooltip\n/cast [@player] Thorns", "a target in need of nothing: on to the player")
missing.player, missing.party2 = nil, "Mark of the Wild"
onEvent(nil, "UNIT_AURA", "party2")
check(macros.MonraBuff == "#showtooltip\n/cast [@party2,help,nodead] Mark of the Wild", "then the next in the group")
missing.party2 = nil
onEvent(nil, "UNIT_AURA", "party2")
check(macros.MonraBuff == "#showtooltip", "everybody buffed: the macro casts nothing")
renew.target = "Mark of the Wild"
onEvent(nil, "PLAYER_TARGET_CHANGED")
check(macros.MonraBuff == "#showtooltip\n/cast [@target,help,nodead] Mark of the Wild", "nothing missing: renew")
form, usable = 3, false
onEvent(nil, "UPDATE_SHAPESHIFT_FORM")
check(macros.MonraBuff:find("/cancelform [nocombat,nostealth]", 1, true), "a shifted druid leaves the form first")
renew.target, form, usable = nil, 0, true
onEvent(nil, "PLAYER_TARGET_CHANGED")
missing.player, missing.party2 = "Thorns", "Mark of the Wild"
onEvent(nil, "PLAYER_TARGET_CHANGED")
check(macros.MonraBuff:find("@party2,help,nodead] Mark of the Wild", 1, true), "the main buff for all, then the rest")
missing.player, missing.party2 = nil, nil
onEvent(nil, "PLAYER_TARGET_CHANGED")
local before = edits
Smart.Update()
check(edits == before, "an unchanged macro is not written again")

check(Smart.Ensure("quest") and macros.MonraQuest == "#showtooltip\n/use item:111", "a quest item from the bags")
tracked = 5
Smart.Update()
check(macros.MonraQuest == "#showtooltip\n/use item:222", "the tracked quest's item first")
tracked, bagItem = nil, 211527
Smart.Update()
check(macros.MonraQuest == "#showtooltip\n/use [@player] item:211527",
    "a quest item that asks for a spot goes at your feet")
bagItem = 111

-- the default places: LT + RT + B and X, only empty ones, once a character
local buffs = UI.Buffs
local db = {}
UI.DB = function() return db end
UI.Say = function(text) said[#said + 1] = text end
UI.PadAssign = { Available = function() return true end, Slot = function(_, id) return id end }
UI.Buffs.CanOffer = function() return canBuff end
slots[31], canBuff = "a spell of the player's", false
Smart.Place()
check(slots[31] == "a spell of the player's" and slots[29] == "MonraQuest", "a full place is left, the next free taken")
canBuff = true
Smart.Place()
check(slots[30] == "MonraBuff" and #said == 2, "the buff follows once there is one to give")
slots[29], slots[30] = nil, nil
Smart.Place()
check(slots[29] == nil and slots[30] == nil, "what the player took off stays off")

macros, room = {}, false
local ok, why = Smart.Ensure("buff")
check(not ok and why ~= nil, "a full macro book is said, not ignored")

UI.Buffs = nil
check(#Smart.Entries() == 1, "without the buffs module there is no buff action")

-- the reminder and our own secure button: the same lines as the macro, shown only while something would be cast
local shown, picture, lines = false, nil, nil
env.MonraGamepad = nil
env.C_Spell.GetSpellTexture = function(spell) return "icon of " .. spell end
env.UIParent = {}
env.CreateFrame = function()
    local part = setmetatable({ SetTexture = function(_, t) picture = t end }, { __index = function() return function() end end })
    return setmetatable({ Show = function() shown = true end, Hide = function() shown = false end,
        SetAttribute = function(_, k, v) if k == "macrotext" then lines = v end end,
        CreateTexture = function() return part end, CreateFontString = function() return part end },
        { __index = function() return function() end end })
end
UI.Movable = function() end
UI.Buffs = buffs
missing.player = "Mark of the Wild"
Smart.Update()
check(shown and picture == "icon of Mark of the Wild", "something lacking: the reminder shows it")
check(lines == "#showtooltip\n/cast [@player] Mark of the Wild", "the button casts it")
missing.player = nil
Smart.Update()
check(not shown, "nothing lacking: gone")
friendly, renew.target = true, "Mark of the Wild"
Smart.Update()
check(lines:find("@target", 1, true) and not shown, "a fresh buff of ours: the key renews it, no reminder")

-- a hunter's press in a fight: the combat aspect, and the rest only out of one
UI.Buffs.CombatSpell = function() return "Aspect of the Hawk" end
missing.player = "Aspect of the Cheetah"
Smart.Update()
check(lines == "#showtooltip\n/cast [@player,nocombat] Aspect of the Cheetah\n/cast [combat] !Aspect of the Hawk",
    "one line for out of a fight, one for in it")
missing.player, renew.target, friendly = nil, nil, false
Smart.Update()
check(lines == "#showtooltip\n/cast [combat] !Aspect of the Hawk" and not shown, "nothing lacking: ready for a fight")

print("PASS smart macros")
