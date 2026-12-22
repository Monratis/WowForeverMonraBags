local Wow = require("wow")

-- Scenario 41: with a controller this window stands in for the game's bags: the D-pad and the item buttons are
-- bound to it, a merchant keeps the pad until RT, and a fight hands the D-pad to the secure header.

local ITEMS = {}
for i = 1, 4 do
    ITEMS[9300 + i] = { itemID = 9300 + i, name = "Ware " .. i, quality = 2, classID = 0, sellPrice = 10 }
end

local c = Wow.new({
    items = ITEMS,
    accountDB = { setupRev = 2 },
    bagCap = { [0] = 16, [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0 },
})
c.env.MonraGamepad = { IsGamepadStyle = function() return true end, CreatePromptBar = function() return nil end }
c.load(".")
local ns, env = c.ns, c.env
for slot = 1, 4 do c.setItem(0, slot, 9300 + slot) end

local bags = env.CreateFrame("Frame", "ContainerFrameCombinedBags", env.UIParent)
bags:Hide()
ns.Pad.Check()
assert(not ns.Pad.IsActive(), "nothing until the game's bags open")

bags:Show()
ns.Pad.Check()
assert(ns.Pad.IsActive() and ns.BagWindow.IsShown(), "our window stands in")
assert(bags:GetAlpha() == 0, "the game's bags are not seen")

local function Keys()
    local keys = {}
    for _, held in pairs(c.bindings) do
        for key, action in pairs(held) do keys[key] = action end
    end
    return keys
end
assert(Keys().PADDRIGHT and Keys().PAD1 and Keys().PAD2 == "OPENALLBAGS", "the pad drives the window")

-- the simulator does not lay anchors out: give the item buttons their places
local placed = 0
for _, frame in ipairs(c.frames) do
    if (frame:GetName() or ""):find("^MonraBagItemBtn%d") then
        placed = placed + 1
        frame._x, frame._y, frame._w, frame._h = placed * 40, 100, 37, 37
        -- (and leaves child frames hidden, which the game does not)
        local parent = frame:GetParent()
        while parent and parent ~= env.UIParent do
            if parent ~= ns.BagWindow.GetFrame() then parent._shown = true end
            parent = parent:GetParent()
        end
    end
end
local items = {}
for _, widget in ipairs(ns.Pad.Candidates()) do
    if (widget:GetName() or ""):find("^MonraBagItemBtn%d") then items[#items + 1] = widget end
end
table.sort(items, function(a, b) return a._x < b._x end)
assert(#items >= 2, "item buttons can be stood on")
for i, widget in ipairs(items) do widget._x, widget._y = i * 40, 100 end
assert(ns.Pad.Neighbour(items[1], "RIGHT", items) == items[2], "right is the next one")
assert(ns.Pad.Neighbour(items[1], "LEFT", items) == nil, "nothing left of the first")

-- beside a merchant: the merchant keeps the pad, RT comes to the bags
local merchant = env.CreateFrame("Frame", "MerchantFrame", env.UIParent)
merchant:Show()
ns.Pad.Check()
assert(ns.BagWindow.IsShown(), "our window stays beside the merchant")
local keys = Keys()
assert(keys.PADRTRIGGER and not keys.PADDRIGHT and not keys.PAD1, "only RT is held while the merchant has the pad")
env.MonraBagPadBack:GetScript("OnClick")(env.MonraBagPadBack, "LeftButton", false)
assert(Keys().PADDRIGHT and Keys().PADLTRIGGER, "RT brings the pad to the bags, LT leads back")
merchant:Hide()
ns.Pad.Check()

-- a fight: bindings move to the secure header, and go again after it
ns.Pad.StartFight()
assert(c.bindings[env.MonraBagPadFight] and c.bindings[env.MonraBagPadFight].PADDRIGHT, "the header holds the D-pad")
c.inCombat = true
ns.Pad.Check()
assert(ns.BagWindow.IsShown(), "the window stays through the fight")
-- B in the fight: nothing of ours may touch bindings then
local clear = env.ClearOverrideBindings
env.ClearOverrideBindings = function() assert(not c.inCombat, "bindings are locked in combat") end
env.MonraBagPadFightClose:GetScript("OnClick")(env.MonraBagPadFightClose, "LeftButton", true)
assert(not ns.Pad.IsActive() and not ns.BagWindow.IsShown(), "B closes ours in a fight")
env.ClearOverrideBindings = clear
-- (the secure snippet and the backpack click, which the simulator does not run)
c.bindings[env.MonraBagPadFight] = nil
bags:Hide()
c.inCombat = false
ns.Pad.Check()
bags:Show()
ns.Pad.Check()
ns.Pad.StartFight()
c.inCombat = false
ns.Pad.EndFight()
assert(c.bindings[env.MonraBagPadFight] == nil and Keys().PADDRIGHT, "back to the usual bindings")

bags:Hide()
ns.Pad.Check()
assert(not ns.Pad.IsActive() and not ns.BagWindow.IsShown() and next(c.bindings) == nil, "closing the bags gives it all back")
