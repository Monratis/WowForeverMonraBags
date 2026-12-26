local Wow = require("wow")

-- Scenario 40: guild bank tab buying / editing / money input, selection mode in combat, and the bank windows
-- never covering the bag window.
local c = Wow.new({ inGuild = true, money = 1000000 })
-- Monra - Libraries' question boxes: here they go to the StaticPopup stand-in of the scenario
do
    local e = c.env
    e.MonraPopup = { Dialogs = {}, Show = function(...) return e.StaticPopup_Show(...) end }
end
c.load(".")
local ns, env = c.ns, c.env

-- A confirmed popup says so.
env.StaticPopup_Show = function(key) env.MonraPopup.Dialogs[key].OnAccept() end
local confirmed
ns.ShowConfirmPopup({ message = "?", onConfirm = function(value) confirmed = value end })
assert(confirmed == true, "Accept must reach onConfirm as true")

-- Selection mode ends when a fight starts and cannot be entered during one.
ns.Select.EnterJunkMarkMode()
assert(ns.Select.GetMode() == "junk")
c.fire("PLAYER_REGEN_DISABLED")
assert(ns.Select.GetMode() == "none", "combat must close the selection overlay")
c.inCombat = true
ns.Select.EnterPinSelectMode()
assert(ns.Select.GetMode() == "none", "no selection overlay in combat")
c.inCombat = false

-- The game's window geometry: rects follow the anchor set last, in the frame's own units.
local SCREEN_W, SCREEN_H = 1366, 768
env.UIParent.GetWidth = function() return SCREEN_W end
env.UIParent.GetHeight = function() return SCREEN_H end
local function Window(width, height, left, top)
    local f = env.CreateFrame("Frame", nil, env.UIParent)
    f:SetSize(width, height)
    function f:SetPoint(point, _, relativePoint, x, y)
        assert(point == "TOPLEFT" and relativePoint == "BOTTOMLEFT", "unexpected anchor")
        self._left, self._top = x, y
    end
    f._left, f._top = left, top
    f:Show()
    return f
end
local function Rect(f)
    local k = f:GetScale()
    return f:GetLeft() * k, f:GetRight() * k, f:GetTop() * k, f:GetBottom() * k
end
local function Apart(a, b)
    local al, ar, at, ab = Rect(a)
    local bl, br, bt, bb = Rect(b)
    return ar <= bl or al >= br or at <= bb or ab >= bt
end
local function OnScreen(f)
    local l, r, t, b = Rect(f)
    return l >= -1 and r <= SCREEN_W + 1 and t <= SCREEN_H + 1 and b >= -1
end

local realBag = ns.BagWindow.GetFrame
local function Check(bagW, bankW, bagLeft, bankLeft, what)
    local bag = Window(bagW, 520, bagLeft, 600)
    local bank = Window(bankW, 500, bankLeft, 600)
    ns.BagWindow.GetFrame = function() return bag end
    ns.KeepClearOfBag(bank)
    assert(Apart(bag, bank), what .. ": windows overlap")
    assert(OnScreen(bag) and OnScreen(bank), what .. ": window off screen")
    ns.BagWindow.GetFrame = realBag
    return bag, bank
end

local bag = Check(500, 600, 800, 500, "room beside the bags")
assert(bag:GetLeft() == 800, "the bags stay put when the bank fits beside them")
bag = Check(600, 600, 390, 300, "bags in the middle")
assert(bag:GetLeft() ~= 390, "the bags must step aside")
local _, bank = Check(900, 800, 300, 200, "too wide for the screen")
assert(bank:GetScale() < 1, "both windows shrink when they cannot fit at full size")

print("40 ok")
