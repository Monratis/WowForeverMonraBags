-- Where each biome is and which items care about it. The game tells addons neither, so both tables are taken
-- from Lay of the Land by Ninsew (MIT, see LAYOFTHELAND-LICENSE.txt), who took them from Wowhead's "Biomes Overview
-- Guide" and database for WoW Forever 1.60.1 (read 2026-12-18). A wrong biome there is a wrong biome here.
local UI = MonraUI.UI

local byItem = {}
local function Add(ids, _, biomes)
    for _, id in ipairs(ids) do byItem[id] = biomes end
end

local F, M, W, D, S = "forest", "marsh", "wasteland", "desert", "snow"
local MT, H, U, C = "mountain", "haunted", "underground", "city"

local rows = {}

local function Zone(map, name, ...)
    rows[#rows + 1] = { kind = "zone", map = map, name = name, biomes = { ... } }
end

local function Subzone(name, parentMap, area, ...)
    rows[#rows + 1] = { kind = "subzone", name = name, parentMap = parentMap, area = area, biomes = { ... } }
end

local function Instance(instance, name, ...)
    rows[#rows + 1] = { kind = "instance", instance = instance, name = name, biomes = { ... } }
end

local function Area(name, ...)
    rows[#rows + 1] = { kind = "area", name = name, biomes = { ... } }
end

---------------------------------------------------------------------------
-- Eastern Kingdoms
---------------------------------------------------------------------------
Zone(1416, "Alterac Mountains",     S, MT)
Zone(1417, "Arathi Highlands",      F, MT)
Zone(1418, "Badlands",              W, D, MT)
Zone(1419, "Blasted Lands",         W, D)
Zone(1428, "Burning Steppes",       W, MT)
Zone(1430, "Deadwind Pass",         W, MT, H)
Zone(1426, "Dun Morogh",            F, S, MT)
Zone(1431, "Duskwood",              F, H)
Zone(1423, "Eastern Plaguelands",   F, W, H)
Zone(1429, "Elwynn Forest",         F)
Zone(1424, "Hillsbrad Foothills",   F, MT)
Zone(1425, "The Hinterlands",       F, MT)
Zone(1455, "Ironforge",             U, C)
Zone(1432, "Loch Modan",            F, MT)
Zone(1433, "Redridge Mountains",    F, MT)
Zone(nil,  "Riverglades",           F, M)
Zone(1427, "Searing Gorge",         W, MT)
Zone(1421, "Silverpine Forest",     F, W, H)
Zone(1453, "Stormwind City",        F, C)
Zone(1434, "Stranglethorn Vale",    F, MT)
Zone(1435, "Swamp of Sorrows",      F, M, H)
Zone(1420, "Tirisfal Glades",       F, W, H)
Zone(1458, "Undercity",             W, H, U, C)
Zone(1422, "Western Plaguelands",   F, W, H)
Zone(1436, "Westfall",              F, W)
Zone(1437, "Wetlands",              F, M)

Subzone("Booty Bay",          1434, 35,  F, C)
Subzone("Blackrock Mountain", nil,  nil, MT, C) -- between Searing Gorge and Burning Steppes
Subzone("Ruins of Lordaeron", 1420, nil, W, H, C)

---------------------------------------------------------------------------
-- Kalimdor
---------------------------------------------------------------------------
Zone(1440, "Ashenvale",             F)
Zone(1447, "Azshara",               F, MT)
Zone(1413, "The Barrens",           W, D, MT)
Zone(1439, "Darkshore",             F, M)
Zone(1457, "Darnassus",             F, C)
Zone(1443, "Desolace",              W, D)
Zone(1411, "Durotar",               W, D)
Zone(1445, "Dustwallow Marsh",      F, M)
Zone(1448, "Felwood",               F, W, H)
Zone(1444, "Feralas",               F, M)
Zone(1450, "Moonglade",             F)
Zone(nil,  "Mount Hyjal",           F, MT)
Zone(1412, "Mulgore",               F, MT)
Zone(1454, "Orgrimmar",             W, D, C)
Zone(nil,  "Shen'dralas",           F, W, H)
Zone(1451, "Silithus",              W, D)
Zone(1442, "Stonetalon Mountains",  F, MT)
Zone(1446, "Tanaris",               W, D)
Zone(1438, "Teldrassil",            F)
Zone(1441, "Thousand Needles",      D, MT)
Zone(1456, "Thunder Bluff",         MT, C)
Zone(1449, "Un'Goro Crater",        F, M)
Zone(1452, "Winterspring",          F, S, MT)

Subzone("Everlook",           1452, 2255, C)
Subzone("Gadgetzan",          1446, 976,  C)
Subzone("Thalanaar",          1444, 489,  F)
Subzone("Gates of Ahn'Qiraj", 1451, nil,  D, C)

---------------------------------------------------------------------------
-- Dungeons and raids
---------------------------------------------------------------------------
Instance(48,  "Blackfathom Deeps",         C)
Instance(230, "Blackrock Depths",          U, C)
Instance(229, "Blackrock Spire",           U, C)
Instance(469, "Blackwing Lair",            U, C)
Instance(36,  "The Deadmines",             U, C)
Instance(429, "Dire Maul",                 F, H, C)
Instance(90,  "Gnomeregan",                U, C)
Instance(349, "Maraudon",                  M, H, U)
Instance(409, "Molten Core",               U)
Instance(533, "Naxxramas",                 H, C)
Instance(249, "Onyxia's Lair",             U)
Instance(389, "Ragefire Chasm",            U)
Instance(129, "Razorfen Downs",            W, H, C)
Instance(47,  "Razorfen Kraul",            W, C)
Instance(509, "Ruins of Ahn'Qiraj",        D, C)
Instance(189, "Scarlet Monastery",         H, C)
Instance(289, "Scholomance",               H, C)
Instance(33,  "Shadowfang Keep",           F, H, C)
Instance(34,  "The Stockade",              U, C)
Instance(329, "Stratholme",                W, H, C)
Instance(531, "Temple of Ahn'Qiraj",       D, C)
Instance(109, "The Temple of Atal'Hakkar", M, H, C)
Instance(70,  "Uldaman",                   D, U, C)
Instance(43,  "Wailing Caverns",           M, U)
Instance(209, "Zul'Farrak",                W, D, H, C)
Instance(309, "Zul'Gurub",                 F, H, C)

-- Battlegrounds
Instance(30,  "Alterac Valley",            F, S, MT)
Instance(529, "Arathi Basin",              F, MT)
Instance(489, "Warsong Gulch",             F, C)

---------------------------------------------------------------------------
-- Places new in WoW: Forever (IDs are filled in below)
---------------------------------------------------------------------------
Area("Ahn'Qiraj",                 D, C)
Area("Alcaz Prison",              U, C)
Area("Blackmaw Hold",             F, MT, U, C)
Area("City of Dalaran",           C)
Area("Dalaran",                   C)
Area("Darkspear Islands",         F)
Area("The Drowned City",          M, H, C)
Area("Excavation Site: Wetlands", F, M)
Area("The Hall of Thanes",        H, U, C)
Area("Krol'dok Stronghold",       F, MT, C)
Area("The Shaper's Terrace",      F, M)
Area("Valanaar",                  F, C)
Area("Zephras Isle",              F, MT)

---------------------------------------------------------------------------
-- IDs for the places above, from /lotl ids on the owner's client
-- (WoW: Forever 1.60.1, 2026-12-18; see DECISIONS.md D-006).
-- map = uiMapID, area = area ID (gives the localized name in every locale).
-- Where a name has several area IDs, the Forever one (16xxx) is used.
---------------------------------------------------------------------------
local IDS = {
    ["Riverglades"]               = { map = 2548, area = 16591 },
    ["Mount Hyjal"]               = { map = 2482, area = 16004 },
    ["Shen'dralas"]               = { map = 2652, area = 16651 },
    ["Zephras Isle"]              = { map = 2521, area = 16593, alsoMap = 2665 },
    ["Darkspear Islands"]         = { map = 2524, area = 16606 },
    ["Ahn'Qiraj"]                 = { area = 3428 },
    ["Alcaz Prison"]              = { area = 16620 },
    ["Blackmaw Hold"]             = { area = 16554 },
    ["City of Dalaran"]           = { area = 16544 },
    ["Dalaran"]                   = { area = 16558 },
    ["The Drowned City"]          = { area = 16550 },
    ["Excavation Site: Wetlands"] = { area = 16732 },
    ["The Hall of Thanes"]        = { area = 16919 },
    ["Krol'dok Stronghold"]       = { area = 16842 },
    ["The Shaper's Terrace"]      = { area = 16667 },
    ["Valanaar"]                  = { area = 16638 },
}

local extra = {}
for _, row in ipairs(rows) do
    local ids = IDS[row.name]
    if ids then
        row.map = row.map or ids.map
        row.area = row.area or ids.area
        if ids.alsoMap then
            extra[#extra + 1] = { kind = row.kind, name = row.name, map = ids.alsoMap, biomes = row.biomes }
        end
    end
end
for _, row in ipairs(extra) do rows[#rows + 1] = row end



-- forest
Add({ 19120 },  "Rune of the Guard Captain",      { "forest" }, "AP 14 -> 42", 1317999, 1287704)
Add({ 270275 }, "Cleansed Vilebranch Medallion",  { "forest" }, "AP 14 -> 42", 1317999, 1287704)
Add({ 270225 }, "Jewel of the Guard Captain",     { "forest" }, "Spell power 8 -> 24", 1318002, 1318003)
Add({ 270276 }, "Cleansed Vilebranch Icon",       { "forest" }, "Spell power 8 -> 24", 1318002, 1318003)
Add({ 18470 },  "Royal Seal of Eldre'Thalas (Druid)", { "forest" }, "+16 Spirit", 1318478)
Add({ 21566 },  "Rune of Perfection",             { "forest" }, "Spell Piercing 2 -> 6", 1315971)
Add({ 21565 },  "Rune of Perfection",             { "forest" }, "Spell Piercing 3 -> 10", 1317444)
Add({ 21568 },  "Rune of Duty",                   { "forest" }, "Resistances 2 -> 6", 1315990)
Add({ 21567 },  "Rune of Duty",                   { "forest" }, "Resistances 3 -> 10", 1317442)
Add({ 271905 }, "Enriched Seal",                  { "forest" }, "Mp5 3 -> 9", 1316054)
Add({ 271903 }, "Enriched Seal",                  { "forest" }, "Mp5 5 -> 15", 1318132)
Add({ 272059 }, "Darkspear Voodoo Seal",          { "forest" }, "Mp5 3 -> 9", 1316056)
Add({ 272061 }, "Darkspear Voodoo Seal",          { "forest" }, "Mp5 5 -> 15", 1318125)
Add({ 271904 }, "Volunteer's Lucky Seal",         { "forest" }, "Resistances 3 -> 8", 1316058)
Add({ 271906 }, "Volunteer's Lucky Seal",         { "forest" }, "Resistances 4 -> 12", 1318103)
Add({ 272062 }, "Relentless Raider's Seal",       { "forest" }, "Resistances 3 -> 8", 1316052)
Add({ 272060 }, "Relentless Raider's Seal",       { "forest" }, "Resistances 4 -> 12", 1318130)
Add({ 279892 }, "Wisdom of Ursol",                { "forest" }, "Mp5 +4", 1308531)
Add({ 278211 }, "Grovewalker Treads",             { "forest" }, "+5% move speed", 1306076)
Add({ 278480 }, "Foreststalker Treads",           { "forest" }, "Stealth level +1", 1308022)
Add({ 287043 }, "Predaceous Band",                { "forest" }, "+2% move speed")
Add({ 279891 }, "Guidance of Ursoc",              { "forest" }, "+2% move speed")
Add({ 270226 }, "Golden Banana",                  { "forest" }, "Use: +16 -> +32 stats, 15 -> 30 s")
Add({ 277910 }, "Mysticbloom Seed",               { "forest" }, "Use: also +10 Stamina")

-- marsh
Add({ 12930 },  "Briarwood Reed",                 { "marsh" }, "Spell power 15 -> 30", 1318327)
Add({ 278250 }, "Sporebloom Bracers",             { "marsh" }, "Hp5 +30", 1306672)

-- wasteland
Add({ 278253 }, "Fallen Grove Sabatons",          { "wasteland" }, "Mp5 +10", 1306632)
Add({ 277950 }, "Wastewanderer Rations",          { "wasteland" }, "Well Fed lasts longer")
Add({ 11302 },  "Uther's Strength",               { "wasteland", "haunted" }, "Proc 2% -> 4%")
Add({ 20512 },  "Sanctified Orb",                 { "wasteland", "haunted" }, "Use: mana x2")

-- desert
Add({ 274648 }, "The Desert Rose",                { "desert" }, "+7% mounted speed", 1294646)
Add({ 277844 }, "Mirage Mirror",                  { "desert" }, "Use: +25% speed, invisibility")
Add({ 286556 }, "Winds of Tanaris",               { "desert" }, "Use: slow 50% -> 80%")

-- snow
Add({ 278656 }, "Snowrunners",                    { "snow" }, "Spell power 21 -> 42", 1308352)
Add({ 278611 }, "Legguards of Bitter Cold",       { "snow" }, "Crit 1% -> 2%", 1308511)
Add({ 278316 }, "Froststride Sabatons",           { "snow" }, "+3% move speed", 1306908)
Add({ 278223 }, "Fang of the Forlorn",            { "snow" }, "+18 healing, +6 spell damage", 1306905)
Add({ 278224 }, "Yjn'raathma, Sword of the Still Wind", { "snow" }, "Proc: also Fire damage")
Add({ 249469 }, "Frozen Heart of the Mountain",   { "snow" }, "Use: Frost/Shadow power x2")
Add({ 274760 }, "Everlook Delivery Bot",          { "snow" }, "Half as many hits to trigger")

-- mountain
Add({ 278268 }, "Girdle of Living Granite",       { "mountain" }, "+18 healing, +6 spell damage", 1306699)
Add({ 278915 }, "Pauldrons of Shattered Summits", { "mountain" }, "+6 Strength", 1308764)
Add({ 278920 }, "Talusguard Legplates",           { "mountain" }, "Block 1% -> 2%", 1308770)
Add({ 11819 },  "Second Wind",                    { "mountain" }, "Use: mana x2")

-- haunted
Add({ 18472 },  "Royal Seal of Eldre'Thalas (Paladin)", { "haunted" }, "Mp5 +9", 1318477)
Add({ 278433 }, "Loop of Lingering Echoes",       { "haunted" }, "AP 38 -> 50", 1307199)
Add({ 278450 }, "Phantomspeaker Mask",            { "haunted" }, "+18 healing, +6 spell damage", 1307334)

-- underground
Add({ 18469 },  "Royal Seal of Eldre'Thalas (Priest)", { "underground" }, "+16 Spirit", 1318480)

-- city
Add({ 279863 }, "Black Horn Necklace",            { "city" }, "Healing and spell power x2", 1320332)
Add({ 19287 },  "Darkmoon Card: Heroism",         { "city" }, "Heal procs twice as often")

-- volcanic
Add({ 249470 }, "Molten Heart of the Mountain",   { "volcanic" }, "Use: AP x2")

UI.BiomeData = { rows = rows, items = byItem }
