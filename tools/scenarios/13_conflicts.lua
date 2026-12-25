-- Conflict handling (contract protocol 1): automatic hand-over between our own addons, a choice for external
-- addons in the shared "Who does what" window (libs/MonraConflictCenter.lua), the GetHandledConflicts() API,
-- /eb conflicts and the one login chat line.
local Wow = require("wow")

local ITEMS = {
    [10001] = { itemID = 10001, name = "Ruined Pelt", quality = 0, classID = 15, subClassID = 0, sellPrice = 1500 },
}

-- A client with stand-ins for the other addons: loaded = folder names, globals = their saved settings or APIs.
-- Runs past the center's login question (PLAYER_LOGIN + 6 s).
local function NewClient(opts)
    local c = Wow.new({ money = 10000, items = ITEMS, loadedAddOns = opts.loaded, charDB = opts.charDB,
        accountDB = opts.accountDB or { setupRev = 3 } })
    for k, v in pairs(opts.globals or {}) do c.env[k] = v end
    c.inCombat = opts.inCombat == true
    c.load(".")
    c.advance(7)
    return c, c.ns, c.env.MonraConflictCenter
end

local function SellsAtVendor(c)
    c.setItem(0, 1, 10001)
    c.atMerchant = true
    c.fire("MERCHANT_SHOW")
    c.advance(0.5)
    c.atMerchant = false
    c.fire("MERCHANT_CLOSED")
    return c.env.C_Container.GetContainerItemInfo(0, 1) == nil
end

local function Find(list, feature, off)
    for _, e in ipairs(list) do
        if e.feature == feature and e.off == off then return e end
    end
end

local function RowById(rows, id)
    for _, r in ipairs(rows) do
        if r.id == id then return r end
    end
end

local function ChatCount(c, text)
    local n = 0
    for _, line in ipairs(c.chatLog) do
        if line:find(text, 1, true) then n = n + 1 end
    end
    return n
end

local function WindowShown(center)
    return center.frame ~= nil and center.frame:IsShown()
end

-- The shown row widget of the window whose feature label (and, for an automatic row, the addon doing it) match.
local function WindowRow(center, label, addon)
    for key, w in pairs(center.frame.pool) do
        if key:sub(1, 1) == "r" and w:IsShown() and w.label:GetText() == label
            and (addon == nil or (w.owner:IsShown() and w.owner:GetText() == addon)) then
            return w
        end
    end
end

local function ShownHeaders(center)
    local out = {}
    for key, w in pairs(center.frame.pool) do
        if key:sub(1, 1) == "h" and w:IsShown() then out[w.text:GetText()] = true end
    end
    return out
end

