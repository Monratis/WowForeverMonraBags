-- Monra UI modules (modules/): the community chat keeps a reader's place, nameplates change their kind with the
-- unit's side and a cast without a duration object is still counted. The bag simulator does not carry these
-- modules, so each file is loaded into the small stand-in of tools/sim/modules.lua.

local Modules = require("modules")
local blank, environment, load = Modules.blank, Modules.environment, Modules.load

-- Community chat -----------------------------------------------------------
do
    local function message(n, words)
        return { messageId = { epoch = n * 1000000, position = 0 }, content = words or ("line " .. n),
            author = { name = "Ann" } }
    end
    local messages = {}
    for n = 1, 10 do messages[n] = message(n) end

    -- the parts of ScrollingMessageFrame the page relies on: the offset counts from the newest line
    local log = blank({ lines = {}, offset = 0, clears = 0 })
    function log:Clear() self.lines, self.offset, self.clears = {}, 0, self.clears + 1 end
    function log:AddMessage(line) self.lines[#self.lines + 1] = line end
    function log:GetScrollOffset() return self.offset end
    function log:SetScrollOffset(n) self.offset = n end

    local start, pages
    local Kit = blank({
        Window = function(opts) pages = opts.pages return blank({ title = blank(), sub = blank() }) end,
        List = function() return blank() end,
        Button = function() return blank() end,
        Paragraph = function() return blank({ GetStringHeight = function() return 10 end }) end,
        Heading = function() return blank() end,
        Text = function() return blank() end,
        Tex = function() return blank() end,
    })
    -- the painted pieces: widgets that take anything
    local function widget() return blank({ words = blank(), line = blank(),
        GetText = function() return "" end }) end
    local Look = blank({ W = 420, list = function(page) page.list, page.empty = blank(), blank() end,
        drawer = function() end, showDrawer = function() end, words = widget, field = widget, ground = widget,
        img = widget, subtabs = function() end, menu = function() end })
    local Painted = blank({ button = widget, words = widget, slice = widget, place = function() end,
        color = function() end })
    local env = environment({
        MonraUI = { UI = blank({ Kit = Kit, SocialLook = Look, Painted = Painted, Secret = function() return false end,
            Module = function(_, fn) start = fn end }) },
        CreateFrame = function(kind)
            if kind == "ScrollingMessageFrame" then return log end
            return blank()
        end,
        StaticPopupDialogs = {},
        Enum = {},
        date = os.date,
        C_Club = blank({
            GetSubscribedClubs = function() return { { clubId = 1, name = "Club", clubType = 0 } } end,
            GetStreams = function() return { { streamId = 2, name = "General" } } end,
            GetClubMembers = function() return {} end,
            GetMessageRanges = function() return { { newestMessageId = {} } } end,
            GetMessagesBefore = function() return messages end,
        }),
        C_ChatInfo = false,
    })
    load("modules/MonraUISocial/SocialWindow.lua", env)
    start()

    local def
    for _, p in ipairs(pages) do
        if p.key == "communities" then def = p end
    end
    local page = blank({ lists = {} })
    def.build(page)
    def.refresh(page)
    assert(#log.lines == 10 and log.clears == 1, "the history is written")

    log.offset = 4 -- line 6 is at the foot
    def.refresh(page)
    assert(log.clears == 1 and log.offset == 4, "nothing new: the log is left alone")

    messages[11] = message(11)
    def.refresh(page)
    assert(#log.lines == 11 and log.offset == 5, "a new line keeps the reader's place")

    messages[6] = message(6, "edited")
    def.refresh(page)
    assert(log.lines[6]:find("edited", 1, true) and log.offset == 5, "an edit shows, the place stays")

    log.offset = 0
    messages[11].destroyed = true
    def.refresh(page)
    assert(#log.lines == 10 and log.offset == 0, "a deleted line goes; a reader at the foot stays there")
end

-- Nameplates ---------------------------------------------------------------
do
    local hostile, added = true, 0
    local widget, _, made = Modules.widgets()
    local function edges() return { widget(), widget(), widget(), widget() } end

    local base = widget()
    local softIgnored = false
    local softFrame = widget()
    softFrame.SetIgnoreParentAlpha = function(_, v) softIgnored = v end
    base.UnitFrame = widget()
    base.UnitFrame.SoftTargetFrame = softFrame
    base.UnitFrame.CastBarsContainer = false
    base.UnitFrame.AurasFrame = false
    base.UnitFrame.ClassificationFrame = false
    base.UnitFrame.HealthBarsContainer = false
    base.UnitFrame.WidgetContainer = false
    local db = {}
    local UI = blank({
        DB = function() return db end,
        Secret = function() return false end,
        Try = function(fn, ...) fn(...) return true end,
        Border = edges,
        Frames = blank({ plate = function() end, bar = function() local b = widget() b.bg = widget() return b end, font = widget, border = edges, Prediction = function() return { clip = widget() } end, Predict = function() end, Look = function() return { border = 1 } end }),
        Auras = blank({ List = widget }),
        Dots = blank(),
        Aggro = { IsTank = function() return false end, Colour = function() return { 1, 0, 0 } end },
    })
    local plate
    local env = environment({
        MonraUI = { UI = UI },
        CreateFrame = function() return widget() end,
        hooksecurefunc = function() end,
        C_NamePlate = blank({ GetNamePlateForUnit = function(unit) return unit == "nameplate1" and base or nil end }),
        C_Timer = blank(),
        UnitCanAttack = function() return hostile end,
        UnitIsFriend = function() return not hostile end,
        UnitExists = function() return false end,
        UnitName = function() return "Ann" end,
        UnitCastingInfo = function() return "Bolt", nil, 1, 1000, 3000 end,
        UnitCastingDuration = function() return nil end,
        UnitIsPlayer = function() return false end,
        UnitReaction = function() return 2 end,
        UnitClassification = function() return "normal" end,
        UnitClass = function() return "Mage", "MAGE" end,
        UnitLevel = function() return 10 end,
        UnitHealth = function() return 5 end,
        UnitHealthMax = function() return 10 end,
        UnitNameplateShowsWidgetsOnly = false, UnitIsUnit = false, UnitIsTapDenied = false,
        UnitThreatSituation = false, UnitDetailedThreatSituation = false, UnitHealthPercent = false,
        UnitGetTotalAbsorbs = false, GetRaidTargetIndex = false, C_TooltipInfo = false, GetComboPoints = false,
        UnitCreatureType = false, GetCreatureDifficultyColor = false, CreateColor = false,
        UnitChannelDuration = false, Enum = {},
        wipe = function(t) for k in pairs(t) do t[k] = nil end end,
    })
    load("modules/MonraUINameplates/Plates.lua", env)
    local Plates = UI.Plates
    local add = Plates.Added
    function Plates.Added(unit) added = added + 1 return add(unit) end

    Plates.Added("nameplate1")
    assert(softIgnored, "gamepad interact icon stays visible when the game's plate is hidden")
    for _, frame in ipairs(made) do
        if frame.scripts.OnEvent and frame.unit == "nameplate1" then plate = frame end
    end
    local event = plate.scripts.OnEvent

    plate.cast.time.words = "9.9"
    event(plate, "UNIT_SPELLCAST_START", "nameplate1")
    assert(plate.cast.from == 1 and plate.cast.to == 3, "no duration object: the cast's times are used")

    event(plate, "UNIT_FACTION", "nameplate1")
    assert(added == 1, "same side: only recoloured")
    hostile = false
    plate.combo[1]:Show()
    event(plate, "UNIT_FACTION", "nameplate1")
    assert(added == 2 and plate.nameOnly, "turned friendly: a bare name")
    assert(plate.edges.off and not plate.edges[1]:IsShown() and not plate.combo[1]:IsShown(),
        "no edge or combo point is left on it")
    -- WoW Forever player names carry a surname as the second return of UnitName
    local fontArgs = {}
    local realSetFont = plate.name.SetFont
    plate.name.SetFont = function(self, ...) fontArgs = { ... }; if realSetFont then return realSetFont(self, ...) end end
    env.RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 } }
    env.UnitIsPlayer = function() return true end
    env.UnitName = function() return "Jan", "Kowalski" end
    Plates.Added("nameplate1")
    assert(plate.name.words == "Jan Kowalski", "name-only shows first and surname for players")
    assert(fontArgs[2] == 15 and fontArgs[3] == "OUTLINE", "name-only uses larger outlined letters")
    env.UnitIsPlayer = function() return false end
    env.UnitName = function() return "Bob" end
    Plates.Added("nameplate1")
    assert(plate.name.words == "Bob", "NPC keeps its single name")
    env.RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 } }
    env.UnitIsPlayer = function() return true end
    env.UnitName = function() return "Jan Kowalski", "Ignored" end
    Plates.Added("nameplate1")
    assert(plate.name.words == "Jan Kowalski", "already combined name is not doubled")
    env.UnitIsPlayer = function() return false end
    env.UnitName = function() return "Ann" end
    hostile = true
    event(plate, "UNIT_FACTION", "nameplate1")
    assert(not plate.nameOnly and not plate.edges.off, "hostile again: the whole plate")
    assert(fontArgs[2] == 11 and fontArgs[3] == "", "back to bar: normal plate font")

    -- a mailbox: nothing of ours over it, the game shows its name without health or level
    env.UnitIsGameObject = function() return true end
    Plates.Added("nameplate1")
    assert(not plate.unit and not plate:IsShown(), "a game object keeps the game's plate")
    assert(not Plates.CountsFor("nameplate1"), "and we count no quest on it")
end
