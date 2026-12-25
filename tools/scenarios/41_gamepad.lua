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
c.env.Enum.InputDeviceInterfaceType = { Mkb = 0, Gamepad = 1 }
c.env.C_InputInterfaceStyle = { GetCurrentStyle = function() return 1 end }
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

-- Y lists what else can be done; A runs it, and destroying asks twice
local function Press(name) env[name]:GetScript("OnClick")(env[name], "LeftButton", false) end
-- (places were given after it opened: a repaint of the highlight finds the first item)
ns.Pad.Move("RIGHT")
for _ = 1, 40 do
    if ns.Pad.Focused() and (ns.Pad.Focused():GetName() or ""):find("^MonraBagItemBtn%d") then break end
    ns.Pad.Move("DOWN")
end
ns.Pad.Check()
assert(Keys().PAD4 == "CLICK MonraBagPadMenu:LeftButton", "Y opens the actions")
assert(Keys().PADLSHOULDER and Keys().PADRSHOULDER and Keys().PADBACK, "LB, RB and View are ours")
Press("MonraBagPadMenu")
assert(Keys().PAD1 == "CLICK MonraBagPadConfirm:LeftButton", "A picks in the list")
assert(Keys().PAD2 == "CLICK MonraBagPadCancel:LeftButton", "B leaves the list")
Press("MonraBagPadCancel")
assert(ns.BagWindow.IsShown() and Keys().PAD2 == "OPENALLBAGS", "back to the bags")
-- destroy is the last entry, and one press is not enough
local destroyed = 0
local realDelete, realPickup, realHas = env.DeleteCursorItem, env.C_Container.PickupContainerItem, env.CursorHasItem
local holding = false
env.DeleteCursorItem = function() destroyed, holding = destroyed + 1, false end
env.C_Container.PickupContainerItem = function(bag, slot) holding = env.C_Container.GetContainerItemID(bag, slot) end
env.CursorHasItem = function() return holding and true or false end
local realInfo = env.GetCursorInfo
env.GetCursorInfo = function()
    if holding then return "item", holding end
end
Press("MonraBagPadMenu")
ns.Pad.Move("UP")
Press("MonraBagPadConfirm")
assert(destroyed == 0, "the first press only asks")
Press("MonraBagPadConfirm")
assert(destroyed == 1, "the second press destroys")
-- the bags change while the list is open: what lies in the slot now is not what the list was opened for
local held = ns.Pad.Focused()
local bag, slot = held:GetParent():GetID(), held:GetID()
local old = env.C_Container.GetContainerItemID(bag, slot)
local another = old == 9301 and 9302 or 9301
Press("MonraBagPadMenu")
ns.Pad.Move("UP")
Press("MonraBagPadConfirm")
c.setItem(bag, slot, another)
Press("MonraBagPadConfirm")
assert(destroyed == 1, "another item in the slot is never destroyed")
c.setItem(bag, slot, old)
env.DeleteCursorItem, env.C_Container.PickupContainerItem, env.CursorHasItem = realDelete, realPickup, realHas
env.GetCursorInfo = realInfo
Press("MonraBagPadNext")
Press("MonraBagPadPrevious")

-- the game's action bar screen takes every button, and gives them back when it closes
local bars = env.CreateFrame("Frame", "GamepadActionBarEditFrame", env.UIParent)
bars:Show()
ns.Pad.Check()
assert(not Keys().PAD1 and not Keys().PADDRIGHT, "the pad is the action bar screen's")
bars:Hide()
ns.Pad.Check()
assert(Keys().PAD1 and Keys().PADDRIGHT, "and ours again")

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
assert(env.MonraBagPadFight, "the secure header is made out of a fight, ahead of time")
env.MonraBagPadMenu:GetScript("OnClick")(env.MonraBagPadMenu, "LeftButton", false)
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

-- Opened on its own (/eb, "Open bags"): the pad drives it without the game's bags, and B closes it.
ns.BagWindow.Hide()
bags:Hide()
ns.Pad.Check()
assert(not ns.Pad.IsActive() and not ns.BagWindow.IsShown(), "closed before opening it alone")
ns.BagWindow.Toggle()
assert(ns.Pad.IsActive() and ns.BagWindow.IsShown(), "the pad drives a window opened alone")
assert(Keys().PADDRIGHT and Keys().PAD2 ~= "OPENALLBAGS", "B closes it rather than opening the game's bags")
env.MonraBagPadCancel:GetScript("OnClick")(env.MonraBagPadCancel)
assert(not ns.Pad.IsActive() and not ns.BagWindow.IsShown(), "B closed it")
assert(not Keys().PADDRIGHT, "the pad is given back")
