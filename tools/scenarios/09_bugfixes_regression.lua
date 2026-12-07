local Wow = require("wow")

-- Scenario 09: Regression suite for code/API audit bugfixes.
local c = Wow.new({
    now = 1000,
    bankTabCount = 2,
    money = 500,
    guildMoney = 0,
    canGuildRepair = true,
    inGuild = true,
    canMerchantRepair = true,
    repairCost = 2000,
    charDB = {
        bagPos = { point = "TOPLEFT", relativePoint = "BOTTOMLEFT", x = 123, y = 456, corner = false },
        bankGroupByCategory = false,
    },
    items = {
        [50001] = { itemID = 50001, name = "Bismuth Ore", quality = 2, classID = 7, subClassID = 7, sellPrice = 200 },
        [50002] = { itemID = 50002, name = "BoE Helm", quality = 3, ilvl = 600, classID = 4, subClassID = 4, equipLoc = "INVTYPE_HEAD", sellPrice = 1000, bindText = "Binds when equipped" },
    },
})

c.env.SecondsToTime = function(sec)
    return math.floor(sec / 60) .. "m"
end

local lastPopupKey
c.env.StaticPopupDialogs = {}
c.env.StaticPopup_Show = function(key)
    lastPopupKey = key
    local dlg = c.env.StaticPopupDialogs[key]
    assert(type(dlg) == "table" and type(dlg.text) == "string", "StaticPopupDialogs entry must be valid")
    local fakeBox = {
        _text = "",
        _parent = { Hide = function() end },
        SetText = function(self, t) self._text = t end,
        GetText = function(self) return self._text end,
        HighlightText = function() end,
        SetFocus = function() end,
        GetParent = function(self) return self._parent end,
    }
    local fakeDialog = {
        GetEditBox = function() return fakeBox end,
    }
    if dlg.OnShow then dlg.OnShow(fakeDialog) end
    fakeBox:SetText("QA Custom")
    if dlg.OnAccept then dlg.OnAccept(fakeDialog) end
end

c.load(".")
local ns = c.ns

-- 1. Restored window position on login
local bagFrame = ns.BagWindow.GetFrame()
local pt, _, relPt, px, py = bagFrame:GetPoint(1)
assert(pt == "TOPLEFT" and relPt == "BOTTOMLEFT" and px == 123 and py == 456,
    "Expected bagPos to restore on EnsureFrame")

-- 2. RegisterEscapeClose adds frame names (not skipped strings) to UISpecialFrames
c.setItem(101, 1, 50001, { stackCount = 10 })
c.setItem(0, 1, 50002)
c.atBank = true
c.fire("BANKFRAME_OPENED")
ns.OfflineView.Show()
ns.Keyring.Toggle()

local specialSet = {}
for _, name in ipairs(c.env.UISpecialFrames) do specialSet[name] = true end
assert(specialSet["MonraBagFrame"], "MonraBagFrame must be in UISpecialFrames")
assert(specialSet["MonraBankFrame"], "MonraBankFrame must be in UISpecialFrames")
assert(specialSet["MonraBankSnapshotFrame"], "MonraBankSnapshotFrame must be in UISpecialFrames")
assert(specialSet["MonraBagKeyringFrame"], "MonraBagKeyringFrame must be in UISpecialFrames")

-- 3. BankWindow respects bankGroupByCategory = false & keeps Select slots when BagWindow refreshes
local bankFrame = ns.BankWindow.GetFrame()
assert(bankFrame and bankFrame:IsShown())
assert(ns.Select.GetMode() == "none")
ns.Select.EnterPinSelectMode()
ns.BagWindow.Refresh()
-- Bank slot button must still be registered for selection after BagWindow.Refresh()
local bankBtn
for _, f in ipairs(c.frames) do
    if f._name and f._name:find("MonraBagItemBtn") and f._shown and ns.Slots.Meta(f).isBank then
        bankBtn = f
        break
    end
end
assert(bankBtn ~= nil, "Bank item button must remain active")
bankBtn._left, bankBtn._top, bankBtn._w, bankBtn._h = 100, 600, 34, 34
local p = bankBtn._parent
while p do p._shown = true; p = p._parent end
c.env.GetCursorPosition = function() return 110, 590 end
local overlay
for _, f in ipairs(c.frames) do
    if f._name == "MonraBagSelectOverlay" then overlay = f end
end
local wasPinned = ns.Data.IsItemPinned(ns.Slots.Meta(bankBtn).link, 50001)
overlay._scripts.OnClick(overlay, "LeftButton")
assert(ns.Data.IsItemPinned(ns.Slots.Meta(bankBtn).link, 50001) ~= wasPinned,
    "Pin mode click on Bank item must toggle pin even after BagWindow.Refresh()")
ns.Select.ExitMode()
c.env.GetCursorPosition = function() return 500, 500 end

c.atBank = false
c.fire("BANKFRAME_CLOSED")

-- 4. Snapshot age & valid |cffRRGGBB tooltip color + secret value safety
c.advance(300) -- +5m since snapshot at 1000
local age = ns.Offline.FormatSnapshotAge()
assert(age == "Saved 5m ago", "Expected 'Saved 5m ago', got: " .. tostring(age))

local tipLines = c.tooltipFor(50001)
local foundValidHex = false
for _, ln in ipairs(tipLines) do
    if ln.leftText and ln.leftText:find("^|cff%x%x%x%x%x%xIn Bank: 10|r$") then
        foundValidHex = true
    end
end
assert(foundValidHex, "Tooltip In Bank line must start with valid 6-digit |cff hex escape")

