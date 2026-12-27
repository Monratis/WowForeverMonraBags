-- A click on a recipe picks it for the right-hand side. A recipe carries its category, so it must not be taken for
-- the category switch of the filter list.
local sim = require("modules")
local widget = sim.widgets()

local module, pages, list
local UI = sim.blank({
    Secret = function() return false end,
    Module = function(_, fn) module = fn end,
    Shopping = { Price = function() end },
    CraftData = false, CraftWhere = false,
    CraftCooldowns = { Every = function() end, Span = tostring },
    CraftTaught = false, CraftNeeds = false,
})
local function made() return widget() end
UI.Kit = {
    GOLD = { 1, 1, 1 }, TEXT = { 1, 1, 1 }, MUTED = { 1, 1, 1 }, GOLD_TEXT = { 1, 1, 1 },
    Text = made, Tex = made, Panel = made, Lines = made, Fade = made, Button = made,
    Color = function() end, Coins = tostring,
    Picked = function() return widget() end,
    List = function(_, opts)
        local l = widget()
        function l:Set(items) self.items = items end
        list = list or { frame = l, click = opts.click }
        return l
    end,
    Window = function(opts)
        pages = pages or opts.pages
        return widget()
    end,
}
local function card() local c = widget() c.Set = function() end return c end
UI.CraftCards = { SkillBar = card, Heading = card, Tiles = card, Profit = card }
UI.CraftLevel = { Pages = function() return {}, {} end }

local env = sim.environment({
    MonraUI = { UI = UI },
    CreateFrame = made,
    ChatFontNormal = {},
    GetTime = function() return 0 end,
    IsModifiedClick = function() return false end,
    wipe = function(t) for k in pairs(t) do t[k] = nil end end,
    C_Item = {
        GetItemNameByID = function() end, GetItemInfo = function() end, GetItemCount = function() return 0 end,
        GetItemIconByID = function() end, GetItemInfoInstant = function() end,
    },
    C_TradeSkillUI = {
        GetBaseProfessionInfo = function() return { professionID = 197, skillLevel = 247 } end,
        GetAllRecipeIDs = function() return { 1, 2 } end,
        GetRecipeInfo = function(id)
            return { name = ({ "Faction Banner", "Mooncloth" })[id], learned = true, numAvailable = 0 }
        end,
        GetRecipeSchematic = function() end,
    },
})
sim.load("modules/MonraUICharacter/CraftWindow.lua", env)
module()

local def, page = pages[1], widget()
page.lists = {}
def.build(page)
def.refresh(page)
local function row(name)
    for _, item in ipairs(list.frame.items) do
        if item.name == name then return item end
    end
end
assert(page.picked == 1, "the first recipe is picked at the start")
list.click(row("Mooncloth"))
assert(page.picked == 2, "the clicked recipe is picked")
assert(next(page.hidden) == nil, "and its category stays shown")
print("PASS craft click")

-- the game reports none craftable while the materials are there: ours counts them
env.C_TradeSkillUI.GetRecipeSchematic = function()
    return { outputItemID = 3, reagentSlotSchematics = { { reagents = { { itemID = 9 } }, quantityRequired = 2 } } }
end
env.C_Item.GetItemCount = function() return 8 end
env.C_TradeSkillUI.GetRecipeInfo = function(id)
    return { name = ({ "Faction Banner", "Mooncloth" })[id], learned = true, numAvailable = 0 }
end
def.refresh(page)
assert(page.most == 4, "eight of a material, two a craft")
print("PASS craft count")

-- a tool the recipe asks for is named, with a way to get it
UI.CraftNeeds = { [1] = { 1, 5956 }, [2] = { 883 } }
UI.CraftToolVendors = { [5956] = { 1 } }
env.C_Item.GetItemCount = function() return 0 end
env.C_Item.GetItemNameByID = function() return "Blacksmith Hammer" end
page.picked = 1
def.refresh(page)
local rows = page.places.items
assert(rows[1].words == "Needs Blacksmith Hammer: buy it from a vendor" and rows[1].go, rows[1].words)
assert(rows[2].words:find("^Needs Anvil") and rows[2].go, rows[2].words)
print("PASS craft needs")
