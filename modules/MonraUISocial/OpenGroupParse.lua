-- What a chat line is about, read as OpenGroup's Nearby.lua reads it, so the same posts are passed on and shown:
-- "LFM BRD need heals", "healer LFG scholo", "suche Heiler fuer BRD". MIT License, Copyright (c) 2026 OpenGroup
-- contributors (OPENGROUP-LICENSE.txt).
local UI = MonraUI.UI
local P = UI.OpenGroupProto
if not P then return end

local Parse = {}
UI.OpenGroupParse = Parse

local TANK, HEAL, DPS = P.TANK, P.HEALER, P.DAMAGE

-- the game's activities, by id: asked once it has them
local A = { info = {} }
function A.load()
    if next(A.info) or not (C_LFGList and C_LFGList.GetAvailableCategories) then return end
    for _, category in ipairs(C_LFGList.GetAvailableCategories() or {}) do
        for _, id in ipairs(C_LFGList.GetAvailableActivities(category) or {}) do
            local t = C_LFGList.GetActivityInfoTable(id)
            if t and t.fullName then
                A.info[id] = { name = t.fullName, short = t.shortName ~= "" and t.shortName or t.fullName,
                    min = t.minLevelSuggestion or 0 }
            end
        end
    end
end

-- what people type -> a piece of the activity's (English) name; every one is matched against the
-- activities the game actually has, so one with no such activity simply finds nothing
local SHORT = {
	rfc = "ragefire", wc = "wailing", vc = "deadmines", deadmines = "deadmines", deadmine = "deadmines",
	sfk = "shadowfang", bfd = "blackfathom", stocks = "stockade", stockade = "stockade", stockades = "stockade",
	gnomer = "gnomeregan", gnomeregan = "gnomeregan", rfk = "razorfen kraul", sm = "scarlet", scarlet = "scarlet",
	rfd = "razorfen downs", ulda = "uldaman", uld = "uldaman", uldaman = "uldaman", zf = "zul'farrak",
	mara = "maraudon", maraudon = "maraudon", princess = "maraudon",
	st = "sunken temple", sunken = "sunken temple",
	brd = "blackrock depths", emp = "blackrock depths", jailbreak = "blackrock depths",
	lbrs = "lower blackrock", ubrs = "upper blackrock",
	dme = "dire maul", dmw = "dire maul", dmn = "dire maul", dmt = "dire maul", dire = "dire maul",
	scholo = "scholomance", scholomance = "scholomance", strat = "stratholme", strath = "stratholme",
	stratholme = "stratholme", baron = "stratholme",
	-- raids
	mc = "molten core", ony = "onyxia", onyxia = "onyxia", zg = "zul'gurub", bwl = "blackwing",
	aq20 = "ahn'qiraj", aq40 = "ahn'qiraj", aq = "ahn'qiraj", naxx = "naxxramas", naxxramas = "naxxramas",
	-- Forever's own
	krol = "krol", kroldok = "krol", thanes = "thanes", lordaeron = "lordaeron", ruins = "lordaeron",
	blackmaw = "blackmaw", shaper = "shaper", shapers = "shaper",
}
-- typed in other alphabets (matched as plain text)
local SHORT_UTF8 = { ["\208\177\209\128\208\180"] = "blackrock depths", ["\208\145\208\160\208\148"] = "blackrock depths", ["\209\129\209\130\209\128\208\176\209\130"] = "stratholme",
	["\208\161\209\130\209\128\208\176\209\130"] = "stratholme", ["\209\136\208\190\208\187\208\190"] = "scholomance", ["\208\168\208\190\208\187\208\190"] = "scholomance" }
-- a wing named in the post narrows to the activities with that word in their name, if any have it
local WINGS = {
	lib = "library", library = "library", arm = "armory", armory = "armory", armoury = "armory",
	cath = "cathedral", cathedral = "cathedral", gy = "graveyard", graveyard = "graveyard",
	east = "east", west = "west", north = "north", tribute = "north",
	dme = "east", dmw = "west", dmn = "north", dmt = "north",
	live = "main", ud = "service", undead = "service", baron = "service",
	princess = "inner", inner = "inner", orange = "orange", purple = "purple",
}
-- service and sell lines: never a group post
local SELL = { "wts", "wtb", "wtt", "lfw", "selling", "buying", "boost", "boosts", "boosting", "carry", "carries",
	"recruit", "recruiting", "lf guild", "lfguild", "guild lf", "apply" }
-- these alone make a line a service ad, unless it's plainly a group post ("LFM BRD, can summon")
local SERVICE = { "summons?", "portals?", "port", "enchanter", "enchanting", "enchants", "crafter", "crafting", "guild" }

