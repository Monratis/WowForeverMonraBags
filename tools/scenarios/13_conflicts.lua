-- Conflict handling (contract protocol 1): automatic hand-over between our own addons, a one-time choice for
-- external addons, the GetHandledConflicts() API, /mbs conflicts and the once-per-character chat line.
local Wow = require("wow")

local ITEMS = {
    [10001] = { itemID = 10001, name = "Ruined Pelt", quality = 0, classID = 15, subClassID = 0, sellPrice = 1500 },
}

-- A client with stand-ins for the other addons: loaded = folder names, globals = their saved settings or APIs.
local function NewClient(opts)
    local c = Wow.new({ money = 10000, items = ITEMS, loadedAddOns = opts.loaded, charDB = opts.charDB,
        accountDB = opts.accountDB })
    for k, v in pairs(opts.globals or {}) do c.env[k] = v end
    c.popups = {}
    c.env.StaticPopupDialogs = {}
    c.env.StaticPopup_Show = function(which, text, _, data)
        local dialog = { which = which, text = text, data = data }
        c.popups[#c.popups + 1] = dialog
        return dialog
    end
    c.load(".")
    c.advance(5)
    return c, c.ns
end

local function Answer(c, dialog, who)
    local def = c.env.StaticPopupDialogs[dialog.which]
    if who == "us" then def.OnAccept(dialog) else def.OnCancel(dialog, dialog.data, "clicked") end
    def.OnHide(dialog)
    c.advance(1)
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

local function ChatHas(c, text, from)
    for i = from or 1, #c.chatLog do
        if c.chatLog[i]:find(text, 1, true) then return true end
    end
    return false
end

local function CountChat(c, text)
    local n = 0
    for _, line in ipairs(c.chatLog) do
        if line:find(text, 1, true) then n = n + 1 end
    end
    return n
end

-- Alone: protocol published, nothing handled, nothing asked, our features run.
do
    local c, ns = NewClient({})
    local api = c.env.MonraBagSystemAPI
    assert(api.conflictProtocol == 1, "conflictProtocol = 1 is published")
    assert(type(api.GetHandledConflicts) == "function", "GetHandledConflicts is published")
    local a, b = api.GetHandledConflicts(), api.GetHandledConflicts()
    assert(type(a) == "table" and #a == 0 and a ~= b, "a new empty array when there is no conflict")
    assert(#c.popups == 0, "nothing asked without another addon")
    assert(SellsAtVendor(c), "auto-sell runs alone")
    assert(ns.Conflicts.Yields("bags.window") == false)
end

-- Siblings: Quest Tracker Pro and Who Won That step aside by the owner list, with no question and one chat line.
local siblingCharDB
do
    local c, ns = NewClient({ loaded = { QuestTrackerPro = true, WhoWonThat = true } })
    local api = c.env.MonraBagSystemAPI
    local list = api.GetHandledConflicts()
    local sell = Find(list, "vendor.autoSell", "QuestTrackerPro")
    assert(sell and sell.owner == "MonraBagSystem" and sell.auto == true and type(sell.note) == "string",
        "auto-sell: QTP's copy is off, ours runs")
    local repair = Find(list, "vendor.autoRepair", "QuestTrackerPro")
    assert(repair and repair.owner == "MonraBagSystem" and repair.auto == true, "auto-repair entry")
    local tip = Find(list, "tooltip.bankCount", "WhoWonThat")
    assert(tip and tip.owner == "MonraBagSystem" and tip.auto == true, "bank count tooltip entry")
    assert(#c.popups == 0, "siblings are never asked about")
    assert(CountChat(c, "/mbs conflicts") == 3, "one chat line per new sibling conflict")

    -- yield off: our option off means QTP does it again, so the entry goes away
    ns.db.autoSellJunk = false
    assert(Find(api.GetHandledConflicts(), "vendor.autoSell", "QuestTrackerPro") == nil, "no entry with our option off")
    ns.db.bankTooltipCount = false
    assert(Find(api.GetHandledConflicts(), "tooltip.bankCount", "WhoWonThat") == nil, "no tooltip entry when ours is off")
    ns.db.autoSellJunk, ns.db.bankTooltipCount = true, true
    assert(type(ns.db.conflictSignature) == "string" and ns.db.conflictSignature ~= "", "signature stored")
    siblingCharDB = ns.db
end

-- The chat line does not repeat on the next login; a new conflict gets only its own line.
do
    local c = NewClient({ loaded = { QuestTrackerPro = true, WhoWonThat = true }, charDB = siblingCharDB })
    assert(CountChat(c, "/mbs conflicts") == 0, "no repeated chat lines on the next login")
end
do
    local c = NewClient({ loaded = { QuestTrackerPro = true }, charDB = { autoRepair = false } })
    assert(CountChat(c, "/mbs conflicts") == 1, "only auto-sell is new")
end

-- External auto-sell (EllesmereUI): asked once, our default stays until the answer, then the choice is followed.
local answeredCharDB, answeredAccountDB
do
    local eui = {}
    local c, ns = NewClient({ loaded = { EllesmereUIQoL = true }, globals = { EllesmereUIDB = eui } })
    local api = c.env.MonraBagSystemAPI
    assert(#c.popups == 1, "one question at a time")
    local ask = c.popups[1]
    assert(ask.data == "vendor.autoSell@EllesmereUIQoL" and ask.text:find("EllesmereUI", 1, true), "the question names them")
    assert(c.env.StaticPopupDialogs.MONRABAG_CONFLICT.button2 == "EllesmereUI", "the choice offers them")
    assert(ns.Conflicts.Yields("vendor.autoSell") == false, "ours stays on until the player answers")
    assert(SellsAtVendor(c), "ours sells before the answer")
    assert(#api.GetHandledConflicts() == 0, "nothing handled before the answer")

    -- them: ours is off, the entry is the player's choice
    Answer(c, ask, "them")
    assert(#c.popups == 2 and c.popups[2].data == "vendor.autoRepair@EllesmereUIQoL", "then asked about auto-repair")
    assert(ns.Conflicts.Yields("vendor.autoSell") == true, "yield on after choosing them")
    assert(not SellsAtVendor(c), "ours does not sell once they do it")
    assert(api.SellsJunk() == true, "SellsJunk still keeps Quest Tracker Pro out of it")
    local e = Find(api.GetHandledConflicts(), "vendor.autoSell", "MonraBagSystem")
    assert(e and e.owner == "EllesmereUIQoL" and e.auto == false, "entry: theirs runs, player's choice")

    -- their option off: ours comes back by itself
    eui.autoSellJunk = false
    assert(ns.Conflicts.Yields("vendor.autoSell") == false, "yield off when their option is off")
    eui.autoSellJunk = nil

    -- us: their live switch is turned off and remembered
    ns.Conflicts.Switch("vendor.autoSell@EllesmereUIQoL")
    assert(eui.autoSellJunk == false, "their option turned off for a player who picked us")
    assert(ns.Conflicts.Yields("vendor.autoSell") == false)
    e = Find(api.GetHandledConflicts(), "vendor.autoSell", "EllesmereUIQoL")
    assert(e and e.owner == "MonraBagSystem" and e.auto == false, "entry: ours runs, theirs off")
    ns.Conflicts.Switch("vendor.autoSell@EllesmereUIQoL")
    assert(eui.autoSellJunk == nil, "their old value comes back")
    assert(ns.Conflicts.Yields("vendor.autoSell") == true)

    Answer(c, c.popups[2], "us")
    assert(eui.autoRepair == false, "auto-repair answered: theirs off")
    answeredCharDB, answeredAccountDB = ns.db, ns.accountDB
end

-- Answered questions are not asked again on the next login.
do
    local c = NewClient({ loaded = { EllesmereUIQoL = true }, globals = { EllesmereUIDB = { autoRepair = false } },
        charDB = answeredCharDB, accountDB = answeredAccountDB })
    assert(#c.popups == 0, "no question after the answer")
end

-- An unanswered question comes back on the next login, and only one dialog shows at a time.
do
    local c, ns = NewClient({ loaded = { Vendor = true } })
    assert(#c.popups == 1, "unreadable option: being loaded counts, asked once")
    ns.Conflicts.AskPending()
    assert(#c.popups == 1, "no second dialog while one is open")
    local again = NewClient({ loaded = { Vendor = true }, charDB = ns.db })
    assert(#again.popups == 1, "asked again until answered")
end

-- ElvUI auto-repair: its own option decides whether ours yields.
do
    local elv = { { db = { general = { autoRepair = "NONE", vendorGrays = false } }, private = { bags = { enable = false } } } }
    local c, ns = NewClient({ loaded = { ElvUI = true }, globals = { ElvUI = elv } })
    assert(#c.popups == 0, "nothing asked while ElvUI's options are off")
    ns.db.conflictChoices = { ["vendor.autoRepair@ElvUI"] = "them" }
    assert(ns.Conflicts.Yields("vendor.autoRepair") == false, "ElvUI repair off: ours runs")
    elv[1].db.general.autoRepair = "PLAYER"
    assert(ns.Conflicts.Yields("vendor.autoRepair") == true, "ElvUI repair on: ours yields")
    c.env.ElvUI = "broken"
    assert(ns.Conflicts.Yields("vendor.autoRepair") == true, "an unreadable option counts as on while loaded")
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

-- Bag window: a core feature, never off without the player's answer; /mbs still opens it by hand.
do
    local c, ns = NewClient({ loaded = { Bagnon = true } })
    local ask
    for _, p in ipairs(c.popups) do
        if p.data == "bags.window@Bagnon" then ask = p end
    end
    assert(ask and ask.text:find("Bagnon", 1, true), "asked which bags to use")
    c.env.ToggleAllBags()
    assert(ns.BagWindow.IsShown() == true, "our window still opens before the answer")
    c.advance(1)
    c.env.ToggleAllBags()
    Answer(c, ask, "them")
    c.advance(1)
    c.env.ToggleAllBags()
    assert(ns.BagWindow.IsShown() == false, "the bag key leaves our window to Bagnon")
    ns.BagWindow.Show()
    assert(ns.BagWindow.IsShown() == false, "vendors and mailboxes do not open it either")
    c.slash("")
    assert(ns.BagWindow.IsShown() == true, "/mbs opens it by hand")
    c.slash("")
    local e = Find(c.env.MonraBagSystemAPI.GetHandledConflicts(), "bags.window", "MonraBagSystem")
    assert(e and e.owner == "Bagnon" and e.auto == false, "bags entry is the player's choice")

    -- /mbs conflicts lists it; reset forgets the answers and asks again
    local from = #c.chatLog + 1
    c.slash("conflicts")
    assert(ChatHas(c, "Bagnon", from), "/mbs conflicts lists the conflict")
    local asked = #c.popups
    c.slash("conflicts reset")
    assert(next(ns.db.conflictChoices) == nil, "answers forgotten")
    assert(#c.popups > asked, "asked again after reset")
    c.advance(1)
    c.env.ToggleAllBags()
    assert(ns.BagWindow.IsShown() == true, "ours back until the player answers again")
end

-- Integrations page: the "Handled conflicts" section lists the same rows.
do
    local c, ns = NewClient({ loaded = { QuestTrackerPro = true } })
    local page = ns.Integrations.BuildPage()
    page:GetScript("OnShow")(page)
    assert(#ns.Conflicts.Rows() == 2, "two rows for Quest Tracker Pro")
    local _ = c
end
