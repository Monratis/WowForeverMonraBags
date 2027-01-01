-- Items whose use asks where to put the thing down: a ground circle the pad cannot click. Used from a pad button
-- (or the bags' X) they are cast at the player's feet or at the crosshair instead, so one press places them.
-- The lists are the campsite and explosive items of WoW Forever that ask for a spot (as Controller Forever knows
-- them): feet items take [@player], picked-spot items and bombs take [@cursor].
local F = MonraUI
local UI = F.UI
local Ground = {}
UI.GroundItems = Ground

local FEET, SPOT = {}, {}
local FEET_NAMES, SPOT_NAMES = {}, {}

local function feet(id, ...)
    FEET[id] = true
    for _, name in ipairs({ ... }) do FEET_NAMES[name] = true end
end

local function spot(id, ...)
    SPOT[id] = true
    for _, name in ipairs({ ... }) do SPOT_NAMES[name] = true end
end

-- go down at your feet (or ask for a spot that [@player] fills at your feet)
feet(211527, "cozy sleeping bag")
feet(279979, "camp chair")
feet(279978, "camp tent")
feet(279968, "first aid kit")
feet(279960, "lodestone")
feet(279962, "incense candle")
feet(279967, "fish bowl")
feet(279969, "field guide")
feet(279970, "fermenter")
feet(279972, "faction banner")
feet(279973, "faction banner")
feet(279976, "enchanted lute")
feet(279988, "anvil")
feet(279941, "tanning rack")
feet(279943, "spinning wheel")
feet(279944, "sharpening wheel")
feet(279948, "rock garden")
feet(279949, "repair bot")
feet(279950, "reagent bot")
feet(279956, "mana well")

-- put down where the crosshair points
spot(279981, "basic campfire kit")
spot(279961, "journeyman campfire kit")
spot(279974, "expert campfire kit")
spot(288185, "adventurer's tent")
spot(279938, "trapper's workbench")
spot(279940, "toxin study")
spot(279945, "sewing machine")
spot(279947, "seed hybridizer")
spot(279951, "plague doctor's laboratory")
spot(279952, "molten foundry")
spot(279955, "master forge")
spot(279957, "cookie's feast")
spot(279959, "loom")
spot(279964, "greenhouse")
spot(279965, "fishing rack")
spot(279966, "fishing hut")
spot(279982, "iron oven")
spot(279985, "arcane salvager")
spot(279987, "arcane forge")
spot(279989, "anarchist's workbench")
spot(279990, "alchemy laboratory")

-- bombs and grenades (not the self-centred charges, they have no circle)
spot(4358, "rough dynamite")
spot(4360, "rough copper bomb")
spot(4365, "coarse dynamite")
spot(4370, "large copper bomb")
spot(4374, "small bronze bomb")
spot(4378, "heavy dynamite")
spot(4380, "big bronze bomb")
spot(4390, "iron grenade")
spot(4394, "big iron bomb")
spot(6714, "ez-thro dynamite")
spot(10507, "solid dynamite")
spot(10514, "mithril frag bomb")
spot(10562, "hi-explosive bomb")
spot(10586, "the big one")
spot(15993, "thorium grenade")
spot(16005, "dark iron bomb")
spot(16040, "arcane bomb")
spot(18588, "ez-thro dynamite ii")
spot(18641, "dense dynamite")
spot(23736, "fel iron bomb")
spot(23737, "adamantite grenade")
spot(32413, "frost grenade")
spot(41119, "saronite bomb")

local function nameOf(id)
    local name
    pcall(function()
        if C_Item and C_Item.GetItemNameByID then name = C_Item.GetItemNameByID(id)
        elseif GetItemInfo then name = GetItemInfo(id) end
    end)
    if UI.Secret and UI.Secret(name) then return nil end
    return type(name) == "string" and name ~= "" and name or nil
end

local function textOf(value)
    local s = tostring(value or "")
    return s:match("^%s*(.-)%s*$"):lower()
end

-- "player" (at your feet), "cursor" (at the crosshair) or nil for an ordinary item.
-- `value` is an item ID or a macro item value such as "item:211527" or an item name.
function Ground.Kind(value)
    if value == nil or (UI.Secret and UI.Secret(value)) then return nil end
    local id = tonumber(value) or tonumber(tostring(value or ""):match("item:(%d+)"))
    if id then
        if FEET[id] then return "player" end
        if SPOT[id] then return "cursor" end
    end
    local name = id and nameOf(id)
    local text = textOf(id and name or tostring(value or ""):gsub("^[Ii][Tt][Ee][Mm]:", ""))
    if text == "" then return nil end
    if FEET_NAMES[text] or text:find("sleeping bag", 1, true) then return "player" end
    if SPOT_NAMES[text] or text:find("campfire kit", 1, true) then return "cursor" end
    return nil
end

-- The macro line that uses the item in one press, nil for an ordinary item.
function Ground.Command(value)
    if value == nil or (UI.Secret and UI.Secret(value)) then return nil end
    local mode = Ground.Kind(value)
    if not mode then return nil end
    local id = tonumber(tostring(value or ""):match("item:(%d+)")) or tonumber(value)
    local target = id and ("item:" .. id) or tostring(value):gsub("^[Ii][Tt][Ee][Mm]:", "")
    return "/use [@" .. mode .. "] " .. target
end