-- role words: English shorthands, and the obvious words in other languages
local TANK_W = { "tanks?", "tnk", "mt", "prot", "tanque" }
local HEAL_W = { "heals?", "healers?", "healz", "heala", "hps", "resto", "heiler", "soigneur", "sanador", "curandero" }
local DPS_W = { "dps", "dd", "rdps", "mdps", "casters?", "melee", "ranged", "damage", "dmg" }
local TANK_U = { "\209\130\208\176\208\189\208\186" }
local HEAL_U = { "\209\133\208\184\208\187" }
local DPS_U = { "\208\180\208\180", "\208\180\208\191\209\129" }
-- a class asked for, when no role word says which role: the role it most likely fills
local CLASS_ROLE = { priest = HEAL, druid = HEAL, shaman = HEAL, shammy = HEAL, paladin = HEAL, pala = HEAL, pally = HEAL,
	mage = DPS, lock = DPS, warlock = DPS, hunter = DPS, hunt = DPS, rogue = DPS }

local function has(t, pat) return t:find("%f[%w]" .. pat .. "%f[^%w]") ~= nil end
local function any(t, list) for _, p in ipairs(list) do if has(t, p) then return true end end return false end
local function anyPlain(t, list) for _, p in ipairs(list) do if t:find(p, 1, true) then return true end end return false end

