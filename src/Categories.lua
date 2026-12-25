-- MonraUIBags: locale-safe item categorization (Enum.ItemClass), groups, custom categories, and Junk Marker logic.
local _, ns = ...

local L, SpecialBags, FifthSlotFamily = ns.L, ns.SpecialBags, ns.FifthSlotFamily
local IsSecret = ns.IsSecret
local GetItemInfoInstantFn = C_Item.GetItemInfoInstant

local IC = Enum and Enum.ItemClass or {}
local IC_CONSUMABLE   = IC.Consumable or 0
local IC_CONTAINER    = IC.Container or 1
local IC_WEAPON       = IC.Weapon or 2
local IC_GEM          = IC.Gem or 3
local IC_ARMOR        = IC.Armor or 4
local IC_REAGENT      = IC.Reagent or 5
local IC_TRADESKILL   = IC.Tradegoods or 7
local IC_ITEM_ENHANCE = IC.ItemEnhancement or 8
local IC_RECIPE       = IC.Recipe or 9
local IC_QUEST        = IC.Questitem or 12
local IC_MISC         = IC.Miscellaneous or 15
local IC_PROFESSION   = IC.Profession or 19
local IC_BATTLEPET    = IC.Battlepet or 17

local WEAPON_SUB_GENERIC     = (Enum and Enum.ItemWeaponSubclass and Enum.ItemWeaponSubclass.Generic) or 14
local WEAPON_SUB_FISHINGPOLE = (Enum and Enum.ItemWeaponSubclass and Enum.ItemWeaponSubclass.Fishingpole) or 20
local WEAPON_SUB_THROWN      = (Enum and Enum.ItemWeaponSubclass and Enum.ItemWeaponSubclass.Thrown) or 16
local ARMOR_SUB_COSMETIC     = (Enum and Enum.ItemArmorSubclass and Enum.ItemArmorSubclass.Cosmetic) or 5
local ARMOR_SUB_LIBRAM       = (Enum and Enum.ItemArmorSubclass and Enum.ItemArmorSubclass.Libram) or 7
local ARMOR_SUB_IDOL         = (Enum and Enum.ItemArmorSubclass and Enum.ItemArmorSubclass.Idol) or 8
local ARMOR_SUB_TOTEM        = (Enum and Enum.ItemArmorSubclass and Enum.ItemArmorSubclass.Totem) or 9
local ARMOR_SUB_SIGIL        = (Enum and Enum.ItemArmorSubclass and Enum.ItemArmorSubclass.Sigil) or 10
local ARMOR_SUB_RELIC        = (Enum and Enum.ItemArmorSubclass and Enum.ItemArmorSubclass.Relic) or 11
local MISC_SUB_JUNK          = (Enum and Enum.ItemMiscellaneousSubclass and Enum.ItemMiscellaneousSubclass.Junk) or 0

-- Shirts, tabards, trinkets, and bag-slot items are Armor by classID but never auto-junk.
local WHITE_ARMOR_EXCLUDED_SLOTS = {
    INVTYPE_BODY    = true,
    INVTYPE_TABARD  = true,
    INVTYPE_TRINKET = true,
    INVTYPE_BAG     = true,
    INVTYPE_QUIVER  = true,
}

local JUNK_COIN = 133784 -- Interface\Icons\INV_Misc_Coin_01
local JUNK_KEY = "Junk"

local FOREVER_CAMP_IDS = {
    [279956] = true, [279970] = true, [279990] = true, [279944] = true, [279988] = true,
    [279955] = true, [279976] = true, [279985] = true, [279987] = true, [279950] = true,
    [279949] = true, [279989] = true, [279962] = true, [279964] = true, [279947] = true,
    [279978] = true, [279941] = true, [279945] = true, [279960] = true, [279948] = true,
    [279952] = true, [279979] = true, [279969] = true, [279938] = true, [279973] = true,
    [279943] = true, [279959] = true, [279981] = true, [279961] = true, [279957] = true,
    [279974] = true, [279982] = true, [279968] = true, [279940] = true, [279951] = true,
    [279967] = true, [279965] = true, [279966] = true,
}

-- Reusable profession tools: a recipe or gathering node needs them in the bags, and losing one means a trip
-- back to a trainer or a rare drop, whatever little it sells for.
local PROFESSION_TOOL_IDS = {
    [2901] = true,  -- Mining Pick
    [5956] = true,  -- Blacksmith Hammer
    [7005] = true,  -- Skinning Knife
    [6219] = true,  -- Arclight Spanner
    [10498] = true, -- Gyromatic Micro-Adjustor
    [9149] = true,  -- Philosopher's Stone
    [13503] = true, -- Alchemist's Stone
    [15846] = true, -- Salt Shaker
    [19901] = true, -- Zulian Slicer (skinning)
    [20815] = true, -- Jeweler's Kit
    [40772] = true, -- Gnomish Army Knife
    [6218] = true,  -- Runed Copper Rod
    [6339] = true,  -- Runed Silver Rod
    [11130] = true, -- Runed Golden Rod
    [11145] = true, -- Runed Truesilver Rod
    [16207] = true, -- Runed Arcanite Rod
    [22461] = true, -- Runed Fel Iron Rod
    [22462] = true, -- Runed Adamantite Rod
    [22463] = true, -- Runed Eternium Rod
    [44452] = true, -- Runed Titanium Rod
}

-- Classic / WoW Forever Shaman bag totems -> elemental runic border tint { r, g, b }.
-- Non-empty values are truthy so this table doubles as the category's itemIDs set.
local SHAMAN_TOTEM_COLORS = {
    [5175] = { 0.90, 0.62, 0.26 }, -- Earth Totem (warm earthen amber)
    [5176] = { 1.00, 0.36, 0.14 }, -- Fire Totem (ember orange-red)
    [5177] = { 0.22, 0.68, 1.00 }, -- Water Totem (sapphire water)
    [5178] = { 0.45, 0.94, 0.98 }, -- Air Totem (storm cyan)
}

local RELIC_TOTEM_COLOR = { 0.18, 0.58, 1.00 } -- Shamanic blue for equippable Relic Totems

-- Spell reagents and class-only crafting materials, by class file name.
local CLASS_REAGENT_IDS = {
    MAGE    = { 17020, 17031, 17032, 17056 },        -- Arcane Powder, Runes of Teleportation/Portals, Light Feather
    PRIEST  = { 17028, 17029, 17056 },               -- Holy/Sacred Candle, Light Feather
    PALADIN = { 17033, 21177 },                      -- Symbol of Divinity, Symbol of Kings
    DRUID   = { 17021, 17026, 22147, 17034, 17035, 17036, 17037, 17038, 22148 }, -- Wild Berries/Thornroot/Quillvine, rebirth seeds
    SHAMAN  = { 17030, 17057, 17058 },               -- Ankh, Shiny Fish Scales, Fish Oil
    WARLOCK = { 6265, 5565, 16583 },                 -- Soul Shard, Infernal Stone, Demonic Figurine
    ROGUE   = { 5140, 5530, 2928, 2930, 5173, 8923, 8924, 8925, 3371, 3372 }, -- powders and poison materials
}

-- Filled for the player's class in InitCategories; shared as the category's itemIDs set.
local CLASS_REAGENT_SET = {}

local function FillClassReagentSet()
    wipe(CLASS_REAGENT_SET)
    if type(UnitClass) ~= "function" then return end
    local _, classFile = UnitClass("player")
    if IsSecret(classFile) then return end
    for _, id in ipairs(CLASS_REAGENT_IDS[classFile] or {}) do
        CLASS_REAGENT_SET[id] = true
    end
end

local ITEM_TYPE_OVERRIDES = {
    [180653] = IC_MISC,
}

