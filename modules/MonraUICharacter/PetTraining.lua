-- What the pet training window knows (PetWindow.lua draws it): the trainer's list sorted into what can be taught now,
-- later and what is known, the ranks still to be learned from wild beasts, where those live, and what to spend the
-- training points on. The game lists neither wild ranks the hunter lacks nor advice: those come from PetData.lua.
local UI = MonraUI.UI

local Pet = {}
UI.PetTraining = Pet

local FILTERS = { "available", "unavailable", "used" }

-- one line under an ability's name. Forever's new abilities have none: what they do is in their description.
local HINTS = {
    growl = "holds the enemy", greatstamina = "+ health", naturalarmor = "+ armor", resistance = "+ resistance",
    cower = "lowers threat", bite = "attack", claw = "attack", dash = "runs faster", dive = "flies faster",
    charge = "rushes the target", prowl = "stealth", lightningbreath = "nature damage",
    scorpidpoison = "poison damage", screech = "weakens enemies' attacks", shellshield = "takes less damage",
    thunderstomp = "damages all around", furioushowl = "strengthens the next hit",
}

-- what to teach first, by what the pet is for
local ROLES = {
    damage = { "bite", "claw", "lightningbreath", "scorpidpoison", "greatstamina", "dash", "dive", "naturalarmor",
        "furioushowl", "charge", "growl", "cower" },
    tank = { "growl", "greatstamina", "naturalarmor", "shellshield", "thunderstomp", "screech", "bite", "claw",
        "lightningbreath", "scorpidpoison", "charge", "dash", "dive" },
    pvp = { "dash", "dive", "greatstamina", "naturalarmor", "screech", "charge", "bite", "claw", "lightningbreath",
        "scorpidpoison", "prowl" },
}
-- resistances are in none: whether they are worth their points depends on the fight at hand
Pet.ROLES = { { key = "damage", label = "Damage" }, { key = "tank", label = "Tank" }, { key = "pvp", label = "PvP" } }

local function str(value)
    if UI.Secret(value) or type(value) ~= "string" then return "" end
    return value
end

local function num(value)
    if UI.Secret(value) or type(value) ~= "number" then return 0 end
    return value
end
Pet.Str, Pet.Num = str, num

---------------------------------------------------------------------------
-- The trainer's type filters: all three on while our window reads the list, then back as the player had them
---------------------------------------------------------------------------
local saved

function Pet.ShowAll()
    if saved or not (GetTrainerServiceTypeFilter and SetTrainerServiceTypeFilter) then return end
    saved = {}
    for _, filter in ipairs(FILTERS) do
        saved[filter] = GetTrainerServiceTypeFilter(filter) and true or false
        if not saved[filter] then SetTrainerServiceTypeFilter(filter, true) end
    end
end

function Pet.RestoreFilters()
    if not saved then return end
    for _, filter in ipairs(FILTERS) do
        if not saved[filter] then SetTrainerServiceTypeFilter(filter, false) end
    end
    saved = nil
end

---------------------------------------------------------------------------
-- The trainer's list
---------------------------------------------------------------------------
local wildNames -- the game's name of a wild ability -> our key

local function spellName(id)
    return str(C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id))
end

local function abilityName(key)
    local ability = UI.PetAbilities[key]
    for _, rank in pairs(ability.ranks) do
        local name = spellName(rank[1])
        if name ~= "" then return name end
    end
    return ability.name
end

-- trainer abilities are told apart by their English names
local function keyOf(name)
    if not wildNames then
        wildNames = {}
        for key in pairs(UI.PetAbilities) do wildNames[abilityName(key)] = key end
    end
    if wildNames[name] then return wildNames[name] end
    if name:find(" Resistance$") then return "resistance" end
    local plain = name:lower():gsub("[^%a]", "")
    return plain
end

