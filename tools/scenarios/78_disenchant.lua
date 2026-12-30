-- Disenchanting: the button runs only on a release whose press began on the item it is still aimed at, and it never
-- uses the item by itself.
local items = { [1] = { itemID = 10, quality = 2, hyperlink = "a" }, [2] = { itemID = 11, quality = 3, hyperlink = "b" } }
local made, targeting, pinned = {}, false, false
local function button(name)
    local b = { attrs = {}, scripts = {}, name = name }
    function b:RegisterForClicks() end
    function b:SetAttribute(k, v) self.attrs[k] = v end
    function b:SetScript(k, v) self.scripts[k] = v end
    function b:HookScript() end
    function b:GetName() return self.name end
    function b:SetSize() end
    function b:SetPoint() end
    function b:RegisterEvent() end
    return b
end
local ns = { L = function(k) return k end, IsSecret = function() return false end,
    IsItemPinned = function() return pinned end }
local env = setmetatable({
    CreateFrame = function(_, name) local b = button(name) made[name or "watch"] = b return b end,
    C_SpellBook = { IsSpellKnown = function() return true end },
    C_Container = { GetContainerItemInfo = function(_, slot) return items[slot] end },
    C_Item = { GetItemInfoInstant = function() return 1, "", "", "INVTYPE_HEAD", 0, 4 end },
    InCombatLockdown = function() return false end,
    SpellIsTargeting = function() return targeting end,
    UIParent = {},
}, { __index = _G })
assert(loadfile("src/Disenchant.lua", "t", env))("MonraUIBags", ns)
local D = ns.Disenchant

assert(D.Quick(0, 1) and not D.Quick(0, 2), "one press only for green")
pinned = true
assert(not D.Quick(0, 1), "a pinned item takes the menu")
pinned = false

assert(D.PadButton(0, 1) == "MonraBagDisenchantPad")
local b = made.MonraBagDisenchantPad
assert(b.attrs["*type1"] == "spell" and b.attrs["target-slot"] == 1 and not b.attrs["*macrotext1"])
local function click() b.scripts.PreClick(b, "LeftButton", false) return b.attrs["*type1"] end
local function press() b.scripts.PreClick(b, "LeftButton", true) end

assert(click() == nil, "a release without its press does nothing")
D.PadButton(0, 1) press()
assert(click() == "spell", "press and release on one item")
press() D.PadButton(0, 2)
assert(click() == nil, "the aim moved between press and release")
D.PadButton(0, 1) press() items[1] = { itemID = 12, quality = 2, hyperlink = "c" }
assert(click() == nil, "another item took the slot")
D.PadButton(0, 1) press() targeting = true
assert(click() == nil, "another spell waits for an item")
print("disenchant: ok")
