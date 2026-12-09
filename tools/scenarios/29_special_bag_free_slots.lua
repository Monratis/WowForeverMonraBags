local Wow = require("wow")

-- Scenario 29: an ammo bag with many free slots must not flood the All Items grid with
-- empty plates, the section header counts what is drawn, and Sort keeps the ammo visible.
local ITEMS = {
    [70001] = { itemID = 70001, name = "Hearthstone", quality = 1, classID = 15, subClassID = 0, family = 0 },
    [2512]  = { itemID = 2512, name = "Rough Arrow", quality = 1, classID = 6, subClassID = 2, family = 2, maxStack = 200 },
}

local function Setup()
    local c = Wow.new({
        bagCap = { [0] = 16, [1] = 30, [2] = 0, [3] = 0, [4] = 0, [5] = 0 },
        bagFamily = { [0] = 0, [1] = 2, [2] = 0, [3] = 0, [4] = 0, [5] = 0 },
        bagNames = { [0] = "Backpack", [1] = "Ammo Pouch" },
        items = ITEMS,
    })
    c.load(".")
    local ns = c.ns
    local shown = 0
    local acquire = ns.Slots.AcquireEmptySlot
    ns.Slots.AcquireEmptySlot = function(...)
        shown = shown + 1
        return acquire(...)
    end
    return c, ns, function() local n = shown; shown = 0; return n end
end

local function HeaderTexts(c)
    local texts = {}
    for _, f in ipairs(c.frames) do
        if f._label and f:IsShown() and f._label.GetText then texts[#texts + 1] = f._label:GetText() end
    end
    return texts
end

local function HasHeader(c, prefix)
    for _, t in ipairs(HeaderTexts(c)) do
        if t and t:find(prefix, 1, true) then return t end
    end
end

-- 1. Free slots of the ammo bag are not drawn as plates; they are counted in the header.
do
    local c, ns, plates = Setup()
    c.setItem(0, 1, 70001)
    c.setItem(1, 1, 2512, { stackCount = 100 })
    c.setItem(1, 2, 2512, { stackCount = 100 })
    ns.BagWindow.Show()
    plates()
    ns.BagWindow.Refresh()
    local n = plates()
    assert(n == 15, "only the 15 free backpack slots get plates, got " .. n)
    local hdr = HasHeader(c, "Special Bags")
    assert(hdr, "Special Bags section expected")
    assert(hdr:find("28", 1, true), "header must show the 28 free ammo slots: " .. hdr)
end

-- 2. Sort keeps the ammo stack in the bag grid, packing to the top or the bottom.
for _, toBottom in ipairs({ false, true }) do
    local c, ns, plates = Setup()
    c.setItem(0, 1, 70001)
    c.setItem(0, 2, 2512, { stackCount = 50 })
    c.setItem(1, 5, 2512, { stackCount = 20 })
    ns.BagWindow.Show()
    ns.db.useClientSorter = true
    ns.db.sortToBottom = toBottom
    ns.BagWindow.Refresh()
    ns.BagWindow.Sort()
    c.advance(5)
    local total = 0
    for bag = 0, 1 do
        for slot = 1, 30 do
            local it = c.containers[bag] and c.containers[bag][slot]
            if it and it.itemID == 2512 then total = total + (it.stackCount or 1) end
        end
    end
    assert(total == 70, "ammo must survive Sort, found " .. total)
    plates()
    ns.BagWindow.Refresh()
    assert(HasHeader(c, "Special Bags"), "ammo section must still be drawn after Sort")
end
