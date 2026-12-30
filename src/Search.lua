-- MonraUIBags: advanced item search parser & evaluator (zero loadstring).
local _, ns = ...

local L = ns.L
local IsSecret = ns.IsSecret
local Data = ns.Data
local Categories = ns.CategoryManager
local ItemIDFromString = ns.ItemIDFromString

local Search = {}
ns.Search = Search

local GetItemInfoInstantFn = C_Item.GetItemInfoInstant
local GetItemInfoFn = C_Item.GetItemInfo

-- Fold Latin and Polish diacritics so queries work with or without accents.
local ACCENT_PAIRS = {
    { "À", "a" }, { "Á", "a" }, { "Â", "a" }, { "Ã", "a" }, { "Ä", "a" }, { "Å", "a" },
    { "à", "a" }, { "á", "a" }, { "â", "a" }, { "ã", "a" }, { "ä", "a" }, { "å", "a" },
    { "Ą", "a" }, { "ą", "a" },
    { "Ć", "c" }, { "ć", "c" }, { "Ç", "c" }, { "ç", "c" },
    { "È", "e" }, { "É", "e" }, { "Ê", "e" }, { "Ë", "e" },
    { "è", "e" }, { "é", "e" }, { "ê", "e" }, { "ë", "e" },
    { "Ę", "e" }, { "ę", "e" },
    { "Ì", "i" }, { "Í", "i" }, { "Î", "i" }, { "Ï", "i" },
    { "ì", "i" }, { "í", "i" }, { "î", "i" }, { "ï", "i" },
    { "Ł", "l" }, { "ł", "l" },
    { "Ń", "n" }, { "ń", "n" }, { "Ñ", "n" }, { "ñ", "n" },
    { "Ò", "o" }, { "Ó", "o" }, { "Ô", "o" }, { "Õ", "o" }, { "Ö", "o" },
    { "ò", "o" }, { "ó", "o" }, { "ô", "o" }, { "õ", "o" }, { "ö", "o" },
    { "Ś", "s" }, { "ś", "s" },
    { "Ù", "u" }, { "Ú", "u" }, { "Û", "u" }, { "Ü", "u" },
    { "ù", "u" }, { "ú", "u" }, { "û", "u" }, { "ü", "u" },
    { "Ź", "z" }, { "ź", "z" }, { "Ż", "z" }, { "ż", "z" },
}

local function Clean(str)
    if type(str) ~= "string" or str == "" then return "" end
    if not str:find("[\128-\255]") then return str:lower() end
    local s = str
    for _, pair in ipairs(ACCENT_PAIRS) do
        if s:find(pair[1], 1, true) then
            s = s:gsub(pair[1], pair[2])
        end
    end
    return s:lower()
end
Search.Clean = Clean

local function Trim(s)
    return (s or ""):gsub("^%s+", ""):gsub("%s+$", "")
end

local function Compare(op, a, b)
    if a == nil or b == nil then return false end
    if op == "<" then return a < b
    elseif op == "<=" or op == "=<" then return a <= b
    elseif op == ">" then return a > b
    elseif op == ">=" or op == "=>" then return a >= b
    end
    return a == b
end

-------------------------------------------------------------------------------
--  Quality, Bind & Expansion Lookup Tables
-------------------------------------------------------------------------------

local QUALITY_ALIASES = {
    poor = 0, gray = 0, grey = 0, trash = 0,
    common = 1, white = 1,
    uncommon = 2, green = 2,
    rare = 3, blue = 3,
    epic = 4, purple = 4,
    legendary = 5, orange = 5,
    artifact = 6,
    heirloom = 7,
}

local _qualityBuilt = false
local function EnsureQualityAliases()
    if _qualityBuilt then return end
    _qualityBuilt = true
    for i = 0, 8 do
        local desc = _G["ITEM_QUALITY" .. i .. "_DESC"]
        if type(desc) == "string" and desc ~= "" then
            QUALITY_ALIASES[Clean(desc)] = i
        end
    end
end