-- (spaces by hand: %s can take bytes of other alphabets, e.g. the 0xA0 inside a Cyrillic letter)
local function clean(text)
	return (text:gsub("|cn[^:|]*:", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1"):gsub("|T.-|t", "")
		:gsub("{.-}", ""):gsub("[%[%]]", " "):gsub("[ \t\r\n]+", " "):gsub("^ ", ""):gsub(" $", ""))
end

local function actsMatching(fragment)
	local out = {}
	for id, i in pairs(A.info) do
		if type(i.name) == "string" and i.name:lower():find(fragment, 1, true) then out[#out + 1] = id end
	end
	table.sort(out, function(a, b) return (A.info[a].min or 0) > (A.info[b].min or 0) end)
	return out
end

local function findActs(t, raw)
	local found, seen = {}, {}
	local function add(list) for _, id in ipairs(list) do if not seen[id] then seen[id] = true found[#found + 1] = id end end end
	local wing
	local lvl = UnitLevel and UnitLevel("player") or 60
	for w in t:gmatch("[%w']+") do
		w = w:gsub("'", "")
		local frag = SHORT[w]
		-- "dm" alone: Dire Maul at 55 and up (or with a wing named), the Deadmines below
		if w == "dm" then
			frag = (lvl >= 55 or has(t, "east") or has(t, "west") or has(t, "north") or has(t, "tribute")) and "dire maul" or "deadmines"
		end
		if frag then add(actsMatching(frag)) end
		wing = wing or WINGS[w]
	end
	for word, frag in pairs(SHORT_UTF8) do if raw:find(word, 1, true) then add(actsMatching(frag)) end end
	-- the game's own names and short names, in the player's language
	for id, i in pairs(A.info) do
		if not seen[id] then
			local name, short = (i.name or ""):lower(), (i.short or ""):lower()
			if (#name >= 5 and t:find(name, 1, true)) or (#short >= 3 and short ~= name and has(t, short:gsub("(%p)", "%%%1"))) then
				seen[id] = true found[#found + 1] = id
			end
		end
	end
	if wing and #found > 1 then
		local narrowed = {}
		for _, id in ipairs(found) do if A.info[id].name:lower():find(wing, 1, true) then narrowed[#narrowed + 1] = id end end
		if #narrowed > 0 then found = narrowed end
	end
	return found
end

local function roles(t, raw)
	local need = 0
	if any(t, TANK_W) or anyPlain(raw, TANK_U) then need = need + TANK end
	if any(t, HEAL_W) or anyPlain(raw, HEAL_U) then need = need + HEAL end
	if any(t, DPS_W) or anyPlain(raw, DPS_U) then need = need + DPS end
	if need == 0 and (has(t, "need all") or has(t, "all roles")) then need = TANK + HEAL + DPS end
	if need == 0 then
		for cls, r in pairs(CLASS_ROLE) do if has(t, cls .. "s?") and need % (r * 2) < r then need = need + r end end
	end
	return need
end

-- "need 2 more" / "LF1M" / "LF2" / "LFM1" -> how many they still want (1-4), or nil
local function stillWanted(t)
	local n = t:match("lf%s?(%d)%s?m%f[^%w]") or t:match("lfm%s?(%d)%f[^%d]") or t:match("lf(%d)%f[^%d]")
		or t:match("need (%d) more") or t:match("%f[%w](%d) more%f[^%w]") or t:match("need (%d)%f[^%w]")
	n = tonumber(n)
	return n and n >= 1 and n <= 4 and n or nil
end

-- seeking players for a group / a group for oneself, in other languages (plain text)
local SEEK_U = { "\208\184\209\137\209\131", "\208\184\209\137\208\181\208\188", "\208\189\209\131\208\182\208\181\208\189", "\208\189\209\131\208\182\208\189\208\176", "\208\189\209\131\208\182\208\189\209\139", "\208\187\209\132\208\188", "\208\152\209\137\209\131", "\208\152\209\137\208\181\208\188", "\208\157\209\131\208\182\208\181\208\189", "\208\157\209\131\208\182\208\189\208\176", "\208\157\209\131\208\182\208\189\209\139", "\208\155\208\164\208\156" }
local SEEK = { "suche", "suchen", "such", "cherche", "recherche", "cherchons", "busco", "buscamos", "procuro", "procuramos" }
local GROUP_WORD = { "gruppe", "grp", "groupe", "grupo", "group", "gruppo" }

-- One chat line -> { kind = "group" | "player", acts, need, size, min, max, text } or nil. Pure, for tests.
function Parse.parse(text)
	if type(text) ~= "string" or #text < 3 then return nil end
	local shown = clean(text)
	local t = " " .. shown:lower() .. " "
	if any(t, SELL) then return nil end
	local lfRole = has(t, "lf") and (any(t, TANK_W) or any(t, HEAL_W) or any(t, DPS_W)) and t:find("lf%s+%a") ~= nil
	local lfClass = false
	for cls in pairs(CLASS_ROLE) do if has(t, "lf " .. cls) or has(t, "need " .. cls) then lfClass = true end end
	local n = stillWanted(t)
	local seek = any(t, SEEK) or anyPlain(shown, SEEK_U)
	local seekGroup = seek and any(t, GROUP_WORD)
	local player = any(t, { "lfg", "lf group", "lf grp", "lf party", "looking for group", "looking for a group" })
		or seekGroup or (has(t, "sucht") and any(t, GROUP_WORD))
	local group = not player and (any(t, { "lfm", "lf more", "looking for more", "need", "needs" }) or n ~= nil
		or lfRole or lfClass or t:find("%d%s*/%s*%d") ~= nil or seek)
	if not group and not player then return nil end
	local strong = player or any(t, { "lfm", "lf more", "looking for more" }) or n ~= nil or lfRole or lfClass or seek
	-- "can summon" in a group post is fine; on its own it's a service ad
	if any(t, SERVICE) and not strong then return nil end
	if A.load then A.load() end
	local p = { kind = group and "group" or "player", acts = findActs(t, shown), need = roles(t, shown), text = shown }
	-- "need help" is noise; "need a tank for BRD" or "LF2M Hogger" is a group
	if #p.acts == 0 and p.need == 0 and not strong then return nil end
	if group then
		local have, of = t:match("(%d+)%s*/%s*(%d+)")
		have, of = tonumber(have), tonumber(of)
		if not (have and (of == 5 or of == 10 or of == 20 or of == 40) and have >= 1 and have < of) then have = nil end
		p.size = have or (n and 5 - n) or 2
		p.sizeGuess = not have and not n
	else
		p.size = 1
	end
	-- levels: "48-52", "lvl 50+", "50+"
	local lo, hi = t:match("%f[%d](%d%d)%s*%-%s*(%d%d)%f[^%d]")
	if lo then p.min, p.max = tonumber(lo), tonumber(hi)
	else
		lo = t:match("%f[%d](%d%d)%+") or t:match("lvl%s*(%d%d)%f[^%d]") or t:match("level%s*(%d%d)%f[^%d]")
		if lo then p.min, p.max = tonumber(lo), 60 end
	end
	if p.min and (p.min < 1 or p.min > 60 or (p.max or 60) < p.min) then p.min, p.max = nil, nil end
	return p
end

-- worth passing on? Trade ads, crafters, group posts. Pure, for tests.
local FEED_SPAM = { "www", "http", "%.com", "%.net", "%.org", "discord", "cheap gold", "gold for", "%d+k gold",
	"boost", "boosts", "boosting", "carry", "carries", "%$" }
local FEED_SELL = { "wts", "wtb", "wtt", "lfw", "selling", "buying", "crafting", "crafter", "enchanter", "enchanting",
	"enchants", "your mats", "tips", "alchemist", "blacksmith", "leatherworker", "tailor", "engineer", "transmute" }
function Parse.keep(packed)
	if type(packed) ~= "string" or #packed < 3 then return false end
	local t = " " .. packed:lower() .. " "
	for _, pat in ipairs(FEED_SPAM) do if t:find(pat) then return false end end
	for _, w in ipairs(FEED_SELL) do if t:find("%f[%w]" .. w .. "%f[^%w]") then return true end end
	return Parse.parse(packed) ~= nil
end
