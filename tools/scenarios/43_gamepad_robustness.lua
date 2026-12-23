local Wow = require("wow")

-- Scenario 43: controller edge cases that once went wrong: a held D-pad that kept repeating after the pad moved
-- away, an actions pop-up left open when a fight began, and secure frames made inside a fight.

local ITEMS = {}
for i = 1, 4 do
    ITEMS[9400 + i] = { itemID = 9400 + i, name = "Ware " .. i, quality = 2, classID = 0, sellPrice = 10 }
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
for slot = 1, 4 do c.setItem(0, slot, 9400 + slot) end

local bags = env.CreateFrame("Frame", "ContainerFrameCombinedBags", env.UIParent)
bags:Hide()
bags:Show()
ns.Pad.Check()
assert(ns.Pad.IsActive(), "the window stands in for the game's bags")
assert(env.MonraBagPadFight, "the secure fight header is made when the window opens, not in the fight")

-- the simulator does not lay anchors out: give the item buttons their places in a row
local placed = 0
for _, frame in ipairs(c.frames) do
    if (frame:GetName() or ""):find("^MonraBagItemBtn%d") then
        placed = placed + 1
        frame._x, frame._y, frame._w, frame._h = placed * 40, 100, 37, 37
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
assert(#items >= 3, "enough item buttons to walk along")
for i, widget in ipairs(items) do widget._x, widget._y = i * 40, 100 end

local function Click(name, down)
    env[name]:GetScript("OnClick")(env[name], "LeftButton", down)
end

local function Owner()
    for _, f in ipairs(c.frames) do
        if f._events and f._events.PLAYER_REGEN_DISABLED and f._scripts.OnUpdate then return f end
    end
end
local owner = assert(Owner(), "the pad's own frame is found")

local function Tick(seconds)
    owner._scripts.OnUpdate(owner, seconds)
end

-- stand on the first item
ns.Pad.Move("RIGHT")
for _ = 1, 40 do
    if ns.Pad.Focused() and (ns.Pad.Focused():GetName() or ""):find("^MonraBagItemBtn%d") then break end
    ns.Pad.Move("DOWN")
end
-- walk to the left end of the row, so there is room to go right
Tick(0.2)
for _ = 1, 200 do
    if ns.Pad.Focused() == items[1] then break end
    ns.Pad.Move("LEFT")
end
local start = ns.Pad.Focused()
assert(start == items[1], "the first item of the row is stood on, not " .. tostring(start and start:GetName()))

-- a held D-pad repeats...
Click("MonraBagPadRIGHT", true)
local afterPress = ns.Pad.Focused()
assert(afterPress ~= start, "the press moves one step")
Tick(0.5)
local whileHeld = ns.Pad.Focused()
assert(whileHeld ~= afterPress or whileHeld == items[#items], "a held press repeats")

-- ...but not once the pad belongs to another screen, whose release we never see
local bars = env.CreateFrame("Frame", "GamepadActionBarEditFrame", env.UIParent)
bars:Show()
Tick(0.2)
local frozen = ns.Pad.Focused()
for _ = 1, 10 do Tick(0.5) end
assert(ns.Pad.Focused() == frozen, "no repeat on its own while the action bar screen has the pad")
bars:Hide()
Tick(0.2)

-- same for a window beside the bags taking the pad
Click("MonraBagPadLEFT", true)
local merchant = env.CreateFrame("Frame", "MerchantFrame", env.UIParent)
merchant:Show()
Tick(0.2)
local parked = ns.Pad.Focused()
for _ = 1, 10 do Tick(0.5) end
assert(ns.Pad.Focused() == parked, "no repeat on its own while the merchant has the pad")
Click("MonraBagPadLEFT", false)
merchant:Hide()
Tick(0.2)

-- an actions pop-up open when a fight starts must not stay behind
local function PopUp()
    for _, f in ipairs(c.frames) do
        if f.rows then return f end
    end
end
local menu = assert(PopUp(), "the actions pop-up is found")
-- (only buttons that hold something have actions: walk to one)
for _ = 1, 200 do
    Click("MonraBagPadMenu", false)
    if menu:IsShown() then break end
    ns.Pad.Move("RIGHT")
end
assert(menu:IsShown(), "Y opens the actions")
local realCreate = env.CreateFrame
env.CreateFrame = function(kind, name, parent, template, ...)
    assert(not (c.inCombat and template and template:find("Secure")), "no secure frame is made in a fight")
    return realCreate(kind, name, parent, template, ...)
end
c.inCombat = true
c.fire("PLAYER_REGEN_DISABLED")
assert(not menu:IsShown(), "the pop-up closes when the fight starts")
assert(c.bindings[env.MonraBagPadFight] and c.bindings[env.MonraBagPadFight].PADDRIGHT, "the header holds the D-pad")
assert(c.bindings[owner] == nil, "nothing of ours is left bound")

c.inCombat = false
c.fire("PLAYER_REGEN_ENABLED")
env.CreateFrame = realCreate
assert(c.bindings[env.MonraBagPadFight] == nil, "the header lets go after the fight")
assert(c.bindings[owner] and c.bindings[owner].PADDRIGHT, "the pad is ours again")
assert(not menu:IsShown(), "the pop-up stays shut")