local function ResolveQuality(val)
    local n = tonumber(val)
    if n then return n end
    EnsureQualityAliases()
    if QUALITY_ALIASES[val] ~= nil then return QUALITY_ALIASES[val] end
    for k, q in pairs(QUALITY_ALIASES) do
        if #val >= 2 and k:find(val, 1, true) then
            return q
        end
    end
    return nil
end

local _expacAliases
local function ResolveExpansion(val)
    local n = tonumber(val)
    if n then return n end
    if not _expacAliases then
        _expacAliases = {}
        for i = 0, 15 do
            local name = _G["EXPANSION_NAME" .. i]
            if type(name) == "string" and name ~= "" then
                _expacAliases[Clean(name)] = i
            end
        end
    end
    if _expacAliases[val] ~= nil then return _expacAliases[val] end
    for k, id in pairs(_expacAliases) do
        if #val >= 2 and k:find(val, 1, true) then
            return id
        end
    end
    return nil
end

local BIND_ENUM = Enum and Enum.ItemBind or {}
local BIND_ON_ACQUIRE = BIND_ENUM.OnAcquire or 1
local BIND_ON_EQUIP   = BIND_ENUM.OnEquip or 2
local BIND_ON_USE     = BIND_ENUM.OnUse or 3
local BIND_QUEST      = BIND_ENUM.Quest or 4

-------------------------------------------------------------------------------
--  Item Property Helpers (safe against missing/secret fields & read-only items)
-------------------------------------------------------------------------------

local function GetItemNameClean(data)
    if data._cleanName ~= nil then return data._cleanName end
    local name = data._sortName or ""
    if name == "" and not IsSecret(data.itemLink) and data.itemLink then
        name = data.itemLink:match("%[(.-)%]") or ""
    end
    local cleaned = Clean(name)
    if cleaned ~= "" then data._cleanName = cleaned end
    return cleaned
end

local function GetItemTypeText(data)
    if data._cleanType ~= nil then return data._cleanType end
    local link = data.itemLink
    local itemID = (data.info and data.info.itemID) or (link and ItemIDFromString(link))
    local typeName, subTypeName
    local q = link or itemID
    if q and GetItemInfoFn then
        local _, _, _, _, _, t, st = GetItemInfoFn(q)
        typeName, subTypeName = t, st
    end
    if (not typeName or typeName == "") and q and GetItemInfoInstantFn then
        local _, t, st = GetItemInfoInstantFn(q)
        typeName, subTypeName = t, st
    end
    local combined = Clean((typeName or "") .. " " .. (subTypeName or ""))
    if combined ~= "" then data._cleanType = combined end
    return combined
end

local function GetEquipSlotClean(data)
    if data._cleanSlot ~= nil then return data._cleanSlot end
    local loc = data._equipLoc
    if (not loc or loc == "") and data.itemLink and GetItemInfoInstantFn then
        local _, _, _, el = GetItemInfoInstantFn(data.itemLink)
        loc = el
    end
    local label = (loc and loc ~= "" and _G[loc]) or loc or ""
    local cleaned = Clean(label)
    data._cleanSlot = cleaned
    return cleaned
end

local function ItemMatchesBind(data, kw, isReadOnly)
    local info = data.info or {}
    local link = data.itemLink or info.hyperlink
    local bag = (not isReadOnly) and data.bag or nil
    local slot = (not isReadOnly) and data.slot or nil
    local bindEnum = data._bindType
    if not bindEnum and (link or info.itemID) and GetItemInfoFn then
        bindEnum = select(14, GetItemInfoFn(link or info.itemID))
        data._bindType = bindEnum or 0
    end

    if kw == "bound" or kw == "soulbound" then
        return info.isBound == true
    elseif kw == "bop" then
        return bindEnum == BIND_ON_ACQUIRE
    elseif kw == "boe" then
        local btxt = Data.GetBindTypeText(bag, slot, link, info.isBound)
        return (btxt == L("bind_boe")) or (bindEnum == BIND_ON_EQUIP and info.isBound ~= true)
    elseif kw == "bou" then
        local btxt = Data.GetBindTypeText(bag, slot, link, info.isBound)
        return (btxt == "BoU") or (bindEnum == BIND_ON_USE and info.isBound ~= true)
    elseif kw == "boa" or kw == "account" then
        return Data.GetBindTypeText(bag, slot, link, info.isBound) == L("bind_boa")
    end
    return false
