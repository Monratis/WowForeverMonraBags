local Wow = require("wow")

local c = Wow.new({
    bankTabCount = 3,
    items = {
        [50001] = { itemID = 50001, name = "Bismuth Ore", quality = 2, classID = 7, subClassID = 7, sellPrice = 200 },
        [50002] = { itemID = 50002, name = "Bank Relic Sword", quality = 4, ilvl = 610, classID = 2, subClassID = 7, equipLoc = "INVTYPE_WEAPON", sellPrice = 5000 },
    },
})

c.load(".")
local ns = c.ns
local Offline = ns.Offline
local OfflineView = ns.OfflineView
local BankWindow = ns.BankWindow

-- Put items into CharacterBankTab_1 (101) and CharacterBankTab_2 (102)
c.setItem(101, 1, 50001, { stackCount = 50 })
c.setItem(102, 4, 50002)

-- Open Bank at NPC
c.atBank = true
c.fire("BANKFRAME_OPENED")
assert(BankWindow.IsOpen() == true, "BankWindow should be open")
assert(c.env.BankFrame:GetParent() ~= c.env.UIParent, "Blizzard BankFrame should be reparented offscreen without Hide()")

-- Snapshot should be captured automatically
local snap = Offline.GetSnapshot()
assert(snap ~= nil, "Bank Snapshot should be captured on bank open")
assert(snap.usedSlots == 2 and snap.totalSlots == 84, "Expected 2 / 84 bank slots")
assert(Offline.GetBankItemCount(50001) == 50, "Bismuth Ore count should be 50")
assert(Offline.GetBankItemCount(50002) == 1, "Bank Relic Sword count should be 1")

-- Add more ore while bank is open -> PLAYERBANKSLOTS_CHANGED updates live & snapshot
c.setItem(101, 2, 50001, { stackCount = 25 })
c.fire("PLAYERBANKSLOTS_CHANGED")
c.advance(0) -- bank events are settled once per frame
assert(Offline.GetBankItemCount(50001) == 75, "Updated Bismuth Ore count should be 75")

-- Close bank
c.atBank = false
c.fire("BANKFRAME_CLOSED")
assert(BankWindow.IsOpen() == false)
assert(c.env.BankFrame:GetParent() == c.env.UIParent, "Blizzard BankFrame restored cleanly on close")

-- Bank data still persisted in single-character snapshot when bags are empty!
c.containers[101] = nil
c.containers[102] = nil
assert(Offline.GetBankItemCount(50001) == 75, "Snapshot must survive outside bank!")

-- Tooltip hook injects "In Bank: 75"
local lines = c.tooltipFor(50001)
local foundBankTip = false
for _, ln in ipairs(lines) do
    if ln.leftText and ln.leftText:find("75", 1, true) then foundBankTip = true end
end
assert(foundBankTip, "Item tooltip should display In Bank count from snapshot")

-- Toggle offline Bank Snapshot view via /mbs bank
c.slash("bank")
assert(OfflineView.IsShown() == true, "/mbs bank should open OfflineView when not at bank")
c.slash("bank")
assert(OfflineView.IsShown() == false, "/mbs bank toggles OfflineView closed")
