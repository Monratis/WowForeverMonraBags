-- Aggro.IsTank: group role, MAINTANK and manual healer pick win; an explicit DPS or healer role is not turned into a
-- tank by a tank aura or stance, while unassigned units still fall back to aura/stance detection.
local function check(cond, msg)
    if not cond then error("ASSERT FAILED: " .. msg, 2) end
end

local db, roles, mainTank, aura, names, players, secret = {}, {}, {}, {}, {}, {}, {}
local form, powerType, playerClass = 0, "ENERGY", "DRUID"

local UI = {
    Secret = function(v) return v ~= nil and secret[v] == true end,
    DB = function() return db end,
    PadOff = function() return true end,
}

local env = setmetatable({
    MonraUI = { UI = UI },
    CreateFrame = function()
        return {
            RegisterUnitEvent = function() end,
            RegisterEvent = function() end,
            SetScript = function() end,
        }
    end,
    UnitGroupRolesAssigned = function(u) return roles[u] end,
    GetPartyAssignment = function(kind, u) return kind == "MAINTANK" and mainTank[u] or false end,
    UnitHasEffectivelyTankAura = function(u) return aura[u] end,
    UnitName = function(u) return names[u] end,
    UnitIsPlayer = function(u) return players[u] ~= false end,
    UnitClass = function() return playerClass, playerClass end,
    GetShapeshiftForm = function() return form end,
    UnitPowerType = function() return 0, powerType end,
}, { __index = _G })

assert(loadfile("modules/MonraUI/Aggro.lua", "t", env))()
local IsTank = UI.Aggro.IsTank

-- assigned TANK role
roles.party1 = "TANK"
check(IsTank("party1") == true, "assigned TANK role is a tank")

-- explicit DAMAGER / HEALER is NOT overridden by UnitHasEffectivelyTankAura
roles.party2 = "DAMAGER"
aura.party2 = true
check(IsTank("party2") == false, "DAMAGER with tank aura is not a tank")

roles.party3 = "HEALER"
aura.party3 = true
check(IsTank("party3") == false, "HEALER with tank aura is not a tank")

-- explicit DAMAGER player in Bear Form / Defensive Stance is NOT a tank
roles.player = "DAMAGER"
powerType = "RAGE"
aura.player = true
check(IsTank("player") == false, "DAMAGER player in bear form is not a tank")

-- MAINTANK overrides DAMAGER
mainTank.party2 = true
check(IsTank("party2") == true, "MAINTANK mark is a tank even with DAMAGER role")
mainTank.party2 = nil

-- manual healer tank pick matches by player name (and ignores NPCs with the same name)
names.party4 = "Blatni"
roles.party4 = "NONE"
db.heal = { tank = "Blatni" }
check(IsTank("party4") == true, "manual healer tank pick is recognized")
players.npc1 = false
names.npc1 = "Blatni"
check(IsTank("npc1") == false, "NPC sharing tank name is ignored")
players.npc1 = nil

-- unassigned unit with manual healer pick still wins even if role is DAMAGER
roles.party4 = "DAMAGER"
check(IsTank("party4") == true, "manual healer tank pick overrides DAMAGER role")
db.heal = nil
roles.party4 = "NONE"
check(IsTank("party4") == false, "without pick or aura, NONE role is not a tank")

-- unassigned unit falls back to tank aura / player stance
aura.party4 = true
check(IsTank("party4") == true, "unassigned unit with tank aura is a tank")
roles.player = "NONE"
aura.player = nil
powerType = "RAGE"
check(IsTank("player") == true, "unassigned druid player in bear form is a tank")
powerType = "ENERGY"
check(IsTank("player") == false, "unassigned druid player in cat form is not a tank")

playerClass = "WARRIOR"
form = 2
check(IsTank("player") == true, "unassigned warrior player in defensive stance is a tank")
form = 1
check(IsTank("player") == false, "unassigned warrior player in battle stance is not a tank")

-- secret values are treated safely (never match or throw)
secret["SECRET_ROLE"] = true
secret["SECRET_NAME"] = true
roles.party4 = "SECRET_ROLE"
names.party4 = "SECRET_NAME"
aura.party4 = nil
db.heal = { tank = "Blatni" }
check(IsTank("party4") == false, "secret role and name safely return false")

print("PASS aggro tank")
