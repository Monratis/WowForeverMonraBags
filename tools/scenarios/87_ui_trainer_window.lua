-- Our class / profession trainer window over the game's: what it says about the skills, and that the game's window
-- only lies under it (nothing of theirs hidden, written to or trained by us) and gets everything back.
local unpack = unpack or table.unpack
local sim = require("modules")
local widget = sim.widgets()

-- name, kind, level needed, rank words, cost
local offered = {
    { "Blessing of Might", "available", 4, "Rank 1", 100 },
    { "Devotion Aura", "unavailable", 10, "Rank 2", 400 },
    { "Seal of Righteousness", "used", 1, "Rank 1", 100 },
}

local module, window
local trainerType, pad, money, rankValue = 0, false, 20050, 0
local frames = {}

local UI = sim.blank({
    Secret = function() return false end,
    Module = function(_, fn) module = fn end,
})
local function made() return widget() end
UI.Kit = {
    PadOwnsPanels = function() return pad end,
    Window = function(opts)
        window = widget()
        window.shown, window.sub, window.title, window.close = false, widget(), widget(), widget()
        window.GetScale = function() return 1 end
        local page = widget()
        page.window, page.lists, page.def = window, {}, opts.pages[1]
        page.def.build(page)
        window.pages = { page }
        function window:Refresh() if self.shown then page.def.refresh(page) end end
        local hide = window.Hide
        function window:Hide()
            hide(self)
            page.def.hidden(page)
        end
        return window
    end,
}
local function button(_, _, _, _, _, label, opts)
    local b = widget()
    b.label, b.click = label, opts.click
    function b:SetOff(off) self.off = off end
    return b
end
local function words()
    local w = widget()
    w.GetStringWidth = function() return 50 end
    return w
end
UI.Painted = {
    CREAM = { 1, 1, 1 }, GOLD = { 1, 1, 1 }, TEXT = { 1, 1, 1 }, MUTED = { 1, 1, 1 },
    words = words, slice = made, chevron = made, button = button, place = function(region) return region end,
    color = function(region, color) region.color = color end, fade = function() end,
}
UI.Shell = { DIM = { 1, 1, 1 }, rule = made, ground = made, words = made, picked = made, dress = function() end,
    section = function()
        local s = widget()
        s.Place = function() end
        s.Set = function(self, words) self.words = words end
        return s
    end }

local function part(strata)
    local p = widget()
    p.strata, p.alpha, p.points, p.shown = strata, 1, { { "BOTTOMRIGHT" } }, true
    function p:GetFrameStrata() return self.strata end
    function p:SetFrameStrata(v) self.strata = v end
    function p:GetAlpha() return self.alpha end
    function p:SetAlpha(v) self.alpha = v end
    function p:GetNumPoints() return #self.points end
    function p:GetPoint(i) return unpack(self.points[i]) end
    function p:ClearAllPoints() self.points = {} end
    function p:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function p:GetSize() return 80, 22 end
    function p:GetScale() return self.scale or 1 end
    function p:SetScale(v) self.scale = v end
    function p:GetHeight() return 330 end
    function p:IsShown() return self.shown end
    function p:IsEnabled() return true end
    function p:IsMouseOver() return false end
    return p
end
local theirs = part("MEDIUM")
theirs.ScrollBox, theirs.ScrollBar = part("HIGH"), part("HIGH")
theirs.TrainButton, theirs.CloseButton, theirs.FilterDropdown = part("MEDIUM"), part("MEDIUM"), part("MEDIUM")
theirs.skillStepButton = part("MEDIUM")
theirs.skillStepButton.shown = false
local function theirRow(index)
    local row = part("HIGH")
    row.buttonContext, row.GetID = "ButtonContext_TrainerUISkill", function() return index end
    return row
end
local head = part("HIGH")
head.buttonContext = "ButtonContext_TrainerUICategory"
head.Label = { GetText = function() return "Retribution" end }
head.CollapseIcon = { GetAtlas = function() return "Professions-recipe-header-expand" end }
local children = { head, theirRow(1), theirRow(2), theirRow(3) }
theirs.ScrollBox.ScrollTarget = { GetChildren = function() return unpack(children) end }
theirs.Hide = function() error("their window is never hidden") end
theirs.SetPoint = function() error("their window is never moved") end