local function service(index)
    local name, kind, icon, level, subText = GetTrainerServiceInfo(index)
    name, kind = str(name), str(kind)
    if name == "" or (kind ~= "available" and kind ~= "unavailable" and kind ~= "used") then return nil end
    local key = keyOf(name)
    return {
        index = index, name = name, kind = kind, key = key, hint = HINTS[key],
        icon = not UI.Secret(icon) and icon or nil,
        level = num(level), rank = tonumber(str(subText):match("%d+")) or 0,
        cost = num((GetTrainerServiceCost(index))),
    }
end

function Pet.Services()
    local list = {}
    for i = 1, num(GetNumTrainerServices()) do
        list[#list + 1] = service(i)
    end
    return list
end

-- the list is re-read before it is bought from: its numbers move when the game filters or trains
function Pet.Train(item)
    for _, now in ipairs(Pet.Services()) do
        if now.name == item.name and now.rank == item.rank and now.kind == "available" then
            BuyTrainerService(now.index)
            return true
        end
    end
    return false
end

---------------------------------------------------------------------------
-- The pet
---------------------------------------------------------------------------
function Pet.Info()
    local total, used
    if C_PetInfo and C_PetInfo.GetPetTrainingPoints then total, used = C_PetInfo.GetPetTrainingPoints() end
    local family = str(UnitCreatureFamily("pet"))
    local info = {
        name = str(UnitName("pet")), level = num(UnitLevel("pet")), familyName = family,
        family = UI.PetFamilies[family], free = math.max(num(total) - num(used), 0),
        loyalty = str(C_PetInfo and C_PetInfo.GetPetLoyalty and C_PetInfo.GetPetLoyalty()),
    }
    if C_PetInfo and C_PetInfo.GetPetHappiness then
        local happiness, damage = C_PetInfo.GetPetHappiness()
        info.happiness, info.damage = num(happiness), num(damage)
    end
    return info
end

---------------------------------------------------------------------------
-- What the hunter has learned. Beast Training lists all of it for the pet at hand; a pet trainer only sells their
-- own, so what Beast Training showed is remembered for each character.
---------------------------------------------------------------------------
local function best(known, name, rank)
    if rank > (known[name] or 0) then known[name] = rank end
end

local function learnedByHunter(services, atTrainer)
    local db = UI.DB()
    db.petKnown = db.petKnown or {}
    local who = str(UnitName("player")) .. "-" .. str(GetRealmName and GetRealmName())
    if not atTrainer then db.petKnown[who] = db.petKnown[who] or {} end
    local remembered = db.petKnown[who]
    if not remembered then return nil end
    for _, item in ipairs(services) do
        if not atTrainer or item.kind == "used" then best(remembered, item.name, item.rank) end
    end
    return remembered
end

---------------------------------------------------------------------------
-- Wild beasts
---------------------------------------------------------------------------
local taught -- "ability:rank" -> beasts

local function beastsOf(key, rank)
    if not taught then
        taught = {}
        for _, beast in ipairs(UI.PetBeasts) do
            for word in beast[9]:gmatch("%S+") do
                taught[word] = taught[word] or {}
                taught[word][#taught[word] + 1] = beast
            end
        end
    end
    return taught[key .. ":" .. rank] or {}
end

local function here()
    local map = C_Map.GetBestMapForUnit("player")
    local at = map and C_Map.GetPlayerMapPosition(map, "player")
    if not at then return nil end
    return C_Map.GetWorldPosFromMapPos(map, at)
end

-- yards to a beast's spot, huge on another continent or off the maps
local function away(beast, continent, me)
    if not me or beast[6] == 0 then return math.huge end
    local theirs, them = C_Map.GetWorldPosFromMapPos(beast[6], CreateVector2D(beast[7] / 100, beast[8] / 100))
    if theirs ~= continent or not them then return math.huge end
    return math.sqrt((me.x - them.x) ^ 2 + (me.y - them.y) ^ 2)
end

-- where a rank is learned: beasts the hunter can tame now first, the nearest of them first
function Pet.WhereToTame(key, rank)
    local continent, me = here()
    local level = num(UnitLevel("player"))
    local list = {}
    for _, beast in ipairs(beastsOf(key, rank)) do
        local zone = str(C_Map.GetAreaInfo and C_Map.GetAreaInfo(beast[5]))
        list[#list + 1] = {
            name = beast[2], low = beast[3], high = beast[4], zone = zone, map = beast[6], x = beast[7], y = beast[8],
            away = away(beast, continent, me), high_level = beast[3] > level,
        }
    end
    table.sort(list, function(a, b)
        if a.high_level ~= b.high_level then return b.high_level end
        if a.away ~= b.away then return a.away < b.away end
        if a.low ~= b.low then return a.low < b.low end
        return a.name < b.name
    end)
    if list[1] and list[1].away < math.huge then list[1].nearest = true end
    return list
end

local function learnable(ability, family)
    return ability.families == "" or (" " .. ability.families .. " "):find(" " .. family .. " ", 1, true) ~= nil
end

-- the best rank of each wild ability the pet could use at its level and the hunter does not have yet
local function wild(pet, known)
    local list = {}
    for key, ability in pairs(UI.PetAbilities) do
        if learnable(ability, pet.family) then
            local name, found = abilityName(key), nil
            for rank, data in pairs(ability.ranks) do
                if rank > (known[name] or 0) and data[2] <= pet.level and (not found or rank > found)
                    and #beastsOf(key, rank) > 0 then
                    found = rank
                end
            end
            if found then
                local data = ability.ranks[found]
                list[#list + 1] = {
                    wild = true, key = key, name = name, rank = found, spell = data[1], level = data[2],
                    cost = data[3], hint = HINTS[key],
                    icon = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(data[1]),
                }
            end
        end
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end

-- a waypoint only: the world map is never opened from addon code (it taints the map's pins)
function Pet.ShowOnMap(beast)
    UI.CraftWhere.Go(beast.map, beast.x, beast.y, beast.name)
end

---------------------------------------------------------------------------
-- The best beasts: the game ranks none, so ours goes by the one thing that sets a beast apart for good, how fast it
-- attacks (nearly all swing every 2 seconds). Classic data: Forever may have changed a beast.
---------------------------------------------------------------------------
local SOON = 5

-- "Dash 1, Cower 2" in the client's words
local function teaches(list)
    local words = {}
    for key, rank in list:gmatch("(%a+):(%d+)") do
        if UI.PetAbilities[key] then words[#words + 1] = abilityName(key) .. " " .. rank end
    end
    return table.concat(words, ", ")
end

local function fastBeast(data, level)
    local zone = data[7] > 0 and str(C_Map.GetAreaInfo and C_Map.GetAreaInfo(data[7])) or ""
    return {
        name = data[1], family = data[2], low = data[3], high = data[4], speed = data[5], rank = data[6],
        map = data[8], x = data[9], y = data[10], zone = zone ~= "" and zone or data[11], spots = data[12],
        instance = data[11]:find("(", 1, true) ~= nil, teaches = teaches(data[13]), diet = UI.PetDiets[data[2]],
        tier = data[5] <= 1.2 and "S" or "A", ready = data[3] <= level, how = data[14], npc = data[15] or 0,
    }
end

-- what it takes to get it, a line each
function Pet.HowTo(beast, level)
    local lines = {}
    if not beast.ready then
        lines[#lines + 1] = "You need level " .. beast.low .. " first (you are " .. level .. ")."
    end
    if beast.how then
        for line in beast.how:gmatch("[^\n]+") do lines[#lines + 1] = line end
    end
    if beast.rank:find("rare", 1, true) then
        lines[#lines + 1] = "Rare: it is not always there. Walk its spots and come back later."
    end
    if beast.rank:find("elite", 1, true) then
        lines[#lines + 1] = "Elite: it hits far harder than others of its level."
    end
    if beast.instance then
        lines[#lines + 1] = "It lives inside an instance: you need a group to get there."
    elseif beast.map == 0 then
        lines[#lines + 1] = "No spot of it is known to us: search " .. beast.zone .. "."
    elseif beast.spots > 1 and not beast.how then
        lines[#lines + 1] = "The map mark is one of " .. beast.spots .. " places it was seen at."
    end
    lines[#lines + 1] = "Send your pet away and have room in the stable, then use Tame Beast."
    return lines
end

-- what a hunter of `level` can tame, and what comes within a few levels: the fastest first, then the highest
function Pet.Best(level)
    local now, soon = {}, {}
    for _, data in ipairs(UI.PetFast) do
        local beast = fastBeast(data, level)
        if beast.ready then
            now[#now + 1] = beast
        elseif beast.low <= level + SOON then
            soon[#soon + 1] = beast
        end
    end
    local function better(a, b)
        if a.speed ~= b.speed then return a.speed < b.speed end
        if a.high ~= b.high then return a.high > b.high end
        return a.name < b.name
    end
    table.sort(now, better)
    table.sort(soon, better)
    return now, soon
end

---------------------------------------------------------------------------
-- The whole picture
---------------------------------------------------------------------------
local function byName(a, b) return a.name < b.name end

local function values(map)
    local list = {}
    for _, item in pairs(map) do list[#list + 1] = item end
    table.sort(list, byName)
    return list
end

-- one row an ability in each group: the highest rank to teach now, the next one for later, the highest the pet has
local function sorted(services, free)
    local has = {}
    for _, item in ipairs(services) do
        if item.kind == "used" then best(has, item.name, item.rank) end
    end
    local now, later, known = {}, {}, {}
    for _, item in ipairs(services) do
        local name, rank = item.name, item.rank
        item.petRank = has[name]
        if item.kind == "used" then
            if rank == has[name] then known[name] = item end
        elseif rank >= (has[name] or 0) then
            if item.kind == "available" and item.cost <= free then
                if not now[name] or rank > now[name].rank then now[name] = item end
            elseif not later[name] or rank < later[name].rank then
                later[name] = item
            end
        end
    end
    -- what matters most to a fighting pet leads the list that can be acted on
    local order = {}
    for i, key in ipairs(ROLES.damage) do order[key] = i end
    local teach = values(now)
    table.sort(teach, function(a, b)
        local first, second = order[a.key] or math.huge, order[b.key] or math.huge
        if first ~= second then return first < second end
        return a.name < b.name
    end)
    return teach, values(later), values(known)
end

-- atTrainer: a pet trainer's window, not Beast Training
function Pet.Read(atTrainer)
    local pet = Pet.Info()
    local services = Pet.Services()
    local data = { pet = pet }
    data.now, data.later, data.known = sorted(services, pet.free)
    local known = learnedByHunter(services, atTrainer)
    if not pet.family then
        data.note = "No list of wild abilities for this pet family."
    elseif not known then
        data.note = "Open Beast Training once to see what to learn in the wild."
    end
    data.wild = not data.note and wild(pet, known) or {}
    return data
end

---------------------------------------------------------------------------
-- Spend your points
---------------------------------------------------------------------------
-- picks: what to teach now, in order; save: the first thing worth waiting for with what is left
function Pet.Suggest(data, role)
    local left, picks, save = data.pet.free, {}, nil
    local order = {}
    for i, key in ipairs(ROLES[role]) do order[key] = i end
    local wanted = {}
    for _, group in ipairs({ data.now, data.later }) do
        for _, item in ipairs(group) do
            if order[item.key] then wanted[#wanted + 1] = item end
        end
    end
    table.sort(wanted, function(a, b)
        if order[a.key] ~= order[b.key] then return order[a.key] < order[b.key] end
        if a.name ~= b.name then return a.name < b.name end
        return a.kind == "available" and b.kind ~= "available"
    end)
    local taken = {}
    for _, item in ipairs(wanted) do
        if taken[item.name] then -- its better rank now is picked already
        elseif item.kind == "available" and item.cost <= left then
            picks[#picks + 1] = item
            taken[item.name] = true
            left = left - item.cost
        elseif not save and item.cost > 0 then
            save = item
        end
    end
    return picks, save, left
end