c.env.issecretvalue = function(v) return v == "SECRET_ID" end
c.client_secret_ok = pcall(function()
    c._tooltipPostCall(c.env.GameTooltip, { id = "SECRET_ID", hyperlink = "SECRET_ID" })
end)
assert(c.client_secret_ok, "Tooltip post-call must not error on secret values")
c.env.issecretvalue = nil

-- 5. Panel percent sliders & bgOpacity default/get/set consistency
for _, pair in ipairs({
    { var = "MONRABAG_bgOpacity", expected = 95, key = "bgOpacity", stored = 95 },
    { var = "MONRABAG_bagScale", expected = 100, key = "bagScale", stored = 1.0 },
    { var = "MONRABAG_barOpacity", expected = 100, key = "barOpacity", stored = 1.0 },
    { var = "MONRABAG_junkDesaturation", expected = 70, key = "junkDesaturation", stored = 0.70 },
}) do
    local s = c.settingsList[pair.var]
    assert(s, "Missing setting " .. pair.var)
    assert(s.get() == pair.expected, pair.var .. " getter expected " .. pair.expected .. ", got " .. tostring(s.get()))
    assert(s.def == pair.expected, pair.var .. " default expected " .. pair.expected .. ", got " .. tostring(s.def))
    s.set(s.def)
    assert(math.abs(ns.db[pair.key] - pair.stored) < 0.001,
        pair.var .. " reset via set(def) produced wrong stored value: " .. tostring(ns.db[pair.key]))
end

-- 6. GetBindTypeText must not cache false while item tooltip has <= 1 lines
local origGetBagItem = c.env.C_TooltipInfo.GetBagItem
c.env.C_TooltipInfo.GetBagItem = function()
    return { lines = { { leftText = "Retrieving item information..." } } }
end
local uncachedLink = "|cff0070dd|Hitem:50099:0:0:0:0:0:0:0:80:0:0:0:0|h[Uncached]|h|r"
assert(ns.Data.GetBindTypeText(0, 1, uncachedLink, false) == nil)
c.env.C_TooltipInfo.GetBagItem = function()
    return { lines = { { leftText = "Uncached" }, { leftText = "Binds when equipped" } } }
end
assert(ns.Data.GetBindTypeText(0, 1, uncachedLink, false) == "BoE",
    "GetBindTypeText must succeed once tooltip lines finish loading")
c.env.C_TooltipInfo.GetBagItem = origGetBagItem

-- 7. Sidebar ShowInputPopup via "+ Add Category" & RenameGroup custom preservation
local addBtn
for _, f in ipairs(c.frames) do
    if f._scripts and f._scripts.OnClick and f._text == "" then
        -- Find sidebar add category button via its child label text
        for _, cf in ipairs(c.frames) do
            if cf._parent == f and cf._text == "Add Category" then addBtn = f; break end
        end
    end
end
assert(addBtn, "Sidebar Add Category button should exist")
addBtn._scripts.OnClick(addBtn)
assert(lastPopupKey ~= nil, "Clicking Add Category should trigger ShowInputPopup")
local foundCustom = false
for _, cat in ipairs(ns.CategoryManager:GetCategories()) do
    if cat.name == "QA Custom" then foundCustom = true end
end
assert(foundCustom, "Add Category popup OnAccept should create 'QA Custom'")

ns.CategoryManager:RenameGroup("The Armory", "Custom Armory")
local armorIdx
for i, cat in ipairs(ns.CategoryManager:GetCategories()) do
    if cat._defaultName == "Armor" then armorIdx = i; break end
end
ns.CategoryManager:RenameCategory(armorIdx, "Plate Gear")
assert(ns.CategoryManager:GetCategories()[armorIdx].groupName == "Custom Armory",
    "Renamed group name must survive member category rename")

-- 8. Guild bank repair with 0 funds must NOT report repaired
local beforeChat = #c.chatLog
c.atMerchant = true
c.fire("MERCHANT_SHOW")
c.advance(0.5)
assert(c.repairCost == 2000, "Repair cost must remain 2000 when neither guild nor player can afford it")
for i = beforeChat + 1, #c.chatLog do
    assert(not c.chatLog[i]:find("Repaired all items", 1, true),
        "Must not print false guild repair message when guild funds are 0")
end
c.atMerchant = false
c.fire("MERCHANT_CLOSED")

-- 9. Ungroup format arg, holdLayout, pinnedInOneBag, splitSetGear live toggle, autoOpenMerchant=false + OpenAllBags
assert(not ns.L("ungroup", "Armory"):find("%s", 1, true), "L('ungroup', name) must format group name")

ns.db.autoOpenMerchant = false
ns.BagWindow.Hide()
c.atMerchant = true
c.fire("MERCHANT_SHOW")
c.env.OpenAllBags()
assert(not ns.BagWindow.IsShown(), "OpenAllBags hook must not open bags when autoOpenMerchant is false")
c.atMerchant = false
c.fire("MERCHANT_CLOSED")

ns.db.bagScale = 1.25
ns.OfflineView.Show()
assert(math.abs(c.env.MonraBankSnapshotFrame:GetScale() - 1.25) < 0.001, "OfflineView must apply bagScale")
ns.OfflineView.Hide()

ns.db.holdLayout = true
ns.BagWindow.Show()
ns.Data.Hold.Set("bags")
c.setItem(0, 1, nil)
c.fire("BAG_UPDATE_DELAYED")
assert(ns.Data.Hold.events.bags == true, "holdLayout while hovering must defer relayout")
ns.Data.Hold.Release()
ns.BagWindow.Hide()