local selected = 1
local env = sim.environment({
    MonraUI = { UI = UI },
    CreateFrame = function()
        local f = widget()
        frames[#frames + 1] = f
        return f
    end,
    Enum = { TrainerType = { Class = 0, Pet = 3 } },
    C_Trainer = { GetTrainerType = function() return trainerType end },
    C_Timer = { After = function(_, fn) fn() end },
    GameTooltip = { IsShown = function() return false end },
    ClassTrainerFrame = theirs,
    GetTrainerSelectionIndex = function() return selected end,
    GetNumTrainerServices = function() return #offered end,
    GetTrainerServiceInfo = function(i)
        local s = offered[i]
        if s then return s[1], s[2], 1, s[3], s[4], "Retribution" end
    end,
    GetTrainerServiceCost = function(i) return offered[i][5] end,
    GetTrainerServiceSkillReq = function() end,
    GetTrainerServiceNumAbilityReq = function() return 0 end,
    GetTrainerServiceSkillLine = function() return "Tailoring" end,
    GetTrainerServiceStepIndex = function() end,
    GetTrainerTradeskillRankValues = function() return rankValue, 75, 0 end,
    IsTradeskillTrainer = function() return rankValue > 0 end,
    GetTrainerServiceDescription = function() return "What it does." end,
    BuyTrainerService = function() error("protected: the game alone may call it") end,
    CloseTrainer = function() error("closing our helper ends nothing") end,
    GetMoney = function() return money end,
    UnitName = function() return "Aramis Hammerhand" end,
    UnitLevel = function() return 5 end,
    UnitClass = function() return "Paladin", "PALADIN" end,
})
sim.load("modules/MonraUI/TrainerDock.lua", env)
sim.load("modules/MonraUITrade/TrainerWindow.lua", env)

module()
local events
for _, f in ipairs(frames) do
    if f.events.TRAINER_SHOW then events = f end
end
local function fire(event) events.scripts.OnEvent(events, event) end

fire("TRAINER_SHOW")
local page = window.pages[1]
assert(window.shown, "ours opens over the game's")
assert(theirs.alpha == 0 and theirs.strata == "HIGH", "theirs unseen under ours, its buttons still clicked")
assert(theirs.TrainButton.points[1][2] == window, "their Train button lies where ours is painted")
assert(theirs.FilterDropdown.points[1][2] == window, "and their filter under Settings")
assert(window.title.words == "Aramis Hammerhand")
assert(theirs:GetScale() == 0.85, "both drawn smaller")
assert(window.sub.words:find("Paladin trainer · 1 to learn now, all for 1|T"), window.sub.words)
page.scripts.OnUpdate(page)
local rows = page.look.rows
assert(rows[1].name.words == "Blessing of Might" and rows[1].under.words == "Requires Level 4")
assert(rows[2].under.words == "Requires Level 10" and rows[2].under.color[2] < 0.5, "what is missing, in red")
assert(rows[3].under.words == "Already known" and rows[3].cost.words == "")
assert(page.look.heads[1].section.words == "Retribution" and page.look.heads[1].shut.shown, "a shut category")
assert(page.detail.shown and page.detail.name.words == "Blessing of Might")
local pairs_ = page.detail.pairs
assert(pairs_[2].label.words == "Price" and pairs_[3].label.words == "Your money after")
assert(pairs_[3].value.words:find("^1|T.-99|T.-50|T"), pairs_[3].value.words)
money, selected = 50, 2
page.scripts.OnUpdate(page)
assert(page.detail.name.words == "Devotion Aura", "follows the pick in their list")
assert(pairs_[3].label.words == "You are short", "told when the purse does not reach")
print("PASS trainer window: rows and detail")

-- a profession: the next rank is painted over their step button
rankValue = 68
theirs.skillStepButton.shown, theirs.skillStepButton.GetID = true, function() return 1 end
window:Refresh()
page.scripts.OnUpdate(page)
assert(page.skill.shown and page.skill.count.words == "68 / 75" and page.top == 114, "the rank bar")
assert(page.look.step.under.words:find("^Next rank"), "the step is told apart")
assert(window.sub.words:find("^Tailoring trainer"))

window:Hide()
assert(theirs.strata == "MEDIUM" and theirs.alpha == 1 and theirs.ScrollBox.strata == "HIGH", "all given back")
assert(theirs:GetScale() == 1, "their size too")
assert(theirs.TrainButton.points[1][1] == "BOTTOMRIGHT" and theirs.FilterDropdown.points[1][1] == "BOTTOMRIGHT")

trainerType = 3
fire("TRAINER_SHOW")
assert(not window.shown and theirs.alpha == 1, "the pet trainer is not ours here")
trainerType, pad = 0, true
fire("TRAINER_SHOW")
assert(not window.shown and theirs.alpha == 1, "with a controller the game's window stays alone")
pad = false
fire("TRAINER_SHOW")
assert(window.shown)
pad = true
fire("GAME_PAD_ACTIVE_CHANGED")
assert(not window.shown and theirs.alpha == 1, "the controller taken up: the game's window again")
pad = false
fire("TRAINER_SHOW")
fire("TRAINER_CLOSED")
assert(not window.shown)
print("PASS trainer window: profession, giving back")
