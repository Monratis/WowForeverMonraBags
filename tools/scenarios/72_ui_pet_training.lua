-- Our pet training window: the trainer's list sorted and advised on, wild ranks and their beasts from our data, and
-- the game's window inside ours, which alone does the learning.
local unpack = unpack or table.unpack
local sim = require("modules")
local widget = sim.widgets()

-- the trainer: name, kind, rank, pet level needed, cost
local offered = {
    { "Growl", "used", 4, 30, 0 },
    { "Growl", "unavailable", 5, 40, 20 },
    { "Great Stamina", "used", 2, 20, 0 },
    { "Great Stamina", "available", 3, 30, 15 },
    { "Natural Armor", "available", 3, 30, 15 },
    { "Claw", "used", 4, 24, 0 },
    { "Cower", "available", 3, 25, 13 },
}
local filters = { available = true, unavailable = true, used = true }
local function visible()
    local list = {}
    for _, s in ipairs(offered) do
        if filters[s[2]] then list[#list + 1] = s end
    end
    return list
end

local module, window
local trainerType, npc, pad = 3, false, false
local db, events = {}, {}

local UI = sim.blank({
    Secret = function() return false end,
    DB = function() return db end,
    Module = function(_, fn) module = fn end,
})
local function made() return widget() end
UI.Kit = {
    PadOwnsPanels = function() return pad end,
    List = function()
        local list = widget()
        function list:Set(items) self.items = items end
        return list
    end,
    Window = function(opts)
        window = widget()
        window.shown, window.sub = false, widget()
        window.GetWidth, window.GetHeight = function() return 760 end, function() return 620 end
        window.close = widget()
        local pages, at = {}, 1
        for i, def in ipairs(opts.pages) do
            local page = widget()
            page.lists, page.window, page.def = {}, window, def
            def.build(page)
            pages[i] = page
        end
        window.page, window.beasts = pages[1], pages[2]
        function window:Refresh() if self.shown then pages[at].def.refresh(pages[at]) end end
        function window:Go(key)
            for i, page in ipairs(pages) do
                if page.def.key == key then at = i end
            end
            window.at = key
            self:Refresh()
        end
        local hide = window.Hide
        function window:Hide()
            hide(self)
            for _, page in ipairs(pages) do
                if page.def.hidden then page.def.hidden(page) end
            end
        end
        return window
    end,
}
UI.Painted = {
    CREAM = { 1, 1, 1 }, GOLD = { 1, 1, 1 }, TEXT = { 1, 1, 1 }, MUTED = { 1, 1, 1 },
    words = made, slice = made, place = function(region) return region end, color = function() end,
    fade = function() end,
    button = function(_, _, _, _, _, label, opts)
        local b = widget()
        b.label, b.click = label, opts.click
        function b:SetOff(off) self.off = off end
        function b:SetLabel(value) self.label = value end
        b.SetWords = false -- the painted button has no such method
        function b:SetMain(main) self.main = main end
        return b
    end,
}
local function section()
    local s = widget()
    s.Place = function() end
    s.Set = function(self, words) self.words = words end
    return s
end
UI.Shell = { DIM = { 1, 1, 1 }, BRUSH = { 1, 1, 1 }, img = made, rule = made, ground = made, words = made,
    picked = made, section = section, dress = function() end }

-- the game's window: it may be faded, raised and two buttons moved, never hidden, resized or written to
local function part(strata)
    local p = widget()
    p.strata, p.alpha, p.points = strata, 1, { { "BOTTOMRIGHT" } }
    function p:GetFrameStrata() return self.strata end
    function p:SetFrameStrata(v) self.strata = v end
    function p:GetAlpha() return self.alpha end
    function p:SetAlpha(v) self.alpha = v end
    function p:GetNumPoints() return #self.points end
    function p:GetPoint(i) return unpack(self.points[i]) end
    function p:ClearAllPoints() self.points = {} end
    function p:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function p:GetSize() return 80, 22 end
    function p:GetScale() return 1 end
    function p:GetHeight() return 330 end
    function p:IsEnabled() return true end
    function p:IsMouseOver() return false end
    return p
end
local theirs = part("MEDIUM")
theirs.ScrollBox, theirs.ScrollBar = part("HIGH"), part("HIGH")
theirs.TrainButton, theirs.CloseButton = part("MEDIUM"), part("MEDIUM")
local theirRow = part("HIGH")
theirRow.buttonContext = "ButtonContext_TrainerUISkill"
theirRow.shown, theirRow.GetID, theirRow.IsShown = true, function() return 1 end, function() return true end
theirs.ScrollBox.ScrollTarget = { GetChildren = function() return theirRow end }
theirs.SetPoint = function() error("their window is never moved") end
theirs.Hide = function() error("their window is never hidden") end

local selected = 4
local names = { [16827] = "Claw", [17253] = "Bite", [23099] = "Dash", [1742] = "Cower" }
local env = sim.environment({
    MonraUI = { UI = UI },
    CreateFrame = function()
        local f = widget()
        events[#events + 1] = f
        return f
    end,
    Enum = { TrainerType = { Class = 0, Pet = 3 } },
    C_Trainer = { GetTrainerType = function() return trainerType end },
    C_Timer = { After = function(_, fn) fn() end, NewTicker = function() return { Cancel = function() end } end },
    ClassTrainerFrame = theirs,
    GetTrainerSelectionIndex = function() return selected end,
    CloseTrainer = function() error("closing our helper ends nothing") end,
    GetNumTrainerServices = function() return #visible() end,
    GetTrainerServiceInfo = function(i)
        local s = visible()[i]
        return s[1], s[2], 1, s[4], "Rank " .. s[3]
    end,
    GetTrainerServiceCost = function(i) return visible()[i][5] end,
    GetTrainerServiceDescription = function() return "What it does." end,
    GetTrainerServiceTypeFilter = function(f) return filters[f] end,
    SetTrainerServiceTypeFilter = function() error("the filter is the player's to set") end,
    BuyTrainerService = function() error("protected: the game alone may call it") end,
    UnitExists = function(unit) return unit == "pet" or npc end,
    UnitName = function(unit) return unit == "pet" and "Broken Tooth" or "Hunter" end,
    UnitLevel = function(unit) return unit == "pet" and 37 or 38 end,
    UnitCreatureFamily = function() return "Cat", 2 end,
    GetRealmName = function() return "Realm" end,
    C_PetInfo = {
        GetPetTrainingPoints = function() return 140, 100 end,
        GetPetLoyalty = function() return "Loyalty Level 4" end,
        GetPetHappiness = function() return 2, 100, 1 end,
    },
    C_Spell = {
        GetSpellName = function(id) return names[id] end,
        GetSpellTexture = function() return 1 end,
        GetSpellDescription = function() return "" end,
    },
    C_Map = {
        GetBestMapForUnit = function() return 1446 end,
        GetPlayerMapPosition = function() return { x = 0.5, y = 0.5 } end,
        GetWorldPosFromMapPos = function(map, at) return map == 1446 and 1 or 0, { x = at.x * 100, y = at.y * 100 } end,
        GetAreaInfo = function(area) return "Area " .. area end,
    },
    CreateVector2D = function(x, y) return { x = x, y = y } end,
})
sim.load("modules/MonraUICharacter/PetData.lua", env)
sim.load("modules/MonraUICharacter/PetTraining.lua", env)
sim.load("modules/MonraUICharacter/PetTrack.lua", env)
sim.load("modules/MonraUICharacter/PetBeasts.lua", env)
sim.load("modules/MonraUI/TrainerDock.lua", env)
sim.load("modules/MonraUICharacter/PetGameWindow.lua", env)
sim.load("modules/MonraUICharacter/PetWindow.lua", env)
local Pet = UI.PetTraining

local function row(list, name)
    for _, item in ipairs(list) do
        if item.name == name then return item end
    end
end

-- our data: every beast points at a known ability and rank
for _, beast in ipairs(UI.PetBeasts) do
    for key, rank in beast[9]:gmatch("(%a+):(%d+)") do
        assert(UI.PetAbilities[key] and UI.PetAbilities[key].ranks[tonumber(rank)], beast[2] .. " teaches " .. key)
    end
end

-- the list as the game window's filter shows it
local data = Pet.Read(false)
assert(row(data.known, "Growl").rank == 4, "what the pet has, though the player had it filtered out")
assert(row(data.now, "Great Stamina").petRank == 2 and #data.now == 3, "three to teach now")
assert(row(data.later, "Growl").rank == 5, "the next Growl waits for the level")
local claw = row(data.wild, "Claw")
assert(claw.rank == 5, "a level 37 cat could use Claw 5, which the hunter does not have")
assert(row(data.wild, "Dash").rank == 1 and row(data.wild, "Bite").rank == 5, "other wild abilities of a cat")
assert(row(data.wild, "Cower").rank == 4, "above what the trainer's list has, the next rank is still in the wild")
assert(not row(data.wild, "Claw 4") and not row(data.wild, "Growl"), "what the trainer teaches is not tamed for")
assert(not row(data.wild, "Charge"), "only boars charge")
assert(not data.filtered and not data.knownHidden)
filters.used = false
local hidden = Pet.Read(false)
assert(hidden.filtered and hidden.knownHidden and #hidden.known == 0, "what the filter hides is told")
filters.used = true

-- advice: within the free points, the rest kept for what comes later
local picks, save, left = Pet.Suggest(data, "damage")
assert(picks[1].name == "Great Stamina" and picks[2].name == "Natural Armor" and #picks == 2, "damage picks")
assert(save.name == "Growl" and left == 10, "ten points kept for Growl 5")
picks = Pet.Suggest(data, "tank")
assert(picks[1].name == "Great Stamina", "a tank is never told to lower its threat first")

-- beasts: those the hunter can tame first, the nearest of them on top
local beasts = Pet.WhereToTame("claw", 5)
assert(#beasts > 1, "Claw 5 is known from beasts")
for i = 2, #beasts do
    assert(beasts[i].high_level or not beasts[i - 1].high_level, "too high ones last")
    if beasts[i].high_level == beasts[i - 1].high_level then
        assert(beasts[i].away >= beasts[i - 1].away, "nearer first")
    end
end

-- a pet trainer sells only its own: without a look at Beast Training nothing is said about the wild
db = {}
data = Pet.Read(true)
assert(data.note and #data.wild == 0, "unknown what the hunter has")
Pet.Read(false)
data = Pet.Read(true)
assert(not data.note and row(data.wild, "Claw").rank == 5, "remembered from Beast Training")
print("PASS pet training list and advice")

-- the fastest beasts for a level
local now, soon = Pet.Best(38)
assert(now[1].name == "Broken Tooth" and now[1].tier == "S" and now[1].teaches == "Dash 1", "the fastest comes first")
for _, beast in ipairs(now) do assert(beast.low <= 38 and beast.speed <= 1.3, beast.name) end
for _, beast in ipairs(soon) do assert(beast.low > 38 and beast.low <= 43, beast.name) end
assert(#soon > 0, "what comes in the next levels is told too")
local top = Pet.Best(60)[1]
assert(top.name == "Ta'shkal" and top.how:find("Lantern"), "Forever's secret cat leads at its level")
print("PASS best beasts")

-- the window
module()
local frame
for _, f in ipairs(events) do
    if f.events.TRAINER_SHOW then frame = f end
end
local function fire(event) frame.scripts.OnEvent(frame, event) end

fire("TRAINER_SHOW")
local page = window.page
assert(window.shown, "ours opens over the game's")
assert(theirs.strata == "HIGH" and theirs.alpha == 0, "theirs unseen under ours, its buttons still clicked")
assert(theirs.TrainButton.points[1][2] == window, "their Train button lies where ours is painted")
page.scripts.OnUpdate(page)
local painted = page.look.rows[1]
assert(painted and painted.name.words == "Growl" and painted.under.words == "on your pet", "our row over theirs")
assert(page.detail.name.words == "Great Stamina", "what is picked in their list is told about")
selected = 5
page.scripts.OnUpdate(page)
assert(page.detail.name.words == "Natural Armor", "and follows their pick")
assert(page.picked == page.list.items[1] and page.picked.wild, "the first wild rank has its beasts")
filters.used = false
window:Refresh()
assert(page.hint.words:find("Used"), "what the filter keeps from us is told")
filters.used = true
page.scripts.OnHide(page)
assert(theirs.strata == "LOW" and theirs.ScrollBox.strata == "LOW", "another page covers theirs")
assert(theirs.CloseButton.strata == "HIGH", "their cross still closes the trainer")
window:Refresh()
assert(theirs.strata == "HIGH")

window:Go("beasts")
local beasts = window.beasts
assert(beasts.level == 38 and beasts.picked.name == "Broken Tooth", "the best beast for the hunter's level")
assert(beasts.detail.shown and beasts.detail.how.words:find("Rare"), "and how to get it")
assert(beasts.detail.model.npc == 2850, "with the beast's model")

-- followed on our tracker when it is there
local sent
env.QuestTrackerProAPI = {
    ShowsExternalSections = function() return true end,
    SetExternalSection = function(_, data) sent = data end,
}
Pet.Track({ name = "Broken Tooth", map = 1418, x = 60, y = 30, lines = { "Badlands" } })
assert(Pet.IsTracked("Broken Tooth") and sent.title == "Broken Tooth" and sent.lines[1] == "Badlands")
assert(sent.stop, "and can be let go from there")
sent.stop()
assert(sent == nil and not Pet.IsTracked("Broken Tooth"))
env.QuestTrackerProAPI = nil
Pet.Track({ name = "Broken Tooth", map = 1418, x = 60, y = 30, lines = { "Badlands" } })
assert(Pet.IsTracked("Broken Tooth"), "and beside the game's tracker without ours")
window:Refresh()
assert(beasts.detail.track.label == "Stop tracking", "the button says what it will do")
print("PASS tracking a beast")

window:Hide()
assert(theirs.strata == "MEDIUM" and theirs.alpha == 1 and theirs.ScrollBox.strata == "HIGH", "all given back")
assert(theirs.TrainButton.points[1][1] == "BOTTOMRIGHT", "and its Train button is back in its place")
fire("TRAINER_SHOW")
assert(window.shown)
fire("TRAINER_CLOSED")
assert(not window.shown, "the game closed the trainer")

trainerType = 0
fire("TRAINER_SHOW")
assert(not window.shown, "nothing of ours at a class trainer")

trainerType, pad = 3, true
fire("TRAINER_SHOW")
assert(not window.shown, "with a controller the game's window stays alone")
-- no pet out: the game's window stays
pad = false
env.UnitExists = function(unit) return unit ~= "pet" end
fire("TRAINER_SHOW")
assert(not window.shown, "nothing of ours to show without a pet")
print("PASS pet training window")