end

local function BuildSetItemLookup(setQuery)
    local out = {}
    if not (C_EquipmentSet and C_EquipmentSet.GetEquipmentSetIDs) then return out end
    local ids = C_EquipmentSet.GetEquipmentSetIDs()
    if not ids then return out end
    local wantAny = (setQuery == nil or setQuery == "" or setQuery == "*")
    for _, setID in ipairs(ids) do
        local sname = C_EquipmentSet.GetEquipmentSetInfo(setID)
        if wantAny or (sname and Clean(sname):find(setQuery, 1, true)) then
            local setItems = C_EquipmentSet.GetItemIDs and C_EquipmentSet.GetItemIDs(setID)
            if setItems then
                for _, sid in pairs(setItems) do
                    if sid then out[sid] = true end
                end
            end
        end
    end
    return out
end

local function ItemMatchesSet(data, setQuery, ctx)
    local info = data.info or {}
    local itemID = info.itemID or (data.itemLink and ItemIDFromString(data.itemLink))
    if not itemID then return false end
    local key = (setQuery == nil or setQuery == "") and "*" or setQuery
    if ctx then
        local cache = ctx.sets
        if not cache then
            cache = {}
            ctx.sets = cache
        end
        local lookup = cache[key]
        if not lookup then
            lookup = BuildSetItemLookup(key)
            cache[key] = lookup
        end
        return lookup[itemID] == true
    end
    return BuildSetItemLookup(key)[itemID] == true
end

local function ItemIsQuest(data, isReadOnly)
    if data._sortClassID == 12 then return true end
    local info = data.info or {}
    if not isReadOnly and data.bag and data.slot and C_Container and C_Container.GetContainerItemQuestInfo then
        local q = C_Container.GetContainerItemQuestInfo(data.bag, data.slot)
        if q and not IsSecret(q.isQuestItem) and (q.isQuestItem or (not IsSecret(q.questID) and q.questID)) then
            return true
        end
    end
    local link = data.itemLink or info.hyperlink
    if link and GetItemInfoFn then
        if select(14, GetItemInfoFn(link)) == BIND_QUEST then return true end
    end
    return false
end

local function ItemMatchesTooltip(data, search, isReadOnly)
    local info = data.info or {}
    local link = data.itemLink or info.hyperlink
    local bag = (not isReadOnly) and data.bag or nil
    local slot = (not isReadOnly) and data.slot or nil
    local lines = Data.GetTooltipLines(bag, slot, link)
    for _, line in ipairs(lines) do
        if Clean(line):find(search, 1, true) then
            return true
        end
    end
    return false
end

local function ItemIsNew(data, isReadOnly)
    if isReadOnly or data.bag == nil or data.slot == nil then return false end
    return data.info ~= nil and Data.IsNewItem(data.info.itemID)
end

local function ItemIsReagent(data)
    local info = data.info or {}
    local link = data.itemLink or info.hyperlink
    local itemID = info.itemID or (link and ItemIDFromString(link))
    if (link or itemID) and GetItemInfoFn then
        if select(17, GetItemInfoFn(link or itemID)) == true then
            return true
        end
    end
    return Categories.IsClassReagent ~= nil and itemID ~= nil and Categories:IsClassReagent(itemID) == true
end

local function ItemIsCollectedMog(data, isReadOnly)
    local info = data.info or {}
    local link = data.itemLink or info.hyperlink
    local itemID = info.itemID or (link and ItemIDFromString(link))
    if not (link or itemID) then return false end
    if C_TransmogCollection and C_TransmogCollection.GetItemInfo then
        local ok, appID = pcall(C_TransmogCollection.GetItemInfo, link or itemID)
        if not ok or IsSecret(appID) or not appID then return false end
    end
    local bag = (not isReadOnly) and data.bag or nil
    local slot = (not isReadOnly) and data.slot or nil
    return Data.IsItemUncollected(bag, slot, link, itemID) ~= true
