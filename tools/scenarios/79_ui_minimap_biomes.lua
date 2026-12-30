-- The minimap's biomes: a town adds its own to its zone's, a dungeon never takes the zone's, and a worn item lights
-- the biome it works in.
local sim = require("modules")
local widget = sim.widgets()

local made = {}
local lines = {}
local tooltip = widget()
function tooltip:SetText(t) lines = { t } end
function tooltip:AddLine(t) lines[#lines + 1] = t end

local UI = sim.blank({ Skin = sim.blank({ Ours = {} }), Secret = function() return false end })
local instance = { "Kalimdor", "none", 0, "", 0, 0, false, 1 }
local subzone, map, link = "", 1446, nil

local env = sim.environment({
    MonraUI = { UI = UI },
    CreateFrame = function()
        local f = widget()
        f.scripts = {}
        function f:SetScript(kind, fn) self.scripts[kind] = fn end
        function f:Show() self.shown = true end
        function f:Hide() self.shown = false end
        made[#made + 1] = f
        return f
    end,
    GameTooltip = tooltip,
    Enum = { UIMapType = { Zone = 3 } },
    C_Map = {
        GetBestMapForUnit = function() return map end,
        GetMapInfo = function(id) return { mapType = 3, name = "?", parentMapID = 0, mapID = id } end,
        GetAreaInfo = function() return nil end,
    },
    C_TooltipInfo = false,
    GetInstanceInfo = function() return (table.unpack or unpack)(instance) end,
    GetRealZoneText = function() return "" end,
    GetSubZoneText = function() return subzone end,
    GetInventoryItemLink = function(_, slot) return slot == 13 and link or nil end,
})
sim.load("modules/MonraUIHUD/BiomeData.lua", env)
sim.load("modules/MonraUIHUD/Biomes.lua", env)

local function shown()
    UI.Biomes.Refresh(widget(), widget(), false)
    local list = {}
    for _, medal in ipairs(made) do
        if medal.shown then list[#list + 1] = medal.kind end
    end
    return table.concat(list, ",")
end

assert(shown() == "wasteland,desert", "Tanaris: " .. shown())
subzone = "Gadgetzan"
assert(shown() == "wasteland,desert,city", "Gadgetzan: " .. shown())

link = "|Hitem:274648:0|h[The Desert Rose]|h"
shown()
made[2].scripts.OnEnter(made[2])
assert(table.concat(lines, "/") == "Desert/The Desert Rose: active", table.concat(lines, "/"))

subzone, map = "", 1429
assert(shown() == "forest", "Elwynn: " .. shown())
made[1].scripts.OnEnter(made[1])
assert(table.concat(lines, "/") == "Forest/Nothing you wear uses it/The Desert Rose needs: Desert",
    table.concat(lines, "/"))

instance = { "The Deadmines", "party", 1, "", 5, 0, false, 36 }
assert(shown() == "underground,city", "Deadmines: " .. shown())
instance = { "Somewhere", "party", 1, "", 5, 0, false, 9999 }
assert(shown() == "", "an unknown dungeon shows nothing: " .. shown())

-- day and night stand first; an item that is stronger at night lights the moon
local isDay = true
env.C_DateAndTime = { IsDayTime = function() return isDay end }
env.C_TooltipInfo = { GetInventoryItem = function()
    return { lines = { { leftText = "Equip: Healing increased by 22. This effect is doubled at Night." } } }
end }
instance = { "Kalimdor", "none", 0, "", 0, 0, false, 1 }
link = "|Hitem:1:0|h[Moonwoven Leggings]|h"
assert(shown() == "day,forest", "day: " .. shown())
made[1].scripts.OnEnter(made[1])
assert(table.concat(lines, "/") == "Day/Nothing you wear uses it/Moonwoven Leggings needs: Night",
    table.concat(lines, "/"))
isDay = false
assert(shown() == "night,forest", "night: " .. shown())
made[1].scripts.OnEnter(made[1])
assert(table.concat(lines, "/") == "Night/Moonwoven Leggings: active", table.concat(lines, "/"))

print("PASS minimap biomes")
