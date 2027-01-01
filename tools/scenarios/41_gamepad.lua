local Wow = require("wow")

-- Scenario 41: with a controller this window stands in for the game's bags: the D-pad and the item buttons are
-- bound to it, a merchant keeps the pad until RT, and a fight gives every button back.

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
-- pin mode: A and X mark the item instead of picking it up or using it, and B ends the mode
ns.Pad.Check()
local standing = ns.Pad.Focused()
local pinBag, pinSlot = standing:GetParent():GetID(), standing:GetID()
local pinID = env.C_Container.GetContainerItemID(pinBag, pinSlot)
ns.Select.EnterPinSelectMode()
ns.Pad.Check()
assert(Keys().PAD1 == "CLICK MonraBagPadMark:LeftButton" and Keys().PAD3 == Keys().PAD1, "A and X mark")
assert(Keys().PAD2 == "CLICK MonraBagPadCancel:LeftButton", "B ends the mode")
Press("MonraBagPadMark")
assert(ns.IsItemPinned(nil, pinID), "the first press pins")
ns.Pad.Check()
-- the item moved to the pinned strip: mark it there (the simulator lays nothing out to walk to it)
for _, frame in ipairs(c.frames) do
    if (frame:GetName() or ""):find("^MonraBagItemBtn%d") and frame:GetID() == pinSlot
        and frame:GetParent():GetID() == pinBag then ns.Select.ApplyToButton(frame) end
    if not ns.IsItemPinned(nil, pinID) then break end
end
assert(not ns.IsItemPinned(nil, pinID), "the second press unpins")
Press("MonraBagPadCancel")
ns.Pad.Check()
assert(not ns.Select.IsActive() and Keys().PAD1 ~= "CLICK MonraBagPadMark:LeftButton", "the mode is over")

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
-- a ground-target item uses its macro in open bags, but X stays a normal right-click beside a merchant
local prevUI = env.MonraUI
env.MonraUI = { UI = { GroundItems = { Command = function(id)
    if id == 211527 then return "/use [@player] item:211527" end
end } } }
local gFocus = ns.Pad.Focused()
local gBag, gSlot = gFocus:GetParent():GetID(), gFocus:GetID()
local gOld = env.C_Container.GetContainerItemID(gBag, gSlot)
c.setItem(gBag, gSlot, 211527, { name = "Cozy Sleeping Bag" })
ns.Pad.Check()
assert(Keys().PAD3 == "CLICK " .. gFocus:GetName() .. ":RightButton", "beside a merchant, X stays a right-click to sell")
merchant:Hide()
ns.Pad.Check()
assert(Keys().PAD3 == "CLICK MonraBagPadUse:LeftButton", "in open bags, X places a ground item in one press")
assert(env.MonraBagPadUse:GetAttribute("macrotext") == "/use [@player] item:211527", "its macro targets the player")
c.setItem(gBag, gSlot, gOld)
env.MonraUI = prevUI
ns.Pad.Check()

-- a fight: every button goes back to the game, and the window returns after it
local function Fight()
    c.fire("PLAYER_REGEN_DISABLED")
    c.inCombat = true
    ns.Pad.Check()
    assert(not ns.Pad.IsActive() and not ns.BagWindow.IsShown() and next(c.bindings) == nil, "nothing is ours in a fight")
    c.inCombat = false
    c.fire("PLAYER_REGEN_ENABLED")
end
env.MonraBagPadMenu:GetScript("OnClick")(env.MonraBagPadMenu, "LeftButton", false)
Fight()
assert(ns.BagWindow.IsShown() and Keys().PADDRIGHT, "back over the game's bags")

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

-- opened on its own, it comes back after a fight too
ns.BagWindow.Toggle()
Fight()
assert(ns.Pad.IsActive() and ns.BagWindow.IsShown(), "the window opened alone is back")