-- Alone: protocol published, our provider registered, nothing handled, nothing asked, our features run.
do
    local c, ns, center = NewClient({})
    local api = c.env.MonraBagSystemAPI
    assert(api.conflictProtocol == 1, "conflictProtocol = 1 is published")
    assert(type(api.GetHandledConflicts) == "function", "GetHandledConflicts is published")
    local a, b = api.GetHandledConflicts(), api.GetHandledConflicts()
    assert(type(a) == "table" and #a == 0 and a ~= b, "a new empty array when there is no conflict")
    assert(type(center) == "table" and center.minor >= 5, "the shared window is loaded")
    local folders = {}
    for i, p in ipairs(center.providers) do folders[i] = p.folder end
    assert(table.concat(folders, " ") == "MonraUIBags ~Detected ~Modules", "ours and the window's own")
    local p = center.providers[1]
    assert(p.folder == "MonraUIBags" and p.title == "Monra UI Bags" and p.command == "/eb conflicts",
        "provider names")
    assert(#p.Rows() == 0, "no rows alone")
    assert(not WindowShown(center), "the window does not open without a question")
    assert(ChatCount(c, "/eb conflicts") == 0, "no chat line alone")
    assert(SellsAtVendor(c), "auto-sell runs alone")
    assert(ns.Conflicts.Yields("bags.window") == false)
    c.slash("conflicts")
    assert(WindowShown(center), "/eb conflicts opens the window")
    assert(center.frame.empty:IsShown() and center.frame.empty:GetText():find("No conflicts", 1, true),
        "the window says nothing is done twice")
end

-- Siblings: Quest Tracker Pro and Who Won That step aside by the owner list, with no question and one chat line.
local siblingCharDB
do
    local c, ns, center = NewClient({ loaded = { QuestTrackerPro = true, WhoWonThat = true } })
    local api = c.env.MonraBagSystemAPI
    local list = api.GetHandledConflicts()
    local sell = Find(list, "vendor.autoSell", "QuestTrackerPro")
    assert(sell and sell.owner == "MonraUIBags" and sell.auto == true and type(sell.note) == "string",
        "auto-sell: QTP's copy is off, ours runs")
    local repair = Find(list, "vendor.autoRepair", "QuestTrackerPro")
    assert(repair and repair.owner == "MonraUIBags" and repair.auto == true, "auto-repair entry")
    local tip = Find(list, "tooltip.bankCount", "WhoWonThat")
    assert(tip and tip.owner == "MonraUIBags" and tip.auto == true, "bank count tooltip entry")

    local rows = ns.Conflicts.CenterRows()
    assert(#rows == 3, "three automatic rows")
    local row = RowById(rows, "vendor.autoSell>QuestTrackerPro")
    assert(row and row.auto == true and row.label == "Auto-sell junk" and row.us == nil and row.choice == nil,
        "automatic row: localized label, no choice")
    assert(row.note == "Monra - Quest Buddy steps aside, Monra UI Bags does it.", "automatic row note")

    assert(not WindowShown(center), "siblings are never asked about")
    assert(ChatCount(c, "/eb conflicts") == 1, "one chat line for all new sibling conflicts")
    local line = c.chatLog[#c.chatLog]
    assert(line:find("Who does what", 1, true) and line:find("Auto-sell junk: Monra - Quest Buddy steps aside", 1, true)
        and line:find("Bank count in item tooltips: Monra - Who Won That steps aside", 1, true), "the line holds every new note")
    assert(#ns.Conflicts.NewNotes() == 0, "notes are told only once")
    assert(type(ns.db.conflictSignature) == "string" and ns.db.conflictSignature ~= "", "signature stored")

    -- yield off: our option off means QTP does it again, so the entry goes away
    ns.db.autoSellJunk = false
    assert(Find(api.GetHandledConflicts(), "vendor.autoSell", "QuestTrackerPro") == nil, "no entry with our option off")
    ns.db.autoSellJunk = true

    -- the window lists them as settled, with no buttons
    c.slash("conflicts")
    assert(ShownHeaders(center)["Settled automatically"], "automatic section")
    local w = WindowRow(center, "Auto-repair", "Monra UI Bags")
    assert(w and (w.us == nil or not (w.us:IsShown() or w.them:IsShown())), "automatic rows have no choice buttons")
    siblingCharDB = ns.db
end

-- The chat line does not repeat on the next login; a new conflict gets only its own note.
do
    local c = NewClient({ loaded = { QuestTrackerPro = true, WhoWonThat = true }, charDB = siblingCharDB })
    assert(ChatCount(c, "/eb conflicts") == 0, "no repeated chat line on the next login")
end
do
    local c = NewClient({ loaded = { QuestTrackerPro = true }, charDB = { autoRepair = false } })
    assert(ChatCount(c, "/eb conflicts") == 1, "one line")
    assert(ChatCount(c, "Auto-sell junk") == 1 and ChatCount(c, "Auto-repair") == 0, "only auto-sell is new")
end

-- External auto-sell (EllesmereUI): asked in the window, our default stays until the answer, then the choice is
-- followed. Answers come from the window's own buttons.
local answeredCharDB, answeredAccountDB
do
    local eui = {}
    local c, ns, center = NewClient({ loaded = { EllesmereUIQoL = true }, globals = { EllesmereUIDB = eui } })
    local api = c.env.MonraBagSystemAPI
    assert(WindowShown(center), "the window opens for a new question")
    assert(ShownHeaders(center)["EllesmereUI"], "a card for the other addon")
    local rows = ns.Conflicts.CenterRows()
    local sell = RowById(rows, "vendor.autoSell@EllesmereUIQoL")
    assert(sell and sell.us == "Monra UI Bags" and sell.them == "EllesmereUI" and sell.choice == nil
        and not sell.auto, "external row: us, them, no choice yet")
    assert(sell.asked == true, "shown rows are marked asked")
    assert(ns.db.conflictAsked["vendor.autoRepair@EllesmereUIQoL"] == true, "asked is kept per character")
    assert(ns.Conflicts.Yields("vendor.autoSell") == false, "ours stays on until the player answers")
    assert(SellsAtVendor(c), "ours sells before the answer")
    assert(#api.GetHandledConflicts() == 0, "nothing handled before the answer")

    local w = WindowRow(center, "Auto-sell junk")
    assert(w and w.us.label:GetText() == "Monra UI Bags" and w.them.label:GetText() == "EllesmereUI",
        "the row's buttons name both addons")
    assert(not w.us.selected and not w.them.selected and w.mark:IsShown(), "the row asks who does it")

    -- them: ours is off, the entry is the player's choice
    w.them:GetScript("OnClick")(w.them)
    assert(ns.db.conflictChoices["vendor.autoSell@EllesmereUIQoL"] == "them", "the window's button answers")
    center:Open()
    assert(ShownHeaders(center)["EllesmereUI"], "opened again, the answer stays in its card")
    w = WindowRow(center, "Auto-sell junk")
    assert(w.them.selected and not w.us.selected and w.again:IsShown(), "their button is selected, ask again shown")
    assert(not center.needReload, "auto-sell needs no reload")
    assert(ns.Conflicts.Yields("vendor.autoSell") == true, "yield on after choosing them")
    assert(not SellsAtVendor(c), "ours does not sell once they do it")
    assert(api.SellsJunk() == true, "SellsJunk still keeps Monra - Quest Buddy out of it")
    local e = Find(api.GetHandledConflicts(), "vendor.autoSell", "MonraUIBags")
    assert(e and e.owner == "EllesmereUIQoL" and e.auto == false, "entry: theirs runs, player's choice")
    assert(RowById(ns.Conflicts.CenterRows(), "vendor.autoSell@EllesmereUIQoL").note == "Monra UI Bags's copy is off.")

    -- their option off: ours comes back by itself
    eui.autoSellJunk = false
    assert(ns.Conflicts.Yields("vendor.autoSell") == false, "yield off when their option is off")
    eui.autoSellJunk = nil

    -- us: their live switch is turned off and remembered
    assert(ns.Conflicts.Choose("vendor.autoSell@EllesmereUIQoL", "us") == false, "no reload for auto-sell")
    assert(eui.autoSellJunk == false, "their option turned off for a player who picked us")
    assert(ns.Conflicts.Yields("vendor.autoSell") == false)
    e = Find(api.GetHandledConflicts(), "vendor.autoSell", "EllesmereUIQoL")
    assert(e and e.owner == "MonraUIBags" and e.auto == false, "entry: ours runs, theirs off")
    ns.Conflicts.Choose("vendor.autoSell@EllesmereUIQoL", "them")
    assert(eui.autoSellJunk == nil, "their old value comes back")
    assert(ns.Conflicts.Yields("vendor.autoSell") == true)

    -- ask again: back to the question, ours on
    center:Refresh()
    w = WindowRow(center, "Auto-sell junk")
    w.again:GetScript("OnClick")(w.again)
    assert(ns.db.conflictChoices["vendor.autoSell@EllesmereUIQoL"] == nil, "ask again forgets the answer")
    assert(ns.Conflicts.Yields("vendor.autoSell") == false, "ours back after ask again")
    ns.Conflicts.Choose("vendor.autoSell@EllesmereUIQoL", "them")

    w = WindowRow(center, "Auto-repair")
    w.us:GetScript("OnClick")(w.us)
    assert(eui.autoRepair == false, "auto-repair answered: theirs off")
    answeredCharDB, answeredAccountDB = ns.db, ns.accountDB
end

-- Answered questions are not asked again on the next login.
do
    local _, _, center = NewClient({ loaded = { EllesmereUIQoL = true }, globals = { EllesmereUIDB = { autoRepair = false } },
        charDB = answeredCharDB, accountDB = answeredAccountDB })
    assert(not WindowShown(center), "no question after the answer")
end

-- An unanswered question opens the window once; later logins leave it in the window without opening it.
do
    local _, ns, center = NewClient({ loaded = { Vendor = true } })
    assert(WindowShown(center), "unreadable option: being loaded counts, asked once")
    local row = RowById(ns.Conflicts.CenterRows(), "vendor.autoSell@Vendor")
    assert(row and row.choice == nil and row.asked == true, "still unanswered, but asked")
    local again, _, center2 = NewClient({ loaded = { Vendor = true }, charDB = ns.db })
    assert(not WindowShown(center2), "only new questions open the window")
    assert(ChatCount(again, "/eb conflicts") == 0, "no chat line without new notes")
end

-- In combat at login the question waits until combat ends.
do
    local c, _, center = NewClient({ loaded = { Vendor = true }, inCombat = true })
    assert(not WindowShown(center), "nothing opens in combat")
    c.inCombat = false
    c.fire("PLAYER_REGEN_ENABLED")
    assert(WindowShown(center), "the window opens after combat")
end

-- ElvUI auto-repair: its own option decides whether ours yields.
do
    local elv = { { db = { general = { autoRepair = "NONE", vendorGrays = false } }, private = { bags = { enable = false } } } }
    local c, ns, center = NewClient({ loaded = { ElvUI = true }, globals = { ElvUI = elv } })
    assert(not WindowShown(center), "nothing asked while ElvUI's options are off")
    ns.db.conflictChoices = { ["vendor.autoRepair@ElvUI"] = "them" }
    assert(ns.Conflicts.Yields("vendor.autoRepair") == false, "ElvUI repair off: ours runs")
    elv[1].db.general.autoRepair = "PLAYER"
    assert(ns.Conflicts.Yields("vendor.autoRepair") == true, "ElvUI repair on: ours yields")
    c.env.ElvUI = "broken"
    assert(ns.Conflicts.Yields("vendor.autoRepair") == true, "an unreadable option counts as on while loaded")
end

-- Kept ours but theirs cannot be turned off from here: both run, and the row says where to turn it off.
do
    local _, ns = NewClient({ loaded = { Scrap = true }, globals = { Scrap_Sets = { sell = true } } })
    ns.Conflicts.Choose("vendor.autoSell@Scrap", "us")
    local row = RowById(ns.Conflicts.CenterRows(), "vendor.autoSell@Scrap")
    assert(row and row.choice == "us" and row.hint and row.hint:find("Scrap", 1, true), "both on: a hint")
end

-- Bank count tooltip: given to EllesmereUI Bags, our line goes off; ShowsBankCountTooltip stays true (theirs is shown).
do
    local eui = { bagTooltipCounts = true }
    local c, ns = NewClient({ loaded = { EllesmereUIBags = true }, globals = { EllesmereUIDB = eui } })
    ns.db.bankSnapshot = { itemCounts = { [10001] = 4 } }
    local api = c.env.MonraBagSystemAPI
    local function HasBankLine()
        for _, ln in ipairs(c.tooltipFor(10001)) do
            if ln.leftText and ln.leftText:find("In Bank", 1, true) then return true end
        end
        return false
    end
    assert(HasBankLine() and api.ShowsBankCountTooltip() == true, "our line before the answer")
    ns.Conflicts.Choose("tooltip.bankCount@EllesmereUIBags", "them")
    assert(not HasBankLine() and api.ShowsBankCountTooltip() == true, "our line off after choosing them, theirs still counts")
    ns.Conflicts.Choose("tooltip.bankCount@EllesmereUIBags", "us")
    assert(eui.bagTooltipCounts == false and HasBankLine(), "theirs off, ours on after choosing us")
end

-- A whole bag addon: picking us turns it off for this character (after a reload); "Ask again" turns it back on.
do
    local c, ns, center = NewClient({ loaded = { Bagnon = true } })
    local calls = {}
    c.env.C_AddOns.DisableAddOn = function(name, who) calls[#calls + 1] = "off " .. name .. "@" .. tostring(who) end
    c.env.C_AddOns.EnableAddOn = function(name, who) calls[#calls + 1] = "on " .. name .. "@" .. tostring(who) end
    c.env.UnitGUID = function(u) if u == "player" then return "Player-1-00000001" end end
    local row = RowById(ns.Conflicts.CenterRows(), "bags.window@Bagnon")
    assert(row.offFolder == "Bagnon", "the row names the addon that stops")
    assert(WindowShown(center), "the window asks")
    local w = WindowRow(center, "Bag and bank window")
    assert(w.note:GetText():find("Picking Monra UI Bags turns Bagnon off for this character", 1, true),
        "the question says what picking us does")
    w.us:GetScript("OnClick")(w.us)
    assert(calls[1] == "off Bagnon@Player-1-00000001", "Bagnon off for this character, named by GUID as the game's list does")
    assert(center.needReload == true and center.frame.reload:IsShown(), "a reload is offered")
    w = WindowRow(center, "Bag and bank window")
    assert(w.hint:IsShown() and w.hint:GetText() == "Bagnon is off for this character after a UI reload.",
        "the row says Bagnon stops after the reload")
    w.again:GetScript("OnClick")(w.again)
    assert(calls[2] == "on Bagnon@Player-1-00000001", "ask again turns it back on")

    -- a pick saved earlier whose addon still runs (older versions named the character, which the game ignores):
    -- turned off again once at login
    w = WindowRow(center, "Bag and bank window")
    w.us:GetScript("OnClick")(w.us)
    center.pendingOff.Bagnon = nil
    center:Store().picksFixed = nil
    for k in pairs(calls) do calls[k] = nil end
    assert(center:RepairPicks() == 1 and calls[1] == "off Bagnon@Player-1-00000001", "the old pick takes effect")
    center.pendingOff.Bagnon = nil
    assert(center:RepairPicks() == 0, "only once per character")
end

-- An EllesmereUI module and a whole addon for the same job (Nameplates and Plater): the window asks by itself.
do
    local c, ns, center = NewClient({ loaded = { EllesmereUINameplates = true, Plater = true } })
    local calls = {}
    c.env.C_AddOns.DisableAddOn = function(name) calls[#calls + 1] = name end
    c.advance(8)
    assert(WindowShown(center), "the window asks about the nameplates")
    local w = WindowRow(center, "Nameplates")
    assert(w and w.them.label:GetText() == "Plater", "both named")
    assert(ns.db.centerStore and ns.db.centerStore.pairsAsked["nameplates:Plater"] == true, "shown: remembered here")
    w.them:GetScript("OnClick")(w.them)
    assert(calls[1] == "EllesmereUINameplates", "picking Plater turns the EllesmereUI module off")
    w = WindowRow(center, "Nameplates")
    assert(w.them.selected and w.hint:GetText():find("is off for this character after a UI reload", 1, true),
        "the pick shows until the reload")
end

-- Bag window: a core feature, never off without the player's answer; /eb still opens it by hand.
do
    local c, ns, center = NewClient({ loaded = { Bagnon = true } })
    local row = RowById(ns.Conflicts.CenterRows(), "bags.window@Bagnon")
    assert(row and row.them == "Bagnon" and row.note:find("/eb", 1, true), "asked which bags to use")
    assert(WindowShown(center), "the window asks")
    c.env.ToggleAllBags()
    assert(ns.BagWindow.IsShown() == true, "our window still opens before the answer")
    c.advance(1)
    c.env.ToggleAllBags()
    local w = WindowRow(center, "Bag and bank window")
    w.them:GetScript("OnClick")(w.them)
    assert(center.needReload == true and center.frame.reload:IsShown(), "giving away the bags asks for a reload")
    c.advance(1)
    c.env.ToggleAllBags()
    assert(ns.BagWindow.IsShown() == false, "the bag key leaves our window to Bagnon")
    ns.BagWindow.Show()
    assert(ns.BagWindow.IsShown() == false, "vendors and mailboxes do not open it either")
    c.slash("")
    assert(ns.BagWindow.IsShown() == true, "/eb opens it by hand")
    c.slash("")
    local e = Find(c.env.MonraBagSystemAPI.GetHandledConflicts(), "bags.window", "MonraUIBags")
    assert(e and e.owner == "Bagnon" and e.auto == false, "bags entry is the player's choice")

    -- /eb conflicts list prints it; reset forgets the answers and opens the window again
    center.frame:Hide()
    local from = #c.chatLog
    c.slash("conflicts list")
    assert(#c.chatLog > from and c.chatLog[#c.chatLog - 1]:find("Bagnon", 1, true), "/eb conflicts list prints it")
    assert(not WindowShown(center), "the list stays in chat")
    c.slash("conflicts reset")
    assert(next(ns.db.conflictChoices) == nil and next(ns.db.conflictAsked) ~= nil, "answers forgotten, shown again")
    assert(WindowShown(center), "the window asks again after reset")
    c.advance(1)
    c.env.ToggleAllBags()
    assert(ns.BagWindow.IsShown() == true, "ours back until the player answers again")
end

-- Two copies of the shared file (each addon ships one): the same MINOR again returns early and keeps everything;
-- a newer MINOR takes over the same table, providers included. Another addon's rows show in the same window.
do
    local c, _, center = NewClient({ loaded = { QuestTrackerPro = true } })
    local fh = assert(io.open("../MonraLibraries/Libs/MonraConflictCenter.lua", "rb"))
    local src = fh:read("a")
    fh:close()
    local frame, events, register = center.frame, center.events, center.Register
    center.Register = nil
    assert(load(src, "=QuestTrackerPro/libs/MonraConflictCenter.lua", "t", c.env))()
    assert(c.env.MonraConflictCenter == center and center.Register == nil, "the same MINOR returns early")
    center.Register = register
    assert(#center.providers == 3 and center.providers[1].folder == "MonraUIBags", "providers kept")

    center:Register({ folder = "QuestTrackerPro", title = "Monra - Quest Buddy", command = "/qtp conflicts",
        Rows = function()
            return { { id = "x", label = "Party quest progress", auto = true, note = "Monra - Who Won That leaves it." },
                { id = "vendor.autoSell", label = "Sell junk at vendors automatically", auto = true,
                    feature = "vendor.autoSell", owner = "Monra UI Bags", off = "Monra - Quest Buddy" } }
        end })
    local nextMinor = center.minor + 1
    local newer = src:gsub("local MINOR = %d+", "local MINOR = " .. nextMinor, 1)
    assert(load(newer, "=WhoWonThat/libs/MonraConflictCenter.lua", "t", c.env))()
    assert(c.env.MonraConflictCenter == center and center.minor == nextMinor, "a newer copy takes over the same table")
    assert(#center.providers == 4 and center.providers[1].folder == "MonraUIBags", "providers kept, sorted")
    assert(center.frame == frame and center.events == events, "one window and one event frame")
    center:Open()
    assert(WindowRow(center, "Party quest progress", "Monra - Quest Buddy"), "another addon's row in the same window")
    assert(WindowRow(center, "Auto-sell junk", "Monra UI Bags"), "our row next to it")
    -- the same hand-over told by both addons is one line, with the owner's label and whom it replaces
    assert(not WindowRow(center, "Sell junk at vendors automatically"), "no second line for the same hand-over")
    local w = WindowRow(center, "Auto-sell junk", "Monra UI Bags")
    assert(w.offs:IsShown() and w.offs:GetText() == "instead of Monra - Quest Buddy", "instead of whom")
    local _, _, auto = center:Collect()
    local sells = 0
    for _, item in ipairs(auto) do
        if item.key == "auto:vendor.autoSell>Monra UI Bags" then sells = sells + 1 end
    end
    assert(sells == 1, "one automatic item for the hand-over")

    -- one card per other addon; its "Ours for all" button gives ours every job the two share
    local picked = { b = "them" }
    local demo = { folder = "ZDemo", title = "Demo",
        Rows = function()
            return { { id = "a", label = "A", us = "Demo", them = "Other", choice = picked.a },
                { id = "b", label = "B", us = "Demo", them = "Other", choice = picked.b } }
        end,
        Choose = function(id, choice) picked[id] = choice end }
    center:Register(demo)
    center:Open()
    local h
    for k, w in pairs(center.frame.pool) do
        if k:sub(1, 1) == "h" and w:IsShown() and w.text:GetText() == "Other" then h = w end
    end
    assert(h and h.all:IsShown() and h.all.label:GetText() == "Ours for all", "the other addon's card has its button")
    h.all:GetScript("OnClick")(h.all)
    assert(picked.a == "us" and picked.b == "us", "every shared job, answered or not, goes to ours")
    assert(not h.all:IsShown(), "nothing left to give it: the button hides")

    -- at login: a question shown before stays quiet, but one that went away and came back opens the window again
    local present = true
    center:Register({ folder = "ZOnce", title = "Once",
        Rows = function()
            return present and { { id = "q", label = "Q", us = "Once", them = "Z", asked = true } } or {}
        end,
        Choose = function() end })
    center:Store().openNow = nil
    assert(center:Announce() >= 1, "first login with the list: open questions count as new")
    local before = center:Announce()
    present = false
    center:Announce()
    present = true
    assert(center:Announce() == before + 1, "gone at one login, back at the next: new again")
    assert(center:Announce() == before, "still there at the login after: not new any more")

    -- during play: a conflict that shows up later opens the window by itself
    center.frame:Hide()
    center.ready = true
    present = false
    center:Recheck()
    assert(not center.frame:IsShown(), "nothing new: the window stays closed")
    present = true
    center:Recheck()
    assert(center.frame:IsShown(), "a new conflict during play opens the window")
    center:Recheck()
    assert(center.frame:IsShown(), "an open window just refreshes")
end