-- offByDefault: not part of the basic list; the player turns it on in Settings > Categories.
-- While a category is off, its items fall through to the next enabled category that fits:
-- foldInto names the target for categories picked by item ID, and the broader categories
-- drop their exclusions and also take foldTypes (item classes of narrower categories).
local DEFAULT_CATEGORIES = {
    { key = "Pinned Items",       loc = "cat_pinned",           types = {}, isPinned = true, noGroup = true, noMove = true, icon = 134414 },
    { key = "Recent Items",       loc = "cat_recent",           types = {}, isRecent = true, noGroup = true, noMove = true, icon = 134376, offByDefault = true },
    { key = "Reagent Bag",        loc = "cat_reagent_bag",      types = {}, isReagentBag = true, noGroup = true, icon = 133633 },
    { key = "Item Set Gear",      loc = "cat_set_gear",         types = { IC_ARMOR, IC_WEAPON }, isSetGear = true, icon = 132633, defaultGroupName = "The Armory" },
    { key = "Weapons / Trinkets", loc = "cat_weapons_trinkets", types = { IC_WEAPON }, equipSlots = { "INVTYPE_TRINKET" }, icon = 135349, defaultGroupName = "The Armory" },
    { key = "Armor",              loc = "cat_armor",            types = { IC_ARMOR }, excludeEquipSlots = { "INVTYPE_TRINKET" }, excludeSubClasses = { [ARMOR_SUB_TOTEM] = true }, icon = 132631, defaultGroupName = "The Armory" },
    { key = "Totems",             loc = "cat_totems",           types = { IC_ARMOR }, subClasses = { [ARMOR_SUB_TOTEM] = true }, itemIDs = SHAMAN_TOTEM_COLORS, icon = 136058, offByDefault = true, foldInto = "Armor" },
    { key = "Food & Drink",       loc = "cat_food_drink",       types = { IC_CONSUMABLE }, subClasses = { [5] = true }, icon = 133975, defaultGroupName = "Adventure Prep", offByDefault = true },
    { key = "Potions",            loc = "cat_potions",          types = { IC_CONSUMABLE }, subClasses = { [1] = true }, icon = 134830, defaultGroupName = "Adventure Prep", offByDefault = true },
    { key = "Elixirs & Flasks",   loc = "cat_elixirs_flasks",   types = { IC_CONSUMABLE }, subClasses = { [2] = true, [3] = true }, icon = 134712, defaultGroupName = "Adventure Prep", offByDefault = true },
    { key = "Consumables",        loc = "cat_consumables",      types = { IC_CONSUMABLE }, excludeSubClasses = { [1] = true, [2] = true, [3] = true, [5] = true }, foldTypes = { IC_ITEM_ENHANCE }, icon = "Interface\\Icons\\INV_Misc_Rune_01", defaultGroupName = "Adventure Prep" },
    { key = "Gear Enhancements",  loc = "cat_enhancements",     types = { IC_GEM, IC_ITEM_ENHANCE }, icon = 134071, defaultGroupName = "Adventure Prep", offByDefault = true },
    { key = "Class Reagents",     loc = "cat_class_reagents",   itemIDs = CLASS_REAGENT_SET, icon = 133849, defaultGroupName = "Adventure Prep", offByDefault = true, foldInto = "Consumables" },
    { key = "Trade Goods",        loc = "cat_trade_goods",      types = { IC_TRADESKILL, IC_REAGENT }, foldTypes = { IC_GEM, IC_PROFESSION, IC_RECIPE }, icon = 132996 },
    { key = "Professions",        loc = "cat_professions",      types = { IC_PROFESSION, IC_RECIPE }, icon = 134939, offByDefault = true },
    { key = "Miscellaneous",      loc = "cat_misc",             types = { IC_MISC, IC_CONTAINER }, isCatchAll = true, icon = 134400 },
    { key = "Quest Items",        loc = "cat_quest",            types = { IC_QUEST }, icon = 133470 },
}

for i, def in ipairs(DEFAULT_CATEGORIES) do
    if def.key == "Gear Enhancements" then
        table.insert(DEFAULT_CATEGORIES, i + 1, {
            key = "Camp Items",
            loc = "cat_camp",
            itemIDs = FOREVER_CAMP_IDS,
            icon = 135805,
            defaultGroupName = "Adventure Prep",
            offByDefault = true,
            foldInto = "Consumables",
        })
        break
    end
end
DEFAULT_CATEGORIES[#DEFAULT_CATEGORIES + 1] = {
    key = "Special Bags",
    loc = "cat_special_bags",
    types = {},
    isSpecialBag = true,
    noGroup = true,
    appendLast = true,
    icon = "Interface\\Icons\\INV_Misc_Bag_EnchantedRunecloth",
}

DEFAULT_CATEGORIES[#DEFAULT_CATEGORIES + 1] = {
    key = JUNK_KEY,
    loc = "cat_junk",
    types = {},
    isJunk = true,
    appendLast = true,
    noGroup = true,
    icon = JUNK_COIN,
}

local DEFAULT_GROUP_LOC = {
    ["The Armory"] = "grp_armory",
    ["Adventure Prep"] = "grp_prep",
}

local CategoryManager = { JUNK_KEY = JUNK_KEY, JUNK_COIN = JUNK_COIN, PROFESSION_TOOL_IDS = PROFESSION_TOOL_IDS }

local function DB() return ns.accountDB or {} end

local function DefaultLabel(key)
    for _, def in ipairs(DEFAULT_CATEGORIES) do
        if def.key == key then return L(def.loc) end
    end
    return key
end

-- One-time move for saved orders that still hold the old default slot of Quest
-- Items (right after Item Set Gear): it now defaults to the bottom. A manual
-- placement elsewhere is left alone.
local function MigrateQuestItemsToBottom(acct)
    if acct.questOrderMigrated then return end
    acct.questOrderMigrated = true
    local order = acct.categoryOrder
    if type(order) ~= "table" then return end
    local qi
    for i, key in ipairs(order) do
        if key == "Quest Items" then qi = i; break end
    end
    if not qi or order[qi - 1] ~= "Item Set Gear" then return end
    table.remove(order, qi)
    local insertAt = #order + 1
    for i, key in ipairs(order) do
        if key == "Junk" or key == "Special Bags" then insertAt = i; break end
    end
    table.insert(order, insertAt, "Quest Items")
end

local function InsertCategoryIfMissing(order, key, targetKey, beforeTarget)
    for _, existing in ipairs(order) do
        if existing == key then return end
    end
    for i, existing in ipairs(order) do
        if existing == targetKey then
            table.insert(order, beforeTarget and i or (i + 1), key)
            return
        end
    end
end

-- One-time insertion of Totems and the split Consumable tabs into existing
-- saved category orders at their intended positions rather than appending at the bottom.
local function MigrateTotemAndConsumableCategories(acct)
    if acct.totemConsumablesMigrated then return end
    acct.totemConsumablesMigrated = true
    local order = acct.categoryOrder
    if type(order) ~= "table" or #order == 0 then return end
    InsertCategoryIfMissing(order, "Totems", "Armor", false)
    InsertCategoryIfMissing(order, "Food & Drink", "Consumables", true)
    InsertCategoryIfMissing(order, "Potions", "Consumables", true)
    InsertCategoryIfMissing(order, "Elixirs & Flasks", "Consumables", true)
end

-- One-time placement of Class Reagents in saved orders, right before Trade Goods.
local function MigrateClassReagentsCategory(acct)
    if acct.classReagentsMigrated then return end
    acct.classReagentsMigrated = true
    local order = acct.categoryOrder
    if type(order) ~= "table" or #order == 0 then return end
    InsertCategoryIfMissing(order, "Class Reagents", "Trade Goods", true)
end

-- The set of categories that start turned off, as a fresh disabledCategories table.
local function DefaultDisabledSet()
    local set = {}
    for _, def in ipairs(DEFAULT_CATEGORIES) do
        if def.offByDefault then set[def.key] = true end
    end
    return set
end

-- Keys whose saved place can drift from the default order without the player moving
-- anything: fixed rows, rows appended by later versions, and Camp Items (older profiles got
-- it just above Miscellaneous).
local ORDER_DRIFT_KEYS = { ["Camp Items"] = true, ["Special Bags"] = true, [JUNK_KEY] = true }

-- True when the saved order puts the built-in categories in a different order than the
-- defaults, i.e. the player dragged sections around.
local function OrderCustomized(order)
    if type(order) ~= "table" or #order == 0 then return false end
    local rank = {}
    for i, def in ipairs(DEFAULT_CATEGORIES) do
        if not def.noMove and not ORDER_DRIFT_KEYS[def.key] then rank[def.key] = i end
    end
    local last = 0
    for _, key in ipairs(order) do
        local r = rank[key]
        if r then
            if r < last then return true end
            last = r
        end
    end
    return false
end

