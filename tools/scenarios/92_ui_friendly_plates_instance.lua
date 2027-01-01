-- Friendly nameplates in dungeons (EllesmereUI-style): CVars and shared font objects.
local Modules = require("modules")
local blank, environment, load = Modules.blank, Modules.environment, Modules.load

do
    local db, cvars, inside, combat = {}, {
        nameplateShowOnlyNameForFriendlyPlayerUnits = "0",
        nameplateUseClassColorForFriendlyPlayerUnitNames = "0",
        nameplateShowFriendlyNPCs = "1",
    }, true, false
    local timers = {}
    local hooks = {}

    local function makeFont(face, size, flags)
        local obj = { face = face, size = size, flags = flags, calls = {} }
        function obj:GetFont() return self.face, self.size, self.flags end
        function obj:SetFont(f, s, fl)
            self.face, self.size, self.flags = f, s, fl
            self.calls[#self.calls + 1] = { f, s, fl }
        end
        return obj
    end

    local plainRoman = makeFont("Fonts\\FRIZQT__.TTF", 12, "SLUG")
    local plainObj = makeFont("Fonts\\FRIZQT__.TTF", 12, "SLUG")
    plainObj.members = { roman = plainRoman }
    function plainObj:GetFontObjectForAlphabet(a) return self.members[a] end

    local outObj = makeFont("Fonts\\FRIZQT__.TTF", 12, "NORMAL, OUTLINE")
    local widget, _, made = Modules.widgets()
    local function edges() return { widget(), widget(), widget(), widget() } end
    local UI = blank({
        DB = function() return db end,
        Secret = function() return false end,
        Try = function(fn, ...) fn(...) return true end,
        ReadableFont = function() return "Fonts\\ARIALN.TTF" end,
        Border = edges,
        Frames = blank({
            plate = function() end,
            bar = function() local b = widget() b.bg = widget() return b end,
            font = widget,
            border = edges,
            Prediction = function() return { clip = widget() } end,
            Predict = function() end,
            Look = function() return { border = 1, font = 2 } end,
        }),
        Auras = blank({ List = widget }),
        Dots = blank(),
        Aggro = { IsTank = function() return false end, Colour = function() return { 1, 0, 0 } end },
    })

    local driver = { OnNamePlateAdded = function() end, UpdateNamePlateOptions = function() end }
    local env = environment({
        MonraUI = { UI = UI },
        CreateFrame = function() return widget() end,
        hooksecurefunc = function(tbl, key, fn)
            hooks[key] = fn
        end,
        C_NamePlate = blank({ GetNamePlates = function() return {} end, GetNamePlateForUnit = function() return nil end }),
        C_Timer = blank({ After = function(_, fn) timers[#timers + 1] = fn end }),
        NamePlateDriverFrame = driver,
        SystemFont_NamePlate = plainObj,
        SystemFont_NamePlate_Outlined = outObj,
        STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF",
        GetCVar = function(name) return cvars[name] end,
        SetCVar = function(name, value) cvars[name] = tostring(value) end,
        IsInInstance = function() return inside, inside and "party" or "none" end,
        InCombatLockdown = function() return combat end,
        UnitClass = function() return "Druid", "DRUID" end,
        UnitNameplateShowsWidgetsOnly = false, UnitIsUnit = false, UnitIsTapDenied = false,
        UnitThreatSituation = false, UnitDetailedThreatSituation = false, UnitHealthPercent = false,
        UnitGetTotalAbsorbs = false, GetRaidTargetIndex = false, C_TooltipInfo = false, GetComboPoints = false,
        UnitCreatureType = false, GetCreatureDifficultyColor = false, CreateColor = false,
        UnitChannelDuration = false, Enum = {},
        wipe = function(t) for k in pairs(t) do t[k] = nil end end,
    })
    env._G = env
    load("modules/MonraUINameplates/Plates.lua", env)
    local Plates = UI.Plates
    Plates.Build()

    -- Name only inside a dungeon: CVars flipped, missing CVar casing skipped, fonts overridden with OUTLINE + SLUG
    assert(cvars.nameplateShowOnlyNameForFriendlyPlayerUnits == "1", "name-only CVar on")
    assert(cvars.nameplateUseClassColorForFriendlyPlayerUnitNames == "1", "class color CVar on")
    assert(cvars.nameplateShowFriendlyNPCs == "0", "friendly NPC plates hidden in dungeon")
    assert(cvars.nameplateShowFriendlyNpcs == nil, "missing CVar casing is never written")
    assert(plainObj.face == "Fonts\\ARIALN.TTF" and plainObj.size == 17 and plainObj.flags == "SLUG, OUTLINE",
        "plain nameplate font gets readable face, scaled size and OUTLINE preserving SLUG")
    assert(plainRoman.face == "Fonts\\ARIALN.TTF" and plainRoman.size == 17 and plainRoman.flags == "SLUG, OUTLINE",
        "alphabet member font also updated")
    assert(outObj.face == "Fonts\\ARIALN.TTF" and outObj.size == 17 and outObj.flags == "NORMAL, OUTLINE",
        "already outlined font keeps its flags without duplicating OUTLINE")

    -- UpdateNamePlateOptions hook triggers restore-first font re-apply on next tick
    local callsBefore = #plainObj.calls
    assert(hooks.UpdateNamePlateOptions, "hooked UpdateNamePlateOptions")
    hooks.UpdateNamePlateOptions()
    assert(#timers > 0, "font re-apply is deferred")
    local queued = table.remove(timers)
    queued()
    assert(#plainObj.calls == callsBefore + 2, "force re-apply restores original then re-sets ours")

    -- Leaving the dungeon restores friendly NPC CVar while keeping player name-only active
    inside = false
    Plates.SyncFriendly()
    assert(cvars.nameplateShowFriendlyNPCs == "1", "friendly NPC CVar restored outside dungeon")
    assert(cvars.nameplateShowOnlyNameForFriendlyPlayerUnits == "1", "name-only CVar stays on")

    -- Combat lockdown defers CVar changes until PLAYER_REGEN_ENABLED
    inside = true
    combat = true
    Plates.SyncFriendly()
    assert(cvars.nameplateShowFriendlyNPCs == "1", "CVars are not changed in combat")
    combat = false
    local eventsFrame
    for _, f in ipairs(made) do
        if f.scripts and f.scripts.OnEvent then eventsFrame = f end
    end
    assert(eventsFrame, "event frame captured")
    eventsFrame.scripts.OnEvent(eventsFrame, "PLAYER_REGEN_ENABLED")
    assert(cvars.nameplateShowFriendlyNPCs == "0", "CVars applied on PLAYER_REGEN_ENABLED")

    -- Switching to "game" restores every saved CVar and both font objects
    Plates.Settings().friends = "game"
    Plates.Apply()
    assert(cvars.nameplateShowOnlyNameForFriendlyPlayerUnits == "0", "name-only restored")
    assert(cvars.nameplateUseClassColorForFriendlyPlayerUnitNames == "0", "class color restored")
    assert(cvars.nameplateShowFriendlyNPCs == "1", "NPC CVar restored")
    assert(db.platesFriendlyWas == nil, "saved table cleared once everything is restored")
    assert(plainObj.face == "Fonts\\FRIZQT__.TTF" and plainObj.size == 12 and plainObj.flags == "SLUG",
        "plain nameplate font restored")
    assert(plainRoman.face == "Fonts\\FRIZQT__.TTF" and plainRoman.size == 12 and plainRoman.flags == "SLUG",
        "alphabet member font restored")
    assert(outObj.face == "Fonts\\FRIZQT__.TTF" and outObj.size == 12 and outObj.flags == "NORMAL, OUTLINE",
        "outlined nameplate font restored")

    -- Switching to "bar" turns name-only off and keeps fonts untouched
    Plates.Settings().friends = "bar"
    Plates.Apply()
    assert(cvars.nameplateShowOnlyNameForFriendlyPlayerUnits == "0", "bar mode turns name-only off")
    assert(cvars.nameplateUseClassColorForFriendlyPlayerUnitNames == "1", "bar mode applies class color CVar")
    assert(cvars.nameplateShowFriendlyNPCs == "0", "bar mode hides friendly NPC plates in dungeon")
    assert(plainObj.face == "Fonts\\FRIZQT__.TTF", "bar mode does not override Blizzard fonts")
    print("PASS friendly plates in instance")
end