end

-------------------------------------------------------------------------------
--  Query Compiler (OR of AND of (negated) terms)
-------------------------------------------------------------------------------

local _compiledCache = {}
local _compiledCount = 0
local COMPILED_CACHE_MAX = 128

local COMPARISON_TAGS = {
    l = true, lvl = true, ilvl = true, level = true,
    r = true, req = true, rl = true, reqlvl = true,
    q = true, quality = true, rarity = true,
    e = true, expac = true, expansion = true,
}

local function StripQuotes(s)
    if #s >= 2 and s:sub(1, 1) == '"' and s:sub(-1) == '"' then
        return s:sub(2, -2)
    end
    return s
end

local function TokenizeAndPart(segment)
    local tokens = {}
    local cur = {}
    local inQuote = false
    for i = 1, #segment do
        local ch = segment:sub(i, i)
        if ch == '"' then
            inQuote = not inQuote
            cur[#cur + 1] = ch
        elseif ch:match("%s") and not inQuote then
            if #cur > 0 then
                tokens[#tokens + 1] = table.concat(cur)
                cur = {}
            end
        else
            cur[#cur + 1] = ch
        end
    end
    if #cur > 0 then
        tokens[#tokens + 1] = table.concat(cur)
    end
    return tokens
end

local function ParseOperatorAndValue(raw)
    local op, rest = raw:match("^(=*[<>]=*)(.*)$")
    if op then
        return op, rest
    end
    local eqRest = raw:match("^=(.+)$")
    if eqRest then
        return "=", eqRest
    end
    return nil, raw
end

local function ParseTerm(token)
    local negate = false
    local firstChar = token:sub(1, 1)
    if firstChar == "!" or firstChar == "~" then
        negate = true
        token = token:sub(2)
    end
    if token == "" then return nil end

    local tag, val = token:match("^([%w_]+):(.*)$")
    if tag then
        val = StripQuotes(val)
        -- While typing "ilvl:" or "q:" before typing a value, do not hide the whole grid.
        if val == "" then return nil end
        local op, operand = ParseOperatorAndValue(val)
        operand = StripQuotes(operand)
        if operand == "" then return nil end
        return { negate = negate, tag = tag, op = op, val = operand }
    end

    local cmpTag, cmpOp, cmpVal = token:match("^([%w_]+)([<>=]+)(.*)$")
    if cmpTag and COMPARISON_TAGS[cmpTag] then
        cmpVal = StripQuotes(cmpVal)
        if cmpVal == "" then return nil end
        return { negate = negate, tag = cmpTag, op = cmpOp, val = cmpVal }
    end

    token = StripQuotes(token)
    if token == "" then return nil end
    return { negate = negate, val = token }
end

local function CompileQuery(rawQuery)
    local cleaned = Clean(Trim(rawQuery or ""))
    if cleaned == "" then return nil end

    local cached = _compiledCache[cleaned]
    if cached ~= nil then return cached end

    -- Normalize " or " / " and " textual conjunctions into symbols
    -- (only outside quotes: "sword and shield" is one phrase)
    local pieces, quoted = {}, false
    for piece in (" " .. cleaned .. " " .. '"'):gmatch('([^"]*)"') do
        if not quoted then piece = piece:gsub("%s+or%s+", " | "):gsub("%s+and%s+", " & ") end
        pieces[#pieces + 1] = piece
        quoted = not quoted
    end
    local normalized = Trim(table.concat(pieces, '"'))

    local branches = {}
    for orPart in normalized:gmatch("[^|]+") do
        local terms = {}
        for andPart in orPart:gmatch("[^&]+") do
            for _, tok in ipairs(TokenizeAndPart(andPart)) do
                local parsed = ParseTerm(tok)
                if parsed then
                    terms[#terms + 1] = parsed
                end
            end
        end
        if #terms > 0 then
            branches[#branches + 1] = terms
        end
    end

    local result = #branches > 0 and branches or false
    if _compiledCount >= COMPILED_CACHE_MAX then
        for k in pairs(_compiledCache) do _compiledCache[k] = nil end
        _compiledCount = 0
    end
    _compiledCache[cleaned] = result
    _compiledCount = _compiledCount + 1
    return result
end

local UNTAGGED_BIND = {
    boe = true, bop = true, bou = true, boa = true, bound = true, soulbound = true,
}

local function MatchTaggedTerm(term, data, catName, isReadOnly, ctx)
    local tag, op, val = term.tag, term.op, term.val
    local info = data.info or {}
    local link = data.itemLink or info.hyperlink
    local itemID = info.itemID or (link and ItemIDFromString(link))

    if tag == "n" or tag == "name" then
        return GetItemNameClean(data):find(val, 1, true) ~= nil
    elseif tag == "c" or tag == "cat" or tag == "category" then
        return catName ~= nil and Clean(catName):find(val, 1, true) ~= nil
    elseif tag == "t" or tag == "type" then
        return GetItemTypeText(data):find(val, 1, true) ~= nil
    elseif tag == "s" or tag == "slot" then
        return GetEquipSlotClean(data):find(val, 1, true) ~= nil
    elseif tag == "l" or tag == "lvl" or tag == "ilvl" or tag == "level" then
        local num = tonumber(val)
        if not num then return false end
        return Compare(op, data._sortILvl or 0, num)
    elseif tag == "r" or tag == "req" or tag == "rl" or tag == "reqlvl" then
        local num = tonumber(val)
        if not num then return false end
        local req = data._reqLevel
        if req == nil and (link or itemID) and GetItemInfoFn then
            req = select(5, GetItemInfoFn(link or itemID)) or 0
            data._reqLevel = req
        end
        return Compare(op, req or 0, num)
    elseif tag == "q" or tag == "quality" or tag == "rarity" then
        local target = ResolveQuality(val)
        if not target then return false end
        local qual = info.quality or data._sortQuality or 1
        return Compare(op, qual, target)
    elseif tag == "e" or tag == "expac" or tag == "expansion" then
        local target = ResolveExpansion(val)
        if not target then return false end
        local expac = data._expacID
        if expac == nil and (link or itemID) and GetItemInfoFn then
            expac = select(15, GetItemInfoFn(link or itemID)) or 0
            data._expacID = expac
        end
        return Compare(op, expac or 0, target)
    elseif tag == "b" or tag == "bind" then
        return ItemMatchesBind(data, val, isReadOnly)
    elseif tag == "set" then
        return ItemMatchesSet(data, val, ctx)
    elseif tag == "tt" or tag == "tip" or tag == "tooltip" then
        return ItemMatchesTooltip(data, val, isReadOnly)
    elseif tag == "pin" or tag == "pinned" then
        local want = (val ~= "false" and val ~= "no" and val ~= "0")
        return (data.pinned == true) == want
    elseif tag == "junk" or tag == "trash" then
        local liveBag = (not isReadOnly) and data.bag or nil
        local isJ = Categories:IsJunk(itemID, info.quality or data._sortQuality, liveBag, data.slot, link)
        local want = (val ~= "false" and val ~= "no" and val ~= "0")
        return (isJ == true) == want
    elseif tag == "unusable" then
        local bag = (not isReadOnly) and data.bag or nil
        local slot = (not isReadOnly) and data.slot or nil
        return Data.IsItemUnusable(bag, slot, link) == true
    elseif tag == "usable" then
        local bag = (not isReadOnly) and data.bag or nil
        local slot = (not isReadOnly) and data.slot or nil
        return Data.IsItemUnusable(bag, slot, link) ~= true
    elseif tag == "uncollected" or tag == "tmog" then
        local bag = (not isReadOnly) and data.bag or nil
        local slot = (not isReadOnly) and data.slot or nil
        return Data.IsItemUncollected(bag, slot, link, itemID) == true
    elseif tag == "collected" then
        return ItemIsCollectedMog(data, isReadOnly)
    elseif tag == "new" then
        return ItemIsNew(data, isReadOnly)
    elseif tag == "reagent" then
        return ItemIsReagent(data)
    elseif tag == "locked" then
        return (not isReadOnly) and data.bag ~= nil and data.slot ~= nil
            and Data.IsSlotLocked(data.bag, data.slot)
    elseif tag == "quest" then
        return ItemIsQuest(data, isReadOnly)
    end
    return false
end

local function MatchUntaggedTerm(term, data, catName, isReadOnly, ctx)
    local val = term.val
    if GetItemNameClean(data):find(val, 1, true) then return true end
    if catName and Clean(catName):find(val, 1, true) then return true end
    if GetItemTypeText(data):find(val, 1, true) then return true end
    if #val >= 3 and GetEquipSlotClean(data):find(val, 1, true) then return true end

    if UNTAGGED_BIND[val] then
        return ItemMatchesBind(data, val, isReadOnly)
    elseif val == "set" then
        return ItemMatchesSet(data, "*", ctx)
    elseif val == "pin" or val == "pinned" then
        return data.pinned == true
    elseif val == "junk" then
        local info = data.info or {}
        local link = data.itemLink or info.hyperlink
        local itemID = info.itemID or (link and ItemIDFromString(link))
        local liveBag = (not isReadOnly) and data.bag or nil
        return Categories:IsJunk(itemID, info.quality or data._sortQuality, liveBag, data.slot, link) == true
    elseif val == "unusable" then
        local info = data.info or {}
        local link = data.itemLink or info.hyperlink
        local bag = (not isReadOnly) and data.bag or nil
        local slot = (not isReadOnly) and data.slot or nil
        return Data.IsItemUnusable(bag, slot, link) == true
    elseif val == "usable" then
        local info = data.info or {}
        local link = data.itemLink or info.hyperlink
        local bag = (not isReadOnly) and data.bag or nil
        local slot = (not isReadOnly) and data.slot or nil
        return Data.IsItemUnusable(bag, slot, link) ~= true
    elseif val == "uncollected" or val == "tmog" then
        local info = data.info or {}
        local link = data.itemLink or info.hyperlink
        local itemID = info.itemID or (link and ItemIDFromString(link))
        local bag = (not isReadOnly) and data.bag or nil
        local slot = (not isReadOnly) and data.slot or nil
        return Data.IsItemUncollected(bag, slot, link, itemID) == true
    elseif val == "collected" then
        return ItemIsCollectedMog(data, isReadOnly)
    elseif val == "new" then
        return ItemIsNew(data, isReadOnly)
    elseif val == "reagent" then
        return ItemIsReagent(data)
    elseif val == "locked" then
        return (not isReadOnly) and data.bag ~= nil and data.slot ~= nil
            and Data.IsSlotLocked(data.bag, data.slot)
    elseif val == "quest" then
        return ItemIsQuest(data, isReadOnly)
    end
    return false
end

local function MatchTerm(term, data, catName, isReadOnly, ctx)
    local ok
    if term.tag then
        ok = MatchTaggedTerm(term, data, catName, isReadOnly, ctx)
    else
        ok = MatchUntaggedTerm(term, data, catName, isReadOnly, ctx)
    end
    if term.negate then
        return not ok
    end
    return ok
end

function Search.Matches(data, query, catName, opts)
    if not query or query == "" then return true end
    if not data then return false end
    local branches = CompileQuery(query)
    if not branches then return true end
    local isReadOnly = opts and opts.isReadOnly == true
    local ctx = {}
    for _, terms in ipairs(branches) do
        local allOk = true
        for _, term in ipairs(terms) do
            if not MatchTerm(term, data, catName, isReadOnly, ctx) then
                allOk = false
                break
            end
        end
        if allOk then return true end
    end
    return false
end