-- True when the player renamed, re-iconed, regrouped or assigned items to a category.
local function CategoryCustomized(acct, def)
    local st = type(acct.categoryState) == "table" and acct.categoryState[def.key]
    if st then
        if st.rename or st.icon or st.groupNameCustom then return true end
        if st.groupName ~= nil and st.groupName ~= (def.defaultGroupName or false) then return true end
    end
    for _, key in pairs(acct.itemAssignments or {}) do
        if key == def.key then return true end
    end
    return false
end

-- One-time switch to the short basic category list. New profiles get the full default
-- set; an existing profile only loses categories the player never touched, and nothing at
-- all when the player already turned categories off or reordered them.
local function MigrateBasicCategorySet(acct)
    if acct.basicCategoriesMigrated then return end
    acct.basicCategoriesMigrated = true
    if type(acct.disabledCategories) ~= "table" then acct.disabledCategories = {} end
    local dc = acct.disabledCategories
    if next(dc) ~= nil or OrderCustomized(acct.categoryOrder) then return end
    for _, def in ipairs(DEFAULT_CATEGORIES) do
        if def.offByDefault and not CategoryCustomized(acct, def) then dc[def.key] = true end
    end
end

function CategoryManager:InitCategories()
    local acct = DB()
    FillClassReagentSet()
    MigrateQuestItemsToBottom(acct)
    MigrateTotemAndConsumableCategories(acct)
    MigrateClassReagentsCategory(acct)
    MigrateBasicCategorySet(acct)
    local userState = acct.categoryState or {}
    local userOrder = acct.categoryOrder
    local userCats = acct.userCategories

    local defByKey = {}
    for _, def in ipairs(DEFAULT_CATEGORIES) do
        defByKey[def.key] = def
    end
    local userCatByKey = {}
    if type(userCats) == "table" then
        for _, uc in ipairs(userCats) do
            userCatByKey[uc.key] = uc
        end
    end

    local ordered = {}
    if type(userOrder) == "table" and #userOrder > 0 then
        local seen = {}
        for _, key in ipairs(userOrder) do
            if defByKey[key] then
                ordered[#ordered + 1] = defByKey[key]
                seen[key] = true
            elseif userCatByKey[key] then
                ordered[#ordered + 1] = { key = key, _isCustom = true }
                seen[key] = true
            end
        end
        for _, def in ipairs(DEFAULT_CATEGORIES) do
            if not seen[def.key] then
                if def.noMove then
                    table.insert(ordered, 1, def)
                elseif def.appendLast then
                    ordered[#ordered + 1] = def
                else
                    local ins = #ordered + 1
                    for i, od in ipairs(ordered) do
                        if od.isCatchAll then ins = i; break end
                    end
                    table.insert(ordered, ins, def)
                end
            end
        end
    else
        for _, def in ipairs(DEFAULT_CATEGORIES) do
            ordered[#ordered + 1] = def
        end
    end

    -- Enforce noMove at top and Junk last
    local pinnedSet = {}
    for _, d in ipairs(ordered) do
        if d.noMove then pinnedSet[d.key] = true end
    end
    local topDefs, restDefs, junkDef = {}, {}, nil
    for _, def in ipairs(DEFAULT_CATEGORIES) do
        if def.noMove and pinnedSet[def.key] then topDefs[#topDefs + 1] = def end
    end
    for _, d in ipairs(ordered) do
        if d.isJunk then
            junkDef = d
        elseif not d.noMove then
            restDefs[#restDefs + 1] = d
        end
    end
    ordered = {}
    for _, d in ipairs(topDefs) do ordered[#ordered + 1] = d end
    for _, d in ipairs(restDefs) do ordered[#ordered + 1] = d end
    if junkDef then
        ordered[#ordered + 1] = junkDef
    end

    local cats = {}
    local customInserted = {}
    for _, def in ipairs(ordered) do
        if def._isCustom then
            local uc = userCatByKey[def.key]
            if uc then
                local st = userState[uc.key]
                cats[#cats + 1] = {
                    _defaultName = uc.key,
                    name = (st and st.rename) or uc.name,
                    types = {},
                    icon = uc.icon or 134400,
                    rule = uc.rule,
                    isUserCreated = true,
                    groupName = st and st.groupName or nil,
                    groupNameCustom = st and st.groupNameCustom or nil,
                }
                customInserted[uc.key] = true
            end
        else
            local st = userState[def.key]
            local groupName
            if st and st.groupName ~= nil then
                groupName = st.groupName or nil
            elseif def.defaultGroupName then
                groupName = def.defaultGroupName
            end
            local icon = (st and (type(st.icon) == "number" or type(st.icon) == "string") and st.icon) or def.icon
            cats[#cats + 1] = {
                _defaultName = def.key,
                name = (st and st.rename) or L(def.loc),
                types = def.types,
                itemIDs = def.itemIDs,
                icon = icon,
                builtinIcon = def.icon,
                equipSlots = def.equipSlots,
                excludeEquipSlots = def.excludeEquipSlots,
                subClasses = def.subClasses,
                excludeSubClasses = def.excludeSubClasses,
                foldTypes = def.foldTypes,
                foldInto = def.foldInto,
                isCatchAll = def.isCatchAll,
                isSetGear = def.isSetGear,
                isReagentBag = def.isReagentBag,
                isSpecialBag = def.isSpecialBag,
                isJunk = def.isJunk,
                isPinned = def.isPinned,
                isRecent = def.isRecent,
                noGroup = def.noGroup,
                noMove = def.noMove,
                groupName = groupName,
                groupNameCustom = st and st.groupNameCustom or nil,
                defaultGroupName = def.defaultGroupName,
            }
        end
    end

    if type(userCats) == "table" then
        local catchIdx = #cats + 1
        for i, c in ipairs(cats) do
            if c.isCatchAll then catchIdx = i; break end
        end
        for _, uc in ipairs(userCats) do
            if not customInserted[uc.key] then
                local st = userState[uc.key]
                table.insert(cats, catchIdx, {
                    _defaultName = uc.key,
                    name = (st and st.rename) or uc.name,
                    types = {},
                    icon = uc.icon or 134400,
                    rule = uc.rule,
                    isUserCreated = true,
                    groupName = st and st.groupName or nil,
                    groupNameCustom = st and st.groupNameCustom or nil,
                })
                catchIdx = catchIdx + 1
            end
        end
    end

    self._categories = cats
    self._builtReady = ns.accountDB ~= nil
    local hasItemIDs = false
    for _, cat in ipairs(cats) do
        if cat.itemIDs then hasItemIDs = true end
    end
    self._hasItemIDCats = hasItemIDs
end

function CategoryManager:SaveState()
    if not ns.accountDB then return end
    local cats = self._categories
    if not cats then return end
    local userState, userOrder = {}, {}
    local sawJunk = false
    for _, cat in ipairs(cats) do
        if cat.isJunk then sawJunk = true end
        userOrder[#userOrder + 1] = cat._defaultName
        local hasState, entry = false, {}
        if not cat.isUserCreated and cat.name ~= DefaultLabel(cat._defaultName) then
            entry.rename = cat.name
            hasState = true
        elseif cat.isUserCreated then
            local ucName
            for _, uc in ipairs(ns.accountDB.userCategories or {}) do
                if uc.key == cat._defaultName then ucName = uc.name; break end
            end
            if ucName and cat.name ~= ucName then
                entry.rename = cat.name
                hasState = true
            end
        end
        if cat.groupName then
            entry.groupName = cat.groupName
            hasState = true
        elseif cat.defaultGroupName then
            entry.groupName = false
            hasState = true
        end
        if cat.groupNameCustom then
            entry.groupNameCustom = true
            hasState = true
        end
        if cat.builtinIcon ~= nil and cat.icon ~= nil and cat.icon ~= cat.builtinIcon then
            entry.icon = cat.icon
            hasState = true
        end
        if hasState then
            userState[cat._defaultName] = entry
        end
    end
    if not sawJunk and ns.accountDB.categoryState and ns.accountDB.categoryState[JUNK_KEY] then
        userState[JUNK_KEY] = ns.accountDB.categoryState[JUNK_KEY]
    end
    ns.accountDB.categoryState = userState
    ns.accountDB.categoryOrder = userOrder

    local ucList = {}
    for _, cat in ipairs(cats) do
        if cat.isUserCreated then
            ucList[#ucList + 1] = { key = cat._defaultName, name = cat.name, icon = cat.icon, rule = cat.rule }
        end
    end
    ns.accountDB.userCategories = #ucList > 0 and ucList or nil
end

function CategoryManager:GetCategories()
    if not self._categories or (not self._builtReady and ns.accountDB ~= nil) then
        self:InitCategories()
    end
    return self._categories
end

function CategoryManager:ResetCategories()
    if ns.accountDB then
        ns.accountDB.categoryState = nil
        ns.accountDB.categoryOrder = nil
        ns.accountDB.userCategories = nil
        ns.accountDB.disabledCategories = DefaultDisabledSet()
        ns.accountDB.hiddenInAllItems = nil
    end
    self._categories = nil
    self:InitCategories()
end

-- Equipment set lookup
local _setGearLookup = {}
local _itemIDSetLookup = {}
local _setLookupReady = false

local function BuildSetGearLookup(includeBank)
    wipe(_setGearLookup)
    wipe(_itemIDSetLookup)
    _setLookupReady = true
    if not (C_EquipmentSet and C_EquipmentSet.GetEquipmentSetIDs) then return end
    local setIDs = C_EquipmentSet.GetEquipmentSetIDs()
    if not setIDs then return end
    -- Set membership is matched by item ID: item locations are not reliable on Forever.
    for _, setID in ipairs(setIDs) do
        local ids = C_EquipmentSet.GetItemIDs(setID)
        if ids then
            for _, itemID in pairs(ids) do
                if type(itemID) == "number" and not IsSecret(itemID) and itemID > 0 then
                    if not _itemIDSetLookup[itemID] then _itemIDSetLookup[itemID] = setID end
                end
            end
        end
    end
    if next(_itemIDSetLookup) then
        for bag = 0, 5 do
            for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
                local id = C_Container.GetContainerItemID(bag, slot)
                if id and not IsSecret(id) and _itemIDSetLookup[id] then
                    _setGearLookup[bag * 1000 + slot] = _itemIDSetLookup[id]
                end
            end
        end
        if includeBank and Enum and Enum.BagIndex then
            for _, bag in pairs(Enum.BagIndex) do
                if type(bag) == "number" and bag > 5 then
                    for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
                        local id = C_Container.GetContainerItemID(bag, slot)
                        if id and not IsSecret(id) and _itemIDSetLookup[id] then
                            _setGearLookup[bag * 1000 + slot] = _itemIDSetLookup[id]
                        end
                    end
                end
            end
        end
    end
end

function CategoryManager:GetSetGearLookup()
    BuildSetGearLookup(false)
    return _setGearLookup
end

function CategoryManager:InvalidateSetLookup()
    _setLookupReady = false
end

local function EnsureSetGearLookup()
    if not _setLookupReady then
        BuildSetGearLookup(false)
    end
end

function CategoryManager:GetSlotSetID(bag, slot, itemID, isReadOnly)
    if not isReadOnly and bag ~= nil and slot ~= nil then
        local setID = _setGearLookup[bag * 1000 + slot]
        if setID then return setID end
    end
    if itemID then
        return _itemIDSetLookup[itemID]
    end
    return nil
end

local _classifySpecial
local _claCounts = {}
local _offIdx = {}       -- category index -> true while that category is turned off
local _offBatch = false -- ClassifyAll already filled _offIdx for the items it sorts
-- Within one ClassifyAll the categories and their on/off state are fixed, so items of the same
-- type or ID land in the same category: the answers are kept for the rest of that pass.
local _typeMemo = {} -- ["class:sub:slot"] = category index or false
local _idMemo = {}   -- [itemID] = category index or false
local _ruleCats = {} -- indices of the turned-on custom categories with a search rule, in order

function CategoryManager:CanDisableCategory(cat)
    if not cat then return false end
    return not (cat.isCatchAll or cat.isPinned or cat.isReagentBag or cat.isSpecialBag)
end

function CategoryManager:IsCategoryOff(cat, dc)
    if not dc or not cat then return false end
    return (dc[cat._defaultName] and self:CanDisableCategory(cat)) and true or false
end

function CategoryManager:FirstOnMember(groupName, dc)
    local cats = self:GetCategories()
    for i = 1, #cats do
        local c = cats[i]
        if c.groupName == groupName and not self:IsCategoryOff(c, dc) then
            return i, c
        end
    end
end

-- Gear worn lately, so a second set (tank, healer, damage) carried in the bags is never junked or sold, even
-- when it is not saved as an equipment set. Kept per character and per equipment slot: the newest few pieces, so
-- swapping between three sets keeps all of them, while outgrown gear drops out after a few upgrades.
local WORN_PER_SLOT = 3
local LAST_EQUIP_SLOT = 18 -- 19 is the tabard

function CategoryManager:RecordWornGear()
    local db = ns.db
    if not (db and GetInventoryItemID) then return end
    local worn = db.wornGear or {}
    db.wornGear = worn
    for slot = 1, LAST_EQUIP_SLOT do
        local id = GetInventoryItemID("player", slot)
        if id and not IsSecret(id) then
            local list = worn[slot] or {}
            worn[slot] = list
            for i = #list, 1, -1 do
                if list[i] == id then table.remove(list, i) end
            end
            table.insert(list, 1, id)
            list[WORN_PER_SLOT + 1] = nil
        end
    end
end

function CategoryManager:IsWornGear(itemID)
    local worn = ns.db and ns.db.wornGear
    if not worn then return false end
    for _, list in pairs(worn) do
        for _, id in ipairs(list) do
            if id == itemID then return true end
        end
    end
    return false
end

-- True when the game says the item in a bag slot starts a quest (a quest-starting item is never trash).
local function SlotStartsQuest(bag, slot)
    if not (bag and slot and C_Container and C_Container.GetContainerItemQuestInfo) then return false end
    local q = C_Container.GetContainerItemQuestInfo(bag, slot)
    if not q or IsSecret(q.questID) or IsSecret(q.isActive) then return q ~= nil end
    return q.questID ~= nil
end

-- True when the game marks a live container slot as a quest item or quest starter (fail closed on secret fields).
local function SlotIsQuest(bag, slot)
    if not (bag and slot and C_Container and C_Container.GetContainerItemQuestInfo) then return false end
    local q = C_Container.GetContainerItemQuestInfo(bag, slot)
    if not q then return false end
    if IsSecret(q.isQuestItem) or IsSecret(q.questID) then return true end
    return q.isQuestItem == true or q.questID ~= nil
end

local _pendingJunkItems = {}
local _failedJunkItems = {}
local _onPendingJunk

function CategoryManager:SetPendingJunkCallback(cb)
    _onPendingJunk = cb
end

function CategoryManager:HasPendingJunkItems()
    return next(_pendingJunkItems) ~= nil
end

function CategoryManager:ConsumePendingJunkItem(itemID, success)
    if not itemID or not _pendingJunkItems[itemID] then return false end
    _pendingJunkItems[itemID] = nil
    if success == false then
        _failedJunkItems[itemID] = true
        return false
    end
    return true
end

local function QueuePendingJunkItem(itemID)
    if not itemID or _failedJunkItems[itemID] or _pendingJunkItems[itemID] then return end
    _pendingJunkItems[itemID] = true
    if C_Item and C_Item.RequestLoadItemDataByID then
        pcall(C_Item.RequestLoadItemDataByID, itemID)
    end
    if _onPendingJunk then _onPendingJunk() end
end

local function IsBattlePetItem(itemID, itemLink, classID)
    if classID == IC_BATTLEPET or itemID == 82800 then return true end
    return type(itemLink) == "string" and not IsSecret(itemLink)
        and itemLink:find("|Hbattlepet:", 1, true) ~= nil
end

local function HasUseSpell(itemID, itemLink)
    local getSpell = C_Item and C_Item.GetItemSpell
    if not getSpell then return false end
    local query = (type(itemLink) == "string" and not IsSecret(itemLink) and itemLink) or itemID
    if not query or IsSecret(query) then return false end
    local ok, spellName = pcall(getSpell, query)
    if not ok then return false end
    if IsSecret(spellName) then return true end
    return spellName ~= nil and spellName ~= ""
end

local function MatchesUniqueTag(text, tag)
    if type(tag) ~= "string" or tag == "" then return false end
    if text == tag then return true end
    return text:find(tag .. " (", 1, true) == 1 or text:find(tag .. ":", 1, true) == 1
end

local function IsUniqueLine(text)
    if type(text) ~= "string" or IsSecret(text) then return false end
    if MatchesUniqueTag(text, _G.ITEM_UNIQUE) or MatchesUniqueTag(text, _G.ITEM_UNIQUE_EQUIPPABLE) then
        return true
    end
    local low = text:lower()
    return MatchesUniqueTag(low, "unique") or MatchesUniqueTag(low, "unique-equipped")
end

local function IsUniqueItem(bag, slot, itemLink)
    local data = ns.Data
    if not (data and data.GetTooltipLines) then return false end
    local lines = data.GetTooltipLines(bag, slot, itemLink)
    if not lines then return false end
    local limit = math.min(#lines, 10)
    -- Line 1 is the item name, never the Unique tag.
    for i = 2, limit do
        if IsUniqueLine(lines[i]) then return true end
    end
    return false
end

-- Trinkets, items with an active "Use:" spell, and Unique / Unique-Equipped items are never auto-junked
-- or auto-sold by price rules, keeping quest rewards and utility items safe.
function CategoryManager:IsSpecialUtilityGear(itemID, itemLink, bag, slot)
    if not itemID or IsSecret(itemID) then return false end
    if HasUseSpell(itemID, itemLink) then return true end
    if IsUniqueItem(bag, slot, itemLink) then return true end
    return false
end

-- White (Common) items are junk only for standard weapons, standard armor, and Miscellaneous > Junk;
-- consumables, trade goods, reagents, recipes, containers, profession tools, shirts, tabards, totems,
-- fishing poles, and Misc Other/Reagents/Pets/Holiday/Mounts stay out of Junk.
local function IsWhiteJunkClass(classID, subClassID, equipSlot)
    if classID == IC_WEAPON then
        -- Thrown weapons are ammunition: the spare stacks in the bags are needed.
        return subClassID ~= WEAPON_SUB_GENERIC and subClassID ~= WEAPON_SUB_FISHINGPOLE
            and subClassID ~= WEAPON_SUB_THROWN
    elseif classID == IC_ARMOR then
        if WHITE_ARMOR_EXCLUDED_SLOTS[equipSlot] then return false end
        if subClassID == ARMOR_SUB_COSMETIC or subClassID == ARMOR_SUB_TOTEM
            or subClassID == ARMOR_SUB_LIBRAM or subClassID == ARMOR_SUB_IDOL
            or subClassID == ARMOR_SUB_SIGIL or subClassID == ARMOR_SUB_RELIC then
            return false
        end
        return true
    elseif classID == IC_MISC then
        return subClassID == MISC_SUB_JUNK
    end
    return false
end

local function IsExcludedSlotOrProtected(itemID, itemLink, bag, slot)
    -- Several tools are white or green weapons (Skinning Knife is a dagger) and would pass as spare gear.
    if PROFESSION_TOOL_IDS[itemID] then return true end
    if bag ~= nil and bag >= 0 and bag <= 5 then
        if bag == 5 and FifthSlotFamily and (FifthSlotFamily() or 0) ~= 0 then return true end
        local sp = SpecialBags and SpecialBags()
        if sp and sp[bag] then return true end
    end
    if ns.Data and ns.Data.IsItemPinned and ns.Data.IsItemPinned(itemLink, itemID) then
        return true
    end
    if CategoryManager:IsWornGear(itemID) then return true end
    EnsureSetGearLookup()
    if _itemIDSetLookup[itemID] then return true end
    if bag ~= nil and slot ~= nil then
        if _setGearLookup[bag * 1000 + slot] then return true end
        if C_Container and C_Container.GetContainerItemEquipmentSetInfo then
            local inSet = C_Container.GetContainerItemEquipmentSetInfo(bag, slot)
            if IsSecret(inSet) or inSet then return true end
        end
    end
    if SlotIsQuest(bag, slot) then return true end
    local companions = ns.Companions
    if companions and companions.QuestState and companions.QuestState(itemID) ~= nil then
        return true
    end
    return false
end

-- The same protections the white junk rules use (special and reagent bags, pins, worn gear, equipment sets,
-- quest items),
-- shared with the price-based gear selling in GearSell.lua.
function CategoryManager:IsProtectedFromSale(itemID, itemLink, bag, slot)
    return IsExcludedSlotOrProtected(itemID, itemLink, bag, slot)
end

-- Ordinary weapons and armor (no shirts, tabards, bags, cosmetics, relics, fishing poles or profession tools).
function CategoryManager:IsPlainGear(classID, subClassID, equipSlot)
    return (classID == IC_WEAPON or classID == IC_ARMOR) and IsWhiteJunkClass(classID, subClassID, equipSlot)
end

-- The category key the player gave an item by hand, or nil.
function CategoryManager:GetAssignment(itemID)
    local assignments = DB().itemAssignments
    return assignments and assignments[itemID] or nil
end

-- Pawn or GearQuest Forever calls this weapon or armor piece an upgrade, so it is never junk, whatever its
-- quality. Without such a yes it follows the junk rules; when Pawn has no answer yet the windows redraw shortly,
-- so a late yes still takes the piece out of Junk.
local function IsGearUpgrade(itemLink, classID)
    if classID ~= IC_WEAPON and classID ~= IC_ARMOR then return false end
    local upgrades = ns.Upgrades
    if not (upgrades and upgrades.IsSureUpgrade) then return false end
    local sure, pending = upgrades.IsSureUpgrade(itemLink)
    if pending then upgrades.RefreshSoon() end
    return sure
end

local function IsAutoQualityJunk(itemLink, itemID, bag, slot, slotQuality, classID, subClassID, equipSlot)
    if not itemID or IsSecret(itemID) then return false end
    if not classID and GetItemInfoInstantFn then
        local queryInst = (type(itemLink) == "string" and not IsSecret(itemLink) and itemLink) or itemID
        local _, _, _, eq, _, cid, scid = GetItemInfoInstantFn(queryInst)
        if not cid and queryInst ~= itemID then
            _, _, _, eq, _, cid, scid = GetItemInfoInstantFn(itemID)
        end
        equipSlot, classID, subClassID = eq, cid, scid
    end
    if classID == IC_QUEST or IsBattlePetItem(itemID, itemLink, classID) then return false end
    if equipSlot == "INVTYPE_TRINKET" then return false end
    if IsExcludedSlotOrProtected(itemID, itemLink, bag, slot) then return false end
    if HasUseSpell(itemID, itemLink) then return false end

    local itemQuality, sellPrice
    local query = (type(itemLink) == "string" and not IsSecret(itemLink) and itemLink) or itemID
    if C_Item and C_Item.GetItemInfo and query then
        local _, _, iq, _, _, _, _, _, _, _, sp = C_Item.GetItemInfo(query)
        if iq ~= nil and not IsSecret(iq) then itemQuality = iq end
        if sp ~= nil and not IsSecret(sp) then sellPrice = sp end
    end

    -- Fail closed: take the higher of container quality and item quality, never junk if unknown.
    local q = (not IsSecret(slotQuality) and type(slotQuality) == "number") and slotQuality or nil
    if itemQuality ~= nil and (q == nil or itemQuality > q) then
        q = itemQuality
    end
    if q == nil then
        QueuePendingJunkItem(itemID)
        return false
    end
    if q == 0 then
        if IsUniqueItem(bag, slot, itemLink) then return false end
        return not IsGearUpgrade(itemLink, classID)
    end
    if q ~= 1 then return false end

    if itemQuality == nil or sellPrice == nil then
        QueuePendingJunkItem(itemID)
        return false
    end
    if type(sellPrice) ~= "number" or sellPrice <= 0 then return false end

    if bag ~= nil and slot ~= nil and C_Container and C_Container.GetContainerItemInfo then
        local info = C_Container.GetContainerItemInfo(bag, slot)
        if info then
            if IsSecret(info.hasNoValue) or IsSecret(info.hasLoot)
                or info.hasNoValue or info.hasLoot then
                return false
            end
        end
    end

    if CLASS_REAGENT_SET[itemID] or FOREVER_CAMP_IDS[itemID]
        or SHAMAN_TOTEM_COLORS[itemID] or ITEM_TYPE_OVERRIDES[itemID] then
        return false
    end

    if not IsWhiteJunkClass(classID, subClassID, equipSlot) then return false end
    if IsUniqueItem(bag, slot, itemLink) then return false end

    if bag ~= nil and slot ~= nil and C_Container and C_Container.GetContainerItemPurchaseInfo then
        local purchase = C_Container.GetContainerItemPurchaseInfo(bag, slot, false)
        if purchase then
            if IsSecret(purchase.refundSeconds) then return false end
            if type(purchase.refundSeconds) == "number" and purchase.refundSeconds > 0 then return false end
        end
    end

    return not IsGearUpgrade(itemLink, classID)
end

-- With Quest Tracker Pro: a quest item no quest needs any more (its clean-up window would offer it, e.g. a leftover
-- after a quest) counts as trash. `bag` and `slot`, when known, add the game's own "starts a quest" check.
function CategoryManager:IsObsoleteQuestItem(itemID, bag, slot)
    local companions = ns.Companions
    return itemID ~= nil and companions ~= nil
        and companions.IsObsolete(itemID) == true and not SlotStartsQuest(bag, slot)
end

function CategoryManager:IsJunk(itemID, quality, bag, slot, itemLink)
    if not itemID or IsSecret(itemID) then return false end
    local assignments = DB().itemAssignments
    local assigned = assignments and assignments[itemID]
    if assigned == JUNK_KEY then return true end
    if assigned then return false end
    if self:IsObsoleteQuestItem(itemID, bag, slot) then return true end
    return IsAutoQualityJunk(itemLink, itemID, bag, slot, quality)
end

-- Sold without asking: what the player marked as junk by hand, and items gray by both the slot and the item data.
function CategoryManager:IsSureJunk(itemID, quality, itemLink)
    if not itemID or IsSecret(itemID) then return false end
    local assignments = DB().itemAssignments
    if assignments and assignments[itemID] == JUNK_KEY then return true end
    if IsSecret(quality) or quality ~= 0 or not (C_Item and C_Item.GetItemInfo) then return false end
    local query = (type(itemLink) == "string" and not IsSecret(itemLink) and itemLink) or itemID
    local _, _, itemQuality = C_Item.GetItemInfo(query)
    return not IsSecret(itemQuality) and itemQuality == 0
end

-- Index of the first category with `key`, or nil.
local function IndexOfKey(cats, key)
    for i, cat in ipairs(cats) do
        if cat._defaultName == key then return i end
    end
end

-- Index of the first enabled category with the given flag (isCatchAll, isReagentBag, ...).
local function FirstOnWith(cats, flag)
    for i, cat in ipairs(cats) do
        if cat[flag] and not _offIdx[i] then return i end
    end
end

local function ListHas(list, value)
    if not list or value == nil then return false end
    for _, v in ipairs(list) do
        if v == value then return true end
    end
    return false
end

-- Item class / slot rules of one category. `relaxed` is the fallback pass for items whose
-- narrower category is off: exclusions no longer apply and foldTypes count as own types.
local function TypeMatches(cat, classID, subClassID, equipSlot, relaxed)
    local match = ListHas(cat.types, classID) or ListHas(cat.equipSlots, equipSlot)
        or (relaxed and ListHas(cat.foldTypes, classID))
    if not match then return false end
    if cat.subClasses and not (subClassID ~= nil and cat.subClasses[subClassID] == true) then return false end
    if relaxed then return true end
    if cat.excludeSubClasses and subClassID ~= nil and cat.excludeSubClasses[subClassID] then return false end
    return not ListHas(cat.excludeEquipSlots, equipSlot)
end

local function TypeCategoryIndex(cats, classID, subClassID, equipSlot, relaxed)
    for i, cat in ipairs(cats) do
        if not _offIdx[i] and cat.types and #cat.types > 0 and not cat.isSetGear
            and TypeMatches(cat, classID, subClassID, equipSlot, relaxed) then
            return i
        end
    end
end

-- Category for an item picked by item ID; an item of a turned-off category goes to its foldInto.
local function ItemIDCategoryIndex(cats, itemID)
    for i, cat in ipairs(cats) do
        if cat.itemIDs and cat.itemIDs[itemID] then
            if not _offIdx[i] then return i end
            local fold = cat.foldInto and IndexOfKey(cats, cat.foldInto)
            if fold and not _offIdx[fold] then return fold end
        end
    end
end

local function QuestCategoryIndex(cats)
    for i, cat in ipairs(cats) do
        if not _offIdx[i] and ListHas(cat.types, IC_QUEST) then return i end
    end
    return nil
end

-- Marks the turned-off categories, so classification passes over them.
local function FillOffIndex(manager, cats)
    wipe(_offIdx)
    local dc = DB().disabledCategories
    if not dc then return end
    for i, cat in ipairs(cats) do
        if manager:IsCategoryOff(cat, dc) then _offIdx[i] = true end
    end
end

-- Fills `list` with the indices of the turned-on custom categories that have a search rule.
local function FillRuleCats(list, cats)
    for i, cat in ipairs(cats) do
        if cat.isUserCreated and cat.rule and cat.rule ~= "" and not _offIdx[i] then
            list[#list + 1] = i
        end
    end
    return list
end

-- With Quest Tracker Pro: an item a quest in the log needs belongs with the quest items, whatever its item class.
local function NeededByQuestLog(itemID)
    local companions = ns.Companions
    return companions ~= nil and companions.QuestState(itemID) == "needed"
end

local function ResolveItemIDAndClass(data)
    if not data then return nil, nil, nil end
    local info = data.info
    local itemID = (info and info.itemID) or (data.itemLink and ns.ItemIDFromString(data.itemLink))
    if itemID and IsSecret(itemID) then itemID = nil end
    local classID = data._sortClassID
    local subClassID = data._sortSubClassID
    if (not classID or classID == 99 or subClassID == nil) and GetItemInfoInstantFn then
        local query = itemID or (not IsSecret(data.itemLink) and data.itemLink) or nil
        if query then
            local _, _, _, _, _, cid, scid = GetItemInfoInstantFn(query)
            classID, subClassID = cid, scid
        end
    end
    return itemID, classID, subClassID
end

function CategoryManager:GetTotemBorderColor(data)
    local itemID, classID, subClassID = ResolveItemIDAndClass(data)
    if not data then return nil end
    if itemID and SHAMAN_TOTEM_COLORS[itemID] then
        local c = SHAMAN_TOTEM_COLORS[itemID]
        return c[1], c[2], c[3]
    end
    if classID == IC_ARMOR and subClassID == ARMOR_SUB_TOTEM then
        return RELIC_TOTEM_COLOR[1], RELIC_TOTEM_COLOR[2], RELIC_TOTEM_COLOR[3]
    end
    return nil
end

function CategoryManager:IsMaterial(data)
    if not data then return false end
    local itemID, classID = ResolveItemIDAndClass(data)
    if itemID and ITEM_TYPE_OVERRIDES[itemID] then
        local ov = ITEM_TYPE_OVERRIDES[itemID]
        return ov == IC_TRADESKILL or ov == IC_REAGENT
    end
    if data._isReagent == true then return true end
    return classID == IC_TRADESKILL or classID == IC_REAGENT
end

function CategoryManager:IsClassReagent(itemID)
    return itemID ~= nil and CLASS_REAGENT_SET[itemID] == true
end

function CategoryManager:ClassifyItem(itemLink, itemID, bag, slot, quality, separateReagentBag, skipQuestContainerQuery, itemData)
    if not itemLink then return nil end
    local cats = self:GetCategories()
    if not _offBatch then FillOffIndex(self, cats) end
    local assignments = DB().itemAssignments

    -- Class reagents keep their own section even after they move into the reagent bag,
    -- unless the player assigned the item somewhere else.
    if itemID and CLASS_REAGENT_SET[itemID] and not (assignments and assignments[itemID]) then
        local ci = IndexOfKey(cats, "Class Reagents")
        if ci and not _offIdx[ci] then return ci end
    end

    if bag == 5 and (separateReagentBag or (FifthSlotFamily() or 0) ~= 0) then
        local ri = FirstOnWith(cats, "isReagentBag")
        if ri then return ri end
    end
    if _classifySpecial and bag and _classifySpecial[bag] then
        local si = FirstOnWith(cats, "isSpecialBag")
        if si then return si end
    end

    -- An assignment to a turned-off category waits; the item is sorted as if unassigned.
    local assignedKey = itemID and assignments and assignments[itemID]
    if assignedKey then
        if itemData then itemData._isJunk = (assignedKey == JUNK_KEY) end
        local ai = IndexOfKey(cats, assignedKey)
        if ai and not _offIdx[ai] then return ai end
    end

    if itemID and self._hasItemIDCats then
        local ii
        if _offBatch then
            ii = _idMemo[itemID]
            if ii == nil then
                ii = ItemIDCategoryIndex(cats, itemID) or false
                _idMemo[itemID] = ii
            end
        else
            ii = ItemIDCategoryIndex(cats, itemID)
        end
        if ii then return ii end
    end

    if itemID and self._junkCatIdx and self:IsObsoleteQuestItem(itemID, bag, slot) then
        if itemData then itemData._isJunk = true end
        return self._junkCatIdx
    end

    if itemID and NeededByQuestLog(itemID) then
        local qi = QuestCategoryIndex(cats)
        if qi then return qi end
    end

    if itemData and ns.Search and ns.Search.Matches then
        local ruleCats = _offBatch and _ruleCats or FillRuleCats({}, cats)
        for _, i in ipairs(ruleCats) do
            local cat = cats[i]
            if ns.Search.Matches(itemData, cat.rule, cat.name, { isReadOnly = skipQuestContainerQuery == true }) then
                return i
            end
        end
    end

    if itemID and ITEM_TYPE_OVERRIDES[itemID] then
        local oi = TypeCategoryIndex(cats, ITEM_TYPE_OVERRIDES[itemID], nil, nil, true)
        if oi then return oi end
    end

    if not skipQuestContainerQuery and bag and slot and C_Container and C_Container.GetContainerItemQuestInfo then
        local qinfo = C_Container.GetContainerItemQuestInfo(bag, slot)
        if qinfo and not IsSecret(qinfo.isQuestItem) and (qinfo.isQuestItem or (qinfo.questID and not IsSecret(qinfo.questID))) then
            local qi = QuestCategoryIndex(cats)
            if qi then return qi end
        end
    end

    local equipSlot, classID, subClassID
    if GetItemInfoInstantFn then
        local _
        _, _, _, equipSlot, _, classID, subClassID = GetItemInfoInstantFn(itemLink)
        if not classID and itemID then
            _, _, _, equipSlot, _, classID, subClassID = GetItemInfoInstantFn(itemID)
        end
    end

    if classID == IC_QUEST then
        local qi = QuestCategoryIndex(cats)
        if qi then return qi end
    end

    if self._junkCatIdx then
        local liveBag = skipQuestContainerQuery and nil or bag
        local liveSlot = skipQuestContainerQuery and nil or slot
        local isAutoJunk = IsAutoQualityJunk(itemLink, itemID, liveBag, liveSlot, quality, classID, subClassID, equipSlot)
        if itemData and itemData._isJunk == nil then itemData._isJunk = isAutoJunk end
        if isAutoJunk then
            return self._junkCatIdx
        end
    end

    if classID and bag and slot and (classID == IC_ARMOR or classID == IC_WEAPON) then
        local setID = _setGearLookup[bag * 1000 + slot]
        if setID then
            for i, cat in ipairs(cats) do
                if cat.isSetGear and not _offIdx[i] then return i end
            end
        end
    end

    -- First the categories' own rules; then, for items whose narrower category is off,
    -- the broader category that would otherwise hold them.
    local ti
    if classID then
        local key = _offBatch and (classID .. ":" .. tostring(subClassID) .. ":" .. tostring(equipSlot))
        if key then ti = _typeMemo[key] end
        if ti == nil then
            ti = TypeCategoryIndex(cats, classID, subClassID, equipSlot, false)
                or TypeCategoryIndex(cats, classID, subClassID, equipSlot, true) or false
            if key then _typeMemo[key] = ti end
        end
    end
    if ti then return ti end

    return FirstOnWith(cats, "isCatchAll") or #cats
end

function CategoryManager:ClassifyAll(items, separateReagentBag, skipQuestContainerQuery)
    local includeBank = skipQuestContainerQuery == true
        or (ns.BankWindow ~= nil and ns.BankWindow.IsOpen ~= nil and ns.BankWindow.IsOpen() == true)
    BuildSetGearLookup(includeBank)
    _classifySpecial = SpecialBags()
    local cats = self:GetCategories()
    FillOffIndex(self, cats)
    wipe(_claCounts)
    for i = 1, #cats do _claCounts[i] = 0 end
    self._junkCatIdx = FirstOnWith(cats, "isJunk")

    wipe(_typeMemo)
    wipe(_idMemo)
    wipe(_ruleCats)
    wipe(_pendingJunkItems)
    FillRuleCats(_ruleCats, cats)
    _offBatch = true
    local total = 0
    for _, data in ipairs(items) do
        if data.info and data.itemLink then
            local idx = self:ClassifyItem(data.itemLink, data.info.itemID,
                data.bag, data.slot, data.info.quality, separateReagentBag, skipQuestContainerQuery, data)
            data.categoryIndex = idx
            if idx then _claCounts[idx] = (_claCounts[idx] or 0) + 1 end
            total = total + 1
        end
    end
    _offBatch = false
    return _claCounts, total
end

function CategoryManager:GroupDisplayName(groupName)
    local key = groupName and DEFAULT_GROUP_LOC[groupName]
    if key then return L(key) end
    return groupName
end

function CategoryManager:IsGroupNameCustom(groupName)
    local cats = self:GetCategories()
    for _, cat in ipairs(cats) do
        if cat.groupName == groupName and (cat.groupNameCustom or cat.defaultGroupName == groupName) then
            return true
        end
    end
    return false
end

function CategoryManager:SetGroupNameCustom(groupName, isCustom)
    local cats = self:GetCategories()
    for _, cat in ipairs(cats) do
        if cat.groupName == groupName then
            cat.groupNameCustom = isCustom or nil
        end
    end
    self:SaveState()
end

function CategoryManager:RenameGroup(oldName, newName)
    if type(newName) ~= "string" then return end
    newName = newName:match("^%s*(.-)%s*$")
    if newName == "" then return end
    local cats = self:GetCategories()
    for _, cat in ipairs(cats) do
        if cat.groupName == oldName then
            cat.groupName = newName
            cat.groupNameCustom = true
        end
    end
    self:SaveState()
end

function CategoryManager:RegenerateGroupName(groupName)
    local cats = self:GetCategories()
    local names = {}
    for _, cat in ipairs(cats) do
        if cat.groupName == groupName then names[#names + 1] = cat.name end
    end
    local newName
    if #names == 2 then
        newName = names[1] .. " & " .. names[2]
    elseif #names >= 3 then
        local last = names[#names]
        newName = table.concat(names, ", ", 1, #names - 1) .. ", & " .. last
    else
        return
    end
    if newName ~= groupName then
        local cats2 = self:GetCategories()
        for _, cat in ipairs(cats2) do
            if cat.groupName == groupName then
                cat.groupName = newName
                cat.groupNameCustom = nil
            end
        end
        self:SaveState()
    end
end

function CategoryManager:RenameCategory(index, newName)
    local cats = self:GetCategories()
    if not cats[index] or not newName or newName == "" then return false end
    local oldGroup = cats[index].groupName
    local regen = oldGroup and not self:IsGroupNameCustom(oldGroup)
    cats[index].name = newName
    if regen then self:RegenerateGroupName(oldGroup) end
    self:SaveState()
    return true
end

function CategoryManager:ReorderCategory(fromIndex, toIndex)
    local cats = self:GetCategories()
    if not cats[fromIndex] then return end
    if cats[fromIndex].isJunk or cats[fromIndex].noMove then return end
    local last = #cats
    if cats[last] and cats[last].isJunk and toIndex > last then toIndex = last end
    if fromIndex == toIndex or toIndex < 1 or toIndex > last + 1 then return end
    local entry = table.remove(cats, fromIndex)
    local insertAt = toIndex
    if fromIndex < toIndex then insertAt = toIndex - 1 end
    table.insert(cats, insertAt, entry)
    self:SaveState()
end

function CategoryManager:GroupCategories(indices, groupName)
    local cats = self:GetCategories()
    if not indices or #indices < 2 then return end
    if not groupName then
        local names = {}
        for _, idx in ipairs(indices) do
            if cats[idx] then names[#names + 1] = cats[idx].name end
        end
        if #names == 2 then
            groupName = names[1] .. " & " .. names[2]
        elseif #names >= 3 then
            local last = names[#names]
            names[#names] = nil
            groupName = table.concat(names, ", ") .. ", & " .. last
        else
            groupName = "Group"
        end
    end
    for _, idx in ipairs(indices) do
        if cats[idx] then
            cats[idx].groupName = groupName
            cats[idx].groupNameCustom = nil
        end
    end
    self:SaveState()
    return groupName
end

function CategoryManager:AddToGroup(catIndex, groupName)
    local cats = self:GetCategories()
    if type(groupName) == "string" then groupName = groupName:match("^%s*(.-)%s*$") end
    if not cats[catIndex] or type(groupName) ~= "string" or groupName == "" then return end
    local custom = self:IsGroupNameCustom(groupName)
    cats[catIndex].groupName = groupName
    cats[catIndex].groupNameCustom = custom or nil
    if not custom then self:RegenerateGroupName(groupName) end
    self:SaveState()
end

function CategoryManager:UngroupCategory(catIndex)
    local cats = self:GetCategories()
    if not cats[catIndex] or not cats[catIndex].groupName then return end
    local oldGroup = cats[catIndex].groupName
    local wasCustom = self:IsGroupNameCustom(oldGroup)
    cats[catIndex].groupName = nil
    cats[catIndex].groupNameCustom = nil
    local remaining = {}
    for i, cat in ipairs(cats) do
        if cat.groupName == oldGroup then remaining[#remaining + 1] = i end
    end
    if #remaining == 1 then
        cats[remaining[1]].groupName = nil
        cats[remaining[1]].groupNameCustom = nil
    elseif #remaining >= 2 and not wasCustom then
        self:RegenerateGroupName(oldGroup)
    end
    self:SaveState()
end

function CategoryManager:DisbandGroup(groupName)
    local cats = self:GetCategories()
    for _, cat in ipairs(cats) do
        if cat.groupName == groupName then
            cat.groupName = nil
            cat.groupNameCustom = nil
        end
    end
    self:SaveState()
end

function CategoryManager:GetGroupNames()
    local cats = self:GetCategories()
    local seen, groups = {}, {}
    for _, cat in ipairs(cats) do
        if cat.groupName and not seen[cat.groupName] then
            seen[cat.groupName] = true
            groups[#groups + 1] = cat.groupName
        end
    end
    return groups
end

function CategoryManager:GetGroupMembers(groupName)
    local cats = self:GetCategories()
    local members = {}
    for i, cat in ipairs(cats) do
        if cat.groupName == groupName then members[#members + 1] = i end
    end
    return members
end

function CategoryManager:AddCustomCategory(name, icon)
    if type(name) == "string" then name = name:match("^%s*(.-)%s*$") end
    if not name or name == "" or not ns.accountDB then return nil end
    if not ns.accountDB.userCategories then ns.accountDB.userCategories = {} end
    local maxN = 0
    for _, uc in ipairs(ns.accountDB.userCategories) do
        local n = tonumber(uc.key:match("Custom_(%d+)"))
        if n and n > maxN then maxN = n end
    end
    local key = "Custom_" .. (maxN + 1)
    icon = icon or 134400
    ns.accountDB.userCategories[#ns.accountDB.userCategories + 1] = { key = key, name = name, icon = icon }

    local cats = self:GetCategories()
    local catchIdx = #cats + 1
    for i, c in ipairs(cats) do
        if c.isCatchAll then catchIdx = i; break end
    end
    table.insert(cats, catchIdx, {
        _defaultName = key,
        name = name,
        types = {},
        icon = icon,
        isUserCreated = true,
    })
    self:SaveState()
    return catchIdx
end

function CategoryManager:RemoveCustomCategory(catIndex)
    local cats = self:GetCategories()
    local cat = cats[catIndex]
    if not cat or not cat.isUserCreated then return false end
    local key = cat._defaultName

    local acct = DB()
    if acct.itemAssignments then
        for itemID, aKey in pairs(acct.itemAssignments) do
            if aKey == key then acct.itemAssignments[itemID] = nil end
        end
    end
    if acct.junkPrev then
        for itemID, pKey in pairs(acct.junkPrev) do
            if pKey == key then acct.junkPrev[itemID] = nil end
        end
    end
    if acct.disabledCategories then acct.disabledCategories[key] = nil end
    if acct.hiddenInAllItems then acct.hiddenInAllItems[key] = nil end
    table.remove(cats, catIndex)
    self:SaveState()
    return true
end

function CategoryManager:DisableDefaultCategory(catIndex, disabled)
    local cat = self:GetCategories()[catIndex]
    if not cat or cat.isUserCreated or not self:CanDisableCategory(cat) then return false end
    return self:SetCategoryEnabled(cat._defaultName, not disabled)
end

-- The built-in categories the player can turn on and off, in default order: { key, label, defaultOn }.
function CategoryManager:GetToggleableCategories()
    local list = {}
    for _, def in ipairs(DEFAULT_CATEGORIES) do
        if self:CanDisableCategory(def) then
            list[#list + 1] = { key = def.key, label = L(def.loc), defaultOn = not def.offByDefault }
        end
    end
    return list
end

function CategoryManager:IsCategoryEnabled(key)
    local dc = DB().disabledCategories
    return not (dc and dc[key])
end

function CategoryManager:SetCategoryEnabled(key, enabled)
    if not ns.accountDB then return false end
    if not ns.accountDB.disabledCategories then ns.accountDB.disabledCategories = {} end
    ns.accountDB.disabledCategories[key] = (not enabled) or nil
    return true
end

function CategoryManager:SetCustomCategoryRule(index, rule)
    local cat = self:GetCategories()[index]
    if not cat or not cat.isUserCreated then return false end
    if type(rule) == "string" then
        rule = rule:gsub("^%s+", ""):gsub("%s+$", "")
    end
    cat.rule = (type(rule) == "string" and rule ~= "") and rule or nil
    self:SaveState()
    return true
end

function CategoryManager:SetCategoryIcon(index, icon)
    local cat = self:GetCategories()[index]
    if not cat then return false end
    if type(icon) == "string" and tonumber(icon) then icon = tonumber(icon) end
    if icon ~= nil and type(icon) ~= "number" and type(icon) ~= "string" then return false end
    cat.icon = icon or cat.builtinIcon or 134400
    self:SaveState()
    return true
end

-- Item assignment + Junk Marker memory (restores previous category on unmark)
local function SetJunkPrev(itemID, key)
    local acct = ns.accountDB
    if not acct then return end
    if key then
        if not acct.junkPrev then acct.junkPrev = {} end
        acct.junkPrev[itemID] = key
    elseif acct.junkPrev then
        acct.junkPrev[itemID] = nil
    end
end

function CategoryManager:AssignItem(itemID, categoryKey)
    if not itemID then return end
    if categoryKey == nil then return self:UnassignItem(itemID) end
    if not ns.accountDB then return end
    if not ns.accountDB.itemAssignments then ns.accountDB.itemAssignments = {} end
    local assignments = ns.accountDB.itemAssignments
    local current = assignments[itemID]
    if categoryKey == JUNK_KEY then
        if current ~= JUNK_KEY then SetJunkPrev(itemID, current) end
    elseif current == JUNK_KEY then
        SetJunkPrev(itemID, nil)
    end
    assignments[itemID] = categoryKey
end

function CategoryManager:UnassignItem(itemID)
    if not itemID then return end
    local acct = ns.accountDB
    local assignments = acct and acct.itemAssignments
    if not assignments then return end
    local back
    if assignments[itemID] == JUNK_KEY and acct.junkPrev then
        back = acct.junkPrev[itemID]
        if back then
            local found = false
            for _, cat in ipairs(self:GetCategories()) do
                if cat._defaultName == back then found = true; break end
            end
            if not found then back = nil end
        end
    end
    SetJunkPrev(itemID, nil)
    assignments[itemID] = back
end

function CategoryManager:ToggleJunk(itemID)
    if not itemID then return end
    local assignments = DB().itemAssignments
    if assignments and assignments[itemID] == JUNK_KEY then
        self:UnassignItem(itemID)
    else
        self:AssignItem(itemID, JUNK_KEY)
    end
end

function CategoryManager:CanAssignToCategory(catIndex)
    local cat = self:GetCategories()[catIndex]
    if not cat then return false end
    if cat.isPinned or cat.isRecent or cat.isReagentBag or cat.isSpecialBag then
        return false
    end
    return true
end

ns.CategoryManager = CategoryManager
