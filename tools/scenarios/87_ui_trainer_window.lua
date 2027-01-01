-- Our class / profession trainer window around the game's: the picked skill it tells about, and that the game's
-- window is shown as it is (nothing of theirs hidden, written to or trained by us) and gets everything back.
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
-- their window's own canvas and title, faded while it lies in ours
local canvas = part("MEDIUM")
theirs.GetRegions = function() return canvas end
theirs.NineSlice, theirs.TitleContainer = part("MEDIUM"), part("MEDIUM")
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
assert(theirs.alpha == 1 and theirs.strata == "HIGH", "theirs seen and on top of ours")
assert(theirs.TrainButton.points[1][1] == "BOTTOMRIGHT", "their buttons stay where the game has them")
assert(theirs.CloseButton.alpha == 0 and theirs.CloseButton.points[1][2] == window.close, "their cross on ours")
assert(window.title.words == "Aramis Hammerhand")
assert(theirs:GetScale() == 1, "their size is theirs")
assert(canvas.alpha == 0 and theirs.NineSlice.alpha == 0 and theirs.TitleContainer.alpha == 0, "no window in a window")
assert(window.sub.words:find("Paladin trainer · 1 to learn now, all for 1|T"), window.sub.words)
assert(page.detail.shown and page.detail.name.words == "Blessing of Might")
local pairs_ = page.detail.pairs
assert(pairs_[2].label.words == "Price" and pairs_[3].label.words == "Your money after")
assert(pairs_[3].value.words:find("^1|T.-99|T.-50|T"), pairs_[3].value.words)
money, selected = 50, 2
page.scripts.OnUpdate(page)
assert(page.detail.name.words == "Devotion Aura", "follows the pick in their list")
assert(pairs_[3].label.words == "You are short", "told when the purse does not reach")

-- a highlighted row in their ScrollBox wins when GetTrainerSelectionIndex lags behind
local pickedRow = part("HIGH")
pickedRow.buttonContext = "ButtonContext_TrainerUISkill"
pickedRow.selectedTex = part("HIGH")
pickedRow.GetID = function() return 3 end
theirs.ScrollBox.ScrollTarget = { GetChildren = function() return pickedRow end }
selected = 1
page.scripts.OnUpdate(page)
assert(page.detail.name.words == "Seal of Righteousness", "follows the highlighted ScrollBox row")
-- buying a skill can shift the list while keeping the same numeric index
offered[3] = { "Holy Light", "available", 6, "Rank 2", 200 }
page.scripts.OnUpdate(page)
assert(page.detail.name.words == "Holy Light", "refreshes when the skill at the same index changes")
theirs.ScrollBox.ScrollTarget = nil
print("PASS trainer window: docking and detail")

-- a profession trainer is named by its skill
rankValue = 68
window:Refresh()
assert(window.sub.words:find("^Tailoring trainer"))

window:Hide()
assert(theirs.strata == "MEDIUM" and theirs.ScrollBox.strata == "HIGH" and theirs.CloseButton.alpha == 1, "all given back")
assert(theirs.CloseButton.points[1][1] == "BOTTOMRIGHT")
assert(canvas.alpha == 1 and theirs.NineSlice.alpha == 1 and theirs.TitleContainer.alpha == 1, "their look given back")

trainerType = 3
fire("TRAINER_SHOW")
assert(not window.shown and theirs.alpha == 1, "the pet trainer is not ours here")
trainerType, pad = 0, true
fire("TRAINER_SHOW")
assert(window.shown and theirs.alpha == 1, "with a controller theirs is inside ours too")
window:Hide()
pad = false
fire("TRAINER_SHOW")
fire("TRAINER_CLOSED")
assert(not window.shown)
print("PASS trainer window: profession, giving back")
