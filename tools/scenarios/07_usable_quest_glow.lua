local Wow = require("wow")

local c = Wow.new({
    items = {
        [3001] = { itemID = 3001, name = "Quest Whistle", quality = 1, classID = 12, useSpell = "Blow Whistle" },
        [3002] = { itemID = 3002, name = "Quest Letter",  quality = 1, classID = 12 },
        [3003] = { itemID = 3003, name = "Healing Potion", quality = 1, classID = 0, useSpell = "Heal" },
    },
})

c.load(".")

c.setItem(0, 1, 3001, { isQuestItem = true })
c.setItem(0, 2, 3002, { isQuestItem = true })
c.setItem(0, 3, 3003)

local ns = c.ns
local Slots = ns.Slots
local parent = c.env.CreateFrame("Frame", nil, c.env.UIParent)
local scan = ns.Data.ScanBags()

local function glowShown(itemID)
    for _, d in ipairs(scan.allItems) do
        if d.info.itemID == itemID then
            local btn = Slots.AcquireItemButton(parent, d.bag, d.slot, 34)
            Slots.UpdateItemSlot(btn, d, {})
            return Slots.Meta(btn).overlay.useGlow:IsShown()
        end
    end
    error("item " .. itemID .. " not found in bags")
end

assert(glowShown(3001) == true, "quest item with a Use effect should glow")
assert(glowShown(3002) == false, "quest item without a Use effect should not glow")
assert(glowShown(3003) == false, "non-quest item should not glow even with a Use effect")

ns.db.usableQuestGlow = false
assert(glowShown(3001) == false, "glow should respect the usableQuestGlow setting")
